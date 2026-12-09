#!/usr/bin/env python3
"""친구할까 — 관리자·테스트용 샌드박스 페이지 생성기.

index.html(실서버)을 그대로 복제한 뒤, 오직 아래 항목만 바꿔 admin/index.html 을 만든다.
  * Supabase 클라이언트 스키마: public -> admin_town (DB 완전 분리)
  * realtime 구독 스키마/채널 이름: admin_town + 'admin-' 접두사 (실서버 접속자와 섞이지 않게)
  * localStorage 키: chingu.admin.* (같은 도메인이라 실서버 자동로그인을 건드리지 않게)
  * 상단 로고 옆 🧪 테스트 배지 + 테스트 전용 골드 지급 버튼

index.html 이 바뀌면 다시 실행해서 admin/index.html 을 갱신한다.
    python3 tools/make_admin.py
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

src = open(os.path.join(ROOT, 'index.html'), encoding='utf-8').read()
out = src


def sub(old, new, count, label):
    global out
    n = out.count(old)
    if n != count:
        sys.exit(f'[make_admin] {label}: expected {count} occurrence(s), found {n}')
    out = out.replace(old, new)


# 1) DB 스키마 분리
sub("var sb = supabase.createClient(SB_URL, SB_KEY, { auth: { persistSession: false } });",
    "var sb = supabase.createClient(SB_URL, SB_KEY, { auth: { persistSession: false }, db: { schema: 'admin_town' } });",
    1, 'createClient schema')

# 2) realtime 구독 스키마
sub("schema:'public'", "schema:'admin_town'", 4, 'realtime schema')

# 3) realtime 채널 이름 (실서버 접속자와 presence/broadcast 가 섞이지 않도록)
sub("sb.channel('world:' + worldKey", "sb.channel('admin-world:' + worldKey", 1, 'world channel')
sub("sb.channel('boss-live')", "sb.channel('admin-boss-live')", 1, 'boss channel')
sub("sb.channel('plaza-chat')", "sb.channel('admin-plaza-chat')", 1, 'chat channel')

# 4) localStorage 키 (같은 오리진의 실서버 자동로그인과 분리)
sub("var LS = { uid:'chingu.uid.v1', pin:'chingu.pin.v1' };",
    "var LS = { uid:'chingu.admin.uid.v1', pin:'chingu.admin.pin.v1' };",
    1, 'localStorage keys')

# 5) 제목/색인 방지
sub("<title>친구할까 — 말랑 픽셀 타운</title>",
    "<title>친구할까 🧪 테스트 서버</title>\n<meta name=\"robots\" content=\"noindex,nofollow\">",
    1, 'title')

# 6) 배지 스타일
sub(".logo .px-heart{font-size:18px;filter:drop-shadow(0 2px 0 #fff)}",
    """.logo .px-heart{font-size:18px;filter:drop-shadow(0 2px 0 #fff)}
/* ===== 🧪 관리자·테스트 서버 배지 ===== */
.sandbox-badge{display:inline-flex;align-items:center;gap:3px;margin-left:4px;padding:2px 7px 3px;
  border-radius:99px;background:#EDE4FF;border:1.5px solid #C9B6F5;color:#7A5BC7;
  font-family:'Jua',sans-serif;font-size:11px;line-height:1.2;letter-spacing:.2px;white-space:nowrap;
  box-shadow:0 2px 0 #DED1FA;cursor:pointer;user-select:none;vertical-align:middle}
.sandbox-badge:active{transform:translateY(1px);box-shadow:none}
.sandbox-float{position:absolute;top:6px;left:8px;z-index:7}
.sandbox-note{margin-top:6px;padding:6px 9px;border-radius:10px;background:#F6F0FF;border:1px solid #E3D8FB;
  color:#7A5BC7;font-size:11px;line-height:1.45;text-align:center}
.sandbox-note a{color:#7A5BC7;font-weight:700}""",
    1, 'badge css')

# 7) 월드 좌상단 배지 (HUD 로고는 좁아서 그대로 두고, 바로 아래 왼쪽에 띄운다)
sub('<div class="mapname" id="mapName">마을 광장</div>',
    '<div class="mapname" id="mapName">마을 광장</div>\n    '
    '<div class="sandbox-float"><span class="sandbox-badge" id="sandboxBadge" '
    'title="테스트 서버 — 누르면 테스트 골드 +1000">🧪 테스트</span></div>',
    1, 'world badge')

# 8) 입장 화면 제목 아래 배지 + 안내
sub("""        <div style="font-family:Jua,sans-serif;font-size:30px;color:#E2768F;text-shadow:0 3px 0 #fff;line-height:1.1">친구할까</div>""",
    """        <div style="font-family:Jua,sans-serif;font-size:30px;color:#E2768F;text-shadow:0 3px 0 #fff;line-height:1.1">친구할까<span class="sandbox-badge">🧪 테스트</span></div>""",
    1, 'join badge')

sub("""      <div class="joinfoot">이메일 필요 없어요 · 처음이면 새 집이 생겨요<br>같은 닉네임+PIN으로 언제든 다시 들어와요</div>""",
    """      <div class="sandbox-note">🧪 <b>테스트 서버</b> — 여기서 만든 계정·골드·기록은 실서버와 완전히 분리돼요<br>운영진 테스트용이에요 · <a href="../">실서버로 가기</a></div>
      <div class="joinfoot">이메일 필요 없어요 · 처음이면 새 집이 생겨요<br>같은 닉네임+PIN으로 언제든 다시 들어와요</div>""",
    1, 'join note')

# 9) 테스트 골드 지급 버튼 동작
sub("""document.addEventListener('DOMContentLoaded', boot);""",
    """/* ===== 🧪 테스트 배지: 테스트 골드/경험치 지급 (admin_town 에만 적용) ===== */
(function(){
  function wire(){
    var b = document.getElementById('sandboxBadge');
    if(!b || b._wired) return;
    b._wired = true;
    b.onclick = function(){
      if(!S.me){ toast('🧪 테스트 서버 — 계정으로 들어오면 골드를 채워 드려요'); return; }
      sb.rpc('pt_sandbox_grant', { p_id: S.me.id, p_gold: 1000, p_exp: 200 }).then(function(r){
        if(r.error){ toast('테스트 골드 지급 실패'); return; }
        var d = r.data || {};
        applyMe({ gold: d.gold, exp: d.exp, level: d.level });
        toast('🧪 테스트: 골드 +1000 · 경험치 +200');
      });
    };
  }
  document.addEventListener('DOMContentLoaded', function(){ setTimeout(wire, 60); });
})();

document.addEventListener('DOMContentLoaded', boot);""",
    1, 'badge handler')

dst_dir = os.path.join(ROOT, 'admin')
os.makedirs(dst_dir, exist_ok=True)
dst = os.path.join(dst_dir, 'index.html')
open(dst, 'w', encoding='utf-8').write(out)
print('built', dst, len(out), 'chars')
