-- ============================================================
-- 친구할까 — [테스트 서버 admin_town] 등급 장비 · +10강 강화(파괴) · 유저 경매장 (2026-12-10)
-- project: mlaubaiaijykufssfdmj (pixel-town) / admin_town
-- 재실행 안전(idempotent)
-- ============================================================

-- ---------- 1. 플레이어에 장착 등급 컬럼 ----------
alter table admin_town.players add column if not exists weapon_grade text not null default 'normal';
alter table admin_town.players add column if not exists armor_grade  text not null default 'normal';

do $$
begin
  begin alter table admin_town.players drop constraint players_weapon_grade_chk; exception when undefined_object then null; end;
  alter table admin_town.players add constraint players_weapon_grade_chk
    check (weapon_grade in ('normal','rare','epic','unique','legendary'));
  begin alter table admin_town.players drop constraint players_armor_grade_chk; exception when undefined_object then null; end;
  alter table admin_town.players add constraint players_armor_grade_chk
    check (armor_grade in ('normal','rare','epic','unique','legendary'));
  -- 강화 상한 +5 → +10
  begin alter table admin_town.players drop constraint players_weapon_lv_check; exception when undefined_object then null; end;
  alter table admin_town.players add constraint players_weapon_lv_check check (weapon_lv between 0 and 10);
  begin alter table admin_town.players drop constraint players_armor_lv_check; exception when undefined_object then null; end;
  alter table admin_town.players add constraint players_armor_lv_check check (armor_lv between 0 and 10);
end $$;

-- 컬럼 권한 다시 (등급 포함, pin_hash 는 제외)
revoke all on admin_town.players from anon, authenticated;
grant select (id, nickname, gold, level, exp, avatar, title, bio, items, job,
              weapon_lv, armor_lv, weapon_grade, armor_grade, last_seen, created_at)
  on admin_town.players to anon, authenticated;

-- ---------- 2. 등급 헬퍼 ----------
create or replace function admin_town.pt_grade_rank(p_grade text)
returns int language sql immutable as $$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then 1 when 'epic' then 2 when 'unique' then 3 when 'legendary' then 4 else 0 end
$$;

create or replace function admin_town.pt_grade_atk(p_grade text)
returns int language sql immutable as $$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then 6 when 'epic' then 14 when 'unique' then 24 when 'legendary' then 38 else 0 end
$$;

create or replace function admin_town.pt_grade_hp(p_grade text)
returns int language sql immutable as $$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then 24 when 'epic' then 55 when 'unique' then 95 when 'legendary' then 150 else 0 end
$$;

create or replace function admin_town.pt_grade_name(p_grade text)
returns text language sql immutable as $$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then '레어' when 'epic' then '에픽' when 'unique' then '유니크'
    when 'legendary' then '전설' else '일반' end
$$;

-- ---------- 3. 장비 인벤토리 ----------
create table if not exists admin_town.player_equipments (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references admin_town.players(id) on delete cascade,
  slot text not null check (slot in ('weapon','armor')),
  grade text not null default 'normal' check (grade in ('normal','rare','epic','unique','legendary')),
  enh_lv int not null default 0 check (enh_lv between 0 and 10),
  equipped boolean not null default false,
  source text,
  created_at timestamptz not null default now()
);
create index if not exists player_equipments_player_idx
  on admin_town.player_equipments (player_id, slot, equipped desc, created_at desc);
create unique index if not exists player_equipments_one_equipped
  on admin_town.player_equipments (player_id, slot) where equipped;
alter table admin_town.player_equipments enable row level security;
revoke all on admin_town.player_equipments from anon, authenticated;

-- ---------- 4. 경매장 매물 ----------
create table if not exists admin_town.market_listings (
  id bigserial primary key,
  seller_id uuid not null references admin_town.players(id) on delete cascade,
  kind text not null check (kind in ('equip','item')),
  item_id text,
  qty int,
  grade text,
  slot text,
  enh_lv int,
  price int not null check (price between 10 and 1000000),
  created_at timestamptz not null default now()
);
create index if not exists market_listings_created_idx on admin_town.market_listings (created_at desc);
create index if not exists market_listings_seller_idx on admin_town.market_listings (seller_id, created_at desc);
alter table admin_town.market_listings enable row level security;
revoke all on admin_town.market_listings from anon, authenticated;

-- ---------- 5. 보스 보상에 장비 드랍 기록 ----------
alter table admin_town.boss_rewards add column if not exists equip jsonb;
alter table admin_town.enhance_log add column if not exists destroyed boolean not null default false;

-- ---------- 6. 내 정보(장비 등급·보너스 포함) ----------
create or replace function admin_town.pt_me(p admin_town.players)
returns jsonb language sql immutable as $$
  select jsonb_build_object('id',p.id,'nickname',p.nickname,'gold',p.gold,'level',p.level,
    'exp',p.exp,'avatar',p.avatar,'title',p.title,'bio',p.bio,'items',to_jsonb(p.items),
    'job',p.job,'weapon_lv',p.weapon_lv,'armor_lv',p.armor_lv,
    'weapon_grade',coalesce(p.weapon_grade,'normal'),'armor_grade',coalesce(p.armor_grade,'normal'),
    'atk_bonus', p.weapon_lv * 4 + admin_town.pt_grade_atk(coalesce(p.weapon_grade,'normal')),
    'hp_bonus',  p.armor_lv * 15 + admin_town.pt_grade_hp(coalesce(p.armor_grade,'normal')),
    'dmg_cut',p.armor_lv,
    'mission_done',coalesce(p.mission_done,0))
$$;

-- ---------- 7. 최대 HP: 등급 HP + 강화 1당 +15 ----------
drop function if exists admin_town.pt_boss_maxhp(text, int);
drop function if exists admin_town.pt_boss_maxhp(text, int, int);
create or replace function admin_town.pt_boss_maxhp(p_job text, p_level int, p_armor_lv int default 0, p_armor_grade text default 'normal')
returns int language sql immutable as $$
  select (case p_job
    when 'warrior' then 140 + p_level * 14
    when 'archer'  then 100 + p_level * 10
    when 'mage'    then  90 + p_level * 9
    when 'healer'  then 105 + p_level * 10
    else 100 + p_level * 10 end)
    + greatest(0, least(10, coalesce(p_armor_lv,0))) * 15
    + admin_town.pt_grade_hp(coalesce(p_armor_grade,'normal'))
$$;

-- ---------- 8. 장비 상태 미러링(장착 장비 → players 컬럼) ----------
create or replace function admin_town.pt_equip_mirror(p_player uuid)
returns void language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; mx int;
begin
  update players pl set
    weapon_lv    = coalesce((select e.enh_lv from player_equipments e
                              where e.player_id = p_player and e.slot = 'weapon' and e.equipped limit 1), pl.weapon_lv),
    weapon_grade = coalesce((select e.grade from player_equipments e
                              where e.player_id = p_player and e.slot = 'weapon' and e.equipped limit 1), pl.weapon_grade),
    armor_lv     = coalesce((select e.enh_lv from player_equipments e
                              where e.player_id = p_player and e.slot = 'armor' and e.equipped limit 1), pl.armor_lv),
    armor_grade  = coalesce((select e.grade from player_equipments e
                              where e.player_id = p_player and e.slot = 'armor' and e.equipped limit 1), pl.armor_grade)
    where pl.id = p_player;

  select * into p from players where id = p_player;
  if found then
    mx := admin_town.pt_boss_maxhp(p.job, p.level, p.armor_lv, p.armor_grade);
    update boss_participants
      set max_hp = mx, hp = least(mx, greatest(1, hp + (mx - max_hp)))
      where player_id = p_player;
  end if;
end $$;

-- ---------- 9. 장비 보유/장착 ----------
-- 레거시 계정(장비 행 없음)은 현재 players 값을 그대로 장착 장비로 승계한다.
create or replace function admin_town.pt_equip_ensure(p_player uuid)
returns void language plpgsql security definer set search_path = admin_town as $$
declare w int; a int; e admin_town.player_equipments;
begin
  select weapon_lv, armor_lv into w, a from players where id = p_player;
  if not exists (select 1 from player_equipments where player_id = p_player and slot = 'weapon') then
    insert into player_equipments (player_id, slot, grade, enh_lv, equipped, source)
      values (p_player, 'weapon', 'normal', greatest(0, least(10, coalesce(w,0))), true, 'starter');
  end if;
  if not exists (select 1 from player_equipments where player_id = p_player and slot = 'armor') then
    insert into player_equipments (player_id, slot, grade, enh_lv, equipped, source)
      values (p_player, 'armor', 'normal', greatest(0, least(10, coalesce(a,0))), true, 'starter');
  end if;
  -- 행은 있는데 장착된 것이 없으면 가장 좋은 장비를 장착
  if not exists (select 1 from player_equipments where player_id = p_player and slot = 'weapon' and equipped) then
    update player_equipments set equipped = true where id = (
      select id from player_equipments where player_id = p_player and slot = 'weapon'
        order by admin_town.pt_grade_rank(grade) desc, enh_lv desc, created_at desc limit 1);
  end if;
  if not exists (select 1 from player_equipments where player_id = p_player and slot = 'armor' and equipped) then
    update player_equipments set equipped = true where id = (
      select id from player_equipments where player_id = p_player and slot = 'armor'
        order by admin_town.pt_grade_rank(grade) desc, enh_lv desc, created_at desc limit 1);
  end if;
  perform admin_town.pt_equip_mirror(p_player);
end $$;

create or replace function admin_town.pt_equip_state(p_player uuid)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; jj jsonb;
begin
  select * into p from players where id = p_player;
  if not found then raise exception 'NO_PLAYER'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', e.id, 'slot', e.slot, 'grade', e.grade, 'enh_lv', e.enh_lv, 'equipped', e.equipped,
      'rank', admin_town.pt_grade_rank(e.grade),
      'atk', admin_town.pt_grade_atk(e.grade) + e.enh_lv * 4,
      'hp',  admin_town.pt_grade_hp(e.grade) + e.enh_lv * 15,
      'created_at', e.created_at
    ) order by e.equipped desc, admin_town.pt_grade_rank(e.grade) desc, e.enh_lv desc, e.created_at desc), '[]'::jsonb)
    into jj from player_equipments e where e.player_id = p_player;
  return jsonb_build_object('ok', true, 'srv', now(), 'equips', jj, 'me', admin_town.pt_me(p));
end $$;

create or replace function admin_town.pt_equip_list(p_id uuid, p_pin text)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players;
begin
  p := pt_auth(p_id, p_pin);
  perform admin_town.pt_equip_ensure(p_id);
  return admin_town.pt_equip_state(p_id);
end $$;

create or replace function admin_town.pt_equip_wear(p_id uuid, p_pin text, p_equip_id uuid)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; e admin_town.player_equipments;
begin
  p := pt_auth(p_id, p_pin);
  select * into e from player_equipments where id = p_equip_id and player_id = p_id for update;
  if not found then raise exception 'NO_EQUIP'; end if;
  update player_equipments set equipped = false where player_id = p_id and slot = e.slot;
  update player_equipments set equipped = true where id = e.id;
  perform admin_town.pt_equip_mirror(p_id);
  return admin_town.pt_equip_state(p_id);
end $$;

-- ---------- 10. 보스 공격/힐: 등급 + 강화 반영 ----------
create or replace function admin_town.pt_boss_attack(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; r admin_town.boss_room; dp admin_town.boss_participants;
  d int; bh int; kn int; g int; it text; who admin_town.boss_participants; myrw jsonb;
  maxlv int; nxt int; k int; sel int; blv int; eqg text; eqs text;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  perform pt_boss_tick(true);
  select * into r from boss_room where id = 1 for update;
  select * into dp from boss_participants where player_id = p_id;
  if not found then raise exception 'NOT_JOINED'; end if;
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
    -- 방에 있는 참여자 전원에게 한 번만 정산 (+ 등급 장비 65% 드랍)
    for who in select * from boss_participants loop
      g := 15 + floor(random() * 11)::int;
      it := null;
      if random() < 0.75 then
        it := (array['jelly_ball','clover','crystal_shard','star_seed','heart_gem'])[1 + floor(random() * 5)::int];
        insert into player_items (player_id, item_id, qty) values (who.player_id, it, 1)
          on conflict (player_id, item_id) do update set qty = player_items.qty + 1;
      end if;

      eqg := null; eqs := null;
      if random() < 0.65 then
        eqg := (array['rare','epic','unique','legendary'])[least(greatest(r.boss_idx,0),3) + 1];
        eqs := case when random() < 0.5 then 'weapon' else 'armor' end;
        insert into player_equipments (player_id, slot, grade, enh_lv, equipped, source)
          values (who.player_id, eqs, eqg, 0, false, 'boss:' || r.boss_idx);
      end if;

      insert into boss_rewards (kill_no, player_id, gold, item_id, equip)
        values (kn, who.player_id, g, it,
          case when eqg is null then null else jsonb_build_object('grade', eqg, 'slot', eqs) end)
        on conflict (kill_no, player_id) do nothing;
      update players set gold = gold + g where id = who.player_id;
    end loop;

    -- 다음 보스: 방에 있는 최고 레벨 + 5 이하인 보스 중 다음 순번
    select coalesce(max(p2.level), 1) into maxlv
      from boss_participants bp join players p2 on p2.id = bp.player_id;
    nxt := null;
    for k in 1..4 loop
      sel := (r.boss_idx + k) % 4;
      select b.boss_lv into blv from pt_boss_def(sel) b;
      if blv is not null and blv <= maxlv + 5 then
        nxt := sel;
        exit;
      end if;
    end loop;
    if nxt is null then nxt := 0; end if;

    update boss_room set hp = 0, status = 'dead', kills = kn,
      boss_idx = nxt, respawn_at = now() + interval '10 seconds',
      last_hit = '{}'::jsonb, updated_at = now()
      where id = 1;
    select jsonb_build_object('gold', gold, 'item', item_id, 'equip', equip) into myrw
      from boss_rewards where kill_no = kn and player_id = p_id;
    return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', 0,
      'status', 'dead', 'kill_no', kn, 'reward', myrw, 'next_boss', nxt);
  end if;

  update boss_room set hp = bh, updated_at = now() where id = 1;
  return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', bh, 'status', 'active');
end $$;

create or replace function admin_town.pt_boss_heal(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; dp admin_town.boss_participants; who admin_town.boss_participants;
  amt int; gain int; healed jsonb := '[]'::jsonb; st jsonb;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select * into dp from boss_participants where player_id = p_id for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if p.job <> 'healer' then raise exception 'NOT_HEALER'; end if;
  if dp.heal_ready_at is not null and dp.heal_ready_at > now() then raise exception 'HEAL_COOLDOWN'; end if;
  amt := 22 + p.level * 2 + p.weapon_lv * 4 + admin_town.pt_grade_atk(p.weapon_grade);   -- 무기 등급·강화 = 힐량
  for who in select * from boss_participants where down_until is null loop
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

-- ---------- 11. 보스 입장/직업 변경: 등급 HP 반영 ----------
create or replace function admin_town.pt_boss_enter(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; cnt int; mx int; ex admin_town.boss_participants;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select * into ex from boss_participants where player_id = p_id;
  if found then
    mx := pt_boss_maxhp(p.job, p.level, p.armor_lv, p.armor_grade);
    update boss_participants
      set last_seen = now(), nick = p.nickname, avatar = p.avatar, job = p.job,
          max_hp = mx, hp = least(mx, ex.hp + greatest(0, mx - ex.max_hp))
      where player_id = p_id;
  else
    select count(*) into cnt from boss_participants;
    if cnt >= 4 then raise exception 'BOSS_FULL'; end if;
    mx := pt_boss_maxhp(p.job, p.level, p.armor_lv, p.armor_grade);
    insert into boss_participants (player_id, nick, avatar, job, hp, max_hp)
      values (p_id, p.nickname, p.avatar, p.job, mx, mx);
  end if;
  return pt_boss_state(p_id, p_pin);
end $$;

create or replace function admin_town.pt_set_job(p_id uuid, p_pin text, p_job text)
returns jsonb
language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; mx int;
begin
  p := pt_auth(p_id, p_pin);
  if p_job not in ('warrior','archer','mage','healer') then raise exception 'BAD_JOB'; end if;
  update players set job = p_job where id = p_id;
  mx := pt_boss_maxhp(p_job, p.level, p.armor_lv, p.armor_grade);
  update boss_participants
    set job = p_job, max_hp = mx, hp = least(hp, mx)
    where player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'job', p_job);
end $$;

-- ---------- 12. 보스 상태 보상에 장비 포함 ----------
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
  select jsonb_build_object('gold', gold, 'item', item_id, 'equip', equip)
    into rw from boss_rewards where kill_no = r.kills and player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(),
    'boss', jsonb_build_object('idx', r.boss_idx, 'id', d.boss_id, 'name', d.boss_name,
      'lv', d.boss_lv, 'hp', r.hp, 'max_hp', r.max_hp, 'status', r.status, 'kills', r.kills,
      'respawn_at', r.respawn_at, 'next_hit_at', r.next_hit_at, 'last_hit', r.last_hit,
      'atk_seq', r.atk_seq, 'atk_at', r.atk_at, 'atk_targets', r.atk_targets),
    'count', cnt, 'players', j, 'me', me, 'reward', rw);
end $$;

-- ---------- 13. 강화 RPC: +10강 · +6부터 파괴 ----------
drop function if exists admin_town.pt_enhance(uuid, text, text);
create or replace function admin_town.pt_enhance(p_id uuid, p_pin text, p_equip_id uuid)
returns jsonb
language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; e admin_town.player_equipments; e2 admin_town.player_equipments;
  cur int; cost int; used_item text; chance numeric; destroy numeric; have int;
  ok boolean; destroyed boolean; nxt int; log_id bigint; fb jsonb; mx int;
begin
  p := pt_auth(p_id, p_pin);
  select * into p from players where id = p_id for update;

  select * into e from player_equipments
    where id = p_equip_id and player_id = p_id for update;
  if not found then raise exception 'NO_EQUIP'; end if;

  cur := e.enh_lv;
  if cur >= 10 then raise exception 'MAX_LEVEL'; end if;

  select t.cost, t.item, t.chance, t.destroy into cost, used_item, chance, destroy
    from (values
      (0,  15, 'jelly_ball',    0.85, 0.00),
      (1,  25, 'clover',        0.70, 0.00),
      (2,  40, 'crystal_shard', 0.55, 0.00),
      (3,  60, 'star_seed',     0.40, 0.00),
      (4,  90, 'heart_gem',     0.25, 0.00),
      (5, 120, 'heart_gem',     0.22, 0.25),
      (6, 160, 'heart_gem',     0.18, 0.35),
      (7, 220, 'heart_gem',     0.14, 0.45),
      (8, 300, 'heart_gem',     0.10, 0.55),
      (9, 420, 'heart_gem',     0.07, 0.65)
    ) as t(lv, cost, item, chance, destroy) where t.lv = cur;
  if cost is null then raise exception 'MAX_LEVEL'; end if;

  if p.gold < cost then raise exception 'NOT_ENOUGH_GOLD'; end if;
  select qty into have from player_items where player_id = p_id and item_id = used_item for update;
  if coalesce(have, 0) < 1 then raise exception 'NOT_ENOUGH_ITEM'; end if;

  -- 재화는 성공·실패·파괴와 무관하게 소모된다
  update players set gold = gold - cost where id = p_id;
  update player_items set qty = qty - 1 where player_id = p_id and item_id = used_item;
  delete from player_items where player_id = p_id and item_id = used_item and qty <= 0;

  ok := random() < chance;
  destroyed := false;
  if ok then
    nxt := cur + 1;
  elsif cur = 0 then
    nxt := 0;                                  -- 0강은 실패해도 그대로
  elsif destroy > 0 and random() < destroy then
    destroyed := true; nxt := 0;               -- +6 도전부터 파괴
  else
    nxt := cur - 1;                            -- 실패 시 1단계 하락
  end if;

  fb := null;
  if destroyed then
    delete from player_equipments where id = e.id;
    if e.equipped then
      -- 남은 장비 중 가장 좋은 것을 자동 장착, 없으면 기본 일반 +0 지급
      select * into e2 from player_equipments
        where player_id = p_id and slot = e.slot
        order by admin_town.pt_grade_rank(grade) desc, enh_lv desc, created_at desc limit 1;
      if found then
        update player_equipments set equipped = true where id = e2.id;
        fb := jsonb_build_object('slot', e.slot, 'grade', e2.grade, 'enh_lv', e2.enh_lv, 'granted', false);
      else
        insert into player_equipments (player_id, slot, grade, enh_lv, equipped, source)
          values (p_id, e.slot, 'normal', 0, true, 'fallback')
          returning * into e2;
        fb := jsonb_build_object('slot', e.slot, 'grade', 'normal', 'enh_lv', 0, 'granted', true);
      end if;
    end if;
    perform admin_town.pt_equip_mirror(p_id);
  else
    update player_equipments set enh_lv = nxt where id = e.id;
    if e.equipped then perform admin_town.pt_equip_mirror(p_id); end if;
  end if;

  insert into enhance_log (player_id, slot, from_lv, to_lv, success, chance, cost, item_id, destroyed)
    values (p_id, e.slot, cur, nxt, ok, chance, cost, used_item, destroyed)
    returning id into log_id;

  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'log_id', log_id,
    'equip_id', e.id, 'slot', e.slot, 'success', ok, 'destroyed', destroyed,
    'from_lv', cur, 'to_lv', nxt, 'max', 10,
    'chance', chance, 'destroy_chance', destroy, 'cost', cost, 'item', used_item,
    'gold', p.gold,
    'item_qty', coalesce((select qty from player_items where player_id = p_id and item_id = used_item), 0),
    'fallback', fb, 'me', admin_town.pt_me(p))
    || admin_town.pt_equip_state(p_id);
end $$;

-- ---------- 14. 경매장 RPC ----------
create or replace function admin_town.pt_market_board(p_id uuid, p_pin text, p_kind text default null, p_grade text default null)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; jj jsonb; mc int;
begin
  p := pt_auth(p_id, p_pin);
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', l.id, 'kind', l.kind, 'item_id', l.item_id, 'qty', l.qty,
      'grade', l.grade, 'slot', l.slot, 'enh_lv', l.enh_lv, 'price', l.price,
      'seller_id', l.seller_id, 'seller_nick', s.nickname, 'seller_avatar', s.avatar,
      'mine', (l.seller_id = p_id), 'created_at', l.created_at
    ) order by l.created_at desc, l.id desc), '[]'::jsonb)
    into jj
    from market_listings l join players s on s.id = l.seller_id
    where (p_kind is null or p_kind = '' or l.kind = p_kind)
      and (p_grade is null or p_grade = '' or l.grade = p_grade);
  select count(*) into mc from market_listings where seller_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'gold', p.gold,
    'listings', jj, 'my_count', mc, 'me', admin_town.pt_me(p));
end $$;

create or replace function admin_town.pt_market_list(p_id uuid, p_pin text, p_kind text,
  p_equip_id uuid default null, p_item_id text default null, p_qty int default 1, p_price int default 0)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; e admin_town.player_equipments; q int; have int; lid bigint;
begin
  p := pt_auth(p_id, p_pin);
  if p_price is null or p_price < 10 then raise exception 'BAD_PRICE'; end if;
  if p_price > 1000000 then raise exception 'BAD_PRICE'; end if;

  if p_kind = 'equip' then
    select * into e from player_equipments
      where id = p_equip_id and player_id = p_id for update;
    if not found then raise exception 'NO_EQUIP'; end if;
    if e.equipped then raise exception 'EQUIPPED'; end if;
    insert into market_listings (seller_id, kind, grade, slot, enh_lv, price)
      values (p_id, 'equip', e.grade, e.slot, e.enh_lv, p_price)
      returning id into lid;
    delete from player_equipments where id = e.id;

  elsif p_kind = 'item' then
    if pt_item_price(p_item_id) is null then raise exception 'BAD_ITEM'; end if;
    q := greatest(1, least(999, coalesce(p_qty, 1)));
    select qty into have from player_items where player_id = p_id and item_id = p_item_id for update;
    if coalesce(have, 0) < q then raise exception 'NOT_ENOUGH_ITEM'; end if;
    update player_items set qty = qty - q where player_id = p_id and item_id = p_item_id;
    delete from player_items where player_id = p_id and item_id = p_item_id and qty <= 0;
    insert into market_listings (seller_id, kind, item_id, qty, price)
      values (p_id, 'item', p_item_id, q, p_price)
      returning id into lid;
  else
    raise exception 'BAD_KIND';
  end if;

  return admin_town.pt_market_board(p_id, p_pin, null, null) || jsonb_build_object('listed', lid);
end $$;

create or replace function admin_town.pt_market_buy(p_id uuid, p_pin text, p_listing_id bigint)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; l admin_town.market_listings; bought jsonb;
begin
  p := pt_auth(p_id, p_pin);
  select * into l from market_listings where id = p_listing_id for update;
  if not found then raise exception 'NO_LISTING'; end if;
  if l.seller_id = p_id then raise exception 'OWN_LISTING'; end if;

  select * into p from players where id = p_id for update;
  if p.gold < l.price then raise exception 'NOT_ENOUGH_GOLD'; end if;

  update players set gold = gold - l.price where id = p_id;
  update players set gold = gold + l.price where id = l.seller_id;

  if l.kind = 'equip' then
    insert into player_equipments (player_id, slot, grade, enh_lv, equipped, source)
      values (p_id, l.slot, l.grade, l.enh_lv, false, 'market');
    bought := jsonb_build_object('kind', 'equip', 'grade', l.grade, 'slot', l.slot, 'enh_lv', l.enh_lv);
  else
    insert into player_items (player_id, item_id, qty) values (p_id, l.item_id, l.qty)
      on conflict (player_id, item_id) do update set qty = player_items.qty + excluded.qty;
    bought := jsonb_build_object('kind', 'item', 'item_id', l.item_id, 'qty', l.qty);
  end if;

  delete from market_listings where id = l.id;
  select * into p from players where id = p_id;
  return admin_town.pt_market_board(p_id, p_pin, null, null)
    || jsonb_build_object('price', l.price, 'bought', bought, 'gold', p.gold, 'me', admin_town.pt_me(p));
end $$;

create or replace function admin_town.pt_market_cancel(p_id uuid, p_pin text, p_listing_id bigint)
returns jsonb language plpgsql security definer set search_path = admin_town as $$
declare p admin_town.players; l admin_town.market_listings;
begin
  p := pt_auth(p_id, p_pin);
  select * into l from market_listings where id = p_listing_id for update;
  if not found then raise exception 'NO_LISTING'; end if;
  if l.seller_id <> p_id then raise exception 'NOT_MINE'; end if;

  if l.kind = 'equip' then
    insert into player_equipments (player_id, slot, grade, enh_lv, equipped, source)
      values (p_id, l.slot, l.grade, l.enh_lv, false, 'market-cancel');
  else
    insert into player_items (player_id, item_id, qty) values (p_id, l.item_id, l.qty)
      on conflict (player_id, item_id) do update set qty = player_items.qty + excluded.qty;
  end if;

  delete from market_listings where id = l.id;
  return admin_town.pt_market_board(p_id, p_pin, null, null) || jsonb_build_object('cancelled', l.id);
end $$;

grant execute on function admin_town.pt_equip_list(uuid, text) to anon, authenticated;
grant execute on function admin_town.pt_equip_wear(uuid, text, uuid) to anon, authenticated;
grant execute on function admin_town.pt_enhance(uuid, text, uuid) to anon, authenticated;
grant execute on function admin_town.pt_market_board(uuid, text, text, text) to anon, authenticated;
grant execute on function admin_town.pt_market_list(uuid, text, text, uuid, text, int, int) to anon, authenticated;
grant execute on function admin_town.pt_market_buy(uuid, text, bigint) to anon, authenticated;
grant execute on function admin_town.pt_market_cancel(uuid, text, bigint) to anon, authenticated;
grant execute on function admin_town.pt_grade_rank(text) to anon, authenticated;
grant execute on function admin_town.pt_grade_atk(text) to anon, authenticated;
grant execute on function admin_town.pt_grade_hp(text) to anon, authenticated;
grant execute on function admin_town.pt_grade_name(text) to anon, authenticated;
-- 내부 헬퍼(pt_equip_mirror/ensure/state)는 SECURITY DEFINER RPC 안에서만 쓰며
-- 클라이언트에 직접 노출하지 않는다(다른 사람 장비 조회·조작 방지).
-- PostgreSQL 은 새 함수에 PUBLIC 실행권을 기본 부여하므로 명시적으로 회수한다.
revoke execute on function admin_town.pt_equip_mirror(uuid) from public;
revoke execute on function admin_town.pt_equip_ensure(uuid) from public;
revoke execute on function admin_town.pt_equip_state(uuid) from public;
revoke execute on function admin_town.pt_equip_mirror(uuid) from anon, authenticated;
revoke execute on function admin_town.pt_equip_ensure(uuid) from anon, authenticated;
revoke execute on function admin_town.pt_equip_state(uuid) from anon, authenticated;
