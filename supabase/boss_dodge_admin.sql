-- ============================================================
-- 친구할까 — 보스 공격 예고(장판) + 회피 판정 (2026-12-10) · admin_town(테스트 서버)
-- ============================================================
-- 기존: pt_boss_tick 이 6초마다 생존자 한 명에게 무조건 확정 피해.
-- 변경: 보스가 1.2초 동안 붉은 장판(반경 68px, 1~2개)을 예고한 뒤 폭발한다.
--       폭발 순간 장판 밖에 있으면 피해 0(회피), 안에 있으면
--       클라이언트가 pt_boss_take_hit 을 호출해 서버가 실제 피해를 적용한다.
--       (서버는 예고 순번·대상·시간을 정하고, 피해량·방어구 감쇄·down 상태를 검증)
-- 기존 boss_participants 하트비트 / 7초 부활 / prune 로직은 그대로 둔다.
-- admin_town 은 테이블 컬럼 권한(grant select (컬럼...))을 쓰므로 새 컬럼을 따로 허용한다.
-- ============================================================

-- ---------- 1. 예고 장판 상태 ----------
alter table admin_town.boss_room add column if not exists atk_seq bigint not null default 0;
alter table admin_town.boss_room add column if not exists atk_at timestamptz;
alter table admin_town.boss_room add column if not exists atk_targets jsonb not null default '[]'::jsonb;
alter table admin_town.boss_participants add column if not exists last_atk_seq bigint not null default 0;

grant select (atk_seq, atk_at, atk_targets) on admin_town.boss_room to anon, authenticated;
grant select (last_atk_seq) on admin_town.boss_participants to anon, authenticated;

-- ---------- 2. tick: 확정 피해 제거 → 예고 장판 예약만 ----------
create or replace function admin_town.pt_boss_tick(p_lock boolean default true)
returns void language plpgsql security definer set search_path = admin_town as $$
declare r admin_town.boss_room; d record; tgt record; alives int; n int; tl jsonb;
begin
  if p_lock then
    select * into r from boss_room where id = 1 for update;
  else
    select * into r from boss_room where id = 1;
  end if;
  if not found then return; end if;

  -- 쓰러진 사람 7초 뒤 50% 체력으로 일어남
  update boss_participants
    set hp = greatest(1, round(max_hp * 0.5)::int), down_until = null
    where down_until is not null and down_until <= now();

  if r.status = 'dead' then
    if r.respawn_at is not null and r.respawn_at <= now() then
      select * into d from pt_boss_def(r.boss_idx);
      update boss_room set status = 'active', hp = d.boss_hp, max_hp = d.boss_hp,
        next_hit_at = now() + interval '4 seconds', last_hit = '{}'::jsonb,
        atk_at = null, atk_targets = '[]'::jsonb, respawn_at = null, updated_at = now()
        where id = 1;
      update boss_participants set hp = max_hp, damage = 0, down_until = null, last_atk_seq = 0
        where true;
    end if;
    return;
  end if;

  -- 보스 반격: 4.5~5.5초마다 장판을 1.2초 예고한 뒤 폭발.
  --   · 대상은 지금 살아있는 참여자 중 1명(2명 이상이면 55% 확률로 2명)
  --   · 실제 피해는 폭발 순간 클라이언트 위치 판정 후 pt_boss_take_hit 으로만 들어온다
  if now() >= r.next_hit_at then
    select count(*) into alives from boss_participants where down_until is null;
    if alives = 0 then
      update boss_room set next_hit_at = now() + interval '2 seconds',
        atk_at = null, atk_targets = '[]'::jsonb, updated_at = now()
        where id = 1;
      return;
    end if;

    n := case when alives >= 2 and random() < 0.55 then 2 else 1 end;
    tl := '[]'::jsonb;
    for tgt in select player_id, nick from boss_participants
                 where down_until is null order by random() limit n loop
      tl := tl || jsonb_build_array(jsonb_build_object('id', tgt.player_id, 'nick', tgt.nick));
    end loop;

    update boss_room set
      atk_seq     = r.atk_seq + 1,
      atk_at      = now() + interval '1.2 seconds',
      atk_targets = tl,
      last_hit    = '{}'::jsonb,
      next_hit_at = now() + interval '1.2 seconds' + ((3.3 + random()) * interval '1 second'),
      updated_at  = now()
      where id = 1;
  end if;
end $$;

-- ---------- 3. 폭발 순간 피격 RPC (장판 안에 있던 클라이언트만 호출) ----------
--   p_seq 는 화면에 보이던 예고 순번(atk_seq). 서버가 대상·순번·시간을 검증한다.
create or replace function admin_town.pt_boss_take_hit(p_id uuid, p_pin text, p_seq bigint)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; r admin_town.boss_room; dp admin_town.boss_participants;
  dmg int; cut int; at timestamptz; hp_after int; downed boolean; mx int;
begin
  p := pt_auth(p_id, p_pin);
  select * into r from boss_room where id = 1 for update;
  select * into dp from boss_participants where player_id = p_id;
  if not found then raise exception 'NOT_JOINED'; end if;
  if r.status <> 'active' then raise exception 'BOSS_DEAD'; end if;
  if p_seq is null or p_seq <> r.atk_seq then raise exception 'STALE_ATTACK'; end if;
  if r.atk_at is null or now() > r.atk_at + interval '3 seconds' then raise exception 'STALE_ATTACK'; end if;
  if dp.last_atk_seq >= p_seq then raise exception 'ALREADY_HIT'; end if;
  if dp.down_until is not null and dp.down_until > now() then raise exception 'DOWNED'; end if;
  if not exists (
      select 1 from jsonb_array_elements(r.atk_targets) e
       where (e->>'id')::uuid = p_id) then
    raise exception 'NOT_TARGET';
  end if;

  -- 보스 단계별 피해(16~24 / 24~34 / 32~44 / 42~58) − 방어구 강화 1당 1
  dmg := (array[16,24,32,42])[least(greatest(r.boss_idx,0),3) + 1]
       + floor(random() * ((array[8,10,12,16])[least(greatest(r.boss_idx,0),3) + 1] + 1))::int;
  select coalesce(armor_lv, 0) into cut from players where id = p_id;
  dmg := greatest(1, dmg - coalesce(cut, 0));

  update boss_participants
    set hp = greatest(0, hp - dmg),
        down_until = case when hp - dmg <= 0 then now() + interval '7 seconds' else down_until end,
        last_atk_seq = p_seq,
        last_seen = now()
    where player_id = p_id
    returning hp, max_hp, (down_until is not null and down_until > now()) into hp_after, mx, downed;

  at := now();
  update boss_room set
      last_hit = jsonb_build_object('id', p_id, 'nick', dp.nick, 'dmg', dmg, 'at', at, 'seq', p_seq),
      updated_at = now()
    where id = 1;

  return jsonb_build_object('ok', true, 'srv', now(), 'dmg', dmg, 'hp', hp_after,
    'max_hp', mx, 'down', downed, 'at', at, 'seq', p_seq);
end $$;

-- ---------- 4. 예고 장판 폴링 RPC (보스방에 있는 동안 1초 간격) ----------
create or replace function admin_town.pt_boss_atk(p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; r admin_town.boss_room; d record; me jsonb;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  perform pt_boss_tick(true);
  select * into r from boss_room where id = 1;
  select * into d from pt_boss_def(r.boss_idx);
  select jsonb_build_object('hp', hp, 'max_hp', max_hp,
      'down', (down_until is not null and down_until > now()))
    into me from boss_participants where player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(),
    'status', r.status,
    'attack', case when r.status = 'active' and r.atk_at is not null
                   then jsonb_build_object('seq', r.atk_seq, 'at', r.atk_at,
                         'targets', r.atk_targets, 'r', 68) end,
    'next_hit_at', r.next_hit_at,
    'last_hit', r.last_hit,
    'boss', jsonb_build_object('idx', r.boss_idx, 'id', d.boss_id, 'name', d.boss_name,
      'lv', d.boss_lv, 'hp', r.hp, 'max_hp', r.max_hp),
    'me', me);
end $$;

-- ---------- 5. state 에도 예고 정보 포함 (입장·새로고침·비트) ----------
create or replace function admin_town.pt_boss_state(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; r admin_town.boss_room; d record; j jsonb; me jsonb; rw jsonb; cnt int;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  perform pt_boss_tick(true);
  select * into r from boss_room where id = 1;
  select * into d from pt_boss_def(r.boss_idx);
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', player_id, 'nick', nick, 'avatar', avatar, 'job', job,
      'hp', hp, 'max_hp', max_hp, 'damage', damage,
      'down', (down_until is not null and down_until > now())
    ) order by want_dmg desc), '[]'::jsonb)
    into j from (select *, damage as want_dmg from boss_participants) s;
  select count(*) into cnt from boss_participants;
  select jsonb_build_object('hp', hp, 'max_hp', max_hp, 'job', job, 'joined', true,
      'heal_ready_at', heal_ready_at, 'down', (down_until is not null and down_until > now()))
    into me from boss_participants where player_id = p_id;
  select jsonb_build_object('gold', gold, 'item', item_id)
    into rw from boss_rewards where kill_no = r.kills and player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(),
    'boss', jsonb_build_object('idx', r.boss_idx, 'id', d.boss_id, 'name', d.boss_name,
      'lv', d.boss_lv, 'hp', r.hp, 'max_hp', r.max_hp, 'status', r.status, 'kills', r.kills,
      'respawn_at', r.respawn_at, 'next_hit_at', r.next_hit_at, 'last_hit', r.last_hit,
      'atk_seq', r.atk_seq, 'atk_at', r.atk_at, 'atk_targets', r.atk_targets),
    'count', cnt, 'players', j, 'me', me, 'reward', rw);
end $$;

grant execute on function admin_town.pt_boss_take_hit(uuid, text, bigint) to anon, authenticated;
grant execute on function admin_town.pt_boss_atk(uuid, text) to anon, authenticated;
