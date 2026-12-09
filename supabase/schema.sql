-- ============================================================
-- 친구할까 (chingu-halkka) — Supabase schema
-- project: mlaubaiaijykufssfdmj (ap-northeast-2)
-- ============================================================
create extension if not exists pgcrypto;

-- ---------- tables ----------
create table if not exists public.players (
  id uuid primary key default gen_random_uuid(),
  nickname text unique not null,
  pin_hash text not null,
  gold int not null default 100 check (gold >= 0),
  level int not null default 1,
  exp int not null default 0,
  avatar text not null default '🐰',
  title text not null default '새내기 주민',
  bio text not null default '',
  items text[] not null default '{}',
  last_seen timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint players_nick_len check (char_length(nickname) between 2 and 12)
);

create table if not exists public.farm_plots (
  player_id uuid not null references public.players(id) on delete cascade,
  plot_idx int not null check (plot_idx between 0 and 5),
  crop_id text,
  planted_at timestamptz,
  ready_at timestamptz,
  primary key (player_id, plot_idx)
);

create table if not exists public.chat_messages (
  id bigserial primary key,
  room text not null default 'plaza',
  sender_id uuid,
  sender_nick text,
  sender_avatar text,
  sender_title text,
  content text not null,
  msg_type text not null default 'text',
  created_at timestamptz not null default now()
);
create index if not exists chat_messages_room_idx on public.chat_messages (room, id desc);

create table if not exists public.friendships (
  id bigserial primary key,
  requester_id uuid not null references public.players(id) on delete cascade,
  target_id uuid not null references public.players(id) on delete cascade,
  status text not null default 'pending',
  created_at timestamptz not null default now(),
  unique (requester_id, target_id)
);

create table if not exists public.dungeon_rooms (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  boss_id text not null,
  boss_hp int not null,
  boss_max_hp int not null,
  status text not null default 'active',
  host_id uuid not null references public.players(id) on delete cascade,
  participants jsonb not null default '[]'::jsonb,
  reward_claimed_by jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.dungeon_participants (
  room_id uuid not null references public.dungeon_rooms(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  nick text not null,
  avatar text not null,
  damage int not null default 0,
  claimed boolean not null default false,
  joined_at timestamptz not null default now(),
  primary key (room_id, player_id)
);

create table if not exists public.hunt_log (
  id bigserial primary key,
  player_id uuid not null references public.players(id) on delete cascade,
  monster_id text not null,
  created_at timestamptz not null default now()
);

-- ---------- RLS ----------
alter table public.players enable row level security;
alter table public.farm_plots enable row level security;
alter table public.chat_messages enable row level security;
alter table public.friendships enable row level security;
alter table public.dungeon_rooms enable row level security;
alter table public.dungeon_participants enable row level security;
alter table public.hunt_log enable row level security;

drop policy if exists pt_read_players on public.players;
create policy pt_read_players on public.players for select to anon, authenticated using (true);
drop policy if exists pt_read_plots on public.farm_plots;
create policy pt_read_plots on public.farm_plots for select to anon, authenticated using (true);
drop policy if exists pt_read_chat on public.chat_messages;
-- 광장 대화만 공개한다. DM(1:1)은 RPC 로만 읽는다.
create policy pt_read_chat on public.chat_messages for select to anon, authenticated using (room = 'plaza');
drop policy if exists pt_read_friends on public.friendships;
create policy pt_read_friends on public.friendships for select to anon, authenticated using (true);
drop policy if exists pt_read_rooms on public.dungeon_rooms;
create policy pt_read_rooms on public.dungeon_rooms for select to anon, authenticated using (true);
drop policy if exists pt_read_dpart on public.dungeon_participants;
create policy pt_read_dpart on public.dungeon_participants for select to anon, authenticated using (true);

-- PIN 해시는 어떤 클라이언트에도 노출하지 않는다 (컬럼 권한)
revoke all on public.players from anon, authenticated;
grant select (id, nickname, gold, level, exp, avatar, title, bio, items, last_seen, created_at)
  on public.players to anon, authenticated;

-- ---------- realtime ----------
do $$
begin
  begin alter publication supabase_realtime add table public.chat_messages; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.dungeon_rooms; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.friendships; exception when duplicate_object then null; end;
end $$;

-- ============================================================
-- helpers
-- ============================================================
create or replace function public.pt_auth(p_id uuid, p_pin text)
returns public.players
language plpgsql security definer set search_path = public as $$
declare p public.players;
begin
  select * into p from players where id = p_id;
  if not found then raise exception 'NO_PLAYER'; end if;
  if p.pin_hash <> lower(coalesce(p_pin,'')) then raise exception 'BAD_PIN'; end if;
  update players set last_seen = now() where id = p_id;
  return p;
end $$;

create or replace function public.pt_levelup(p_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare p public.players; need int;
begin
  loop
    select * into p from players where id = p_id;
    need := 60 + (p.level - 1) * 40;
    exit when p.exp < need;
    update players set exp = exp - need, level = level + 1 where id = p_id;
  end loop;
end $$;

create or replace function public.pt_me(p public.players)
returns jsonb language sql immutable as $$
  select jsonb_build_object('id',p.id,'nickname',p.nickname,'gold',p.gold,'level',p.level,
    'exp',p.exp,'avatar',p.avatar,'title',p.title,'bio',p.bio,'items',to_jsonb(p.items))
$$;

create or replace function public.pt_sync(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players;
begin
  p := pt_auth(p_id, p_pin);
  return jsonb_build_object('ok', true, 'srv', now(), 'me', pt_me(p));
end $$;

-- join / login (nickname + pin)
create or replace function public.pt_join(p_nick text, p_pin text, p_avatar text default '🐰')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; n text;
begin
  n := btrim(coalesce(p_nick,''));
  if char_length(n) < 2 or char_length(n) > 12 then raise exception 'BAD_NICK'; end if;
  if coalesce(p_pin,'') !~ '^[0-9a-f]{64}$' then raise exception 'BAD_PIN_FORMAT'; end if;
  select * into p from players where lower(nickname) = lower(n);
  if found then
    if p.pin_hash <> p_pin then raise exception 'PIN_MISMATCH'; end if;
  else
    insert into players (nickname, pin_hash, avatar)
      values (n, p_pin, coalesce(nullif(p_avatar,''),'🐰'))
      returning * into p;
    insert into farm_plots (player_id, plot_idx) select p.id, g from generate_series(0,5) g
      on conflict do nothing;
  end if;
  update players set last_seen = now() where id = p.id;
  return jsonb_build_object('ok', true, 'srv', now(), 'me', pt_me(p));
end $$;

-- town status: online players + totals
create or replace function public.pt_town()
returns jsonb
language plpgsql security definer set search_path = public as $$
declare online jsonb; total int;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', id, 'nickname', nickname, 'avatar', avatar, 'title', title,
      'level', level, 'bio', bio, 'last_seen', last_seen) order by last_seen desc), '[]'::jsonb)
    into online
    from players where last_seen > now() - interval '5 minutes';
  select count(*) into total from players;
  return jsonb_build_object('ok', true, 'srv', now(), 'online', online, 'total', total);
end $$;

-- farm
create or replace function public.pt_plant(p_id uuid, p_pin text, p_plot int, p_crop text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; c record; cur public.farm_plots; ra timestamptz;
begin
  p := pt_auth(p_id, p_pin);
  if p_plot < 0 or p_plot > 5 then raise exception 'BAD_PLOT'; end if;
  select * into c from (values
    ('strawberry', 10, 15, 24, 3),
    ('carrot',     18, 30, 44, 6),
    ('peach',      30, 45, 78, 10),
    ('tulip',      45, 60, 120, 15),
    ('goldapple',  80, 90, 240, 28)
  ) as t(id, seed, grow_s, reward, xp) where t.id = p_crop;
  if not found then raise exception 'BAD_CROP'; end if;
  select * into cur from farm_plots where player_id = p_id and plot_idx = p_plot for update;
  if found and cur.crop_id is not null then raise exception 'PLOT_BUSY'; end if;
  if p.gold < c.seed then raise exception 'NOT_ENOUGH_GOLD'; end if;
  update players set gold = gold - c.seed where id = p_id;
  ra := now() + (c.grow_s || ' seconds')::interval;
  insert into farm_plots (player_id, plot_idx, crop_id, planted_at, ready_at)
    values (p_id, p_plot, p_crop, now(), ra)
    on conflict (player_id, plot_idx) do update
      set crop_id = excluded.crop_id, planted_at = excluded.planted_at, ready_at = excluded.ready_at;
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'gold', p.gold,
    'planted_at', now(), 'ready_at', ra);
end $$;

create or replace function public.pt_harvest(p_id uuid, p_pin text, p_plot int)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; cur public.farm_plots; rw int; xp int;
begin
  p := pt_auth(p_id, p_pin);
  select * into cur from farm_plots where player_id = p_id and plot_idx = p_plot for update;
  if not found or cur.crop_id is null then raise exception 'EMPTY_PLOT'; end if;
  if cur.ready_at > now() then raise exception 'NOT_READY'; end if;
  select t.reward, t.xp into rw, xp from (values
    ('strawberry', 24, 3), ('carrot', 44, 6), ('peach', 78, 10),
    ('tulip', 120, 15), ('goldapple', 240, 28)
  ) as t(id, reward, xp) where t.id = cur.crop_id;
  if rw is null then rw := 10; xp := 2; end if;
  update players set gold = gold + rw, exp = exp + xp where id = p_id;
  perform pt_levelup(p_id);
  update farm_plots set crop_id = null, planted_at = null, ready_at = null
    where player_id = p_id and plot_idx = p_plot;
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'crop', cur.crop_id,
    'gold_gain', rw, 'exp_gain', xp, 'gold', p.gold, 'level', p.level, 'exp', p.exp);
end $$;

-- solo dungeon reward (5초 쿨다운)
create or replace function public.pt_hunt(p_id uuid, p_pin text, p_monster text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; m record; last_q timestamptz;
begin
  p := pt_auth(p_id, p_pin);
  select * into m from (values
    ('jelly', 12, 8),
    ('raccoon', 28, 16),
    ('cloudgolem', 60, 34),
    ('bubbledragon', 140, 80)
  ) as t(id, gold, xp) where t.id = p_monster;
  if not found then raise exception 'BAD_MONSTER'; end if;
  select max(created_at) into last_q from hunt_log where player_id = p_id;
  if last_q is not null and last_q > now() - interval '5 seconds' then
    raise exception 'TOO_FAST';
  end if;
  insert into hunt_log (player_id, monster_id) values (p_id, p_monster);
  delete from hunt_log where player_id = p_id and created_at < now() - interval '1 hour';
  update players set gold = gold + m.gold, exp = exp + m.xp where id = p_id;
  perform pt_levelup(p_id);
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'gold_gain', m.gold, 'exp_gain', m.xp,
    'gold', p.gold, 'level', p.level, 'exp', p.exp);
end $$;

-- gift
create or replace function public.pt_gift(p_id uuid, p_pin text, p_target uuid, p_amount int, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; t public.players; amt int; rm text;
begin
  p := pt_auth(p_id, p_pin);
  amt := coalesce(p_amount, 0);
  if amt < 1 or amt > 10000 then raise exception 'BAD_AMOUNT'; end if;
  if p_target = p_id then raise exception 'SELF_GIFT'; end if;
  select * into t from players where id = p_target for update;
  if not found then raise exception 'NO_TARGET'; end if;
  select * into p from players where id = p_id for update;
  if p.gold < amt then raise exception 'NOT_ENOUGH_GOLD'; end if;
  update players set gold = gold - amt where id = p_id;
  update players set gold = gold + amt where id = p_target;
  rm := case when p_id::text < p_target::text
             then 'dm:' || p_id::text || ':' || p_target::text
             else 'dm:' || p_target::text || ':' || p_id::text end;
  insert into chat_messages (room, sender_id, sender_nick, sender_avatar, sender_title, content, msg_type)
    values (rm, p_id, p.nickname, p.avatar, p.title,
            jsonb_build_object('amount', amt, 'to_id', p_target, 'to_nick', t.nickname,
                               'note', left(coalesce(p_note,''), 40))::text, 'gift');
  insert into chat_messages (room, sender_id, sender_nick, sender_avatar, sender_title, content, msg_type)
    values ('plaza', p_id, p.nickname, p.avatar, p.title,
            jsonb_build_object('amount', amt, 'to_id', p_target, 'to_nick', t.nickname)::text, 'gift');
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'amount', amt, 'gold', p.gold,
    'to_nick', t.nickname);
end $$;

-- chat
create or replace function public.pt_say(p_id uuid, p_pin text, p_room text, p_content text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; c text; r text; new_id bigint;
begin
  p := pt_auth(p_id, p_pin);
  c := btrim(coalesce(p_content,''));
  if c = '' then raise exception 'EMPTY'; end if;
  c := left(c, 200);
  r := coalesce(nullif(p_room,''),'plaza');
  if r <> 'plaza' and r not like 'dm:%' then raise exception 'BAD_ROOM'; end if;
  r := left(r, 90);
  insert into chat_messages (room, sender_id, sender_nick, sender_avatar, sender_title, content, msg_type)
    values (r, p_id, p.nickname, p.avatar, p.title, c, 'text')
    returning id into new_id;
  return jsonb_build_object('ok', true, 'id', new_id, 'srv', now());
end $$;

create or replace function public.pt_dm_history(p_id uuid, p_pin text, p_other uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare r text; j jsonb;
begin
  perform pt_auth(p_id, p_pin);
  r := case when p_id::text < p_other::text
            then 'dm:' || p_id::text || ':' || p_other::text
            else 'dm:' || p_other::text || ':' || p_id::text end;
  select coalesce(jsonb_agg(msg order by id), '[]'::jsonb) into j from (
    select id, to_jsonb(m) - 'id' as msg
    from (select * from chat_messages where room = r order by id desc limit 60) m
  ) s;
  return jsonb_build_object('ok', true, 'srv', now(), 'messages', j);
end $$;

-- friends
create or replace function public.pt_friend_request(p_id uuid, p_pin text, p_target uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; t public.players; ex public.friendships;
begin
  p := pt_auth(p_id, p_pin);
  if p_target = p_id then raise exception 'SELF'; end if;
  select * into t from players where id = p_target;
  if not found then raise exception 'NO_TARGET'; end if;
  select * into ex from friendships
    where (requester_id = p_id and target_id = p_target) or (requester_id = p_target and target_id = p_id);
  if found then
    if ex.status = 'accepted' then raise exception 'ALREADY_FRIENDS'; end if;
    if ex.requester_id = p_target then
      update friendships set status = 'accepted' where id = ex.id;
      return jsonb_build_object('ok', true, 'srv', now(), 'status', 'accepted', 'nick', t.nickname);
    end if;
    raise exception 'ALREADY_PENDING';
  end if;
  insert into friendships (requester_id, target_id) values (p_id, p_target);
  return jsonb_build_object('ok', true, 'srv', now(), 'status', 'pending', 'nick', t.nickname);
end $$;

create or replace function public.pt_friend_respond(p_id uuid, p_pin text, p_req bigint, p_accept boolean)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; f public.friendships;
begin
  p := pt_auth(p_id, p_pin);
  select * into f from friendships where id = p_req for update;
  if not found then raise exception 'NO_REQUEST'; end if;
  if f.target_id <> p_id or f.status <> 'pending' then raise exception 'NOT_ALLOWED'; end if;
  if p_accept then
    update friendships set status = 'accepted' where id = f.id;
    return jsonb_build_object('ok', true, 'srv', now(), 'status', 'accepted');
  else
    delete from friendships where id = f.id;
    return jsonb_build_object('ok', true, 'srv', now(), 'status', 'rejected');
  end if;
end $$;

-- shop
create or replace function public.pt_buy(p_id uuid, p_pin text, p_item text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; pr int;
begin
  p := pt_auth(p_id, p_pin);
  select t.price into pr from (values
    ('avatar:🍓',200),('avatar:🐼',250),('avatar:🐧',250),('avatar:🦄',600),('avatar:🧚',700),('avatar:👑',1500),
    ('title:딸기 농부',300),('title:말랑 요정',500),('title:광장 인싸',800),('title:하트 부자',1200),('title:픽셀타운 스타',2000)
  ) as t(key, price) where t.key = p_item;
  if pr is null then raise exception 'BAD_ITEM'; end if;
  if p_item = any(p.items) then raise exception 'ALREADY_OWNED'; end if;
  if p.gold < pr then raise exception 'NOT_ENOUGH_GOLD'; end if;
  update players set gold = gold - pr, items = items || p_item where id = p_id;
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'gold', p.gold, 'item', p_item,
    'items', to_jsonb(p.items));
end $$;

create or replace function public.pt_set(p_id uuid, p_pin text, p_avatar text, p_title text, p_bio text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; free_av text[] := array['🐰','🐱','🐻','🦊','🐣'];
  free_ti text[] := array['새내기 주민']; b text;
begin
  p := pt_auth(p_id, p_pin);
  if p_avatar is not null and p_avatar <> '' then
    if not (p_avatar = any(free_av) or ('avatar:' || p_avatar) = any(p.items)) then raise exception 'NOT_OWNED'; end if;
    update players set avatar = p_avatar where id = p_id;
  end if;
  if p_title is not null and p_title <> '' then
    if not (p_title = any(free_ti) or ('title:' || p_title) = any(p.items)) then raise exception 'NOT_OWNED'; end if;
    update players set title = p_title where id = p_id;
  end if;
  if p_bio is not null then
    b := left(btrim(p_bio), 40);
    update players set bio = b where id = p_id;
  end if;
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'avatar', p.avatar, 'title', p.title, 'bio', p.bio);
end $$;

-- ============================================================
-- party dungeon
-- ============================================================
create or replace function public.pt_party_refresh(p_room uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare j jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', player_id, 'nick', nick, 'avatar', avatar, 'damage', damage, 'claimed', claimed
    ) order by damage desc), '[]'::jsonb)
    into j from dungeon_participants where room_id = p_room;
  update dungeon_rooms set participants = j, updated_at = now() where id = p_room;
end $$;

create or replace function public.pt_party_create(p_id uuid, p_pin text, p_title text, p_boss text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; b record; rid uuid; ti text;
begin
  p := pt_auth(p_id, p_pin);
  select * into b from (values
    ('jellyboss', 300, 70, 45),
    ('raccoonboss', 700, 150, 95),
    ('cloudboss', 1400, 300, 190),
    ('dragonboss', 2600, 700, 430)
  ) as t(id, hp, gold, xp) where t.id = p_boss;
  if not found then raise exception 'BAD_BOSS'; end if;
  ti := left(coalesce(nullif(btrim(p_title),''), p.nickname || '의 파티'), 24);
  insert into dungeon_rooms (title, boss_id, boss_hp, boss_max_hp, host_id)
    values (ti, p_boss, b.hp, b.hp, p_id) returning id into rid;
  insert into dungeon_participants (room_id, player_id, nick, avatar)
    values (rid, p_id, p.nickname, p.avatar);
  perform pt_party_refresh(rid);
  insert into chat_messages (room, sender_id, sender_nick, sender_avatar, sender_title, content, msg_type)
    values ('plaza', p_id, p.nickname, p.avatar, p.title,
            jsonb_build_object('title', ti, 'boss', p_boss, 'room', rid)::text, 'system');
  return jsonb_build_object('ok', true, 'srv', now(), 'room', rid);
end $$;

create or replace function public.pt_party_join(p_id uuid, p_pin text, p_room uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; r public.dungeon_rooms;
begin
  p := pt_auth(p_id, p_pin);
  select * into r from dungeon_rooms where id = p_room;
  if not found then raise exception 'NO_ROOM'; end if;
  if r.status <> 'active' then raise exception 'ROOM_CLEARED'; end if;
  insert into dungeon_participants (room_id, player_id, nick, avatar)
    values (p_room, p_id, p.nickname, p.avatar)
    on conflict (room_id, player_id) do update set nick = p.nickname, avatar = p.avatar;
  perform pt_party_refresh(p_room);
  return jsonb_build_object('ok', true, 'srv', now());
end $$;

create or replace function public.pt_party_leave(p_id uuid, p_pin text, p_room uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform pt_auth(p_id, p_pin);
  delete from dungeon_participants where room_id = p_room and player_id = p_id;
  perform pt_party_refresh(p_room);
  return jsonb_build_object('ok', true, 'srv', now());
end $$;

create or replace function public.pt_party_attack(p_id uuid, p_pin text, p_room uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; r public.dungeon_rooms; dmg int; hp int; st text;
begin
  p := pt_auth(p_id, p_pin);
  select * into r from dungeon_rooms where id = p_room for update;
  if not found then raise exception 'NO_ROOM'; end if;
  if r.status <> 'active' then raise exception 'ROOM_CLEARED'; end if;
  if not exists (select 1 from dungeon_participants where room_id = p_room and player_id = p_id) then
    raise exception 'NOT_JOINED';
  end if;
  dmg := 7 + p.level * 2 + floor(random() * 5)::int;
  if random() < 0.12 then dmg := dmg * 2; end if;
  hp := r.boss_hp - dmg;
  if hp <= 0 then
    update dungeon_rooms set boss_hp = 0, status = 'cleared', updated_at = now() where id = p_room;
    hp := 0; st := 'cleared';
  else
    update dungeon_rooms set boss_hp = hp, updated_at = now() where id = p_room;
    st := 'active';
  end if;
  update dungeon_participants set damage = damage + dmg where room_id = p_room and player_id = p_id;
  perform pt_party_refresh(p_room);
  return jsonb_build_object('ok', true, 'srv', now(), 'dmg', dmg, 'boss_hp', hp, 'status', st);
end $$;

create or replace function public.pt_party_claim(p_id uuid, p_pin text, p_room uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; r public.dungeon_rooms; b record; dp public.dungeon_participants;
  bonus numeric := 1.2; g int; x int;
begin
  p := pt_auth(p_id, p_pin);
  select * into r from dungeon_rooms where id = p_room for update;
  if not found then raise exception 'NO_ROOM'; end if;
  if r.status <> 'cleared' then raise exception 'NOT_CLEARED'; end if;
  select * into dp from dungeon_participants where room_id = p_room and player_id = p_id for update;
  if not found then raise exception 'NOT_JOINED'; end if;
  if dp.claimed then raise exception 'ALREADY_CLAIMED'; end if;
  select * into b from (values
    ('jellyboss', 70, 45), ('raccoonboss', 150, 95),
    ('cloudboss', 300, 190), ('dragonboss', 700, 430)
  ) as t(id, gold, xp) where t.id = r.boss_id;
  g := floor(coalesce(b.gold, 50) * bonus)::int;
  x := coalesce(b.xp, 30);
  update players set gold = gold + g, exp = exp + x where id = p_id;
  perform pt_levelup(p_id);
  update dungeon_participants set claimed = true where room_id = p_room and player_id = p_id;
  update dungeon_rooms set reward_claimed_by = (
      select coalesce(jsonb_agg(player_id), '[]'::jsonb) from dungeon_participants
      where room_id = p_room and claimed) where id = p_room;
  perform pt_party_refresh(p_room);
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'gold_gain', g, 'exp_gain', x,
    'gold', p.gold, 'level', p.level, 'exp', p.exp);
end $$;

-- permissions
grant execute on all functions in schema public to anon, authenticated;
