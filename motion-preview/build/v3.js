// STORY 1 — «Марат пен дәптер» (дүкен иесіне)
'use strict';
const C3 = [];
const q3 = (t, s, g = 1) => C3.push({ t: +t.toFixed(3), s, g });
const DAY = (u, n, t0 = 0.2) => { // day chip
  const p = E.outBack(seg(u, t0, t0 + 0.35));
  if (p <= 0) return;
  return c => { c.save(); c.translate(540, 400); c.scale(p, p); c.rotate(-0.04); pill(c, 0, 0, T(n + '-күн', 'День ' + n), { size: 64, bg: C.ink, pad: 40 }); c.restore(); };
};

// ── 0–11 · night + hook ───────────────────────────────────────────────────
q3(0.1, 'paper', 1.0); q3(0.6, 'paper', 0.8); q3(1.1, 'type', 0.7); q3(1.6, 'paper', 0.6); q3(6.2, 'tick', 0.5); q3(7.0, 'buzz', 0.4);
function s3Night(ctx, u) {
  const pull = E.ioC(seg(u, 2.6, 4.6));
  const cam = { x: lerp(620, 520, pull) + Math.sin(u * 0.5) * 12, y: lerp(1180, 980, pull), z: lerp(1.7, 1.05, pull) + u * 0.012, r: lerp(0.04, -0.015, seg(u, 0, 11)) };
  layer(ctx, cam, 1, c => {
    storeRoom(c, -1600, 2600); shoeShelf(c, 40, 460, 980, 3, 301); lamp(c, 520, 220);
    // wall clock 23:00
    circle(c, 860, 360, 60, '#fff', '#555', 6); c.strokeStyle = C.ink; c.lineWidth = 6; c.beginPath(); c.moveTo(860, 360); c.lineTo(860, 318); c.moveTo(860, 360); c.lineTo(838, 348); c.stroke();
    person(c, 'marat', { x: 520, y: FLOOR, s: 0.92, face: u > 5.5 ? 'worried' : 'neutral', armR: u > 4.5 ? 2.55 : 0.9, armL: -0.25, headTilt: u > 4.5 ? -0.08 : 0, blink: (u % 3.1) < 0.12 });
    counter(c, 230, 1130, 620);
    // receipts
    const R = rng(7); for (let i = 0; i < 6; i++) { c.save(); c.translate(280 + R() * 520, 1105 - R() * 10); c.rotate(R() - 0.5); fillRR(c, -26, -40, 52, 80, 4, '#fff', '#ddd', 2); c.restore(); }
    // calculator
    fillRR(c, 700, 1060, 110, 70, 10, '#333'); fillRR(c, 712, 1068, 86, 22, 4, '#b7d8a8');
  });
  // notebook (screen-space, follows camera roughly)
  layer(ctx, cam, 1, c => {
    const flip = u < 2.6 ? (u * 6) % 1 : 1;
    notebook(c, 440, 1085, 270, 170, { rot: -0.05, title: T('Сатылымдар', 'Продажи'), lines: ['Кросс. 42 — 2', T('Жейде M — 1', 'Рубашка M — 1'), 'Кеды 39 — ?'] });
    if (u < 2.6) { c.save(); c.translate(440, 1085); c.scale(Math.cos(flip * Math.PI), 1); c.globalAlpha = 0.9; fillRR(c, 0, -85, 130, 170, 6, '#fffdf6', '#c9bfa8', 2); c.restore(); }
    if (u > 6.0) { const p = E.outBack(seg(u, 6.0, 6.4)); c.save(); c.translate(760, 940); c.rotate(-0.12); c.scale(p, p); fillRR(c, -150, -50, 300, 100, 24, '#fff'); text(c, T('−2 жұп?', '−2 пары?'), 0, 4, font(900, 62), C.red); c.restore(); }
  });
  ctx.save(); ctx.globalAlpha = 0.38 * (1 - seg(u, 10.2, 11)); ctx.fillStyle = '#0a1426'; ctx.fillRect(0, 0, W, H); ctx.restore();
  vignette(ctx, 0.5);
}

// ── 11–17 · install ───────────────────────────────────────────────────────
q3(11.0, 'whoosh', 0.7); q3(11.6, 'tap', 0.8); q3(12.3, 'pop', 0.5); q3(12.5, 'pop', 0.5); q3(12.7, 'pop', 0.5); q3(14.6, 'thud', 0.8); q3(15.0, 'ding', 0.6);
function s3Install(ctx, u) {
  const cam = { x: 540 + u * 10, y: 990, z: 1.05 + u * 0.02, r: lerp(-0.02, 0.015, seg(u, 0, 6)) };
  blurLayer(ctx, cam, 1, c => {
    storeRoom(c, -1600, 2600); shoeShelf(c, 40, 460, 980, 3, 301); lamp(c, 520, 220, 0);
    person(c, 'marat', { x: 300, y: FLOOR, s: 0.92, face: u > 3.6 ? 'happy' : 'smile', hold: 'phone', armR: 1.05, armL: u > 3.2 && u < 4.0 ? -0.8 : -0.2 });
    counter(c, 120, 1130, 560);
    const dz = E.inC(seg(u, 3.3, 3.8));
    if (dz < 1) notebook(c, 380, 1080 + dz * 240, 280, 180, { rot: -0.05 + dz * 0.3, title: T('Сатылымдар', 'Продажи') });
  }, 6);
  const ph = E.outBack(seg(u, 0.2, 0.7), 1.1);
  phone(ctx, 700, lerp(2300, 1110, ph), 500, lerp(0.25, 0.04, ph), (c, w, h) => ui(c, w, c => {
    if (u < 1.2) { c.fillStyle = C.green; c.fillRect(0, 0, 400, 1000); c.drawImage(LOGO, 110, 300, 180, 180); return; }
    appBar(c, T('Қойма', 'Склад'));
    ['Кроссовка · 42', 'Кроссовка · 41', 'Кеды · 39', T('Жейде · M', 'Рубашка · M'), 'Куртка · L'].forEach((s, i) => {
      const a = E.outBack(seg(u, 1.25 + i * 0.18, 1.55 + i * 0.18)); if (a <= 0) return;
      c.save(); c.translate(0, (1 - clamp(a)) * 30); c.globalAlpha = clamp(a);
      appCard(c, 20, 150 + i * 110, 360, 92); sneaker(c, 38, 214 + i * 110, 0.55, [C.green, C.blue, C.amber, C.purple, C.red][i]);
      text(c, s, 110, 196 + i * 110, font(800, 24), C.ink, 'left'); text(c, (5 - i) + T(' дана', ' шт.'), 360, 196 + i * 110, font(800, 24), C.greenDeep, 'right'); c.restore();
    });
  }));
  const d = DAY(u, 1, 0.3); if (d) d(ctx);
  ctx.save(); ctx.globalAlpha = 0.25 * (1 - seg(u, 0, 0.8)); ctx.fillStyle = '#0a1426'; ctx.fillRect(0, 0, W, H); ctx.restore();
}

// ── 17–25 · café, pushes ──────────────────────────────────────────────────
q3(17.0, 'swish', 0.7); q3(18.3, 'notif', 0.9); q3(20.2, 'notif', 0.8); q3(22.0, 'notif', 0.7);
function s3Cafe(ctx, u) {
  const enter = E.outC(seg(u, 0, 0.5));
  const cam = { x: lerp(-200, 520, enter) + u * 12, y: 980, z: 1.02 + u * 0.03, r: lerp(-0.05, 0.012, enter) };
  blurLayer(ctx, cam, 0.7, c => {
    c.fillStyle = '#F3E9DC'; c.fillRect(-2000, -1400, 5000, 4000);
    fillRR(c, -100, 380, 520, 420, 20, '#bfe3f2', '#e6d8c4', 18); fillRR(c, 640, 380, 520, 420, 20, '#bfe3f2', '#e6d8c4', 18);
    plant(c, 1250, 1180, 1.3); lamp(c, 270, 120); lamp(c, 900, 120); c.fillStyle = '#D8C3A5'; c.fillRect(-2000, FLOOR, 5000, 1000);
  }, 9);
  layer(ctx, cam, 1, c => {
    fillRR(c, 40, 1150, 470, 26, 10, C.woodDark); c.fillStyle = C.woodDark; c.fillRect(260, 1170, 26, 180);
    fillRR(c, 120, 1090, 54, 62, 10, '#fff', '#ccc', 3);
    person(c, 'marat', { x: 300, y: FLOOR + 10, s: 0.92, face: u > 1.5 ? 'happy' : 'smile', hold: 'phone', armR: 1.05, armL: -0.2, look: 1 });
  });
  const N = [[T('Сатылым', 'Продажа'), 'Кроссовка · 42 · 38 000 ₸', 1.3], [T('Сатылым', 'Продажа'), 'Кеды · 40 · 22 000 ₸', 3.2], [T('Сатылым', 'Продажа'), 'Куртка · L · 45 000 ₸', 5.0]];
  N.forEach(([a, b, t0], i) => {
    const dd = u - t0; if (dd < 0) return;
    const n = N.filter(x => u > x[2]).length; const pos = n - 1 - i;
    const sp = spring(dd, 1.5, 6);
    notif(ctx, 560, 700 + pos * 180 - (1 - clamp(sp)) * 260, 900, a, b, { logo: LOGO, time: T('қазір', 'сейчас'), scale: lerp(0.85, 1, clamp(sp)) * (1 - pos * 0.04), alpha: clamp(dd * 5) * (1 - pos * 0.18) });
  });
  const d = DAY(u, 2, 0.4); if (d) d(ctx);
}

// ── 25–37.2 · online + promo → rush ───────────────────────────────────────
q3(25.0, 'whoosh', 0.8); q3(25.9, 'tap', 0.8); q3(26.1, 'pop', 0.7); q3(27.2, 'tap', 0.8); q3(27.4, 'chime', 0.6); q3(29.0, 'whoosh', 0.9);
for (let i = 0; i < 14; i++) q3(29.4 + i * 0.5 - Math.min(i, 10) * 0.02, 'notif', 0.35 + Math.min(i, 8) * 0.03);
function s3Rush(ctx, u) {
  if (u < 4.0) {
    const cam = { x: 540, y: 990, z: 1.0 + u * 0.02, r: 0 };
    blurLayer(ctx, cam, 1, c => { storeRoom(c, -1600, 2600); shoeShelf(c, 40, 460, 980, 3, 305); person(c, 'marat', { x: 230, y: FLOOR, s: 0.9, face: 'smile', hold: 'phone', armR: 1.05 }); }, 8);
    const ph = E.outBack(seg(u, 0.05, 0.5), 1.1);
    phone(ctx, 600, lerp(2300, 1080, ph), 520, lerp(0.25, -0.03, ph), (c, w, h) => ui(c, w, c => {
      appBar(c, T('Менің дүкенім', 'Мой магазин'));
      appCard(c, 20, 150, 360, 110); text(c, T('Онлайн дүкен', 'Онлайн-магазин'), 40, 205, font(800, 28), C.ink, 'left');
      const on = E.ioC(seg(u, 0.9, 1.15)); fillRR(c, 290, 185, 74, 40, 20, on > 0.5 ? C.green : C.line); circle(c, lerp(310, 344, on), 205, 16, '#fff');
      appCard(c, 20, 290, 360, 170); text(c, T('Акция', 'Акция'), 40, 335, font(800, 28), C.ink, 'left');
      const pp = E.outBack(seg(u, 2.2, 2.55)); if (pp > 0) pill(c, 200, 405, '−15%', { size: 44, bg: C.red, scale: pp });
      fillRR(c, 20, 490, 360, 84, 42, u > 2.2 ? C.greenDeep : C.green); text(c, u > 2.2 ? T('Іске қосылды ✓', 'Запущено ✓') : T('Іске қосу', 'Запустить'), 200, 533, font(800, 28), '#fff');
      [0.9, 2.2].forEach(tt => { if (u > tt - 0.05 && u < tt + 0.4) { const p = seg(u, tt - 0.05, tt + 0.4); c.save(); c.globalAlpha = 1 - p; circle(c, tt < 1 ? 327 : 200, tt < 1 ? 205 : 533, 20 + p * 70, null, C.green, 8); c.restore(); } });
    }));
    const d = DAY(u, 3, 0.2); if (d) d(ctx);
  } else {
    const v = u - 4.0;
    const shake = 6 + v * 1.2;
    const cam = { x: 560 + noise1(v * 9, 4) * shake + v * 10, y: 990 + noise1(v * 9, 5) * shake, z: 1.0 + v * 0.02, r: noise1(v * 5, 6) * 0.012 };
    layer(ctx, cam, 1, c => {
      storeRoom(c, -1600, 2600); shoeShelf(c, 40, 460, 980, 3, 305);
      // stack of boxes grows
      const nb = Math.min(9, Math.floor(v * 1.4));
      for (let i = 0; i < nb; i++) box3(c, 760 + (i % 3) * 120, FLOOR - Math.floor(i / 3) * 86, 110, 82, ['42', '40', 'L', '39', 'M', '41', '38', 'XL', '43'][i]);
      const run = x0 => x0 + Math.sin(v * 2.2) * 260;
      person(c, 'marat', { x: run(380), y: FLOOR, s: 0.88, dir: Math.cos(v * 2.2) > 0 ? 1 : -1, walk: v * 15, run: 1, moving: true, face: 'worried', sweat: true, hold: 'box', boxLabel: '42', armR: 1.3, armL: -1.2 });
      person(c, 'yeraly', { x: run(620) + 40, y: FLOOR + 6, s: 0.84, dir: Math.cos(v * 2.2 + 2) > 0 ? 1 : -1, walk: v * 15 + 1, run: 1, moving: true, face: 'worried', hold: 'bag', armR: 0.9 });
    });
    // order counter
    const n = Math.round(lerp(3, 48, E.inQ(clamp(v / 8))));
    ctx.save(); ctx.translate(800, 700); const cp = E.outBack(seg(v, 0.1, 0.4)); ctx.scale(cp, cp); ctx.rotate(0.04);
    shadowOn(ctx, 30, 12, 0.2); fillRR(ctx, -190, -100, 380, 200, 32, '#fff'); shadowOff(ctx);
    text(ctx, T('Тапсырыстар', 'Заказы'), 0, -50, font(800, 32), C.ink2); text(ctx, String(n), 0, 30, font(900, 90), C.greenDeep); ctx.restore();
    // raining notifications
    for (let i = 0; i < 14; i++) {
      const dd = v - (0.4 + i * 0.5 - Math.min(i, 10) * 0.02); if (dd < 0 || dd > 1.8) continue;
      const x = 280 + ((i * 337) % 540), y = 420 + dd * 520;
      ctx.save(); ctx.globalAlpha = clamp(dd * 6) * (1 - seg(dd, 1.3, 1.8)); notif(ctx, x + 60, y, 560, T('Жаңа тапсырыс', 'Новый заказ'), ['Кроссовка · 42', 'Кеды · 40', 'Куртка · L', T('Жейде · M', 'Рубашка · M')][i % 4], { logo: LOGO, h: 130, scale: 0.78 }); ctx.restore();
    }
  }
}

// ── 37.2–40.6 · punchline ─────────────────────────────────────────────────
q3(37.3, 'notif', 0.7); q3(38.0, 'notif', 0.6); q3(38.6, 'notif', 0.6); q3(39.3, 'pop', 0.7);
function s3Punch(ctx, u) {
  const cam = { x: 540, y: 1000 - u * 20, z: 1.25 + u * 0.06, r: lerp(0.02, -0.01, seg(u, 0, 3.4)) };
  blurLayer(ctx, cam, 0.8, c => { storeRoom(c, -1600, 2600); shoeShelf(c, 40, 460, 980, 3, 305); }, 7);
  layer(ctx, cam, 1, c => {
    for (let i = 0; i < 6; i++) box3(c, 330 + (i % 3) * 140, FLOOR - Math.floor(i / 3) * 90, 130, 86, ['42', '40', 'L', '39', 'M', '41'][i]);
    person(c, 'marat', { x: 540, y: FLOOR - 170, s: 0.86, face: 'happy', sweat: true, hold: 'phone', armR: 1.1, armL: -2.5, bob: Math.abs(Math.sin(u * 9)) * -6 });
  });
  for (let i = 0; i < 3; i++) { const dd = u - (0.1 + i * 0.65); if (dd < 0) continue; const sp = spring(dd, 1.5, 6); notif(ctx, 560, 800 - i * 26 + (1 - clamp(sp)) * -200, 880, T('Жаңа тапсырыс', 'Новый заказ'), '+' + (49 + i), { logo: LOGO, time: T('қазір', 'сейчас'), scale: 0.95, alpha: clamp(dd * 5) * (1 - i * 0.1) }); }
  headline(ctx, u, 0.4, 9, [T('Жаңа мәселе:', 'Новая проблема:'), T('*үлгермей жатыр*', '*не успевает*')], { y: 330, hcolor: C.amber });
}

const TL3 = [[0, 11, s3Night], [11, 17, s3Install], [17, 25, s3Cafe], [25, 37.2, s3Rush], [37.2, 40.6, s3Punch], [40.6, T(46, 47), (c, u) => storyEnd(c, u)]];
q3(40.6, 'impact', 0.7); q3(40.9, 'pop', 0.9); q3(41.9, 'chime', 0.9);
const SCENE = storyScene({
  id: 'v3', dur: T(46, 47), cues: C3, tl: TL3,
  hook: T('Марат 6 жыл бойы сатылымды дәптерге жазды', '6 лет Марат записывал продажи в тетрадь'),
  vo: [['a', 3.4], ['b', 11.3], ['c', 17.4], ['d', 25.4], ['e', 37.3], ['end', 40.9]],
  music: [[0, 3.2, 'intro'], [3.2, 25, 'groove'], [25, 40.6, 'drop'], [40.6, T(46, 47), 'outro']],
});
