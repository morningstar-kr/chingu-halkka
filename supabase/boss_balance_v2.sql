-- ============================================================
-- 친구할까 — 4인 보스방 밸런스 재조정 (2026-12-09)
-- 3인 파티 · 보스별 권장 레벨/강화 기준 클리어 타임
--   1 왕 젤리 슬라임   Lv.15 · 무기/방어구 +2  → 5분 (300초)
--   2 너구리 두목      Lv.20 · +3              → 6분 (360초)
--   3 구름 왕 골렘     Lv.25 · +4              → 7분 (420초)
--   4 버블 여왕 드래곤 Lv.35 · +5              → 9분 (540초)
-- 체력은 서버 pt_boss_attack 실제 데미지(무기강화 + 크리 12%)와
-- 모바일 연타 2.5타/초(직업 쿨다운 반영) 시뮬레이션으로 산출.
-- ============================================================

-- ---------- 1. 보스 정의: 레벨 + 새 최대 HP ----------
drop function if exists public.pt_boss_def(int);
create or replace function public.pt_boss_def(p_idx int)
returns table(boss_id text, boss_name text, boss_lv int, boss_hp int)
language sql immutable as $$
  select t.boss_id, t.boss_name, t.boss_lv, t.boss_hp from (values
    (0, 'jellyboss',   '왕 젤리 슬라임',   15, 126800),
    (1, 'raccoonboss', '너구리 두목',      20, 194800),
    (2, 'cloudboss',   '구름 왕 골렘',     25, 277000),
    (3, 'dragonboss',  '버블 여왕 드래곤', 35, 465000)
  ) as t(i, boss_id, boss_name, boss_lv, boss_hp) where t.i = p_idx;
$$;

-- ---------- 2. 반격 피해: 보스 단계별 스케일링 ----------
create or replace function public.pt_boss_tick(p_lock boolean default true)
returns void language plpgsql security definer set search_path = public as $$
declare r public.boss_room; d record; tgt public.boss_participants; dmg int; cut int;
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
        next_hit_at = now() + interval '6 seconds', last_hit = '{}'::jsonb, respawn_at = null,
        updated_at = now()
        where id = 1;
      update boss_participants set hp = max_hp, damage = 0, down_until = null where true;
    end if;
    return;
  end if;

  -- 보스 반격: 6초마다 살아있는 참가자 한 명에게 피해 (단계별 16~24 / 24~34 / 32~44 / 42~58)
  if now() >= r.next_hit_at then
    select * into tgt from boss_participants where down_until is null
      order by random() limit 1;
    if found then
      dmg := (array[16,24,32,42])[least(greatest(r.boss_idx,0),3) + 1]
           + floor(random() * ((array[8,10,12,16])[least(greatest(r.boss_idx,0),3) + 1] + 1))::int;
      select coalesce(armor_lv, 0) into cut from players where id = tgt.player_id;
      dmg := greatest(1, dmg - coalesce(cut, 0));
      update boss_participants
        set hp = greatest(0, hp - dmg),
            down_until = case when hp - dmg <= 0 then now() + interval '7 seconds' else down_until end
        where player_id = tgt.player_id;
      update boss_room set last_hit = jsonb_build_object(
          'id', tgt.player_id, 'nick', tgt.nick, 'dmg', dmg, 'at', now()),
        next_hit_at = now() + interval '6 seconds', updated_at = now()
        where id = 1;
    else
      update boss_room set next_hit_at = now() + interval '6 seconds' where id = 1;
    end if;
  end if;
end $$;

-- ---------- 3. 보스 상태에 레벨 포함 ----------
create or replace function public.pt_boss_state(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; r public.boss_room; d record; j jsonb; me jsonb; rw jsonb; cnt int;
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
      'respawn_at', r.respawn_at, 'next_hit_at', r.next_hit_at, 'last_hit', r.last_hit),
    'count', cnt, 'players', j, 'me', me, 'reward', rw);
end $$;

-- ---------- 4. 현재 방 상태 즉시 새 체력으로 리셋 ----------
alter table public.boss_room alter column hp set default 126800;
alter table public.boss_room alter column max_hp set default 126800;

-- 지금 살아 있는 보스를 새 최대 체력으로 가득 채운다 (현재 슬라임 1,200 HP → 126,800)
update public.boss_room
  set hp = case boss_idx when 0 then 126800 when 1 then 194800 when 2 then 277000 else 465000 end,
      max_hp = case boss_idx when 0 then 126800 when 1 then 194800 when 2 then 277000 else 465000 end,
      next_hit_at = now() + interval '6 seconds',
      last_hit = '{}'::jsonb,
      updated_at = now()
  where id = 1 and status = 'active';
