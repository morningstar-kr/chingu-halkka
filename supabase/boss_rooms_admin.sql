-- ============================================================
-- 친구할까 — 보스방 4종 분리 · 보스 선택 입장 (2026-12-10)
-- ============================================================
-- 기존: boss_room 한 줄(id=1)이 보스를 순환하며 4인이 함께 사냥.
-- 변경: 보스 4종마다 독립된 방(boss_room id 0~3, 방마다 4인 제한).
--   0 왕 젤리 슬라임(Lv.15 · 레어)   1 너구리 두목(Lv.20 · 에픽)
--   2 구름 왕 골렘(Lv.25 · 유니크)   3 버블 여왕 드래곤(Lv.35 · 전설)
--   · 각 방은 자기 보스만 처치 10초 뒤 다시 리스폰(순환 없음)
--   · 참여자는 boss_participants.room_id 로 방에 묶인다
--   · 입장 전 pt_boss_rooms 로 4개 방의 인원·HP·드랍 등급 조회
--   · pt_boss_enter(p_id,p_pin,p_boss_idx default 0) 로 방 선택 입장(하위 호환)
--   · tick / attack / take_hit(장판) / atk / heal 모두 방 단위로 동작
-- 테스트 서버(admin_town)용. 실서버 boss_rooms.sql 과 같은 내용, 스키마만 admin_town.
-- ============================================================

-- ---------- 1. 방 4개 + 참여자·보상에 room_id ----------
alter table admin_town.boss_room drop constraint if exists boss_room_id_check;
alter table admin_town.boss_participants add column if not exists room_id int not null default 0;
alter table admin_town.boss_rewards add column if not exists room_id int not null default 0;

-- 단일 방 시절 데이터는 그 방이 돌던 보스 번호의 방으로 옮긴다(진행 중 HP 유지)
do $$
declare k int;
begin
  if (select count(*) from admin_town.boss_room) = 1 then
    select boss_idx into k from admin_town.boss_room where id = 1;
    k := coalesce(k, 0);
    update admin_town.boss_participants set room_id = k where room_id = 0;
    update admin_town.boss_rewards set room_id = k;
    update admin_town.boss_room set id = k where id = 1 and k <> 1;
  end if;
end $$;

insert into admin_town.boss_room (id, boss_idx, status, hp, max_hp, next_hit_at)
select i, i, 'active', d.boss_hp, d.boss_hp, now() + interval '4 seconds'
  from generate_series(0, 3) as i
  join lateral admin_town.pt_boss_def(i) d on true
 where not exists (select 1 from admin_town.boss_room r where r.id = i);

update admin_town.boss_room set boss_idx = id where boss_idx <> id;

alter table admin_town.boss_room add constraint boss_room_id_check check (id between 0 and 3);
alter table admin_town.boss_participants drop constraint if exists boss_participants_room_chk;
alter table admin_town.boss_participants add constraint boss_participants_room_chk check (room_id between 0 and 3);
alter table admin_town.boss_rewards drop constraint if exists boss_rewards_room_chk;
alter table admin_town.boss_rewards add constraint boss_rewards_room_chk check (room_id between 0 and 3);

alter table admin_town.boss_rewards drop constraint if exists boss_rewards_pkey;
alter table admin_town.boss_rewards add constraint boss_rewards_pkey primary key (room_id, kill_no, player_id);

create index if not exists boss_participants_room_idx on admin_town.boss_participants (room_id);

-- ---------- 2. 방별 보스 등급 ----------
create or replace function admin_town.pt_boss_grade(p_idx int)
returns text language sql immutable as $$
  select (array['rare','epic','unique','legendary']::text[])[least(greatest(coalesce(p_idx, 0), 0), 3) + 1]
$$;

-- ---------- 3. 방 하나를 진행시키는 tick (리스폰 · 장판 예고) ----------
create or replace function admin_town.pt_boss_tick_room(p_room int, p_lock boolean default true)
returns void language plpgsql security definer set search_path = admin_town as $$
declare r admin_town.boss_room; d record; tgt record; alives int; n int; tl jsonb;
begin
  if p_lock then
    select * into r from boss_room where id = p_room for update;
  else
    select * into r from boss_room where id = p_room;
  end if;
  if not found then return; end if;

  -- 쓰러진 사람 7초 뒤 50% 체력으로 일어남
  update boss_participants
    set hp = greatest(1, round(max_hp * 0.5)::int), down_until = null
    where room_id = p_room and down_until is not null and down_until <= now();

  if r.status = 'dead' then
    if r.respawn_at is not null and r.respawn_at <= now() then
      select * into d from pt_boss_def(r.boss_idx);
      update boss_room set status = 'active', hp = d.boss_hp, max_hp = d.boss_hp,
        next_hit_at = now() + interval '4 seconds', last_hit = '{}'::jsonb,
        atk_at = null, atk_targets = '[]'::jsonb, respawn_at = null, updated_at = now()
        where id = p_room;
      update boss_participants set hp = max_hp, damage = 0, down_until = null, last_atk_seq = 0
        where room_id = p_room;
    end if;
    return;
  end if;

  -- 보스 반격: 4.5~5.5초마다 장판을 1.2초 예고한 뒤 폭발(방마다 독립)
  if now() >= r.next_hit_at then
    select count(*) into alives from boss_participants where room_id = p_room and down_until is null;
    if alives = 0 then
      update boss_room set next_hit_at = now() + interval '2 seconds',
        atk_at = null, atk_targets = '[]'::jsonb, updated_at = now()
        where id = p_room;
      return;
    end if;

    n := case when alives >= 2 and random() < 0.55 then 2 else 1 end;
    tl := '[]'::jsonb;
    for tgt in select player_id, nick from boss_participants
                 where room_id = p_room and down_until is null order by random() limit n loop
      tl := tl || jsonb_build_array(jsonb_build_object('id', tgt.player_id, 'nick', tgt.nick));
    end loop;

    update boss_room set
      atk_seq     = r.atk_seq + 1,
      atk_at      = now() + interval '1.2 seconds',
      atk_targets = tl,
      last_hit    = '{}'::jsonb,
      next_hit_at = now() + interval '1.2 seconds' + ((3.3 + random()) * interval '1 second'),
      updated_at  = now()
      where id = p_room;
  end if;
end $$;

-- 4개 방을 차례로 진행(방 번호 오름차순으로 잠가 교착을 피한다)
create or replace function admin_town.pt_boss_tick(p_lock boolean default true)
returns void language plpgsql security definer set search_path = admin_town as $$
declare k int;
begin
  for k in 0..3 loop
    perform pt_boss_tick_room(k, p_lock);
  end loop;
end $$;

-- ---------- 4. 보스 선택 목록 (4개 방 현재 인원·HP·드랍 등급) ----------
create or replace function admin_town.pt_boss_rooms(p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; k int; r admin_town.boss_room; d record; cnt int;
  arr jsonb := '[]'::jsonb; myroom int;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  for k in 0..3 loop perform pt_boss_tick_room(k, true); end loop;
  select room_id into myroom from boss_participants where player_id = p_id;
  for k in 0..3 loop
    select * into r from boss_room where id = k;
    select * into d from pt_boss_def(k);
    select count(*) into cnt from boss_participants where room_id = k;
    arr := arr || jsonb_build_array(jsonb_build_object(
      'idx', k, 'id', d.boss_id, 'name', d.boss_name, 'lv', d.boss_lv,
      'grade', pt_boss_grade(k),
      'hp', r.hp, 'max_hp', r.max_hp, 'status', r.status, 'kills', r.kills,
      'count', cnt, 'cap', 4, 'respawn_at', r.respawn_at));
  end loop;
  return jsonb_build_object('ok', true, 'srv', now(), 'rooms', arr, 'me', myroom);
end $$;

-- ---------- 5. 입장 (보스 선택 · 기본값 0 으로 하위 호환) ----------
drop function if exists admin_town.pt_boss_enter(uuid, text);
create or replace function admin_town.pt_boss_enter(p_id uuid, p_pin text, p_boss_idx int default 0)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; k int; cnt int; mx int; ex admin_town.boss_participants;
begin
  p := pt_auth(p_id, p_pin);
  k := coalesce(p_boss_idx, 0);
  if k < 0 or k > 3 then raise exception 'BAD_BOSS'; end if;
  perform pt_boss_prune();
  perform pt_boss_tick_room(k, true);   -- 방 행 잠금 → 동시 입장 정원 체크가 차례로 처리된다
  select * into ex from boss_participants where player_id = p_id;
  mx := pt_boss_maxhp(p.job, p.level, p.armor_lv, p.armor_grade);
  if ex.player_id is not null then
    if ex.room_id <> k then
      select count(*) into cnt from boss_participants where room_id = k;
      if cnt >= 4 then raise exception 'BOSS_FULL'; end if;
      update boss_participants
        set room_id = k, last_seen = now(), nick = p.nickname, avatar = p.avatar, job = p.job,
            max_hp = mx, hp = mx, damage = 0, down_until = null, last_atk_seq = 0, last_atk = null
        where player_id = p_id;
    else
      update boss_participants
        set last_seen = now(), nick = p.nickname, avatar = p.avatar, job = p.job,
            max_hp = mx, hp = least(mx, ex.hp + greatest(0, mx - ex.max_hp))
        where player_id = p_id;
    end if;
  else
    select count(*) into cnt from boss_participants where room_id = k;
    if cnt >= 4 then raise exception 'BOSS_FULL'; end if;
    insert into boss_participants (player_id, nick, avatar, job, hp, max_hp, room_id)
      values (p_id, p.nickname, p.avatar, p.job, mx, mx, k);
  end if;
  return pt_boss_state(p_id, p_pin);
end $$;

-- ---------- 6. 상태 (내가 들어가 있는 방 기준) ----------
create or replace function admin_town.pt_boss_state(p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; k int; r admin_town.boss_room; d record; j jsonb; me jsonb; rw jsonb; cnt int;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select room_id into k from boss_participants where player_id = p_id;
  if k is null then k := 0; end if;
  perform pt_boss_tick_room(k, true);
  select * into r from boss_room where id = k;
  select * into d from pt_boss_def(r.boss_idx);
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', player_id, 'nick', nick, 'avatar', avatar, 'job', job,
      'hp', hp, 'max_hp', max_hp, 'damage', damage,
      'down', (down_until is not null and down_until > now())
    ) order by want_dmg desc), '[]'::jsonb)
    into j from (select *, damage as want_dmg from boss_participants where room_id = k) s;
  select count(*) into cnt from boss_participants where room_id = k;
  select jsonb_build_object('hp', hp, 'max_hp', max_hp, 'job', job, 'joined', true,
      'heal_ready_at', heal_ready_at, 'down', (down_until is not null and down_until > now()))
    into me from boss_participants where player_id = p_id;
  select jsonb_build_object('gold', gold, 'item', item_id, 'equip', equip)
    into rw from boss_rewards where room_id = k and kill_no = r.kills and player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(),
    'room', k,
    'boss', jsonb_build_object('idx', r.boss_idx, 'id', d.boss_id, 'name', d.boss_name,
      'lv', d.boss_lv, 'hp', r.hp, 'max_hp', r.max_hp, 'status', r.status, 'kills', r.kills,
      'respawn_at', r.respawn_at, 'next_hit_at', r.next_hit_at, 'last_hit', r.last_hit,
      'atk_seq', r.atk_seq, 'atk_at', r.atk_at, 'atk_targets', r.atk_targets,
      'grade', pt_boss_grade(r.boss_idx)),
    'count', cnt, 'players', j, 'me', me, 'reward', rw);
end $$;

-- ---------- 7. 공격 · 처치 (그 방의 같은 보스가 10초 뒤 다시 나온다) ----------
create or replace function admin_town.pt_boss_attack(p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; r admin_town.boss_room; dp admin_town.boss_participants; k int;
  d int; bh int; kn int; g int; it text; who admin_town.boss_participants; myrw jsonb;
  eqg text; eqs text;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select * into dp from boss_participants where player_id = p_id;
  if dp.player_id is null then raise exception 'NOT_JOINED'; end if;
  k := dp.room_id;
  perform pt_boss_tick_room(k, true);
  select * into r from boss_room where id = k;
  select * into dp from boss_participants where player_id = p_id for update;
  if dp.down_until is not null and dp.down_until > now() then raise exception 'DOWNED'; end if;
  if r.status <> 'active' or r.hp <= 0 then raise exception 'BOSS_DEAD'; end if;
  if dp.last_atk is not null and dp.last_atk > now() - interval '280 milliseconds' then
    raise exception 'TOO_FAST';
  end if;

  d := case p.job
    when 'warrior' then 13 + p.level * 2
    when 'archer'  then  9 + p.level * 2
    when 'mage'    then 16 + p.level * 3
    when 'healer'  then  8 + p.level * 2
    else 10 + p.level * 2 end;
  d := d + p.weapon_lv * 4 + admin_town.pt_grade_atk(p.weapon_grade);   -- 무기 강화 + 등급
  d := d + floor(random() * 4)::int;
  if random() < 0.12 then d := d * 2; end if;

  update boss_participants set damage = damage + d, last_atk = now(), last_seen = now()
    where player_id = p_id;

  bh := r.hp - d;
  if bh <= 0 then
    kn := r.kills + 1;
    -- 그 방에 있는 참여자 전원에게 한 번만 정산 (+ 보스 등급 장비 65% 드랍)
    for who in select * from boss_participants where room_id = k loop
      g := 15 + floor(random() * 11)::int;
      it := null;
      if random() < 0.75 then
        it := (array['jelly_ball','clover','crystal_shard','star_seed','heart_gem'])[1 + floor(random() * 5)::int];
        insert into player_items (player_id, item_id, qty) values (who.player_id, it, 1)
          on conflict (player_id, item_id) do update set qty = player_items.qty + 1;
      end if;

      eqg := null; eqs := null;
      if random() < 0.65 then
        eqg := pt_boss_grade(r.boss_idx);
        eqs := case when random() < 0.5 then 'weapon' else 'armor' end;
        insert into player_equipments (player_id, slot, grade, enh_lv, equipped, source)
          values (who.player_id, eqs, eqg, 0, false, 'boss:' || r.boss_idx);
      end if;

      insert into boss_rewards (room_id, kill_no, player_id, gold, item_id, equip)
        values (k, kn, who.player_id, g, it,
          case when eqg is null then null else jsonb_build_object('grade', eqg, 'slot', eqs) end)
        on conflict (room_id, kill_no, player_id) do nothing;
      update players set gold = gold + g where id = who.player_id;
    end loop;

    -- 순환하지 않는다: 같은 방의 같은 보스가 10초 뒤 리스폰
    update boss_room set hp = 0, status = 'dead', kills = kn,
      respawn_at = now() + interval '10 seconds',
      last_hit = '{}'::jsonb, atk_at = null, atk_targets = '[]'::jsonb, updated_at = now()
      where id = k;
    select jsonb_build_object('gold', gold, 'item', item_id, 'equip', equip) into myrw
      from boss_rewards where room_id = k and kill_no = kn and player_id = p_id;
    return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', 0,
      'status', 'dead', 'kill_no', kn, 'reward', myrw, 'next_boss', r.boss_idx, 'room', k);
  end if;

  update boss_room set hp = bh, updated_at = now() where id = k;
  return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', bh, 'status', 'active', 'room', k);
end $$;

-- ---------- 8. 장판 폭발 피격 (그 방 기준) ----------
create or replace function admin_town.pt_boss_take_hit(p_id uuid, p_pin text, p_seq bigint)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; r admin_town.boss_room; dp admin_town.boss_participants; k int;
  dmg int; cut int; at timestamptz; hp_after int; downed boolean; mx int;
begin
  p := pt_auth(p_id, p_pin);
  select * into dp from boss_participants where player_id = p_id;
  if dp.player_id is null then raise exception 'NOT_JOINED'; end if;
  k := dp.room_id;
  perform pt_boss_tick_room(k, true);
  select * into r from boss_room where id = k;
  select * into dp from boss_participants where player_id = p_id for update;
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
    where id = k;

  return jsonb_build_object('ok', true, 'srv', now(), 'dmg', dmg, 'hp', hp_after,
    'max_hp', mx, 'down', downed, 'at', at, 'seq', p_seq, 'room', k);
end $$;

-- ---------- 9. 예고 장판 폴링 (그 방 기준) ----------
create or replace function admin_town.pt_boss_atk(p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; r admin_town.boss_room; d record; me jsonb; k int;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select room_id into k from boss_participants where player_id = p_id;
  if k is null then k := 0; end if;
  perform pt_boss_tick_room(k, true);
  select * into r from boss_room where id = k;
  select * into d from pt_boss_def(r.boss_idx);
  select jsonb_build_object('hp', hp, 'max_hp', max_hp,
      'down', (down_until is not null and down_until > now()))
    into me from boss_participants where player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(),
    'room', k,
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

-- ---------- 10. 힐 (같은 방 파티원만) ----------
create or replace function admin_town.pt_boss_heal(p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; dp admin_town.boss_participants; who admin_town.boss_participants;
  amt int; gain int; healed jsonb := '[]'::jsonb; st jsonb; k int;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select * into dp from boss_participants where player_id = p_id;
  if dp.player_id is null then raise exception 'NOT_JOINED'; end if;
  if p.job <> 'healer' then raise exception 'NOT_HEALER'; end if;
  k := dp.room_id;
  perform pt_boss_tick_room(k, true);
  select * into dp from boss_participants where player_id = p_id for update;
  if dp.heal_ready_at is not null and dp.heal_ready_at > now() then raise exception 'HEAL_COOLDOWN'; end if;
  amt := 22 + p.level * 2 + p.weapon_lv * 4 + admin_town.pt_grade_atk(p.weapon_grade);   -- 무기 등급·강화 = 힐량
  for who in select * from boss_participants where room_id = k and down_until is null loop
    gain := least(amt, who.max_hp - who.hp);
    if gain > 0 then
      update boss_participants set hp = hp + gain where player_id = who.player_id;
      healed := healed || jsonb_build_object('id', who.player_id, 'gain', gain);
    end if;
  end loop;
  update boss_participants set heal_ready_at = now() + interval '8 seconds' where player_id = p_id;
  st := pt_boss_state(p_id, p_pin);
  return st || jsonb_build_object('healed', healed, 'heal_amt', amt);
end $$;

grant execute on all functions in schema public to anon, authenticated;
