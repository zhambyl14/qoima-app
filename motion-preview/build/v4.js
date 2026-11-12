// STORY 2 — «Суретпен киіп көру» (клиентке)
'use strict';
const C4 = [];
const q4 = (t, s, g = 1) => C4.push({ t: +t.toFixed(3), s, g });
const SNEAK = ['#ffffff', '#1d1d1f', C.green];

// foot photo: leg + slipper, sneaker revealed above scan line (p 0..1 from top)
function footPhoto(c, x, y, w, h, reveal, col = '#ffffff', flash = 0) {
  c.save(); c.translate(x, y);
  shadowOn(c, 40, 16, 0.25); fillRR(c, -w / 2 - 18, -h / 2 - 18, w + 36, h + 80, 18, '#fff'); shadowOff(c);
  c.save(); rr(c, -w / 2, -h / 2, w, h, 8); c.clip();
  // floor
  c.fillStyle = '#d9b48a'; c.fillRect(-w / 2, -h / 2, w, h);
  c.strokeStyle = 'rgba(0,0,0,0.08)'; c.lineWidth = 6; for (let i = -6; i < 8; i++) { c.beginPath(); c.moveTo(-w / 2 + i * 70, -h / 2); c.lineTo(-w / 2 + i * 70 + 120, h / 2); c.stroke(); }
  // leg (jeans) + ankle, side view filling the frame
  c.fillStyle = C.blue; c.beginPath(); c.moveTo(-130, -h / 2); c.lineTo(70, -h / 2); c.lineTo(95, 110); c.lineTo(-115, 110); c.closePath(); c.fill();
  c.fillStyle = 'rgba(0,0,0,0.12)'; c.fillRect(-115, 80, 210, 30);
  fillRR(c, -85, 90, 160, 110, 40, SKIN.e);
  const drawSlipper = () => {
    fillRR(c, -270, 180, 560, 190, 95, '#f6a9c8');
    for (let i = 0; i < 26; i++) { const R = rng(i + 3); circle(c, -240 + R() * 500, 200 + R() * 60, 24, '#fbc6dc'); }
    fillRR(c, -270, 330, 560, 40, 20, '#e58fb3');
  };
  const drawSneaker = () => {
    c.save(); c.translate(-265, 370); c.scale(5.8, 5.8);
    c.fillStyle = col; c.beginPath(); c.moveTo(0, 0); c.lineTo(0, -34); c.quadraticCurveTo(8, -46, 28, -40); c.lineTo(52, -26); c.quadraticCurveTo(88, -20, 94, -6); c.lineTo(94, 0); c.closePath(); c.fill();
    c.strokeStyle = col === '#ffffff' ? '#cfd6d3' : 'rgba(255,255,255,0.25)'; c.lineWidth = 0.8; c.stroke();
    c.fillStyle = col === C.green ? '#fff' : C.green; c.beginPath(); c.moveTo(20, -14); c.quadraticCurveTo(50, -8, 78, -20); c.quadraticCurveTo(52, -2, 22, -8); c.fill();
    c.fillStyle = col === '#1d1d1f' ? '#fff' : '#e9ecea'; c.fillRect(-2, -7, 98, 7);
    c.strokeStyle = col === '#1d1d1f' ? '#888' : '#bbb'; c.lineWidth = 1.2; for (let i = 0; i < 3; i++) { c.beginPath(); c.moveTo(30 + i * 7, -36 + i * 3); c.lineTo(38 + i * 7, -30 + i * 3); c.stroke(); }
    c.restore();
  };
  const ly = lerp(-h / 2, h / 2, reveal);
  c.save(); c.beginPath(); c.rect(-w / 2, ly, w, h); c.clip(); drawSlipper(); c.restore();
  c.save(); c.beginPath(); c.rect(-w / 2, -h / 2, w, ly + h / 2); c.clip(); drawSneaker(); c.restore();
  if (reveal > 0 && reveal < 1) { c.fillStyle = 'rgba(0,168,98,0.9)'; c.fillRect(-w / 2, ly - 4, w, 8); c.fillStyle = 'rgba(25,210,127,0.25)'; c.fillRect(-w / 2, ly - 60, w, 60); }
  if (flash > 0) { c.fillStyle = `rgba(255,255,255,${flash})`; c.fillRect(-w / 2, -h / 2, w, h); }
  c.restore();
  c.restore();
}

// ── 0–9.5 · hook + sofa ───────────────────────────────────────────────────
q4(1.5, 'tap', 0.9); q4(1.6, 'pop', 0.6); q4(3.2, 'whoosh', 0.7);
function s4Open(ctx, u) {
  if (u < 3.2) {
    ctx.fillStyle = '#2a2a2e'; ctx.fillRect(0, 0, W, H);
    const fl = u > 1.5 ? Math.max(0, 1 - (u - 1.5) * 3) : 0;
    const z = 1 + u * 0.03;
    ctx.save(); ctx.translate(W / 2, 1120); ctx.scale(z, z); footPhoto(ctx, 0, 0, 720, 900, 0, '#fff', fl); ctx.restore();
    // viewfinder UI
    ctx.strokeStyle = 'rgba(255,255,255,0.85)'; ctx.lineWidth = 8;
    [[150, 640, 1, 1], [930, 640, -1, 1], [150, 1600, 1, -1], [930, 1600, -1, -1]].forEach(([x, y, sx, sy]) => { ctx.beginPath(); ctx.moveTo(x, y + sy * 70); ctx.lineTo(x, y); ctx.lineTo(x + sx * 70, y); ctx.stroke(); });
    circle(ctx, W / 2, 1780, 70, null, '#fff', 10); circle(ctx, W / 2, 1780, 52, u > 1.45 && u < 1.7 ? '#ddd' : '#fff');
    return;
  }
  const v = u - 3.2;
  const cam = { x: 540 + v * 14, y: 990, z: 1.04 + v * 0.025, r: lerp(0.02, -0.01, seg(v, 0, 6.3)) };
  blurLayer(ctx, cam, 1, c => {
    c.fillStyle = '#EFE3D3'; c.fillRect(-1000, -1000, 3000, 4000);
    fillRR(c, 640, 360, 380, 460, 16, '#bfe3f2', '#e2d2bb', 18); lamp(c, 200, 200); plant(c, -40, 1240, 1.1);
    c.fillStyle = '#D9C6AE'; c.fillRect(-1000, FLOOR, 3000, 1000);
    fillRR(c, 40, 980, 1000, 300, 60, '#7C5CFC'); fillRR(c, 0, 1100, 1080, 240, 60, '#9277ff');
    person(c, 'madina', { x: 540, y: FLOOR - 40, s: 0.85, face: v > 3.6 ? 'worried' : 'smile', hold: 'phone', armR: 1.15, armL: -0.3, headTilt: v > 3.6 ? 0.08 : 0, blink: (v % 2.9) < 0.1 });
  }, 3);
  if (v > 3.6) { const p = E.outBack(seg(v, 3.6, 3.95)); ctx.save(); ctx.translate(800, 640); ctx.scale(p, p); bubble(ctx, 0, 0, T('Аяғыма жараса ма?', 'Подойдут ли мне?'), { size: 40, tail: -80 }); ctx.restore(); }
  const ph = E.outBack(seg(v, 0.3, 0.8), 1.1);
  phone(ctx, 300, lerp(2400, 1260, ph), 340, lerp(0.3, -0.08, ph), (c, w, h) => ui(c, w, c => {
    appBar(c, 'Qoima');
    fillRR(c, 20, 140, 360, 300, 18, '#EEF4F1'); sneaker(c, 60, 360, 2.4, '#ffffff');
    text(c, T('Ақ кроссовка', 'Белые кроссовки'), 24, 490, font(800, 30), C.ink, 'left'); text(c, '38 000 ₸', 24, 540, font(900, 32), C.greenDeep, 'left');
    fillRR(c, 20, 590, 360, 80, 40, C.purple); text(c, T('✨ Киіп көру', '✨ Примерить'), 200, 631, font(800, 30), '#fff');
  }));
}

// ── 9.5–21 · try-on magic ─────────────────────────────────────────────────
q4(9.5, 'whoosh', 0.8); q4(10.3, 'tap', 0.9); q4(11.0, 'swish', 0.6); q4(11.6, 'focus', 0.6); q4(13.6, 'chime', 0.9); q4(13.7, 'pop', 0.6);
function s4Magic(ctx, u) {
  ctx.fillStyle = '#F3EEFF'; ctx.fillRect(0, 0, W, H);
  for (let i = 0; i < 18; i++) { const R = rng(i + 9); const d = 0.4 + R() * 0.6; star(ctx, R() * W, ((R() * H - u * 40 * d) % H + H) % H, 10 + 18 * d, `rgba(124,92,252,${0.08 + 0.12 * d})`); }
  const z = 1 + u * 0.012;
  ctx.save(); ctx.translate(W / 2, 1000); ctx.scale(z, z); ctx.rotate(Math.sin(u * 0.6) * 0.01);
  phone(ctx, 0, 60, 600, 0, (c, w, h) => ui(c, w, c => {
    appBar(c, T('Киіп көру', 'Примерка'), C.purple);
    if (u < 1.2) {
      fillRR(c, 20, 150, 360, 300, 18, '#EEF4F1'); sneaker(c, 60, 370, 2.4, '#ffffff');
      fillRR(c, 20, 500, 360, 84, 42, u > 0.8 ? '#5638D6' : C.purple); text(c, T('📷 Суретті жүктеу', '📷 Загрузить фото'), 200, 543, font(800, 28), '#fff');
      if (u > 0.75 && u < 1.15) { const p = seg(u, 0.75, 1.15); c.save(); c.globalAlpha = 1 - p; circle(c, 200, 542, 20 + p * 80, null, '#fff', 8); c.restore(); }
      return;
    }
    const rev = E.ioC(seg(u, 2.0, 4.0));
    c.save(); c.translate(200, 470); c.scale(0.44, 0.44); footPhoto(c, 0, 0, 720, 900, rev); c.restore();
    if (u < 2.0) { c.save(); c.globalAlpha = 1 - seg(u, 1.2, 1.5); fillRR(c, 0, 120, 400, 900, 0, 'rgba(255,255,255,0.9)'); c.restore(); }
    if (u > 4.1) { const p = E.outBack(seg(u, 4.1, 4.4)); pill(c, 200, 740, T('Дайын ✓', 'Готово ✓'), { size: 30, bg: C.green, scale: p }); }
  }));
  ctx.restore();
  burst(ctx, W / 2, 1000, u - 4.1, 18, C.purple, 4, 380);
  headline(ctx, u, 0.4, 11, [T('Аяғыңыздың суреті —', 'Фото вашей ноги —'), T('*жаңа кроссовкамен*', '*уже в новых кроссовках*')], { y: 240, hcolor: C.purple, size: 76 });
}

// ── 21–29.6 · choose + cart ───────────────────────────────────────────────
q4(21.0, 'swish', 0.7); q4(22.1, 'tap', 0.7); q4(22.2, 'swish', 0.5); q4(23.2, 'tap', 0.7); q4(23.3, 'swish', 0.5); q4(25.6, 'tap', 0.9); q4(25.8, 'cash', 0.7);
function s4Cart(ctx, u) {
  const col = u < 1.1 ? 0 : u < 2.2 ? 1 : 2;
  const cam = { x: 540 + u * 10, y: 1000, z: 1.0 + u * 0.015, r: lerp(-0.015, 0.015, seg(u, 0, 8.6)) };
  blurLayer(ctx, cam, 1, c => {
    c.fillStyle = '#EFE3D3'; c.fillRect(-1000, -1000, 3000, 4000);
    fillRR(c, 640, 360, 380, 460, 16, '#bfe3f2', '#e2d2bb', 18); c.fillStyle = '#D9C6AE'; c.fillRect(-1000, FLOOR, 3000, 1000);
    fillRR(c, 40, 980, 1000, 300, 60, '#7C5CFC'); fillRR(c, 0, 1100, 1080, 240, 60, '#9277ff');
    person(c, 'madina', { x: 760, y: FLOOR - 40, s: 0.85, face: 'happy', hold: 'phone', armR: 1.2, armL: u > 4.6 ? -2.4 : -0.3 });
  }, 7);
  phone(ctx, 360, 1060, 560, -0.05, (c, w, h) => ui(c, w, c => {
    appBar(c, T('Киіп көру', 'Примерка'), C.purple);
    c.save(); c.translate(200, 420); c.scale(0.4, 0.4); footPhoto(c, 0, 0, 720, 900, 1, SNEAK[col]); c.restore();
    SNEAK.forEach((s, i) => { circle(c, 120 + i * 80, 690, 26, s, i === col ? C.purple : '#ccc', i === col ? 6 : 3); });
    fillRR(c, 20, 750, 360, 84, 42, u > 4.6 ? C.greenDeep : C.green); text(c, u > 4.6 ? T('Себетте ✓', 'В корзине ✓') : T('Себетке', 'В корзину'), 200, 793, font(800, 30), '#fff');
    [[1.1, 200, 690], [2.2, 280, 690], [4.6, 200, 792]].forEach(([tt, x, y]) => { if (u > tt - 0.05 && u < tt + 0.4) { const p = seg(u, tt - 0.05, tt + 0.4); c.save(); c.globalAlpha = 1 - p; circle(c, x, y, 16 + p * 60, null, C.purple, 6); c.restore(); } });
  }));
  if (u > 5.2) { const p = E.outC(seg(u, 5.2, 5.6)); ctx.save(); ctx.globalAlpha = p; pill(ctx, 540, 1720, T('🔒 Суретіңіз сақталмайды', '🔒 Фото нигде не сохраняется'), { size: 30, bg: 'rgba(11,21,18,0.75)', shadow: false }); ctx.restore(); }
  burst(ctx, 360, 1450, u - 4.6, 14, C.green, 6, 240);
  headline(ctx, u, 0.3, 9, [T('Ұнамаса —', 'Не понравилось —'), T('*басқасын киіп көріңіз*', '*примерьте другие*')], { y: 300, hcolor: C.purple, size: 80 });
}

const TL4 = [[0, 9.5, s4Open], [9.5, 21, s4Magic], [21, 29.6, s4Cart], [29.6, T(35, 36.3), (c, u) => storyEnd(c, u)]];
q4(29.6, 'impact', 0.7); q4(29.9, 'pop', 0.9); q4(30.9, 'chime', 0.9);
const SCENE = storyScene({
  id: 'v4', dur: T(35, 36.3), cues: C4, tl: TL4,
  hook: T('Ол кроссовканы сатып алмай тұрып киіп көрді', 'Она примерила кроссовки ещё до покупки'),
  vo: [['a', 3.5], ['b', 9.9], ['c', 21.4], ['end', 29.9]],
  music: [[0, 3.2, 'intro'], [3.2, 9.5, 'groove'], [9.5, 29.6, 'drop'], [29.6, T(35, 36.3), 'outro']],
});
