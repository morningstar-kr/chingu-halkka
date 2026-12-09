-- ============================================================
-- ⚠️ 이 파일은 2026-12-10 보스방 4종 분리(boss_rooms.sql)로 대체되었다.
--    지금 pt_boss_attack 은 방(room_id) 단위로 동작하며 보스를 순환하지 않는다
--    (처치하면 그 방에 같은 보스가 10초 뒤 리스폰). 이 파일을 다시 적용하면
--    단일 방(id=1) 순환 로직으로 되돌아가므로 적용하지 말 것.
-- ============================================================
-- ============================================================
-- 친구할까 — 보스 순환을 파티 레벨에 맞춘다 (2026-12-09)
-- 체력을 5~9분 분량으로 올리면서, 다음 보스가 파티보다 5레벨 이상 높으면
-- 그 보스에서 막혀 방이 영영 그 보스에 머무는 문제가 생긴다.
-- 처치 시 다음 보스는 "방에 있는 최고 레벨 + 5" 이하인 보스 중 다음 순번으로 정한다.
--   · Lv.15 파티: 슬라임 → 너구리(Lv.20) → 슬라임 …
--   · Lv.20 파티: 슬라임 → 너구리 → 구름 골렘(Lv.25) → 슬라임 …
--   · Lv.30+ 파티: 4종 그대로 순환
-- 해당하는 보스가 없으면(1레벨 파티 등) 슬라임으로 돌아간다.
-- ============================================================

create or replace function public.pt_boss_attack(p_id uuid, p_pin text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.players; r public.boss_room; dp public.boss_participants;
  d int; bh int; kn int; g int; it text; who public.boss_participants; myrw jsonb;
  maxlv int; nxt int; k int; sel int; blv int;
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
    select jsonb_build_object('gold', gold, 'item', item_id) into myrw
      from boss_rewards where kill_no = kn and player_id = p_id;
    return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', 0,
      'status', 'dead', 'kill_no', kn, 'reward', myrw, 'next_boss', nxt);
  end if;

  update boss_room set hp = bh, updated_at = now() where id = 1;
  return jsonb_build_object('ok', true, 'srv', now(), 'dmg', d, 'hp', bh, 'status', 'active');
end $$;
