// Kit for long story videos (v7..v10): auto timeline from VO, beat transitions, shared props.
'use strict';
PEOPLE.courier = { skin: SKIN.c, body: '#FFD23F', pants: '#2b2f3a', shoe: '#fff', hair: '#1b1b1b', hairStyle: 'cap', cap: '#0B1512', wide: 1.05, legW: 38, outfit: 'jacket' };

// ── auto timeline ─────────────────────────────────────────────────────────
function autoTL(id, keys, opt = {}) {
  const PFX = LANG === 'ru' ? 'ru_' : '';
  const hook = opt.hook === undefined ? 3.2 : opt.hook, gap = opt.gap || 0.8;
  let t = 0; const beats = [];
  keys.forEach((k, i) => {
    const d = STORYVO[PFX + id + '_' + k].dur;
    const lead = i === 0 ? hook + 0.2 : 0.3;
    const len = Math.max(opt.min || 5, lead + d + gap);
    beats.push({ k, t0: t, t1: t + len, vo: t + lead });
    t += len;
  });
  const endD = STORYVO[PFX + id + '_end'].dur;
  return { beats, endT: t, endVo: t + 0.35, dur: +(t + Math.max(5.2, endD + 1.0)).toFixed(2) };
}
function story2(def) {
  const PFX = LANG === 'ru' ? 'ru_' : '';
  const T0 = autoTL(def.id, Object.keys(def.beats), def.opt);
  const vo = T0.beats.map(b => ({ key: PFX + def.id + '_' + b.k, t: b.vo })).concat([{ key: PFX + def.id + '_end', t: T0.endVo }]);
  const caps = vo.flatMap(v => { const r = STORYVO[v.key]; return chunkVO(r.text.replace(/Қойма/g, 'Qoima').replace(/Қоймаға/g, 'Qoimaға'), v.t, r.dur); });
  const cues = [];
  T0.beats.forEach((b, i) => {
    if (i > 0) cues.push({ t: +(b.t0 - 0.12).toFixed(3), s: i % 2 ? 'whoosh' : 'swish', g: 0.7 });
    (def.cues[b.k] || []).forEach(([dt, s, g]) => { if (b.t0 + dt < b.t1) cues.push({ t: +(b.t0 + dt).toFixed(3), s, g: g || 0.7 }); });
  });
  cues.push({ t: T0.endT, s: 'impact', g: 0.7 }, { t: T0.endT + 0.3, s: 'pop', g: 0.9 }, { t: T0.endT + 1.3, s: 'chime', g: 0.9 });
  const half = T0.beats[Math.floor(T0.beats.length / 2)].t0;
  const music = [[0, 3.2, 'intro'], [3.2, half, 'groove'], [half, T0.endT, 'drop'], [T0.endT, T0.dur, 'outro']];
  const tcol = def.tcol || C.green;
  return {
    dur: T0.dur, sub: 3, cues, vo: vo.map(v => ({ key: v.key, t: v.t })), music,
    draw(ctx, t) {
      ctx.save();
      let drawn = false;
      for (const b of T0.beats) { if (t >= b.t0 && t < b.t1) { def.beats[b.k](ctx, t - b.t0, b.t1 - b.t0); drawn = true; break; } }
      if (!drawn) storyEnd(ctx, t - T0.endT);
      // transitions at beat boundaries
      for (const b of T0.beats.slice(1).concat([{ t0: T0.endT }])) { const p = seg(t, b.t0 - 0.22, b.t0 + 0.22); if (p > 0 && p < 1) wipe(ctx, p, tcol, -0.35); }
      if (def.hook) hookTitle(ctx, t, def.hook);
      captions(ctx, t, caps, { y: 1600 });
      ctx.restore();
    }
  };
}

// ── shared scenery ────────────────────────────────────────────────────────
function homeBg(c, sofa = '#7C5CFC') {
  c.fillStyle = '#EFE3D3'; c.fillRect(-2000, -1400, 5000, 4000);
  fillRR(c, 640, 360, 380, 460, 16, '#bfe3f2', '#e2d2bb', 18); lamp(c, 200, 200); plant(c, -40, 1240, 1.1);
  c.fillStyle = '#D9C6AE'; c.fillRect(-2000, FLOOR, 5000, 1000);
  fillRR(c, 40, 980, 1000, 300, 60, sofa); fillRR(c, 0, 1100, 1080, 240, 60, sofa === '#7C5CFC' ? '#9277ff' : '#4b8ff7');
}
function cafe2(c) {
  c.fillStyle = '#F3E9DC'; c.fillRect(-2000, -1400, 5000, 4000);
  fillRR(c, -100, 380, 520, 420, 20, '#bfe3f2', '#e6d8c4', 18); fillRR(c, 640, 380, 520, 420, 20, '#bfe3f2', '#e6d8c4', 18);
  plant(c, 1250, 1180, 1.3); plant(c, -200, 1180, 1.1); lamp(c, 270, 120); lamp(c, 900, 120);
  c.fillStyle = '#D8C3A5'; c.fillRect(-2000, FLOOR, 5000, 1000);
}
function shopBg(c, u, seed = 701) { storeRoom(c, -1800, 3000); shoeShelf(c, 560, 470, 600, 3, seed); rack(c, -620, 640, 620, seed + 1, u); lamp(c, 300, 240); lamp(c, 900, 240); }
function frontDoor(c, x, open = 0) {
  c.fillStyle = '#E9E1D3'; c.fillRect(-2000, -1400, 5000, 4000); c.fillStyle = '#cdbfa8'; c.fillRect(-2000, FLOOR, 5000, 1000);
  fillRR(c, x - 160, 700, 320, 650, 8, '#6b5541'); c.fillStyle = '#2a2420'; c.fillRect(x - 140, 720, 280, 630);
  c.save(); c.translate(x - 140, 720); c.scale(1 - open * 0.8, 1); fillRR(c, 0, 0, 280, 630, 4, '#8f6d4f'); circle(c, 250, 330, 10, '#e6c26b'); c.restore();
  fillRR(c, x - 60, 640, 120, 44, 8, '#fff'); text(c, '24', x, 662, font(800, 28), C.ink);
  plant(c, x + 330, 1300, 1.0);
}
function deliveryBox(c, x, y, s = 1, label = '') { c.save(); c.translate(x, y); c.scale(s, s); fillRR(c, -80, -110, 160, 110, 8, '#D9A15B'); c.fillStyle = '#c08a45'; c.fillRect(-80, -110, 160, 20); fillRR(c, -40, -70, 80, 40, 6, C.green); text(c, label || 'Q', 0, -50, font(900, 26), '#fff'); c.restore(); }

// ── phone UI helpers (400-wide units) ─────────────────────────────────────
function row(c, y, o) {
  appCard(c, 20, y, 360, o.h || 96);
  if (o.hl) { c.strokeStyle = o.hlc || C.green; c.lineWidth = 4; rr(c, 20, y, 360, o.h || 96, 18); c.stroke(); }
  if (o.icon) o.icon(c, 64, y + (o.h || 96) / 2);
  text(c, o.title, o.icon ? 110 : 40, y + (o.sub ? 34 : (o.h || 96) / 2), font(800, 24), C.ink, 'left');
  if (o.sub) text(c, o.sub, o.icon ? 110 : 40, y + 68, font(600, 20), o.subc || C.ink2, 'left');
  if (o.right) pill(c, 320, y + (o.h || 96) / 2, o.right, { size: 18, pad: 10, bg: o.rbg || C.green, color: o.rcol || '#fff', shadow: false });
}
function chatB(c, y, s, me, opt = {}) {
  c.font = font(600, 20); const lines = wrap(c, s, 230); const h = lines.length * 28 + 22, w = Math.max(...lines.map(l => c.measureText(l).width)) + 34;
  const x = me ? 380 - w : 20;
  fillRR(c, x, y, w, h, 20, me ? (opt.mec || C.green) : '#fff');
  lines.forEach((l, i) => text(c, l, x + 17, y + 25 + i * 28, font(600, 20), me ? '#fff' : C.ink, 'left'));
  return h;
}
function tapRing(c, u, t, x, y, col = C.green) { if (u > t - 0.05 && u < t + 0.4) { const p = seg(u, t - 0.05, t + 0.4); c.save(); c.globalAlpha = 1 - p; circle(c, x, y, 18 + p * 70, null, col, 7); c.restore(); } }
function btn(c, y, label, on, col = C.green) { fillRR(c, 20, y, 360, 80, 40, on ? C.greenDeep : col); text(c, label, 200, y + 41, font(800, 26), '#fff'); }
function bigPhone(ctx, u, screenFn, o = {}) {
  const pin = E.outBack(seg(u, o.t0 || 0.1, (o.t0 || 0.1) + 0.5), 1.1);
  phone(ctx, lerp(o.fromX === undefined ? (o.x || 560) : o.fromX, o.x || 560, pin), lerp(2500, o.y || 1030, pin) + Math.sin(u * 0.8) * 6, o.w || 500, lerp(0.25, o.rot || -0.03, pin) + Math.sin(u * 0.6) * 0.008, (c, w, h) => ui(c, w, cc => screenFn(cc, u)));
}
function sneakIcon(col) { return (c, x, y) => { fillRR(c, x - 34, y - 34, 68, 68, 14, '#EEF4F1'); sneaker(c, x - 28, y + 18, 0.6, col); }; }
function avatarIcon(k) { return (c, x, y) => face(c, x, y, 28, k); }

// ── copied props (try-on, map, winter) ──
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
function cityMap(c, w, h, u, opt = {}) {
  c.fillStyle = '#EAF0EC'; c.fillRect(0, 0, w, h);
  c.fillStyle = '#d7e8dc'; fillRR(c, w * 0.62, h * 0.08, w * 0.3, h * 0.22, 16, '#cfe6d5');
  c.strokeStyle = '#fff'; c.lineWidth = w * 0.05;
  for (let i = 0; i < 6; i++) { c.beginPath(); c.moveTo(0, h * (0.1 + i * 0.17)); c.lineTo(w, h * (0.06 + i * 0.17)); c.stroke(); }
  for (let i = 0; i < 5; i++) { c.beginPath(); c.moveTo(w * (0.08 + i * 0.22), 0); c.lineTo(w * (0.12 + i * 0.22), h); c.stroke(); }
  const me = [w * 0.42, h * 0.62];
  const pins = [[w * 0.55, h * 0.52, C.green, '200 м'], [w * 0.2, h * 0.25, C.ink2, ''], [w * 0.85, h * 0.12, C.ink2, '']];
  if (opt.route) { c.strokeStyle = C.green; c.lineWidth = w * 0.014; c.setLineDash([w * 0.03, w * 0.02]); c.lineDashOffset = -u * 60; c.beginPath(); c.moveTo(me[0], me[1]); c.lineTo(me[0] + (pins[0][0] - me[0]) * opt.route, me[1] + (pins[0][1] - me[1]) * opt.route); c.stroke(); c.setLineDash([]); }
  pins.forEach(([x, y, col, lab], i) => {
    const s = (i === 0 ? 1.25 : 0.9) * w / 400;
    c.save(); c.translate(x, y); c.scale(s, s);
    circle(c, 0, -34, 24, col); circle(c, 0, -34, 9, '#fff'); c.beginPath(); c.moveTo(-16, -20); c.lineTo(0, 6); c.lineTo(16, -20); c.fillStyle = col; c.fill();
    if (lab) { fillRR(c, 26, -66, 96, 40, 20, C.ink); text(c, lab, 74, -46, font(800, 22), '#fff'); }
    c.restore();
  });
  const pr = 1 + 0.25 * Math.sin(u * 5);
  circle(c, me[0], me[1], w * 0.05 * pr, 'rgba(47,125,246,0.2)'); circle(c, me[0], me[1], w * 0.022, C.blue, '#fff', w * 0.008);
}
function snow(ctx, u, n = 60, a = 0.9) { const R = rng(11); ctx.save(); ctx.globalAlpha = a; for (let i = 0; i < n; i++) { const sp = 60 + R() * 120, x0 = R() * W, ph = R() * 10; const y = ((R() * H + u * sp) % H); circle(ctx, x0 + Math.sin(u + ph) * 30, y, 3 + R() * 6, '#fff'); } ctx.restore(); }
function busStop(c, u) {
  c.fillStyle = '#C7D3DE'; c.fillRect(-2000, -1400, 5000, 3000);
  c.fillStyle = '#9fb0c0'; for (let i = 0; i < 6; i++) c.fillRect(-600 + i * 380, 500 - (i % 2) * 120, 260, 900);
  c.fillStyle = '#e9eef2'; c.fillRect(-2000, FLOOR, 5000, 900);
  c.fillStyle = '#ffffff'; c.fillRect(-2000, FLOOR - 10, 5000, 24);
  // shelter
  c.fillStyle = '#556270'; c.fillRect(120, 620, 16, 730); c.fillRect(840, 620, 16, 730); fillRR(c, 90, 590, 800, 50, 10, '#556270');
  c.fillStyle = 'rgba(190,220,240,0.45)'; c.fillRect(136, 640, 704, 520);
  fillRR(c, 170, 700, 200, 120, 12, '#FFD23F'); text(c, '№ 12', 270, 742, font(900, 40), C.ink); text(c, T('25 мин', '25 мин'), 270, 790, font(700, 30), C.ink);
}
function plane(c, x, y, a, col = C.purple) { c.save(); c.translate(x, y); c.rotate(a); c.fillStyle = '#fff'; c.beginPath(); c.moveTo(50, 0); c.lineTo(-40, -30); c.lineTo(-20, 0); c.lineTo(-40, 30); c.closePath(); c.fill(); c.strokeStyle = col; c.lineWidth = 3; c.stroke(); c.restore(); }
