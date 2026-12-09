-- admin_town sandbox clone of public (generated)
create schema if not exists admin_town;
grant usage on schema admin_town to anon, authenticated;

create sequence if not exists admin_town.chat_messages_id_seq as bigint;
create sequence if not exists admin_town.couples_id_seq as bigint;
create sequence if not exists admin_town.enhance_log_id_seq as bigint;
create sequence if not exists admin_town.friendships_id_seq as bigint;
create sequence if not exists admin_town.hunt_log_id_seq as bigint;
create sequence if not exists admin_town.market_listings_id_seq as bigint;

create table if not exists admin_town.players (
  id uuid default gen_random_uuid() not null,
  nickname text not null,
  pin_hash text not null,
  gold integer default 30 not null,
  level integer default 1 not null,
  exp integer default 0 not null,
  avatar text default '🐰'::text not null,
  title text default '새내기 주민'::text not null,
  bio text default ''::text not null,
  items text[] default '{}'::text[] not null,
  last_seen timestamp with time zone default now() not null,
  created_at timestamp with time zone default now() not null,
  job text default 'warrior'::text not null,
  weapon_lv integer default 0 not null,
  armor_lv integer default 0 not null,
  mission_done integer default 0 not null,
  weapon_grade text default 'normal'::text not null,
  armor_grade text default 'normal'::text not null
);

create table if not exists admin_town.farm_plots (
  player_id uuid not null,
  plot_idx integer not null,
  crop_id text,
  planted_at timestamp with time zone,
  ready_at timestamp with time zone
);

create table if not exists admin_town.chat_messages (
  id bigint default nextval('admin_town.chat_messages_id_seq'::regclass) not null,
  room text default 'plaza'::text not null,
  sender_id uuid,
  sender_nick text,
  sender_avatar text,
  sender_title text,
  content text not null,
  msg_type text default 'text'::text not null,
  created_at timestamp with time zone default now() not null
);
alter sequence admin_town.chat_messages_id_seq owned by admin_town.chat_messages.id;

create table if not exists admin_town.friendships (
  id bigint default nextval('admin_town.friendships_id_seq'::regclass) not null,
  requester_id uuid not null,
  target_id uuid not null,
  status text default 'pending'::text not null,
  created_at timestamp with time zone default now() not null
);
alter sequence admin_town.friendships_id_seq owned by admin_town.friendships.id;

create table if not exists admin_town.dungeon_rooms (
  id uuid default gen_random_uuid() not null,
  title text not null,
  boss_id text not null,
  boss_hp integer not null,
  boss_max_hp integer not null,
  status text default 'active'::text not null,
  host_id uuid not null,
  participants jsonb default '[]'::jsonb not null,
  reward_claimed_by jsonb default '[]'::jsonb not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table if not exists admin_town.dungeon_participants (
  room_id uuid not null,
  player_id uuid not null,
  nick text not null,
  avatar text not null,
  damage integer default 0 not null,
  claimed boolean default false not null,
  joined_at timestamp with time zone default now() not null
);

create table if not exists admin_town.hunt_log (
  id bigint default nextval('admin_town.hunt_log_id_seq'::regclass) not null,
  player_id uuid not null,
  monster_id text not null,
  created_at timestamp with time zone default now() not null
);
alter sequence admin_town.hunt_log_id_seq owned by admin_town.hunt_log.id;

create table if not exists admin_town.affinity (
  from_id uuid not null,
  to_id uuid not null,
  points integer default 0 not null,
  free_on date,
  paid_on date,
  paid_n integer default 0 not null,
  updated_at timestamp with time zone default now() not null
);

create table if not exists admin_town.couples (
  id bigint default nextval('admin_town.couples_id_seq'::regclass) not null,
  a_id uuid not null,
  b_id uuid not null,
  status text default 'pending'::text not null,
  requester_id uuid not null,
  note text default ''::text not null,
  created_at timestamp with time zone default now() not null,
  accepted_at timestamp with time zone
);
alter sequence admin_town.couples_id_seq owned by admin_town.couples.id;

create table if not exists admin_town.boss_room (
  id integer not null,
  boss_idx integer default 0 not null,
  status text default 'active'::text not null,
  hp integer default 126800 not null,
  max_hp integer default 126800 not null,
  kills integer default 0 not null,
  next_hit_at timestamp with time zone default (now() + '00:00:06'::interval) not null,
  respawn_at timestamp with time zone,
  last_hit jsonb default '{}'::jsonb not null,
  updated_at timestamp with time zone default now() not null,
  atk_seq bigint default 0 not null,
  atk_at timestamp with time zone,
  atk_targets jsonb default '[]'::jsonb not null
);

create table if not exists admin_town.boss_participants (
  player_id uuid not null,
  nick text not null,
  avatar text default '🐰'::text not null,
  job text default 'warrior'::text not null,
  hp integer default 100 not null,
  max_hp integer default 100 not null,
  damage integer default 0 not null,
  down_until timestamp with time zone,
  heal_ready_at timestamp with time zone,
  last_atk timestamp with time zone,
  last_seen timestamp with time zone default now() not null,
  joined_at timestamp with time zone default now() not null,
  last_atk_seq bigint default 0 not null
);

create table if not exists admin_town.boss_rewards (
  kill_no integer not null,
  player_id uuid not null,
  gold integer not null,
  item_id text,
  created_at timestamp with time zone default now() not null,
  equip jsonb
);

create table if not exists admin_town.enhance_log (
  id bigint default nextval('admin_town.enhance_log_id_seq'::regclass) not null,
  player_id uuid not null,
  slot text not null,
  from_lv integer not null,
  to_lv integer not null,
  success boolean not null,
  chance numeric not null,
  cost integer not null,
  item_id text not null,
  created_at timestamp with time zone default now() not null,
  destroyed boolean default false not null
);
alter sequence admin_town.enhance_log_id_seq owned by admin_town.enhance_log.id;

create table if not exists admin_town.player_items (
  player_id uuid not null,
  item_id text not null,
  qty integer default 0 not null
);

create table if not exists admin_town.player_equipments (
  id uuid default gen_random_uuid() not null,
  player_id uuid not null,
  slot text not null,
  grade text default 'normal'::text not null,
  enh_lv integer default 0 not null,
  equipped boolean default false not null,
  source text,
  created_at timestamp with time zone default now() not null
);

create table if not exists admin_town.market_listings (
  id bigint default nextval('admin_town.market_listings_id_seq'::regclass) not null,
  seller_id uuid not null,
  kind text not null,
  item_id text,
  qty integer,
  grade text,
  slot text,
  enh_lv integer,
  price integer not null,
  created_at timestamp with time zone default now() not null
);
alter sequence admin_town.market_listings_id_seq owned by admin_town.market_listings.id;

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'affinity_pkey' and conrelid = 'admin_town.affinity'::regclass) then
    alter table admin_town.affinity add constraint affinity_pkey PRIMARY KEY (from_id, to_id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'boss_participants_pkey' and conrelid = 'admin_town.boss_participants'::regclass) then
    alter table admin_town.boss_participants add constraint boss_participants_pkey PRIMARY KEY (player_id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'boss_rewards_pkey' and conrelid = 'admin_town.boss_rewards'::regclass) then
    alter table admin_town.boss_rewards add constraint boss_rewards_pkey PRIMARY KEY (kill_no, player_id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'boss_room_pkey' and conrelid = 'admin_town.boss_room'::regclass) then
    alter table admin_town.boss_room add constraint boss_room_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'chat_messages_pkey' and conrelid = 'admin_town.chat_messages'::regclass) then
    alter table admin_town.chat_messages add constraint chat_messages_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'couples_pkey' and conrelid = 'admin_town.couples'::regclass) then
    alter table admin_town.couples add constraint couples_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'dungeon_participants_pkey' and conrelid = 'admin_town.dungeon_participants'::regclass) then
    alter table admin_town.dungeon_participants add constraint dungeon_participants_pkey PRIMARY KEY (room_id, player_id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'dungeon_rooms_pkey' and conrelid = 'admin_town.dungeon_rooms'::regclass) then
    alter table admin_town.dungeon_rooms add constraint dungeon_rooms_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'enhance_log_pkey' and conrelid = 'admin_town.enhance_log'::regclass) then
    alter table admin_town.enhance_log add constraint enhance_log_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'farm_plots_pkey' and conrelid = 'admin_town.farm_plots'::regclass) then
    alter table admin_town.farm_plots add constraint farm_plots_pkey PRIMARY KEY (player_id, plot_idx);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'friendships_pkey' and conrelid = 'admin_town.friendships'::regclass) then
    alter table admin_town.friendships add constraint friendships_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'hunt_log_pkey' and conrelid = 'admin_town.hunt_log'::regclass) then
    alter table admin_town.hunt_log add constraint hunt_log_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'market_listings_pkey' and conrelid = 'admin_town.market_listings'::regclass) then
    alter table admin_town.market_listings add constraint market_listings_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_equipments_pkey' and conrelid = 'admin_town.player_equipments'::regclass) then
    alter table admin_town.player_equipments add constraint player_equipments_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_items_pkey' and conrelid = 'admin_town.player_items'::regclass) then
    alter table admin_town.player_items add constraint player_items_pkey PRIMARY KEY (player_id, item_id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_pkey' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_pkey PRIMARY KEY (id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'couples_a_id_b_id_key' and conrelid = 'admin_town.couples'::regclass) then
    alter table admin_town.couples add constraint couples_a_id_b_id_key UNIQUE (a_id, b_id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'friendships_requester_id_target_id_key' and conrelid = 'admin_town.friendships'::regclass) then
    alter table admin_town.friendships add constraint friendships_requester_id_target_id_key UNIQUE (requester_id, target_id);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_nickname_key' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_nickname_key UNIQUE (nickname);
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'affinity_points_check' and conrelid = 'admin_town.affinity'::regclass) then
    alter table admin_town.affinity add constraint affinity_points_check CHECK ((points >= 0));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'boss_room_id_check' and conrelid = 'admin_town.boss_room'::regclass) then
    alter table admin_town.boss_room add constraint boss_room_id_check CHECK ((id = 1));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'farm_plots_plot_idx_check' and conrelid = 'admin_town.farm_plots'::regclass) then
    alter table admin_town.farm_plots add constraint farm_plots_plot_idx_check CHECK (((plot_idx >= 0) AND (plot_idx <= 5)));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'market_listings_price_check' and conrelid = 'admin_town.market_listings'::regclass) then
    alter table admin_town.market_listings add constraint market_listings_price_check CHECK (((price >= 10) AND (price <= 1000000)));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'market_listings_kind_check' and conrelid = 'admin_town.market_listings'::regclass) then
    alter table admin_town.market_listings add constraint market_listings_kind_check CHECK ((kind = ANY (ARRAY['equip'::text, 'item'::text])));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_equipments_slot_check' and conrelid = 'admin_town.player_equipments'::regclass) then
    alter table admin_town.player_equipments add constraint player_equipments_slot_check CHECK ((slot = ANY (ARRAY['weapon'::text, 'armor'::text])));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_equipments_enh_lv_check' and conrelid = 'admin_town.player_equipments'::regclass) then
    alter table admin_town.player_equipments add constraint player_equipments_enh_lv_check CHECK (((enh_lv >= 0) AND (enh_lv <= 10)));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_equipments_grade_check' and conrelid = 'admin_town.player_equipments'::regclass) then
    alter table admin_town.player_equipments add constraint player_equipments_grade_check CHECK ((grade = ANY (ARRAY['normal'::text, 'rare'::text, 'epic'::text, 'unique'::text, 'legendary'::text])));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_items_qty_check' and conrelid = 'admin_town.player_items'::regclass) then
    alter table admin_town.player_items add constraint player_items_qty_check CHECK ((qty >= 0));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_armor_lv_check' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_armor_lv_check CHECK (((armor_lv >= 0) AND (armor_lv <= 10)));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_gold_check' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_gold_check CHECK ((gold >= 0));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_nick_len' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_nick_len CHECK (((char_length(nickname) >= 2) AND (char_length(nickname) <= 12)));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_weapon_lv_check' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_weapon_lv_check CHECK (((weapon_lv >= 0) AND (weapon_lv <= 10)));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_job_chk' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_job_chk CHECK ((job = ANY (ARRAY['warrior'::text, 'archer'::text, 'mage'::text, 'healer'::text])));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_weapon_grade_chk' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_weapon_grade_chk CHECK ((weapon_grade = ANY (ARRAY['normal'::text, 'rare'::text, 'epic'::text, 'unique'::text, 'legendary'::text])));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'players_armor_grade_chk' and conrelid = 'admin_town.players'::regclass) then
    alter table admin_town.players add constraint players_armor_grade_chk CHECK ((armor_grade = ANY (ARRAY['normal'::text, 'rare'::text, 'epic'::text, 'unique'::text, 'legendary'::text])));
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'affinity_from_id_fkey' and conrelid = 'admin_town.affinity'::regclass) then
    alter table admin_town.affinity add constraint affinity_from_id_fkey FOREIGN KEY (from_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'affinity_to_id_fkey' and conrelid = 'admin_town.affinity'::regclass) then
    alter table admin_town.affinity add constraint affinity_to_id_fkey FOREIGN KEY (to_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'boss_participants_player_id_fkey' and conrelid = 'admin_town.boss_participants'::regclass) then
    alter table admin_town.boss_participants add constraint boss_participants_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'boss_rewards_player_id_fkey' and conrelid = 'admin_town.boss_rewards'::regclass) then
    alter table admin_town.boss_rewards add constraint boss_rewards_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'couples_b_id_fkey' and conrelid = 'admin_town.couples'::regclass) then
    alter table admin_town.couples add constraint couples_b_id_fkey FOREIGN KEY (b_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'couples_a_id_fkey' and conrelid = 'admin_town.couples'::regclass) then
    alter table admin_town.couples add constraint couples_a_id_fkey FOREIGN KEY (a_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'couples_requester_id_fkey' and conrelid = 'admin_town.couples'::regclass) then
    alter table admin_town.couples add constraint couples_requester_id_fkey FOREIGN KEY (requester_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'dungeon_participants_room_id_fkey' and conrelid = 'admin_town.dungeon_participants'::regclass) then
    alter table admin_town.dungeon_participants add constraint dungeon_participants_room_id_fkey FOREIGN KEY (room_id) REFERENCES admin_town.dungeon_rooms(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'dungeon_participants_player_id_fkey' and conrelid = 'admin_town.dungeon_participants'::regclass) then
    alter table admin_town.dungeon_participants add constraint dungeon_participants_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'dungeon_rooms_host_id_fkey' and conrelid = 'admin_town.dungeon_rooms'::regclass) then
    alter table admin_town.dungeon_rooms add constraint dungeon_rooms_host_id_fkey FOREIGN KEY (host_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'enhance_log_player_id_fkey' and conrelid = 'admin_town.enhance_log'::regclass) then
    alter table admin_town.enhance_log add constraint enhance_log_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'farm_plots_player_id_fkey' and conrelid = 'admin_town.farm_plots'::regclass) then
    alter table admin_town.farm_plots add constraint farm_plots_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'friendships_requester_id_fkey' and conrelid = 'admin_town.friendships'::regclass) then
    alter table admin_town.friendships add constraint friendships_requester_id_fkey FOREIGN KEY (requester_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'friendships_target_id_fkey' and conrelid = 'admin_town.friendships'::regclass) then
    alter table admin_town.friendships add constraint friendships_target_id_fkey FOREIGN KEY (target_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'hunt_log_player_id_fkey' and conrelid = 'admin_town.hunt_log'::regclass) then
    alter table admin_town.hunt_log add constraint hunt_log_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'market_listings_seller_id_fkey' and conrelid = 'admin_town.market_listings'::regclass) then
    alter table admin_town.market_listings add constraint market_listings_seller_id_fkey FOREIGN KEY (seller_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_equipments_player_id_fkey' and conrelid = 'admin_town.player_equipments'::regclass) then
    alter table admin_town.player_equipments add constraint player_equipments_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'player_items_player_id_fkey' and conrelid = 'admin_town.player_items'::regclass) then
    alter table admin_town.player_items add constraint player_items_player_id_fkey FOREIGN KEY (player_id) REFERENCES admin_town.players(id) ON DELETE CASCADE;
  end if;
end $$;

CREATE INDEX IF NOT EXISTS chat_messages_room_idx ON admin_town.chat_messages USING btree (room, id DESC);
CREATE INDEX IF NOT EXISTS couples_a_idx ON admin_town.couples USING btree (a_id);
CREATE INDEX IF NOT EXISTS couples_b_idx ON admin_town.couples USING btree (b_id);
CREATE INDEX IF NOT EXISTS couples_status_idx ON admin_town.couples USING btree (status);
CREATE INDEX IF NOT EXISTS enhance_log_player_idx ON admin_town.enhance_log USING btree (player_id, id DESC);
CREATE INDEX IF NOT EXISTS market_listings_created_idx ON admin_town.market_listings USING btree (created_at DESC);
CREATE INDEX IF NOT EXISTS market_listings_seller_idx ON admin_town.market_listings USING btree (seller_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS player_equipments_one_equipped ON admin_town.player_equipments USING btree (player_id, slot) WHERE equipped;
CREATE INDEX IF NOT EXISTS player_equipments_player_idx ON admin_town.player_equipments USING btree (player_id, slot, equipped DESC, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS players_nick_ci_uniq ON admin_town.players USING btree (lower(btrim(nickname)));

alter table admin_town.players enable row level security;
alter table admin_town.farm_plots enable row level security;
alter table admin_town.chat_messages enable row level security;
alter table admin_town.friendships enable row level security;
alter table admin_town.dungeon_rooms enable row level security;
alter table admin_town.dungeon_participants enable row level security;
alter table admin_town.hunt_log enable row level security;
alter table admin_town.affinity enable row level security;
alter table admin_town.couples enable row level security;
alter table admin_town.boss_room enable row level security;
alter table admin_town.boss_participants enable row level security;
alter table admin_town.boss_rewards enable row level security;
alter table admin_town.enhance_log enable row level security;
alter table admin_town.player_items enable row level security;
alter table admin_town.player_equipments enable row level security;
alter table admin_town.market_listings enable row level security;

drop policy if exists pt_read_boss_part on admin_town.boss_participants;
create policy pt_read_boss_part on admin_town.boss_participants for select to anon, authenticated using (true);
drop policy if exists pt_read_boss_rew on admin_town.boss_rewards;
create policy pt_read_boss_rew on admin_town.boss_rewards for select to anon, authenticated using (true);
drop policy if exists pt_read_boss_room on admin_town.boss_room;
create policy pt_read_boss_room on admin_town.boss_room for select to anon, authenticated using (true);
drop policy if exists pt_read_chat on admin_town.chat_messages;
create policy pt_read_chat on admin_town.chat_messages for select to anon, authenticated using ((room = 'plaza'::text));
drop policy if exists pt_read_dpart on admin_town.dungeon_participants;
create policy pt_read_dpart on admin_town.dungeon_participants for select to anon, authenticated using (true);
drop policy if exists pt_read_rooms on admin_town.dungeon_rooms;
create policy pt_read_rooms on admin_town.dungeon_rooms for select to anon, authenticated using (true);
drop policy if exists pt_read_plots on admin_town.farm_plots;
create policy pt_read_plots on admin_town.farm_plots for select to anon, authenticated using (true);
drop policy if exists pt_read_friends on admin_town.friendships;
create policy pt_read_friends on admin_town.friendships for select to anon, authenticated using (true);
drop policy if exists pt_read_items on admin_town.player_items;
create policy pt_read_items on admin_town.player_items for select to anon, authenticated using (true);
drop policy if exists pt_read_players on admin_town.players;
create policy pt_read_players on admin_town.players for select to anon, authenticated using (true);

revoke all on admin_town.players from anon, authenticated;
revoke all on admin_town.farm_plots from anon, authenticated;
revoke all on admin_town.chat_messages from anon, authenticated;
revoke all on admin_town.friendships from anon, authenticated;
revoke all on admin_town.dungeon_rooms from anon, authenticated;
revoke all on admin_town.dungeon_participants from anon, authenticated;
revoke all on admin_town.hunt_log from anon, authenticated;
revoke all on admin_town.affinity from anon, authenticated;
revoke all on admin_town.couples from anon, authenticated;
revoke all on admin_town.boss_room from anon, authenticated;
revoke all on admin_town.boss_participants from anon, authenticated;
revoke all on admin_town.boss_rewards from anon, authenticated;
revoke all on admin_town.enhance_log from anon, authenticated;
revoke all on admin_town.player_items from anon, authenticated;
revoke all on admin_town.player_equipments from anon, authenticated;
revoke all on admin_town.market_listings from anon, authenticated;
grant select (avatar,damage,down_until,heal_ready_at,hp,job,joined_at,last_atk,last_atk_seq,last_seen,max_hp,nick,player_id) on admin_town.boss_participants to anon;
grant select (avatar,damage,down_until,heal_ready_at,hp,job,joined_at,last_atk,last_atk_seq,last_seen,max_hp,nick,player_id) on admin_town.boss_participants to authenticated;
grant select (created_at,equip,gold,item_id,kill_no,player_id) on admin_town.boss_rewards to anon;
grant select (created_at,equip,gold,item_id,kill_no,player_id) on admin_town.boss_rewards to authenticated;
grant select (atk_at,atk_seq,atk_targets,boss_idx,hp,id,kills,last_hit,max_hp,next_hit_at,respawn_at,status,updated_at) on admin_town.boss_room to anon;
grant select (atk_at,atk_seq,atk_targets,boss_idx,hp,id,kills,last_hit,max_hp,next_hit_at,respawn_at,status,updated_at) on admin_town.boss_room to authenticated;
grant select (content,created_at,id,msg_type,room,sender_avatar,sender_id,sender_nick,sender_title) on admin_town.chat_messages to anon;
grant select (content,created_at,id,msg_type,room,sender_avatar,sender_id,sender_nick,sender_title) on admin_town.chat_messages to authenticated;
grant select (avatar,claimed,damage,joined_at,nick,player_id,room_id) on admin_town.dungeon_participants to anon;
grant select (avatar,claimed,damage,joined_at,nick,player_id,room_id) on admin_town.dungeon_participants to authenticated;
grant select (boss_hp,boss_id,boss_max_hp,created_at,host_id,id,participants,reward_claimed_by,status,title,updated_at) on admin_town.dungeon_rooms to anon;
grant select (boss_hp,boss_id,boss_max_hp,created_at,host_id,id,participants,reward_claimed_by,status,title,updated_at) on admin_town.dungeon_rooms to authenticated;
grant select (crop_id,planted_at,player_id,plot_idx,ready_at) on admin_town.farm_plots to anon;
grant select (crop_id,planted_at,player_id,plot_idx,ready_at) on admin_town.farm_plots to authenticated;
grant select (created_at,id,requester_id,status,target_id) on admin_town.friendships to anon;
grant select (created_at,id,requester_id,status,target_id) on admin_town.friendships to authenticated;
grant select (created_at,id,monster_id,player_id) on admin_town.hunt_log to anon;
grant select (created_at,id,monster_id,player_id) on admin_town.hunt_log to authenticated;
grant select (item_id,player_id,qty) on admin_town.player_items to anon;
grant select (item_id,player_id,qty) on admin_town.player_items to authenticated;
grant select (armor_grade,armor_lv,avatar,bio,created_at,exp,gold,id,items,job,last_seen,level,nickname,title,weapon_grade,weapon_lv) on admin_town.players to anon;
grant select (armor_grade,armor_lv,avatar,bio,created_at,exp,gold,id,items,job,last_seen,level,nickname,title,weapon_grade,weapon_lv) on admin_town.players to authenticated;

CREATE OR REPLACE FUNCTION admin_town.pt_auth(p_id uuid, p_pin text)
 RETURNS admin_town.players
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players;
begin
  select * into p from players where id = p_id;
  if not found then raise exception 'NO_PLAYER'; end if;
  if p.pin_hash <> lower(coalesce(p_pin,'')) then raise exception 'BAD_PIN'; end if;
  update players set last_seen = now() where id = p_id;
  return p;
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_atk(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_attack(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_beat(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
begin
  perform pt_auth(p_id, p_pin);
  update boss_participants set last_seen = now() where player_id = p_id;
  return pt_boss_state(p_id, p_pin);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_def(p_idx integer)
 RETURNS TABLE(boss_id text, boss_name text, boss_lv integer, boss_hp integer)
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select t.boss_id, t.boss_name, t.boss_lv, t.boss_hp from (values
    (0, 'jellyboss',   '왕 젤리 슬라임',   15, 126800),
    (1, 'raccoonboss', '너구리 두목',      20, 194800),
    (2, 'cloudboss',   '구름 왕 골렘',     25, 277000),
    (3, 'dragonboss',  '버블 여왕 드래곤', 35, 465000)
  ) as t(i, boss_id, boss_name, boss_lv, boss_hp) where t.i = p_idx;
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_enter(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_heal(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_leave(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
begin
  perform pt_auth(p_id, p_pin);
  delete from boss_participants where player_id = p_id;
  return jsonb_build_object('ok', true, 'srv', now());
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_maxhp(p_job text, p_level integer, p_armor_lv integer DEFAULT 0, p_armor_grade text DEFAULT 'normal'::text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select (case p_job
    when 'warrior' then 140 + p_level * 14
    when 'archer'  then 100 + p_level * 10
    when 'mage'    then  90 + p_level * 9
    when 'healer'  then 105 + p_level * 10
    else 100 + p_level * 10 end)
    + greatest(0, least(10, coalesce(p_armor_lv,0))) * 15
    + admin_town.pt_grade_hp(coalesce(p_armor_grade,'normal'))
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_prune()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
begin
  delete from boss_participants where last_seen < now() - interval '70 seconds';
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_state(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_take_hit(p_id uuid, p_pin text, p_seq bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_boss_tick(p_lock boolean DEFAULT true)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_buy(p_id uuid, p_pin text, p_item text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; pr int;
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_confess(p_id uuid, p_pin text, p_target uuid, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; t admin_town.players; ex admin_town.couples; lo uuid; hi uuid; pts int;
begin
  p := pt_auth(p_id, p_pin);
  if p_target = p_id then raise exception 'SELF_HEART'; end if;
  select * into t from players where id = p_target;
  if not found then raise exception 'NO_TARGET'; end if;
  lo := least(p_id, p_target); hi := greatest(p_id, p_target);

  select * into ex from couples where a_id = lo and b_id = hi for update;
  if found then
    if ex.status = 'accepted' then raise exception 'ALREADY_COUPLE'; end if;
    raise exception 'ALREADY_CONFESSED';
  end if;
  if exists (select 1 from couples where status = 'accepted' and (a_id = p_id or b_id = p_id)) then
    raise exception 'ALREADY_COUPLED'; end if;
  if exists (select 1 from couples where status = 'accepted' and (a_id = p_target or b_id = p_target)) then
    raise exception 'TARGET_COUPLED'; end if;

  select points into pts from affinity where from_id = p_id and to_id = p_target;
  if coalesce(pts,0) < 25 then raise exception 'NOT_ENOUGH_AFFINITY'; end if;

  insert into couples (a_id, b_id, status, requester_id, note)
    values (lo, hi, 'pending', p_id, left(coalesce(p_note,''), 80))
    returning * into ex;
  return jsonb_build_object('ok', true, 'srv', now(), 'couple_id', ex.id, 'points', pts,
    'nick', t.nickname, 'required', 25);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_confess_respond(p_id uuid, p_pin text, p_couple bigint, p_accept boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; ex admin_town.couples; other uuid;
begin
  p := pt_auth(p_id, p_pin);
  select * into ex from couples where id = p_couple for update;
  if not found then raise exception 'NO_REQUEST'; end if;
  if ex.a_id <> p_id and ex.b_id <> p_id then raise exception 'NOT_ALLOWED'; end if;
  if ex.requester_id = p_id then raise exception 'NOT_ALLOWED'; end if;
  if ex.status <> 'pending' then raise exception 'NO_REQUEST'; end if;
  other := case when ex.a_id = p_id then ex.b_id else ex.a_id end;

  if p_accept then
    if exists (select 1 from couples where status = 'accepted' and id <> ex.id and (a_id = p_id or b_id = p_id)) then
      raise exception 'ALREADY_COUPLED'; end if;
    if exists (select 1 from couples where status = 'accepted' and id <> ex.id and (a_id = other or b_id = other)) then
      raise exception 'TARGET_COUPLED'; end if;
    update couples set status = 'accepted', accepted_at = now() where id = ex.id;
    -- 서로의 마음에 보너스
    insert into affinity (from_id, to_id, points) values (p_id, other, 10)
      on conflict (from_id, to_id) do update set points = affinity.points + 10, updated_at = now();
    insert into affinity (from_id, to_id, points) values (other, p_id, 10)
      on conflict (from_id, to_id) do update set points = affinity.points + 10, updated_at = now();
    return jsonb_build_object('ok', true, 'srv', now(), 'status', 'accepted', 'other', other);
  end if;

  delete from couples where id = ex.id;
  return jsonb_build_object('ok', true, 'srv', now(), 'status', 'rejected');
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_destiny(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; o admin_town.players; n int; pts int; partner uuid;
begin
  p := pt_auth(p_id, p_pin);
  select count(*) into n from players where id <> p_id;
  select case when c.a_id = p_id then c.b_id else c.a_id end into partner
    from couples c where c.status = 'accepted' and (c.a_id = p_id or c.b_id = p_id) limit 1;

  if n = 0 then
    return jsonb_build_object('ok', true, 'kind', 'none', 'pool', 0,
      'npc', jsonb_build_object('name', '사랑의 큐피드', 'em', '💘',
        'line', '아직 마을에 다른 주민이 없어. 오늘은 내가 인연이 되어줄게!'));
  end if;

  select * into o from players where id <> p_id and (partner is null or id <> partner)
    order by md5(to_char((now() at time zone 'Asia/Seoul')::date, 'YYYY-MM-DD') || p_id::text || id::text)
    limit 1;
  if not found then
    select * into o from players where id <> p_id
      order by md5(to_char((now() at time zone 'Asia/Seoul')::date, 'YYYY-MM-DD') || p_id::text || id::text)
      limit 1;
  end if;
  select points into pts from affinity where from_id = p_id and to_id = o.id;
  return jsonb_build_object('ok', true, 'kind', 'player', 'pool', n,
    'id', o.id, 'nickname', o.nickname, 'avatar', o.avatar, 'level', o.level,
    'title', o.title, 'bio', o.bio, 'job', o.job, 'points', coalesce(pts,0),
    'coupled', exists (select 1 from couples c where c.status = 'accepted' and (c.a_id = o.id or c.b_id = o.id)));
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_dm_history(p_id uuid, p_pin text, p_other uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_enhance(p_id uuid, p_pin text, p_equip_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_equip_ensure(p_player uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_equip_list(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players;
begin
  p := pt_auth(p_id, p_pin);
  perform admin_town.pt_equip_ensure(p_id);
  return admin_town.pt_equip_state(p_id);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_equip_mirror(p_player uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_equip_state(p_player uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_equip_wear(p_id uuid, p_pin text, p_equip_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; e admin_town.player_equipments;
begin
  p := pt_auth(p_id, p_pin);
  select * into e from player_equipments where id = p_equip_id and player_id = p_id for update;
  if not found then raise exception 'NO_EQUIP'; end if;
  update player_equipments set equipped = false where player_id = p_id and slot = e.slot;
  update player_equipments set equipped = true where id = e.id;
  perform admin_town.pt_equip_mirror(p_id);
  return admin_town.pt_equip_state(p_id);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_friend_request(p_id uuid, p_pin text, p_target uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; t admin_town.players; ex admin_town.friendships;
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_friend_respond(p_id uuid, p_pin text, p_req bigint, p_accept boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; f admin_town.friendships;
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_gift(p_id uuid, p_pin text, p_target uuid, p_amount integer, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; t admin_town.players; amt int; rm text; addp int;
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
  addp := least(10, greatest(1, amt / 10));
  insert into affinity (from_id, to_id, points) values (p_id, p_target, addp)
    on conflict (from_id, to_id) do update set points = affinity.points + addp, updated_at = now();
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
    'to_nick', t.nickname, 'affinity_add', addp);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_give_item(p_id uuid, p_pin text, p_target uuid, p_item text, p_qty integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; t admin_town.players; have admin_town.player_items; nm text;
begin
  p := pt_auth(p_id, p_pin);
  if p_target = p_id then raise exception 'SELF_GIFT'; end if;
  if p_qty is null or p_qty < 1 then raise exception 'BAD_AMOUNT'; end if;
  if pt_item_price(p_item) is null then raise exception 'BAD_ITEM'; end if;
  select * into t from players where id = p_target;
  if not found then raise exception 'NO_TARGET'; end if;
  select * into have from player_items where player_id = p_id and item_id = p_item for update;
  if not found or have.qty < p_qty then raise exception 'NOT_ENOUGH_ITEM'; end if;
  update player_items set qty = qty - p_qty where player_id = p_id and item_id = p_item;
  delete from player_items where player_id = p_id and item_id = p_item and qty <= 0;
  insert into player_items (player_id, item_id, qty) values (p_target, p_item, p_qty)
    on conflict (player_id, item_id) do update set qty = player_items.qty + excluded.qty;
  nm := case p_item
    when 'jelly_ball' then '말랑 젤리방울' when 'clover' then '네잎클로버'
    when 'crystal_shard' then '반짝 수정조각' when 'star_seed' then '별빛 꽃씨'
    when 'heart_gem' then '하트 보석' else p_item end;
  insert into chat_messages (room, sender_id, sender_nick, sender_avatar, sender_title, content, msg_type)
    values ('plaza', p_id, p.nickname, p.avatar, p.title,
      jsonb_build_object('item', nm, 'qty', p_qty, 'to_nick', t.nickname)::text, 'gift');
  return jsonb_build_object('ok', true, 'srv', now(), 'to_nick', t.nickname, 'item', nm);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_grade_atk(p_grade text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then 6 when 'epic' then 14 when 'unique' then 24 when 'legendary' then 38 else 0 end
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_grade_hp(p_grade text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then 24 when 'epic' then 55 when 'unique' then 95 when 'legendary' then 150 else 0 end
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_grade_name(p_grade text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then '레어' when 'epic' then '에픽' when 'unique' then '유니크'
    when 'legendary' then '전설' else '일반' end
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_grade_rank(p_grade text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case lower(coalesce(p_grade,'normal'))
    when 'rare' then 1 when 'epic' then 2 when 'unique' then 3 when 'legendary' then 4 else 0 end
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_harvest(p_id uuid, p_pin text, p_plot integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; cur admin_town.farm_plots; rw int; xp int;
begin
  p := pt_auth(p_id, p_pin);
  select * into cur from farm_plots where player_id = p_id and plot_idx = p_plot for update;
  if not found or cur.crop_id is null then raise exception 'EMPTY_PLOT'; end if;
  if cur.ready_at > now() then raise exception 'NOT_READY'; end if;
  select t.reward, t.xp into rw, xp from (values
    ('strawberry', 13, 3), ('carrot', 23, 6), ('peach', 38, 10),
    ('tulip', 56, 15), ('goldapple', 80, 28)
  ) as t(id, reward, xp) where t.id = cur.crop_id;
  if rw is null then rw := 6; xp := 2; end if;
  update players set gold = gold + rw, exp = exp + xp where id = p_id;
  perform pt_levelup(p_id);
  update farm_plots set crop_id = null, planted_at = null, ready_at = null
    where player_id = p_id and plot_idx = p_plot;
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'crop', cur.crop_id,
    'gold_gain', rw, 'exp_gain', xp, 'gold', p.gold, 'level', p.level, 'exp', p.exp);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_heart(p_id uuid, p_pin text, p_target uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; t admin_town.players; a admin_town.affinity; kd text; today date;
begin
  p := pt_auth(p_id, p_pin);
  today := (now() at time zone 'Asia/Seoul')::date;
  if p_target = p_id then raise exception 'SELF_HEART'; end if;
  select * into t from players where id = p_target;
  if not found then raise exception 'NO_TARGET'; end if;

  select * into a from affinity where from_id = p_id and to_id = p_target for update;
  if not found then
    insert into affinity (from_id, to_id) values (p_id, p_target) returning * into a;
  end if;

  if a.free_on is distinct from today then
    update affinity set points = points + 3, free_on = today, updated_at = now()
      where from_id = p_id and to_id = p_target returning * into a;
    kd := 'free';
  else
    if a.paid_on is distinct from today then
      update affinity set paid_n = 0, paid_on = today where from_id = p_id and to_id = p_target;
      a.paid_n := 0;
    end if;
    if a.paid_n >= 4 then raise exception 'HEARTS_FULL'; end if;
    select * into p from players where id = p_id for update;
    if p.gold < 5 then raise exception 'NOT_ENOUGH_GOLD'; end if;
    update players set gold = gold - 5 where id = p_id;
    update affinity set points = points + 2, paid_n = paid_n + 1, paid_on = today, updated_at = now()
      where from_id = p_id and to_id = p_target returning * into a;
    kd := 'gold';
  end if;

  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'kind', kd, 'points', a.points,
    'gold', p.gold, 'paid_left', greatest(0, 4 - a.paid_n),
    'free_used', (a.free_on = today), 'nick', t.nickname);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_hunt(p_id uuid, p_pin text, p_monster text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; m record; last_q timestamptz;
  drop_rate numeric; item text; got_items text[] := '{}';
  n int := 0; qty int; i int;
begin
  p := pt_auth(p_id, p_pin);
  select * into m from (values
    ('jelly', 2, 8, 0.40),
    ('raccoon', 3, 16, 0.35),
    ('cloudgolem', 5, 34, 0.30),
    ('bubbledragon', 6, 80, 0.25)
  ) as t(id, gold, xp, rate) where t.id = p_monster;
  if not found then raise exception 'BAD_MONSTER'; end if;
  select max(created_at) into last_q from hunt_log where player_id = p_id;
  if last_q is not null and last_q > now() - interval '5 seconds' then
    raise exception 'TOO_FAST';
  end if;
  insert into hunt_log (player_id, monster_id) values (p_id, p_monster);
  delete from hunt_log where player_id = p_id and created_at < now() - interval '1 hour';
  update players set gold = gold + m.gold, exp = exp + m.xp where id = p_id;
  perform pt_levelup(p_id);

  if random() < m.rate then
    for i in 1..1 loop
      select t.item into item from (values
        ('jelly',        'jelly_ball',     70), ('jelly', 'clover', 30),
        ('raccoon',      'clover',         50), ('raccoon', 'crystal_shard', 50),
        ('cloudgolem',   'crystal_shard',  60), ('cloudgolem', 'star_seed', 40),
        ('bubbledragon', 'heart_gem',      60), ('bubbledragon', 'star_seed', 40)
      ) as t(mon, item, w)
      where t.mon = p_monster
      order by random() * (100.0 / t.w) desc limit 1;
      if item is not null then
        insert into player_items (player_id, item_id, qty) values (p_id, item, 1)
          on conflict (player_id, item_id) do update set qty = player_items.qty + 1;
        got_items := array_append(got_items, item);
      end if;
    end loop;
  end if;

  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'gold_gain', m.gold, 'exp_gain', m.xp,
    'gold', p.gold, 'level', p.level, 'exp', p.exp, 'drops', to_jsonb(got_items));
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_item_price(p_item text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p_item
    when 'jelly_ball' then 8
    when 'clover' then 15
    when 'crystal_shard' then 25
    when 'star_seed' then 40
    when 'heart_gem' then 80
    else null end
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_join(p_nick text, p_pin text, p_avatar text DEFAULT '🐰'::text, p_job text DEFAULT NULL::text, p_mode text DEFAULT 'auto'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; n text; j text; m text; created boolean := false;
begin
  n := btrim(coalesce(p_nick,''));
  m := lower(coalesce(nullif(btrim(p_mode),''),'auto'));
  if m not in ('new','login','auto') then raise exception 'BAD_MODE'; end if;
  if char_length(n) < 2 or char_length(n) > 12 then raise exception 'BAD_NICK'; end if;
  if coalesce(p_pin,'') !~ '^[0-9a-f]{64}$' then raise exception 'BAD_PIN_FORMAT'; end if;
  j := coalesce(nullif(p_job,''), 'warrior');
  if j not in ('warrior','archer','mage','healer') then raise exception 'BAD_JOB'; end if;

  select * into p from players where lower(btrim(nickname)) = lower(n);
  if found then
    if m = 'new' then raise exception 'NICK_TAKEN'; end if;      -- 새로 시작: 중복 아이디 금지
    if p.pin_hash <> p_pin then raise exception 'PIN_MISMATCH'; end if;
  else
    if m = 'login' then raise exception 'NO_PLAYER'; end if;     -- 기존 로그인: 없는 아이디
    begin
      insert into players (nickname, pin_hash, avatar, job)
        values (n, p_pin, coalesce(nullif(p_avatar,''),'🐰'), j)
        returning * into p;
    exception when unique_violation then
      raise exception 'NICK_TAKEN';                              -- 동시 가입 경합도 차단
    end;
    created := true;
    insert into farm_plots (player_id, plot_idx) select p.id, g from generate_series(0,5) g
      on conflict do nothing;
  end if;

  update players set last_seen = now() where id = p.id;
  return jsonb_build_object('ok', true, 'srv', now(), 'created', created, 'me', pt_me(p));
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_levelup(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; need int;
begin
  loop
    select * into p from players where id = p_id;
    need := 60 + (p.level - 1) * 40;
    exit when p.exp < need;
    update players set exp = exp - need, level = level + 1 where id = p_id;
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_market_board(p_id uuid, p_pin text, p_kind text DEFAULT NULL::text, p_grade text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_market_buy(p_id uuid, p_pin text, p_listing_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_market_cancel(p_id uuid, p_pin text, p_listing_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_market_list(p_id uuid, p_pin text, p_kind text, p_equip_id uuid DEFAULT NULL::uuid, p_item_id text DEFAULT NULL::text, p_qty integer DEFAULT 1, p_price integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_me(p admin_town.players)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select jsonb_build_object('id',p.id,'nickname',p.nickname,'gold',p.gold,'level',p.level,
    'exp',p.exp,'avatar',p.avatar,'title',p.title,'bio',p.bio,'items',to_jsonb(p.items),
    'job',p.job,'weapon_lv',p.weapon_lv,'armor_lv',p.armor_lv,
    'weapon_grade',coalesce(p.weapon_grade,'normal'),'armor_grade',coalesce(p.armor_grade,'normal'),
    'atk_bonus', p.weapon_lv * 4 + admin_town.pt_grade_atk(coalesce(p.weapon_grade,'normal')),
    'hp_bonus',  p.armor_lv * 15 + admin_town.pt_grade_hp(coalesce(p.armor_grade,'normal')),
    'dmg_cut',p.armor_lv,
    'mission_done',coalesce(p.mission_done,0))
$function$;

CREATE OR REPLACE FUNCTION admin_town.pt_mission(p_id uuid, p_pin text, p_step integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; bit int; mask int;
begin
  p := pt_auth(p_id, p_pin);
  if p_step is null or p_step < 1 or p_step > 3 then raise exception 'BAD_STEP'; end if;
  bit := 1 << (p_step - 1);
  if (coalesce(p.mission_done,0) & bit) <> 0 then
    return jsonb_build_object('ok', true, 'srv', now(), 'step', p_step, 'already', true,
      'mask', p.mission_done, 'gold', p.gold);
  end if;
  mask := coalesce(p.mission_done,0) | bit;
  update players set mission_done = mask, gold = gold + 5 where id = p_id returning * into p;
  return jsonb_build_object('ok', true, 'srv', now(), 'step', p_step, 'already', false,
    'mask', mask, 'gold', p.gold, 'reward', 5);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_party_attack(p_id uuid, p_pin text, p_room uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; r admin_town.dungeon_rooms; dmg int; hp int; st text;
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_party_claim(p_id uuid, p_pin text, p_room uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; r admin_town.dungeon_rooms; b record; dp admin_town.dungeon_participants;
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_party_create(p_id uuid, p_pin text, p_title text, p_boss text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; b record; rid uuid; ti text;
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_party_join(p_id uuid, p_pin text, p_room uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; r admin_town.dungeon_rooms;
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_party_leave(p_id uuid, p_pin text, p_room uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
begin
  perform pt_auth(p_id, p_pin);
  delete from dungeon_participants where room_id = p_room and player_id = p_id;
  perform pt_party_refresh(p_room);
  return jsonb_build_object('ok', true, 'srv', now());
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_party_refresh(p_room uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare j jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', player_id, 'nick', nick, 'avatar', avatar, 'damage', damage, 'claimed', claimed
    ) order by damage desc), '[]'::jsonb)
    into j from dungeon_participants where room_id = p_room;
  update dungeon_rooms set participants = j, updated_at = now() where id = p_room;
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_plant(p_id uuid, p_pin text, p_plot integer, p_crop text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; c record; cur admin_town.farm_plots; ra timestamptz;
begin
  p := pt_auth(p_id, p_pin);
  if p_plot < 0 or p_plot > 5 then raise exception 'BAD_PLOT'; end if;
  select * into c from (values
    ('strawberry',  8, 15, 13, 3),
    ('carrot',     15, 30, 23, 6),
    ('peach',      26, 45, 38, 10),
    ('tulip',      38, 60, 56, 15),
    ('goldapple',  55, 90, 80, 28)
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_say(p_id uuid, p_pin text, p_room text, p_content text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; c text; r text; new_id bigint; cost int := 0;
begin
  p := pt_auth(p_id, p_pin);
  c := btrim(coalesce(p_content,''));
  if c = '' then raise exception 'EMPTY'; end if;
  c := left(c, 200);
  r := coalesce(nullif(p_room,''),'plaza');
  if r <> 'plaza' and r not like 'dm:%' then raise exception 'BAD_ROOM'; end if;
  r := left(r, 90);
  if r = 'plaza' then
    cost := 5;
    select * into p from players where id = p_id for update;
    if p.gold < cost then raise exception 'NOT_ENOUGH_GOLD_CHAT'; end if;
    update players set gold = gold - cost where id = p_id;
  end if;
  insert into chat_messages (room, sender_id, sender_nick, sender_avatar, sender_title, content, msg_type)
    values (r, p_id, p.nickname, p.avatar, p.title, c, 'text')
    returning id into new_id;
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'id', new_id, 'srv', now(), 'gold', p.gold, 'cost', cost);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_sell_item(p_id uuid, p_pin text, p_item text, p_qty integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; price int; have admin_town.player_items; gain int;
begin
  p := pt_auth(p_id, p_pin);
  price := pt_item_price(p_item);
  if price is null then raise exception 'BAD_ITEM'; end if;
  if p_qty is null or p_qty < 1 then raise exception 'BAD_AMOUNT'; end if;
  select * into have from player_items where player_id = p_id and item_id = p_item for update;
  if not found or have.qty < p_qty then raise exception 'NOT_ENOUGH_ITEM'; end if;
  gain := price * p_qty;
  update player_items set qty = qty - p_qty where player_id = p_id and item_id = p_item;
  delete from player_items where player_id = p_id and item_id = p_item and qty <= 0;
  update players set gold = gold + gain where id = p_id;
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(), 'gain', gain, 'gold', p.gold);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_set(p_id uuid, p_pin text, p_avatar text, p_title text, p_bio text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; free_av text[] := array['🐰','🐱','🐻','🦊','🐣','🍓'];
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_set_job(p_id uuid, p_pin text, p_job text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_social_state(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players; today date; aff jsonb; partner jsonb; asking jsonb; asked jsonb; pairs jsonb;
begin
  p := pt_auth(p_id, p_pin);
  today := (now() at time zone 'Asia/Seoul')::date;

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', a.to_id, 'points', a.points,
      'free_used', (a.free_on = today),
      'paid_left', greatest(0, 4 - case when a.paid_on = today then a.paid_n else 0 end))
    order by a.points desc), '[]'::jsonb)
    into aff from affinity a where a.from_id = p_id;

  select jsonb_build_object('id', o.id, 'nickname', o.nickname, 'avatar', o.avatar,
      'since', c.accepted_at)
    into partner
    from couples c join players o on o.id = case when c.a_id = p_id then c.b_id else c.a_id end
    where c.status = 'accepted' and (c.a_id = p_id or c.b_id = p_id)
    limit 1;

  select coalesce(jsonb_agg(jsonb_build_object('couple_id', c.id, 'id', o.id,
      'nickname', o.nickname, 'avatar', o.avatar, 'note', c.note)), '[]'::jsonb)
    into asking
    from couples c join players o on o.id = c.requester_id
    where c.status = 'pending' and c.requester_id <> p_id and (c.a_id = p_id or c.b_id = p_id);

  select coalesce(jsonb_agg(jsonb_build_object('couple_id', c.id, 'id', o.id,
      'nickname', o.nickname, 'avatar', o.avatar)), '[]'::jsonb)
    into asked
    from couples c join players o on o.id = case when c.a_id = p_id then c.b_id else c.a_id end
    where c.status = 'pending' and c.requester_id = p_id and (c.a_id = p_id or c.b_id = p_id);

  select coalesce(jsonb_agg(jsonb_build_object('a', c.a_id, 'b', c.b_id)), '[]'::jsonb)
    into pairs from couples c where c.status = 'accepted';

  return jsonb_build_object('ok', true, 'srv', now(), 'affinity', aff,
    'partner', partner, 'asking', asking, 'asked', asked, 'pairs', pairs);
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_sync(p_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare p admin_town.players;
begin
  p := pt_auth(p_id, p_pin);
  return jsonb_build_object('ok', true, 'srv', now(), 'me', pt_me(p));
end $function$;

CREATE OR REPLACE FUNCTION admin_town.pt_town()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'admin_town'
AS $function$
declare online jsonb; total int;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', id, 'nickname', nickname, 'avatar', avatar, 'title', title,
      'level', level, 'bio', bio, 'last_seen', last_seen) order by last_seen desc), '[]'::jsonb)
    into online
    from players where last_seen > now() - interval '5 minutes';
  select count(*) into total from players;
  return jsonb_build_object('ok', true, 'srv', now(), 'online', online, 'total', total);
end $function$;

insert into admin_town.boss_room (id) values (1) on conflict (id) do nothing;

grant execute on all functions in schema admin_town to anon, authenticated;
-- 내부 헬퍼는 RPC 안에서만 쓰고 클라이언트 직접 호출은 막는다
revoke execute on function admin_town.pt_equip_mirror(uuid) from public, anon, authenticated;
revoke execute on function admin_town.pt_equip_ensure(uuid) from public, anon, authenticated;
revoke execute on function admin_town.pt_equip_state(uuid) from public, anon, authenticated;

-- realtime: same tables the live town streams
do $$ begin
  alter publication supabase_realtime add table admin_town.boss_room;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table admin_town.boss_participants;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table admin_town.chat_messages;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table admin_town.dungeon_rooms;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table admin_town.friendships;
exception when duplicate_object then null; end $$;

grant usage on all sequences in schema admin_town to anon, authenticated;

-- ============================================================
-- 샌드박스 전용: 🧪 테스트 배지가 부르는 골드/경험치 지급 RPC (admin_town 에만 존재)
-- ============================================================
create or replace function admin_town.pt_sandbox_grant(p_id uuid, p_gold int default 0, p_exp int default 0)
returns jsonb
language plpgsql security definer set search_path to admin_town as $$
declare p players;
begin
  update players set gold = greatest(0, gold + coalesce(p_gold,0)),
                     exp  = greatest(0, exp  + coalesce(p_exp,0))
    where id = p_id returning * into p;
  if not found then raise exception 'NO_PLAYER'; end if;
  perform pt_levelup(p_id);
  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'gold', p.gold, 'exp', p.exp, 'level', p.level);
end $$;
grant execute on function admin_town.pt_sandbox_grant(uuid, int, int) to anon, authenticated;

-- ============================================================
-- PostgREST 노출 스키마에 admin_town 추가
--   (Supabase 대시보드 > Project Settings > API > Exposed schemas 와 같은 설정)
--   앱에서는 createClient(..., { db: { schema: 'admin_town' } }) / Accept-Profile, Content-Profile 헤더로 접근합니다.
--   프로젝트 관리 권한이 있는 역할(postgres / SQL Editor)에서 한 번만 실행하세요.
-- alter role authenticator set pgrst.db_schemas = 'public, graphql_public, admin_town';
-- notify pgrst, 'reload config';
-- ============================================================

