-- ============================================================
-- 친구할까 — jobs (전사/궁수/마법사/힐러) + 4인 협동 보스방
-- ============================================================

-- ---------- 1. jobs ----------
alter table public.players add column if not exists job text not null default 'warrior';

do $$
begin
  begin
    alter table public.players drop constraint players_job_chk;
  exception when undefined_object then null;
  end;
  alter table public.players add constraint players_job_chk
    check (job in ('warrior','archer','mage','healer'));
end $$;

-- 컬럼 권한 다시 (job 포함, pin_hash 는 제외)
revoke all on public.players from anon, authenticated;
grant select (id, nickname, gold, level, exp, avatar, title, bio, items, job, last_seen, created_at)
  on public.players to anon, authenticated;

create or replace function public.pt_me(p public.players)
returns jsonb language sql immutable as $$
  select jsonb_build_object('id',p.id,'nickname',p.nickname,'gold',p.gold,'level',p.level,
    'exp',p.exp,'avatar',p.avatar,'title',p.title,'bio',p.bio,'items',to_jsonb(p.items),
    'job',p.job)
$$;

drop function if exists public.pt_join(text, text, text);
create or replace function public.pt_join(p_nick text, p_pin text, p_avatar text default '🐰', p_job text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; n text; j text;
begin
  n := btrim(coalesce(p_nick,''));
  if char_length(n) < 2 or char_length(n) > 12 then raise exception 'BAD_NICK'; end if;
  if coalesce(p_pin,'') !~ '^[0-9a-f]{64}$' then raise exception 'BAD_PIN_FORMAT'; end if;
  j := coalesce(nullif(p_job,''), 'warrior');
  if j not in ('warrior','archer','mage','healer') then raise exception 'BAD_JOB'; end if;
  select * into p from players where lower(nickname) = lower(n);
  if found then
    if p.pin_hash <> p_pin then raise exception 'PIN_MISMATCH'; end if;
  else
    insert into players (nickname, pin_hash, avatar, job)
      values (n, p_pin, coalesce(nullif(p_avatar,''),'🐰'), j)
      returning * into p;
    insert into farm_plots (player_id, plot_idx) select p.id, g from generate_series(0,5) g
      on conflict do nothing;
  end if;
  update players set last_seen = now() where id = p.id;
  return jsonb_build_object('ok', true, 'srv', now(), 'me', pt_me(p));
end $$;

create or replace function public.pt_set_job(p_id uuid, p_pin text, p_job text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players;
begin
  p := pt_auth(p_id, p_pin);
  if p_job not in ('warrior','archer','mage','healer') then raise exception 'BAD_JOB'; end if;
  update players set job = p_job where id = p_id;
  update boss_participants set job = p_job,
    max_hp = pt_boss_maxhp(p_job, p.level),
    hp = least(hp, pt_boss_maxhp(p_job, p.level))
    where player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'job', p_job);
end $$;

-- ---------- 2. boss room tables ----------
create table if not exists public.boss_room (
  id int primary key check (id = 1),
  boss_idx int not null default 0,
  status text not null default 'active',
  hp int not null default 1200,
  max_hp int not null default 1200,
  kills int not null default 0,
  next_hit_at timestamptz not null default now() + interval '6 seconds',
  respawn_at timestamptz,
  last_hit jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
insert into public.boss_room (id, boss_idx, status, hp, max_hp)
values (1, 0, 'active', 1200, 1200)
on conflict (id) do nothing;

create table if not exists public.boss_participants (
  player_id uuid primary key references public.players(id) on delete cascade,
  nick text not null,
  avatar text not null default '🐰',
  job text not null default 'warrior',
  hp int not null default 100,
  max_hp int not null default 100,
  damage int not null default 0,
  down_until timestamptz,
  heal_ready_at timestamptz,
  last_atk timestamptz,
  last_seen timestamptz not null default now(),
  joined_at timestamptz not null default now()
);

create table if not exists public.boss_rewards (
  kill_no int not null,
  player_id uuid not null references public.players(id) on delete cascade,
  gold int not null,
  item_id text,
  created_at timestamptz not null default now(),
  primary key (kill_no, player_id)
);

alter table public.boss_room enable row level security;
alter table public.boss_participants enable row level security;
alter table public.boss_rewards enable row level security;

drop policy if exists pt_read_boss_room on public.boss_room;
create policy pt_read_boss_room on public.boss_room for select to anon, authenticated using (true);
drop policy if exists pt_read_boss_part on public.boss_participants;
create policy pt_read_boss_part on public.boss_participants for select to anon, authenticated using (true);
drop policy if exists pt_read_boss_rew on public.boss_rewards;
create policy pt_read_boss_rew on public.boss_rewards for select to anon, authenticated using (true);

grant select on public.boss_room, public.boss_participants, public.boss_rewards to anon, authenticated;

do $$
begin
  begin alter publication supabase_realtime add table public.boss_room; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.boss_participants; exception when duplicate_object then null; end;
end $$;

-- ---------- 3. boss defs / helpers ----------
create or replace function public.pt_boss_def(p_idx int)
returns table(boss_id text, boss_name text, boss_hp int)
language sql immutable as $$
  select t.boss_id, t.boss_name, t.boss_hp from (values
    (0, 'jellyboss',   '왕 젤리 슬라임',   1200),
    (1, 'raccoonboss', '너구리 두목',      1800),
    (2, 'cloudboss',   '구름 왕 골렘',     2600),
    (3, 'dragonboss',  '버블 여왕 드래곤', 3600)
  ) as t(i, boss_id, boss_name, boss_hp) where t.i = p_idx;
$$;

create or replace function public.pt_boss_maxhp(p_job text, p_level int)
returns int language sql immutable as $$
  select case p_job
    when 'warrior' then 140 + p_level * 14
    when 'archer'  then 100 + p_level * 10
    when 'mage'    then  90 + p_level * 9
    when 'healer'  then 105 + p_level * 10
    else 100 + p_level * 10 end
$$;

create or replace function public.pt_boss_prune()
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from boss_participants where last_seen < now() - interval '70 seconds';
end $$;

-- respawn + boss counterattack tick (row-locked)
create or replace function public.pt_boss_tick(p_lock boolean default true)
returns void language plpgsql security definer set search_path = public as $$
declare r public.boss_room; d record; tgt public.boss_participants; dmg int;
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

  -- 보스 반격: 6초마다 살아있는 참여자 한 명에게 피해
  if now() >= r.next_hit_at then
    select * into tgt from boss_participants where down_until is null
      order by random() limit 1;
    if found then
      dmg := 8 + (r.boss_idx * 3) + floor(random() * 5)::int;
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

-- ---------- 4. boss room RPC ----------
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
      'hp', r.hp, 'max_hp', r.max_hp, 'status', r.status, 'kills', r.kills,
      'respawn_at', r.respawn_at, 'next_hit_at', r.next_hit_at, 'last_hit', r.last_hit),
    'count', cnt, 'players', j, 'me', me, 'reward', rw);
end $$;

create or replace function public.pt_boss_enter(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; cnt int; mx int; ex public.boss_participants;
begin
  p := pt_auth(p_id, p_pin);
  perform pt_boss_prune();
  select * into ex from boss_participants where player_id = p_id;
  if found then
    update boss_participants set last_seen = now(), nick = p.nickname, avatar = p.avatar, job = p.job
      where player_id = p_id;
  else
    select count(*) into cnt from boss_participants;
    if cnt >= 4 then raise exception 'BOSS_FULL'; end if;
    mx := pt_boss_maxhp(p.job, p.level);
    insert into boss_participants (player_id, nick, avatar, job, hp, max_hp)
      values (p_id, p.nickname, p.avatar, p.job, mx, mx);
  end if;
  return pt_boss_state(p_id, p_pin);
end $$;

create or replace function public.pt_boss_leave(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform pt_auth(p_id, p_pin);
  delete from boss_participants where player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now());
end $$;

create or replace function public.pt_boss_beat(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform pt_auth(p_id, p_pin);
  update boss_participants set last_seen = now() where player_id = p_id;
  return pt_boss_state(p_id, p_pin);
end $$;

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
  amt := 22 + p.level * 2;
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

grant execute on all functions in schema public to anon, authenticated;
