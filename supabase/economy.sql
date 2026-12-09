-- ============================================================
-- 친구할까 — economy update: drops, inventory, chat cost, rebalance
-- ============================================================
alter table public.players alter column gold set default 30;

create table if not exists public.player_items (
  player_id uuid not null references public.players(id) on delete cascade,
  item_id text not null,
  qty int not null default 0 check (qty >= 0),
  primary key (player_id, item_id)
);
alter table public.player_items enable row level security;
drop policy if exists pt_read_items on public.player_items;
create policy pt_read_items on public.player_items for select to anon, authenticated using (true);
grant select on public.player_items to anon, authenticated;

-- ---------- crops: tighter margins ----------
create or replace function public.pt_plant(p_id uuid, p_pin text, p_plot int, p_crop text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; c record; cur public.farm_plots; ra timestamptz;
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
end $$;

-- ---------- monster rewards + item drops ----------
create or replace function public.pt_hunt(p_id uuid, p_pin text, p_monster text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; m record; last_q timestamptz;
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
end $$;

-- ---------- plaza chat costs 5 gold (DM free) ----------
create or replace function public.pt_say(p_id uuid, p_pin text, p_room text, p_content text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; c text; r text; new_id bigint; cost int := 0;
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
end $$;

-- ---------- inventory: sell / give ----------
create or replace function public.pt_item_price(p_item text)
returns int language sql immutable as $$
  select case p_item
    when 'jelly_ball' then 8
    when 'clover' then 15
    when 'crystal_shard' then 25
    when 'star_seed' then 40
    when 'heart_gem' then 80
    else null end
$$;

create or replace function public.pt_sell_item(p_id uuid, p_pin text, p_item text, p_qty int default 1)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; price int; have public.player_items; gain int;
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
end $$;

create or replace function public.pt_give_item(p_id uuid, p_pin text, p_target uuid, p_item text, p_qty int default 1)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; t public.players; have public.player_items; nm text;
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
end $$;

grant execute on all functions in schema public to anon, authenticated;
