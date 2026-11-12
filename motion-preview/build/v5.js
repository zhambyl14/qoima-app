// STORY 3 — «Бір код — үш дос» (клиентке)
'use strict';
const C5 = [];
const q5 = (t, s, g = 1) => C5.push({ t: +t.toFixed(3), s, g });

function cafeBg(c) {
  c.fillStyle = '#F3E9DC'; c.fillRect(-2000, -1400, 5000, 4000);
  fillRR(c, -100, 380, 520, 420, 20, '#bfe3f2', '#e6d8c4', 18); fillRR(c, 640, 380, 520, 420, 20, '#bfe3f2', '#e6d8c4', 18);
  plant(c, 1250, 1180, 1.3); plant(c, -200, 1180, 1.1); lamp(c, 270, 120); lamp(c, 900, 120);
  c.fillStyle = '#D8C3A5'; c.fillRect(-2000, FLOOR, 5000, 1000);
}
function plane(c, x, y, a, col = C.purple) { c.save(); c.translate(x, y); c.rotate(a); c.fillStyle = '#fff'; c.beginPath(); c.moveTo(50, 0); c.lineTo(-40, -30); c.lineTo(-20, 0); c.lineTo(-40, 30); c.closePath(); c.fill(); c.strokeStyle = col; c.lineWidth = 3; c.stroke(); c.restore(); }

// ── 0–10 · hook chat + café ───────────────────────────────────────────────
q5(0.8, 'pop', 0.6); q5(1.5, 'notif', 0.9); q5(3.2, 'whoosh', 0.7); q5(6.4, 'tap', 0.8); q5(6.6, 'whoosh', 0.8); q5(7.5, 'notif', 0.8);
function s5Open(ctx, u) {
  if (u < 3.2) {
    ctx.fillStyle = '#ECE5F7'; ctx.fillRect(0, 0, W, H);
    ctx.save(); ctx.translate(W / 2, 1270); ctx.scale(1 + u * 0.03, 1 + u * 0.03);
    phone(ctx, 0, 0, 640, 0.02, (c, w, h) => ui(c, w, c => {
      c.fillStyle = '#f2eefa'; c.fillRect(0, 0, 400, 1000);
      c.fillStyle = '#fff'; c.fillRect(0, 0, 400, 120); face(c, 50, 78, 26, 'madina'); text(c, 'Мадина', 92, 80, font(800, 28), C.ink, 'left');
      fillRR(c, 20, 170, 250, 70, 24, '#fff'); text(c, T('Кроссовка ұнады ма? 😊', 'Нравятся кроссовки? 😊'), 36, 206, font(600, 18), C.ink, 'left');
      if (u < 1.3) { [0, 1, 2].forEach(i => circle(c, 48 + i * 24, 290 + Math.sin(u * 12 + i) * 4, 8, '#bbb')); }
      else { const p = E.outBack(seg(u, 1.3, 1.6)); c.save(); c.translate(150, 300); c.scale(p, p); fillRR(c, -130, -46, 260, 92, 28, C.purple); text(c, 'MADINA10', 0, 2, font(900, 40), '#fff'); c.restore(); }
    }));
    ctx.restore();
    return;
  }
  const v = u - 3.2;
  const cam = { x: 540 + v * 12, y: 990, z: 1.03 + v * 0.025, r: lerp(-0.02, 0.012, seg(v, 0, 6.8)) };
  blurLayer(ctx, cam, 0.75, cafeBg, 8);
  layer(ctx, cam, 1, c => {
    fillRR(c, 200, 1150, 680, 26, 10, C.woodDark); c.fillStyle = C.woodDark; c.fillRect(526, 1170, 28, 180);
    fillRR(c, 300, 1090, 50, 60, 10, '#fff', '#ccc', 3); fillRR(c, 720, 1090, 50, 60, 10, '#fff', '#ccc', 3);
    person(c, 'madina', { x: 250, y: FLOOR + 10, s: 0.86, face: 'happy', hold: 'phone', armR: v > 2.6 ? 1.2 : 0.4, armL: -0.2 });
    person(c, 'aru', { x: 820, y: FLOOR + 10, s: 0.84, dir: -1, face: v > 4.3 ? 'happy' : 'smile', hold: v > 4.0 ? 'phone' : null, armR: v > 4.0 ? 1.15 : 0.9 });
    // Aru admires Madina's sneakers
    if (v > 0.6 && v < 3.0) { const p = E.outBack(seg(v, 0.6, 0.95)) * (1 - E.inC(seg(v, 2.7, 3.0))); c.save(); c.translate(820, 690); c.scale(p, p); bubble(c, 0, 0, T('Қайдан алдың? 😍', 'Где купила? 😍'), { size: 38, tail: -60 }); c.restore(); }
    const d = v - 3.4; if (d > 0 && d < 1.0) { const p = E.ioC(d / 0.9); plane(c, lerp(330, 760, p), lerp(880, 860, p) - Math.sin(p * Math.PI) * 220, -0.3 + p * 0.6); }
    if (v > 4.3) { const p = E.outBack(seg(v, 4.3, 4.6)); c.save(); c.translate(820, 760); c.scale(p, p); pill(c, 0, 0, 'MADINA10', { size: 34, bg: C.purple }); c.restore(); }
  });
  headline(ctx, v, 0.3, 6.6, [T('*Досыңды* шақыр', '*Пригласи* друга')], { y: 330, hcolor: C.purple });
}

// ── 10–20.5 · discount + gift ─────────────────────────────────────────────
q5(10.0, 'whoosh', 0.8); q5(11.0, 'type', 0.6); q5(12.1, 'pop', 0.8); q5(12.6, 'coin', 0.7); q5(13.6, 'tap', 0.8); q5(15.6, 'notif', 1.0); q5(16.4, 'chime', 0.8);
function s5Reward(ctx, u) {
  ctx.fillStyle = '#F4F1FA'; ctx.fillRect(0, 0, W, H);
  const swap = E.ioC(seg(u, 5.0, 5.8));
  // Aru's checkout phone
  phone(ctx, lerp(540, -800, swap), 1130 + Math.sin(u) * 8, 600, lerp(-0.03, -0.3, swap), (c, w, h) => ui(c, w, c => {
    appBar(c, T('Тапсырыс', 'Заказ'));
    fillRR(c, 20, 140, 360, 200, 18, '#EEF4F1'); sneaker(c, 70, 300, 2.1, '#ffffff');
    text(c, T('Ақ кроссовка', 'Белые кроссовки'), 24, 380, font(800, 28), C.ink, 'left');
    text(c, T('Промокод', 'Промокод'), 24, 440, font(700, 22), C.ink2, 'left');
    fillRR(c, 20, 460, 360, 70, 16, '#fff', C.purple, 3);
    const code = 'MADINA10'; const n = Math.floor(clamp(seg(u, 0.9, 1.9)) * code.length + 0.001);
    text(c, code.slice(0, n), 44, 495, font(900, 32), C.ink, 'left');
    const ok = u > 2.0;
    if (ok) pill(c, 320, 495, '−10%', { size: 24, pad: 12, bg: C.purple, shadow: false, scale: E.outBack(seg(u, 2.0, 2.3)) });
    text(c, '38 000 ₸', 24, 590, font(800, 30), ok ? '#aaa' : C.ink, 'left');
    if (ok) { c.strokeStyle = C.red; c.lineWidth = 4; c.beginPath(); c.moveTo(22, 590); c.lineTo(22 + 150 * E.outC(seg(u, 2.0, 2.4)), 590); c.stroke(); text(c, '34 200 ₸', 200, 590, font(900, 34), C.greenDeep, 'left'); }
    fillRR(c, 20, 640, 360, 84, 42, u > 3.6 ? C.greenDeep : C.green); text(c, u > 3.6 ? T('Тапсырыс берілді ✓', 'Заказ оформлен ✓') : T('Тапсырыс беру', 'Оформить заказ'), 200, 683, font(800, 28), '#fff');
  }));
  // Madina's phone with gift notification
  const mp = E.outC(seg(u, 5.0, 5.8));
  phone(ctx, lerp(1700, 540, mp), 1130, 600, lerp(0.3, 0.03, mp), (c, w, h) => ui(c, w, c => {
    c.fillStyle = '#2b2350'; c.fillRect(0, 0, 400, 1000);
    text(c, '12:30', 200, 200, font(700, 70), '#fff');
    if (u > 5.6) { const p = spring(u - 5.6, 1.5, 6); c.save(); c.translate(200, 360); c.scale(clamp(p, 0, 1.1), clamp(p, 0, 1.1)); fillRR(c, -180, -60, 360, 120, 26, 'rgba(255,255,255,0.96)'); c.drawImage(LOGO, -160, -40, 80, 80); text(c, T('Сізге сыйлық!', 'Вам подарок!'), -64, -16, font(800, 26), C.ink, 'left'); text(c, T('Жеке промокод', 'Личный промокод'), -64, 22, font(600, 22), C.ink2, 'left'); c.restore(); }
    if (u > 6.3) { const g = E.outBack(seg(u, 6.3, 6.8)); c.save(); c.translate(200, 640); c.scale(g, g); c.rotate(Math.sin(u * 6) * 0.05);
      fillRR(c, -90, -60, 180, 140, 14, C.purple); fillRR(c, -104, -86, 208, 40, 10, '#9277ff'); c.fillStyle = '#FFD23F'; c.fillRect(-12, -86, 24, 166); c.restore(); }
  }));
  burst(ctx, 540, 900, u - 6.4, 16, C.purple, 8, 300);
  headline(ctx, u, 0.3, 4.6, [T('Досына —', 'Подруге —'), T('*бірінші тапсырысқа жеңілдік*', '*скидка на первый заказ*')], { y: 260, hcolor: C.purple, size: 76 });
  headline(ctx, u, 5.4, 11, [T('Мадинаға —', 'Мадине —'), T('*жеке промокод*', '*личный промокод*')], { y: 260, hcolor: C.purple, size: 76 });
}

// ── 20.5–29.6 · chain + photo ─────────────────────────────────────────────
q5(20.5, 'swish', 0.7); q5(21.2, 'whoosh', 0.7); q5(22.0, 'pop', 0.5); q5(22.2, 'pop', 0.5); q5(22.4, 'pop', 0.5);
for (let i = 0; i < 6; i++) q5(23.0 + i * 0.1, 'pop', 0.3); q5(25.9, 'tap', 0.9); q5(26.0, 'pop', 0.8); q5(26.3, 'chime', 0.7);
function s5Chain(ctx, u) {
  if (u < 5.2) {
    const cam = { x: 540, y: 1000, z: lerp(1.25, 0.95, E.ioC(seg(u, 0, 4.5))), r: u * 0.02 - 0.03 };
    layer(ctx, cam, 1, c => {
      c.fillStyle = '#F4F1FA'; c.fillRect(-3000, -3000, 7000, 7000);
      const nodes = [[540, 1000, 'madina', 0, 0], [300, 840, 'aru', 1, 0], [800, 860, 'c1', 1, 0], [540, 1260, 'c3', 1, 0], [150, 640, 'timur', 2, 1], [380, 600, 'c2', 2, 1], [940, 640, 'c4', 2, 2], [1000, 1080, 'aru', 2, 2], [300, 1400, 'c1', 2, 3], [780, 1430, 'timur', 2, 3]];
      const par = [-1, 0, 0, 0, 1, 1, 2, 2, 3, 3];
      const t0 = [0, 0.6, 2.0];
      nodes.forEach(([x, y, k, l], i) => { if (par[i] < 0) return; const [px, py] = nodes[par[i]]; const a = seg(u, t0[l] + (i % 4) * 0.08, t0[l] + 0.5 + (i % 4) * 0.08); if (a <= 0) return; c.strokeStyle = 'rgba(124,92,252,0.6)'; c.lineWidth = 5; c.setLineDash([14, 10]); c.lineDashOffset = -u * 40; c.beginPath(); c.moveTo(px, py); c.lineTo(lerp(px, x, a), lerp(py, y, a)); c.stroke(); c.setLineDash([]); });
      nodes.forEach(([x, y, k, l], i) => { const p = l === 0 ? 1 : spring(u - (t0[l] + 0.4 + (i % 4) * 0.08), 1.6, 6); if (p <= 0) return; c.save(); c.translate(x, y); c.scale(clamp(p, 0, 1.2), clamp(p, 0, 1.2)); face(c, 0, 0, [80, 58, 44][l], k); if (l === 1) pill(c, 0, 92, '−10%', { size: 24, pad: 12, bg: C.purple, shadow: false }); c.restore(); });
      for (let i = 0; i < 3; i++) { const d = u - (0.3 + i * 0.15); if (d > 0 && d < 0.9) { const tgt = [[300, 840], [800, 860], [540, 1260]][i]; const p = E.ioC(d / 0.8); plane(c, lerp(540, tgt[0], p), lerp(1000, tgt[1], p), Math.atan2(tgt[1] - 1000, tgt[0] - 540)); } }
    });
    { const g = ctx.createLinearGradient(0, 0, 0, 600); g.addColorStop(0, 'rgba(244,241,250,1)'); g.addColorStop(0.75, 'rgba(244,241,250,0.95)'); g.addColorStop(1, 'rgba(244,241,250,0)'); ctx.fillStyle = g; ctx.fillRect(0, 0, W, 600); }
    headline(ctx, u, 0.3, 4.8, [T('Код ары қарай', 'Код летит'), T('*тарала береді*', '*дальше*')], { y: 300, hcolor: C.purple });
  } else {
    const v = u - 5.2;
    const fl = v > 0.7 ? Math.max(0, 1 - (v - 0.7) * 2.5) : 0;
    const cam = { x: 540, y: 990, z: 1.08 - v * 0.01, r: 0 };
    blurLayer(ctx, cam, 0.75, cafeBg, 10);
    layer(ctx, cam, 1, c => {
      person(c, 'aru', { x: 290, y: FLOOR, s: 0.84, face: 'happy', armL: -2.6, armR: 0.3 });
      person(c, 'madina', { x: 540, y: FLOOR + 10, s: 0.86, face: 'happy', armR: 2.5, armL: -2.5 });
      person(c, 'timur', { x: 800, y: FLOOR, s: 0.86, dir: -1, face: 'happy', armL: -2.6, armR: 0.3 });
      [290, 540, 800].forEach((x, i) => { sneaker(c, x - 70, FLOOR + 2, 0.75, [C.purple, '#fff', C.red][i]); });
    });
    // photo frame corners
    ctx.strokeStyle = 'rgba(255,255,255,0.9)'; ctx.lineWidth = 8;
    [[120, 560, 1, 1], [960, 560, -1, 1], [120, 1480, 1, -1], [960, 1480, -1, -1]].forEach(([x, y, sx, sy]) => { ctx.beginPath(); ctx.moveTo(x, y + sy * 70); ctx.lineTo(x, y); ctx.lineTo(x + sx * 70, y); ctx.stroke(); });
    if (fl > 0) { ctx.fillStyle = `rgba(255,255,255,${fl})`; ctx.fillRect(0, 0, W, H); }
    headline(ctx, v, 0.9, 9, [T('Жақсы дүкен туралы', 'О хорошем магазине'), T('*достар айтады*', '*рассказывают друзья*')], { y: 320, hcolor: C.purple });
  }
}

const TL5 = [[0, 10, s5Open], [10, 20.5, s5Reward], [20.5, 29.6, s5Chain], [29.6, T(35, 36.3), (c, u) => storyEnd(c, u)]];
q5(29.6, 'impact', 0.7); q5(29.9, 'pop', 0.9); q5(30.9, 'chime', 0.9);
const SCENE = storyScene({
  id: 'v5', dur: T(35, 36.3), cues: C5, tl: TL5,
  hook: T('Бұл бір сөз Аружанға 10% үнемдеп берді', 'Одно слово сэкономило Аружан 10%'),
  vo: [['a', 3.5], ['b', 10.4], ['c', 20.8], ['end', 29.9]],
  music: [[0, 3.2, 'intro'], [3.2, 10, 'groove'], [10, 29.6, 'drop'], [29.6, T(35, 36.3), 'outro']],
});
