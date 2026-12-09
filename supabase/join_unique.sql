-- ============================================================
-- 친구할까 — 아이디(닉네임) 중복 금지 + 새로 시작 / 기존 로그인
-- project: mlaubaiaijykufssfdmj (pixel-town)
-- ============================================================

-- ---------- 1. 대소문자·앞뒤 공백 무시 UNIQUE 강제 ----------
create unique index if not exists players_nick_ci_uniq
  on public.players (lower(btrim(nickname)));

-- ---------- 2. pt_join: 모드 구분 ----------
drop function if exists public.pt_join(text, text, text, text);
create or replace function public.pt_join(p_nick text, p_pin text,
                                          p_avatar text default '🐰',
                                          p_job text default null,
                                          p_mode text default 'auto')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; n text; j text; m text; created boolean := false;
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
end $$;
