-- ============================================================
-- 친구할까 — 던전 3단계(초급·중급·고급) · 자유 4인 파티 · 상대 프로필 능력치 (2026-12-10)
-- ============================================================
-- 1) pt_hunt 에 p_tier int default 1 추가 — 몬스터가 사는 던전 단계로 골드/경험치/드랍률을 정산
--    · 초급 ×1.0 · 중급 ×1.6 · 고급 ×2.4 (기존 3인자 호출은 기본값 1로 그대로 동작)
--    · 새 몬스터: mushroom(초급) · crystal / shadow(고급)
-- 2) 자유 파티(비밀번호 없음 · 최대 4인) 테이블 + RPC
--    parties / party_members / party_invites  (RLS 켜고 정책 없음 = RPC로만 접근)
--    pt_party_info · pt_party_make · pt_party_invite · pt_party_answer · pt_party_exit · pt_party_kick
--    pt_find_player (닉네임으로 초대 대상 찾기)
-- 3) pt_player_profile — 레벨·직업·총 공격력(+보너스)·최대 HP(+보너스)·장비 등급·강화
-- 테스트 서버(admin_town)용. 실서버 party_dungeon_tier.sql 과 같은 내용, 스키마만 admin_town.
-- ============================================================

-- ------------------------------------------------------------
-- 1. 던전 단계별 사냥 정산
-- ------------------------------------------------------------
drop function if exists admin_town.pt_hunt(uuid, text, text);

create or replace function admin_town.pt_hunt(p_id uuid, p_pin text, p_monster text, p_tier int default 1)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; m record; last_q timestamptz;
  mult numeric; eff_tier int; gold_gain int; xp_gain int; rate numeric;
  item text; got_items text[] := '{}'; i int;
begin
  p := pt_auth(p_id, p_pin);

  -- 몬스터별 기본값(tier = 그 몬스터가 사는 던전 단계, gold/xp = 초급 기준값)
  select * into m from (values
    ('jelly',        1, 2,  8,  0.40::numeric),
    ('mushroom',     1, 3,  12, 0.40),
    ('raccoon',      2, 3,  16, 0.35),
    ('cloudgolem',   2, 5,  34, 0.30),
    ('bubbledragon', 2, 6,  80, 0.25),
    ('crystal',      3, 8,  34, 0.32),
    ('shadow',       3, 10, 55, 0.32)
  ) as t(id, tier, gold, xp, rate) where t.id = p_monster;
  if not found then raise exception 'BAD_MONSTER'; end if;

  -- 난이도는 몬스터가 사는 단계로 확정한다
  --  (낮은 단계 인자로 높은 보상을 파밍할 수 없고, p_tier 1~3 범위 밖 값도 안전하게 무시)
  eff_tier := m.tier;
  mult := (array[1.0, 1.6, 2.4])[greatest(1, least(3, eff_tier))];
  gold_gain := greatest(1, round(m.gold * mult))::int;
  xp_gain   := greatest(1, round(m.xp   * mult))::int;
  rate := least(0.85, m.rate + (eff_tier - 1) * 0.05);

  select max(created_at) into last_q from hunt_log where player_id = p_id;
  if last_q is not null and last_q > now() - interval '5 seconds' then
    raise exception 'TOO_FAST';
  end if;
  insert into hunt_log (player_id, monster_id) values (p_id, p_monster);
  delete from hunt_log where player_id = p_id and created_at < now() - interval '1 hour';
  update players set gold = gold + gold_gain, exp = exp + xp_gain where id = p_id;
  perform pt_levelup(p_id);

  if random() < rate then
    for i in 1..1 loop
      select t.item into item from (values
        ('jelly',        'jelly_ball',     60), ('jelly',        'clover',        40),
        ('mushroom',     'clover',         55), ('mushroom',     'jelly_ball',    45),
        ('raccoon',      'clover',         45), ('raccoon',      'crystal_shard', 55),
        ('cloudgolem',   'crystal_shard',  60), ('cloudgolem',   'star_seed',     40),
        ('bubbledragon', 'heart_gem',      60), ('bubbledragon', 'star_seed',     40),
        ('crystal',      'star_seed',      60), ('crystal',      'crystal_shard', 40),
        ('shadow',       'heart_gem',      45), ('shadow',       'star_seed',     55)
      ) as t(mon, item, w)
      where t.mon = p_monster
      order by power(random(), 1.0 / t.w) desc limit 1;
      if item is not null then
        insert into player_items (player_id, item_id, qty) values (p_id, item, 1)
          on conflict (player_id, item_id) do update set qty = player_items.qty + 1;
        got_items := array_append(got_items, item);
      end if;
    end loop;
  end if;

  select * into p from players where id = p_id;
  return jsonb_build_object('ok', true, 'srv', now(),
    'tier', eff_tier, 'gold_gain', gold_gain, 'exp_gain', xp_gain, 'drop_rate', rate,
    'gold', p.gold, 'level', p.level, 'exp', p.exp, 'drops', to_jsonb(got_items));
end $function$;

grant execute on function admin_town.pt_hunt(uuid, text, text, int) to anon, authenticated;

-- ------------------------------------------------------------
-- 2. 상대 프로필 능력치 (내 정보처럼)
-- ------------------------------------------------------------
create or replace function admin_town.pt_player_profile(p_id uuid, p_pin text, p_target uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare me admin_town.players; t admin_town.players;
begin
  me := pt_auth(p_id, p_pin);
  select * into t from players where id = p_target;
  if not found then raise exception 'NO_TARGET'; end if;
  return jsonb_build_object('ok', true, 'srv', now(),
    'id', t.id, 'nickname', t.nickname, 'avatar', t.avatar, 'title', t.title,
    'bio', t.bio, 'job', t.job, 'level', t.level,
    'weapon_lv', coalesce(t.weapon_lv, 0), 'armor_lv', coalesce(t.armor_lv, 0),
    'weapon_grade', coalesce(t.weapon_grade, 'normal'),
    'armor_grade',  coalesce(t.armor_grade,  'normal'),
    'atk_bonus', coalesce(t.weapon_lv, 0) * 4 + admin_town.pt_grade_atk(coalesce(t.weapon_grade, 'normal')),
    'hp_bonus',  coalesce(t.armor_lv, 0) * 15 + admin_town.pt_grade_hp(coalesce(t.armor_grade, 'normal')),
    'max_hp', admin_town.pt_boss_maxhp(t.job, t.level, coalesce(t.armor_lv, 0), coalesce(t.armor_grade, 'normal')));
end $function$;

grant execute on function admin_town.pt_player_profile(uuid, text, uuid) to anon, authenticated;

-- ------------------------------------------------------------
-- 3. 자유 파티 (비밀번호 없음 · 최대 4인)
-- ------------------------------------------------------------
create table if not exists admin_town.parties (
  id         uuid primary key default gen_random_uuid(),
  title      text not null default '자유 파티',
  leader_id  uuid not null references admin_town.players(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists admin_town.party_members (
  party_id  uuid not null references admin_town.parties(id) on delete cascade,
  player_id uuid not null references admin_town.players(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (party_id, player_id)
);
-- 한 사람은 파티 하나에만
create unique index if not exists party_members_one_party on admin_town.party_members(player_id);

create table if not exists admin_town.party_invites (
  id         bigserial primary key,
  party_id   uuid not null references admin_town.parties(id) on delete cascade,
  from_id    uuid not null references admin_town.players(id) on delete cascade,
  to_id      uuid not null references admin_town.players(id) on delete cascade,
  status     text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now()
);
create index if not exists party_invites_to on admin_town.party_invites(to_id, status);

alter table admin_town.parties        enable row level security;
alter table admin_town.party_members  enable row level security;
alter table admin_town.party_invites  enable row level security;

-- 클라이언트 직접 접근 차단 (모든 읽기·쓰기는 아래 RPC로만)
revoke all on admin_town.parties       from anon, authenticated;
revoke all on admin_town.party_members from anon, authenticated;
revoke all on admin_town.party_invites from anon, authenticated;

-- 내 파티 상태 + 나에게 온 초대
create or replace function admin_town.pt_party_info(p_id uuid, p_pin text)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; pid uuid; pty jsonb; inv jsonb;
begin
  p := pt_auth(p_id, p_pin);

  -- 하루 지난 초대는 정리
  delete from party_invites where created_at < now() - interval '1 day';

  select party_id into pid from party_members where player_id = p_id limit 1;
  if pid is not null then
    select jsonb_build_object(
      'id', pa.id, 'title', pa.title, 'leader_id', pa.leader_id,
      'count', (select count(*) from party_members m where m.party_id = pa.id),
      'members', (select coalesce(jsonb_agg(jsonb_build_object(
            'id', pl.id, 'nick', pl.nickname, 'avatar', pl.avatar, 'title', pl.title,
            'job', pl.job, 'level', pl.level, 'leader', (m.player_id = pa.leader_id)
          ) order by (m.player_id = pa.leader_id) desc, m.joined_at), '[]'::jsonb)
        from party_members m join players pl on pl.id = m.player_id where m.party_id = pa.id))
      into pty
      from parties pa where pa.id = pid;
    if pty is null then delete from party_members where player_id = p_id; end if;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', i.id, 'party_id', i.party_id, 'title', pa.title,
      'from_nick', fl.nickname, 'from_avatar', fl.avatar,
      'leader_nick', ld.nickname,
      'count', (select count(*) from party_members m where m.party_id = i.party_id),
      'created_at', i.created_at) order by i.created_at desc), '[]'::jsonb)
    into inv
    from party_invites i
    join parties pa on pa.id = i.party_id
    join players fl on fl.id = i.from_id
    join players ld on ld.id = pa.leader_id
   where i.to_id = p_id and i.status = 'pending';

  return jsonb_build_object('ok', true, 'srv', now(), 'party', pty, 'invites', inv);
end $function$;

-- 파티 만들기 (누구나 = 곧 방장)
create or replace function admin_town.pt_party_make(p_id uuid, p_pin text, p_title text default null)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; nid uuid; t text;
begin
  p := pt_auth(p_id, p_pin);
  if exists (select 1 from party_members where player_id = p_id) then
    raise exception 'ALREADY_IN_PARTY';
  end if;
  t := nullif(trim(coalesce(p_title, '')), '');
  if t is null then t := p.nickname || '의 파티'; end if;
  insert into parties (title, leader_id) values (left(t, 40), p_id) returning id into nid;
  insert into party_members (party_id, player_id) values (nid, p_id);
  return pt_party_info(p_id, p_pin);
end $function$;

-- 파티 초대 (파티원 누구나 · 최대 4인)
create or replace function admin_town.pt_party_invite(p_id uuid, p_pin text, p_target uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; pid uuid; cnt int;
begin
  p := pt_auth(p_id, p_pin);
  if p_target = p_id then raise exception 'SELF'; end if;
  if not exists (select 1 from players where id = p_target) then raise exception 'NO_TARGET'; end if;
  select party_id into pid from party_members where player_id = p_id;
  if pid is null then raise exception 'NOT_IN_PARTY'; end if;
  if exists (select 1 from party_members where party_id = pid and player_id = p_target) then
    raise exception 'ALREADY_MEMBER';
  end if;
  if exists (select 1 from party_members where player_id = p_target) then
    raise exception 'TARGET_IN_PARTY';
  end if;
  select count(*) into cnt from party_members where party_id = pid;
  if cnt >= 4 then raise exception 'PARTY_FULL'; end if;

  update party_invites set from_id = p_id, created_at = now()
   where party_id = pid and to_id = p_target and status = 'pending';
  if not found then
    insert into party_invites (party_id, from_id, to_id) values (pid, p_id, p_target);
  end if;
  return jsonb_build_object('ok', true, 'srv', now(), 'target', p_target);
end $function$;

-- 초대 수락 / 거절
create or replace function admin_town.pt_party_answer(p_id uuid, p_pin text, p_invite bigint, p_accept boolean)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; i admin_town.party_invites; cnt int;
begin
  p := pt_auth(p_id, p_pin);
  select * into i from party_invites where id = p_invite;
  if not found then raise exception 'NO_REQUEST'; end if;
  if i.to_id <> p_id then raise exception 'NOT_MINE'; end if;
  if i.status <> 'pending' then raise exception 'NO_REQUEST'; end if;

  if not coalesce(p_accept, false) then
    update party_invites set status = 'declined' where id = i.id;
    return pt_party_info(p_id, p_pin);
  end if;

  if exists (select 1 from party_members where player_id = p_id) then
    raise exception 'ALREADY_IN_PARTY';
  end if;
  select count(*) into cnt from party_members where party_id = i.party_id;
  if cnt >= 4 then raise exception 'PARTY_FULL'; end if;

  insert into party_members (party_id, player_id) values (i.party_id, p_id);
  update party_invites set status = 'accepted' where id = i.id;
  update party_invites set status = 'declined' where to_id = p_id and status = 'pending';
  return pt_party_info(p_id, p_pin);
end $function$;

-- 파티 탈퇴 (방장이 나가면 다음 파티원에게 위임, 남는 사람이 없으면 해체)
create or replace function admin_town.pt_party_exit(p_id uuid, p_pin text)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; pid uuid; next_id uuid;
begin
  p := pt_auth(p_id, p_pin);
  select party_id into pid from party_members where player_id = p_id;
  if pid is null then raise exception 'NOT_IN_PARTY'; end if;

  delete from party_members where party_id = pid and player_id = p_id;

  if exists (select 1 from parties pa where pa.id = pid and pa.leader_id = p_id) then
    select player_id into next_id from party_members where party_id = pid order by joined_at limit 1;
    if next_id is null then
      delete from parties where id = pid;
      delete from party_invites where party_id = pid;
    else
      update parties set leader_id = next_id, updated_at = now() where id = pid;
    end if;
  elsif not exists (select 1 from party_members where party_id = pid) then
    delete from parties where id = pid;
    delete from party_invites where party_id = pid;
  end if;

  return pt_party_info(p_id, p_pin);
end $function$;

-- 파티 추방 (방장만)
create or replace function admin_town.pt_party_kick(p_id uuid, p_pin text, p_target uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; pid uuid; lid uuid;
begin
  p := pt_auth(p_id, p_pin);
  select party_id into pid from party_members where player_id = p_id;
  if pid is null then raise exception 'NOT_IN_PARTY'; end if;
  select leader_id into lid from parties where id = pid;
  if lid is null then raise exception 'NOT_IN_PARTY'; end if;
  if lid <> p_id then raise exception 'NOT_LEADER'; end if;
  if p_target = p_id then raise exception 'SELF'; end if;
  delete from party_members where party_id = pid and player_id = p_target;
  if not found then raise exception 'NO_TARGET'; end if;
  return pt_party_info(p_id, p_pin);
end $function$;

-- 닉네임으로 초대 대상 찾기 (친구가 아니어도 초대할 수 있게)
create or replace function admin_town.pt_find_player(p_id uuid, p_pin text, p_nick text)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; t admin_town.players;
begin
  p := pt_auth(p_id, p_pin);
  select * into t from players
   where lower(trim(nickname)) = lower(trim(coalesce(p_nick, ''))) limit 1;
  if not found then return jsonb_build_object('ok', false, 'srv', now()); end if;
  return jsonb_build_object('ok', true, 'srv', now(), 'id', t.id, 'nick', t.nickname,
    'avatar', t.avatar, 'level', t.level, 'job', t.job);
end $function$;

-- 파티 채팅 (파티원끼리만 · 0골드 무료)
create or replace function admin_town.pt_party_say(p_id uuid, p_pin text, p_content text)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; pid uuid; c text; new_id bigint;
begin
  p := pt_auth(p_id, p_pin);
  c := btrim(coalesce(p_content, ''));
  if c = '' then raise exception 'EMPTY'; end if;
  c := left(c, 200);
  select party_id into pid from party_members where player_id = p_id;
  if pid is null then raise exception 'NOT_IN_PARTY'; end if;
  insert into chat_messages (room, sender_id, sender_nick, sender_avatar, sender_title, content, msg_type)
    values ('party:' || pid::text, p_id, p.nickname, p.avatar, p.title, c, 'text')
    returning id into new_id;
  return jsonb_build_object('ok', true, 'id', new_id, 'srv', now(), 'cost', 0);
end $function$;

-- 내 파티 채팅만 읽기 (id > p_since)
create or replace function admin_town.pt_party_chat(p_id uuid, p_pin text, p_since bigint default 0, p_limit int default 40)
returns jsonb
language plpgsql
security definer
set search_path to 'admin_town'
as $function$
declare p admin_town.players; pid uuid; j jsonb;
begin
  p := pt_auth(p_id, p_pin);
  select party_id into pid from party_members where player_id = p_id;
  if pid is null then
    return jsonb_build_object('ok', true, 'srv', now(), 'messages', '[]'::jsonb);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', c.id, 'sender_id', c.sender_id, 'nick', c.sender_nick, 'avatar', c.sender_avatar,
      'content', c.content, 'at', c.created_at) order by c.id), '[]'::jsonb)
    into j
    from (select * from chat_messages
           where room = 'party:' || pid::text and id > coalesce(p_since, 0)
           order by id desc limit least(greatest(coalesce(p_limit, 40), 1), 100)) c;
  return jsonb_build_object('ok', true, 'srv', now(), 'party_id', pid, 'messages', j);
end $function$;

grant execute on function admin_town.pt_party_say(uuid, text, text) to anon, authenticated;
grant execute on function admin_town.pt_party_chat(uuid, text, bigint, int) to anon, authenticated;

grant execute on function admin_town.pt_party_info(uuid, text) to anon, authenticated;
grant execute on function admin_town.pt_party_make(uuid, text, text) to anon, authenticated;
grant execute on function admin_town.pt_party_invite(uuid, text, uuid) to anon, authenticated;
grant execute on function admin_town.pt_party_answer(uuid, text, bigint, boolean) to anon, authenticated;
grant execute on function admin_town.pt_party_exit(uuid, text) to anon, authenticated;
grant execute on function admin_town.pt_party_kick(uuid, text, uuid) to anon, authenticated;
grant execute on function admin_town.pt_find_player(uuid, text, text) to anon, authenticated;

-- PostgREST 스키마 캐시 새로고침
notify pgrst, 'reload schema';
