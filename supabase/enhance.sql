-- ============================================================
-- 친구할까 — 장비(무기/방어구) + 강화(+5 상한, 실패 시 1단계 하락)
-- project: mlaubaiaijykufssfdmj (pixel-town)
-- ============================================================

-- ---------- 1. 장비 컬럼 ----------
alter table public.players add column if not exists weapon_lv int not null default 0
  check (weapon_lv between 0 and 5);
alter table public.players add column if not exists armor_lv int not null default 0
  check (armor_lv between 0 and 5);

-- 컬럼 권한 다시 (장비 포함, pin_hash 는 제외)
revoke all on public.players from anon, authenticated;
grant select (id, nickname, gold, level, exp, avatar, title, bio, items, job,
              weapon_lv, armor_lv, last_seen, created_at)
  on public.players to anon, authenticated;

-- ---------- 2. 강화 기록(감사용, 클라이언트 비공개) ----------
create table if not exists public.enhance_log (
  id bigserial primary key,
  player_id uuid not null references public.players(id) on delete cascade,
  slot text not null,
  from_lv int not null,
  to_lv int not null,
  success boolean not null,
  chance numeric not null,
  cost int not null,
  item_id text not null,
  created_at timestamptz not null default now()
);
create index if not exists enhance_log_player_idx on public.enhance_log (player_id, id desc);
alter table public.enhance_log enable row level security;

-- ---------- 3. 내 정보에 장비/보너스 포함 ----------
create or replace function public.pt_me(p public.players)
returns jsonb language sql immutable as $$
  select jsonb_build_object('id',p.id,'nickname',p.nickname,'gold',p.gold,'level',p.level,
    'exp',p.exp,'avatar',p.avatar,'title',p.title,'bio',p.bio,'items',to_jsonb(p.items),
    'job',p.job,'weapon_lv',p.weapon_lv,'armor_lv',p.armor_lv,
    'atk_bonus',p.weapon_lv * 4,'hp_bonus',p.armor_lv * 15,'dmg_cut',p.armor_lv)
$$;

-- ---------- 4. 최대 HP: 방어구 1강당 +15 ----------
drop function if exists public.pt_boss_maxhp(text, int);
create or replace function public.pt_boss_maxhp(p_job text, p_level int, p_armor_lv int default 0)
returns int language sql immutable as $$
  select (case p_job
    when 'warrior' then 140 + p_level * 14
    when 'archer'  then 100 + p_level * 10
    when 'mage'    then  90 + p_level * 9
    when 'healer'  then 105 + p_level * 10
    else 100 + p_level * 10 end) + greatest(0, least(5, coalesce(p_armor_lv,0))) * 15
$$;

-- ---------- 5. 보스방 입장/직업변경 시 방어구 반영 ----------
create or replace function public.pt_boss_enter(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; cnt int; mx int; ex public.boss_participants;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select * into ex from boss_participants where player_id = p_id;
  if found then
    mx := pt_boss_maxhp(p.job, p.level, p.armor_lv);
    update boss_participants
      set last_seen = now(), nick = p.nickname, avatar = p.avatar, job = p.job,
          max_hp = mx, hp = least(mx, ex.hp + greatest(0, mx - ex.max_hp))
      where player_id = p_id;
  else
    select count(*) into cnt from boss_participants;
    if cnt >= 4 then raise exception 'BOSS_FULL'; end if;
    mx := pt_boss_maxhp(p.job, p.level, p.armor_lv);
    insert into boss_participants (player_id, nick, avatar, job, hp, max_hp)
      values (p_id, p.nickname, p.avatar, p.job, mx, mx);
  end if;
  return pt_boss_state(p_id, p_pin);
end $$;

create or replace function public.pt_set_job(p_id uuid, p_pin text, p_job text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; mx int;
begin
  p := pt_auth(p_id, p_pin);
  if p_job not in ('warrior','archer','mage','healer') then raise exception 'BAD_JOB'; end if;
  update players set job = p_job where id = p_id;
  mx := pt_boss_maxhp(p_job, p.level, p.armor_lv);
  update boss_participants
    set job = p_job, max_hp = mx, hp = least(hp, mx)
    where player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'job', p_job);
end $$;

-- ---------- 6. 보스 공격: 무기 1강당 공격력 +4 ----------
create or replace function public.pt_boss_attack(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; r public.boss_room; dp public.boss_participants;
  d int; bh int; kn int; g int; it text; who public.boss_participants; myrw jsonb;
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
  d := d + p.weapon_lv * 4;              -- 무기 강화
  d := d + floor(random() * 4)::int;
  if random() < 0.12 then d := d * 2; end if;

  update boss_participants set damage = damage + d, last_atk = now(), last_seen = now()
    where player_id = p_id;

  bh := r.hp - d;
  if bh <= 0 then
    kn := r.kills + 1;
    -- 방에 있는 참여자 전원에게 한 번만 정산
    for who in select * from boss_participants loop
      g := 15 + floor(random() * 11)::int;
      it := null;
      if random() < 0.75 then
        it := (array['jelly_ball','clover','crystal_shard','star_seed','heart_gem'])[1 + floor(random() * 5)::int];
        insert into player_items (player_id, item_id, qty) values (who.player_id, it, 1)
          on conflict (player_id, item_id) do update set qty = player_items.qty + 1;
      end if;
      insert into boss_rewards (kill_no, player_id, gold, item_id)
        values (kn, who.player_id, g, it)
        on conflict (kill_no, player_id) do nothing;
      update players set gold = gold + g where id = who.player_id;
    end loop;
    update boss_room set hp = 0, status = 'dead', kills = kn,
      boss_idx = (r.boss_idx + 1) % 4, respawn_at = now() + interval '10 seconds',
      last_hit = '{}'::jsonb, updated_at = now()
      where id = 1;
    select jsonb_build_object('gold', gold, 'item', item_id) into myrw
      from boss_rewards where kill_no = kn and player_id = p_id;
    return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', 0,
      'status', 'dead', 'kill_no', kn, 'reward', myrw);
  end if;

  update boss_room set hp = bh, updated_at = now() where id = 1;
  return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', bh, 'status', 'active');
end $$;

-- ---------- 7. 보스 힐: 무기 1강당 힐량 +4 ----------
create or replace function public.pt_boss_heal(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; dp public.boss_participants; who public.boss_participants;
  amt int; gain int; healed jsonb := '[]'::jsonb; st jsonb;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select * into dp from boss_participants where player_id = p_id for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if p.job <> 'healer' then raise exception 'NOT_HEALER'; end if;
  if dp.heal_ready_at is not null and dp.heal_ready_at > now() then raise exception 'HEAL_COOLDOWN'; end if;
  amt := 22 + p.level * 2 + p.weapon_lv * 4;   -- 무기 강화 = 힐량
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

-- ---------- 8. 보스 반격: 방어구 1강당 피해 -1 ----------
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

  -- 보스 반격: 6초마다 살아있는 참여자 한 명에게 피해 (방어구로 소폭 감소)
  if now() >= r.next_hit_at then
    select * into tgt from boss_participants where down_until is null
      order by random() limit 1;
    if found then
      dmg := 8 + (r.boss_idx * 3) + floor(random() * 5)::int;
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

-- ---------- 9. 강화 RPC ----------
drop function if exists public.pt_enhance(uuid, text, text);
create or replace function public.pt_enhance(p_id uuid, p_pin text, p_slot text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; cur int; cost int; item text; chance numeric; have int;
  ok boolean; nxt int; mx int; log_id bigint; used_item text;
begin
  p := pt_auth(p_id, p_pin);
  if p_slot not in ('weapon','armor') then raise exception 'BAD_SLOT'; end if;

  select * into p from players where id = p_id for update;
  cur := case p_slot when 'weapon' then p.weapon_lv else p.armor_lv end;
  if cur >= 5 then raise exception 'MAX_LEVEL'; end if;

  select t.cost, t.item, t.chance into cost, used_item, chance
    from (values
      (0, 15, 'jelly_ball',    0.85),
      (1, 25, 'clover',        0.70),
      (2, 40, 'crystal_shard', 0.55),
      (3, 60, 'star_seed',     0.40),
      (4, 90, 'heart_gem',     0.25)
    ) as t(lv, cost, item, chance) where t.lv = cur;
  if cost is null then raise exception 'MAX_LEVEL'; end if;

  if p.gold < cost then raise exception 'NOT_ENOUGH_GOLD'; end if;
  select qty into have from player_items where player_id = p_id and item_id = used_item for update;
  if coalesce(have, 0) < 1 then raise exception 'NOT_ENOUGH_ITEM'; end if;

  -- 재화는 성공·실패와 무관하게 소모된다
  update players set gold = gold - cost where id = p_id;
  update player_items set qty = qty - 1 where player_id = p_id and item_id = used_item;

  ok := random() < chance;
  if ok then
    nxt := cur + 1;
  elsif cur = 0 then
    nxt := 0;            -- 0강은 실패해도 그대로
  else
    nxt := cur - 1;      -- 실패 시 1단계 하락
  end if;

  if p_slot = 'weapon' then
    update players set weapon_lv = nxt where id = p_id;
  else
    update players set armor_lv = nxt where id = p_id;
  end if;

  -- 방어구 강화는 보스방 최대 HP에도 즉시 반영
  if p_slot = 'armor' then
    select * into p from players where id = p_id;
    mx := pt_boss_maxhp(p.job, p.level, p.armor_lv);
    update boss_participants
      set max_hp = mx, hp = least(mx, greatest(1, hp + (mx - max_hp)))
      where player_id = p_id;
  end if;

  insert into enhance_log (player_id, slot, from_lv, to_lv, success, chance, cost, item_id)
    values (p_id, p_slot, cur, nxt, ok, chance, cost, used_item)
    returning id into log_id;

  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'log_id', log_id,
    'slot', p_slot, 'success', ok, 'from_lv', cur, 'to_lv', nxt, 'max', 5,
    'chance', chance, 'cost', cost, 'item', used_item, 'gold', p.gold,
    'item_qty', coalesce((select qty from player_items where player_id = p_id and item_id = used_item), 0),
    'weapon_lv', p.weapon_lv, 'armor_lv', p.armor_lv,
    'me', pt_me(p));
end $$;
