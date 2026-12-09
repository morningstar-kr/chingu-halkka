"""친구할까 — 4인 보스방 밸런스 시뮬레이터 (2026-12-09 기준값 검증용)

서버 함수 그대로 모델링한다.
- 공격: pt_boss_attack — base(직업,레벨) + 무기강화*4 + rand(0..3), 12% 확률 2배, 서버 최소 간격 280ms
- 연타: 모바일 실전 2.5타/초(400ms). 직업 자체 쿨다운이 더 길면 그 값(전사 340, 궁수 245, 마법사 520, 힐러 380)
- 반격: pt_boss_tick — 6초마다 생존자 1명, 16~24 / 24~34 / 32~44 / 42~58 에서 방어구 강화만큼 감소(최소 1)
- 쓰러짐: 7초 뒤 최대HP 50%로 복귀, 힐러는 8초마다 생존자 전원 회복

python3 tools/boss_balance_sim.py
"""
import random, statistics

TAP_MS, SERVER_MS, CRIT = 400, 280, 0.12
JOB_CD = {'warrior': 340, 'archer': 245, 'mage': 520, 'healer': 380}
BASE = {'warrior': (13, 2), 'archer': (9, 2), 'mage': (16, 3), 'healer': (8, 2)}
HPB = {'warrior': (140, 14), 'archer': (100, 10), 'mage': (90, 9), 'healer': (105, 10)}

# (보스, 레벨, 권장 강화, 최대 HP, 반격 최소, 반격 폭, 목표 초)
BOSSES = [
    ('왕 젤리 슬라임',   15, 2, 126800, 16, 8,  300),
    ('너구리 두목',      20, 3, 194800, 24, 10, 360),
    ('구름 왕 골렘',     25, 4, 277000, 32, 12, 420),
    ('버블 여왕 드래곤', 35, 5, 465000, 42, 16, 540),
]
COMPS = [
    ('전사+궁수+힐러',   ['warrior', 'archer', 'healer']),
    ('전사+궁수+마법사', ['warrior', 'archer', 'mage']),
    ('전사+마법사+힐러', ['warrior', 'mage', 'healer']),
    ('궁수+마법사+힐러', ['archer', 'mage', 'healer']),
]

def max_hp(job, lv, armor):
    a, b = HPB[job]
    return a + b * lv + armor * 15

def run(boss, party, trials=600, seed=7):
    name, lv, enh, hp0, bmin, bspread, target = boss
    rnd = random.Random(seed)
    times = []
    for _ in range(trials):
        hp, t = hp0, 0.0
        ps = [dict(job=j, hp=max_hp(j, lv, enh), maxhp=max_hp(j, lv, enh),
                   down=-1.0, atk=0.0, heal=8.0 if j == 'healer' else None) for j in party]
        next_hit = 6.0
        while hp > 0 and t < 4000:
            t += 0.02
            for p in ps:
                if p['down'] > 0 and t >= p['down']:
                    p['hp'] = max(1, round(p['maxhp'] * 0.5)); p['down'] = -1.0
            for p in ps:
                if p['down'] > 0 or t + 1e-9 < p['atk']:
                    continue
                a, b = BASE[p['job']]
                d = a + b * lv + enh * 4 + rnd.randint(0, 3)
                if rnd.random() < CRIT:
                    d *= 2
                hp -= d
                p['atk'] = t + max(TAP_MS, JOB_CD[p['job']], SERVER_MS) / 1000.0
                if hp <= 0:
                    break
            if hp <= 0:
                times.append(t); break
            for p in ps:
                if p['job'] == 'healer' and p['down'] <= 0 and t + 1e-9 >= p['heal']:
                    amt = 22 + lv * 2 + enh * 4
                    for q in ps:
                        if q['down'] <= 0:
                            q['hp'] = min(q['maxhp'], q['hp'] + amt)
                    p['heal'] = t + 8.0
            if t + 1e-9 >= next_hit:
                alive = [p for p in ps if p['down'] <= 0]
                if alive:
                    tgt = rnd.choice(alive)
                    tgt['hp'] -= max(1, bmin + rnd.randint(0, bspread) - enh)
                    if tgt['hp'] <= 0:
                        tgt['hp'] = 0; tgt['down'] = t + 7.0
                next_hit = t + 6.0
    return statistics.mean(times), statistics.median(times)

if __name__ == '__main__':
    for boss in BOSSES:
        mean_all = []
        print(f'--- {boss[0]} Lv.{boss[1]} (+{boss[2]}강, {boss[3]:,} HP, 목표 {boss[6]}초) ---')
        for cname, party in COMPS:
            mean, med = run(boss, party)
            mean_all.append(mean)
            print(f'  {cname:20s} 평균 {mean:6.1f}s ({mean/60:.2f}분)')
        print(f'  4개 구성 평균 {sum(mean_all)/len(mean_all):.1f}s → 목표 대비 {sum(mean_all)/len(mean_all)-boss[6]:+.1f}s\n')
