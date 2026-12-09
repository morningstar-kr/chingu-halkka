-- ============================================================
-- 친구할까 — 초보 미션 · 연애/인연 시스템 (호감도 · 고백 · 커플 · 오늘의 인연)
-- project: mlaubaiaijykufssfdmj (pixel-town)
-- 적용 순서: schema.sql → economy.sql → (기존 마이그레이션) → 이 파일
-- ============================================================

-- ---------- 1. 초보 미션 진행도 (bit1 농장 · bit2 사냥 · bit3 인사) ----------
alter table public.players add column if not exists mission_done int not null default 0;

-- ---------- 2. 호감도 · 커플 테이블 ----------
create table if not exists public.affinity (
  from_id    uuid not null references public.players(id) on delete cascade,
  to_id      uuid not null references public.players(id) on delete cascade,
  points     int  not null default 0 check (points >= 0),
  free_on    date,              -- 무료 하트를 마지막으로 보낸 날 (KST)
  paid_on    date,              -- 골드 하트를 마지막으로 보낸 날 (KST)
  paid_n     int  not null default 0,
  updated_at timestamptz not null default now(),
  primary key (from_id, to_id)
);

create table if not exists public.couples (
  id           bigserial primary key,
  a_id         uuid not null references public.players(id) on delete cascade,
  b_id         uuid not null references public.players(id) on delete cascade,
  status       text not null default 'pending',   -- pending | accepted
  requester_id uuid not null references public.players(id) on delete cascade,
  note         text not null default '',
  created_at   timestamptz not null default now(),
  accepted_at  timestamptz,
  unique (a_id, b_id)
);
create index if not exists couples_status_idx on public.couples (status);
create index if not exists couples_a_idx on public.couples (a_id);
create index if not exists couples_b_idx on public.couples (b_id);

alter table public.affinity enable row level security;
alter table public.couples  enable row level security;
-- 정책 없음 = 클라이언트 직접 조회 불가. 모든 접근은 아래 SECURITY DEFINER RPC 로만.
revoke all on public.affinity, public.couples from anon, authenticated;
revoke all on sequence public.couples_id_seq from anon, authenticated;

-- ---------- 3. pt_me: mission_done 포함 ----------
create or replace function public.pt_me(p public.players)
returns jsonb language sql immutable as $$
  select jsonb_build_object('id',p.id,'nickname',p.nickname,'gold',p.gold,'level',p.level,
    'exp',p.exp,'avatar',p.avatar,'title',p.title,'bio',p.bio,'items',to_jsonb(p.items),
    'job',p.job,'weapon_lv',p.weapon_lv,'armor_lv',p.armor_lv,
    'atk_bonus',p.weapon_lv * 4,'hp_bonus',p.armor_lv * 15,'dmg_cut',p.armor_lv,
    'mission_done',coalesce(p.mission_done,0))
$$;

-- ---------- 4. 초보 미션 단계 보상 (+5 골드, 단계당 1회) ----------
create or replace function public.pt_mission(p_id uuid, p_pin text, p_step int)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; bit int; mask int;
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
end $$;

-- ---------- 5. 호감도: 하트 보내기 (무료 1일 1회 +3 / 5골드 +2, 하루 5개까지) ----------
create or replace function public.pt_heart(p_id uuid, p_pin text, p_target uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; t public.players; a public.affinity; kd text; today date;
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
end $$;

-- ---------- 6. 내 소셜 상태 (호감도 목록 · 커플 · 고백) ----------
create or replace function public.pt_social_state(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; today date; aff jsonb; partner jsonb; asking jsonb; asked jsonb; pairs jsonb;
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
end $$;

-- ---------- 7. 고백하기 (호감도 25 이상) ----------
create or replace function public.pt_confess(p_id uuid, p_pin text, p_target uuid, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; t public.players; ex public.couples; lo uuid; hi uuid; pts int;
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
end $$;

-- ---------- 8. 고백 받아주기 / 거절하기 ----------
create or replace function public.pt_confess_respond(p_id uuid, p_pin text, p_couple bigint, p_accept boolean)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; ex public.couples; other uuid;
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
end $$;

-- ---------- 9. 오늘의 인연 ----------
create or replace function public.pt_destiny(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; o public.players; n int; pts int; partner uuid;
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
end $$;

-- ---------- 10. pt_gift: 선물하면 호감도도 함께 (10골드당 +1, 최대 +10) ----------
create or replace function public.pt_gift(p_id uuid, p_pin text, p_target uuid, p_amount int, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; t public.players; amt int; rm text; addp int;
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
end $$;

-- ---------- 11. 권한 ----------
grant execute on function public.pt_mission(uuid, text, int) to anon, authenticated;
grant execute on function public.pt_heart(uuid, text, uuid) to anon, authenticated;
grant execute on function public.pt_social_state(uuid, text) to anon, authenticated;
grant execute on function public.pt_confess(uuid, text, uuid, text) to anon, authenticated;
grant execute on function public.pt_confess_respond(uuid, text, bigint, boolean) to anon, authenticated;
grant execute on function public.pt_destiny(uuid, text) to anon, authenticated;
