// STORY 4 — «200 метр» (клиентке)
'use strict';
const C6 = [];
const q6 = (t, s, g = 1) => C6.push({ t: +t.toFixed(3), s, g });
const STORES = [[T('Street Style', 'Street Style'), '200 м', true], ['Urban Wear', T('1.2 км', '1,2 км'), false], ['Mode KZ', T('3.5 км', '3,5 км'), false]];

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

// ── 0–9.5 · hook map + bus stop ───────────────────────────────────────────
q6(0.4, 'pop', 0.6); q6(1.2, 'ding', 0.6); q6(3.2, 'whoosh', 0.7); q6(5.0, 'hum', 0.3);
function s6Open(ctx, u) {
  if (u < 3.2) {
    ctx.save(); ctx.translate(W / 2, H / 2); ctx.scale(1.15 + u * 0.06, 1.15 + u * 0.06); ctx.rotate(-0.05 + u * 0.02); ctx.translate(-W / 2, -H / 2);
    cityMap(ctx, W, H, u, { route: E.ioC(seg(u, 0.8, 2.4)) }); ctx.restore();
    return;
  }
  const v = u - 3.2;
  const cam = { x: 500 + v * 10, y: 990, z: 1.05 + v * 0.02, r: lerp(0.02, -0.01, seg(v, 0, 6.3)) };
  layer(ctx, cam, 1, c => {
    busStop(c, v);
    person(c, 'timur', { x: 420, y: FLOOR, s: 0.9, face: v > 2.5 ? 'worried' : 'neutral', armR: v > 2.0 && v < 3.4 ? 1.4 : 0.15, armL: -0.15, bob: Math.sin(v * 14) * 2, blink: (v % 2.6) < 0.1 });
    if (v > 2.0 && v < 3.4) { circle(c, 560, 830, 16, '#fff', C.ink, 4); }
  });
  snow(ctx, u, 70);
  if (v > 3.4) { const p = E.outBack(seg(v, 3.4, 3.8)); ctx.save(); ctx.translate(720, 640); ctx.scale(p, p); bubble(ctx, 0, 0, T('Орталыққа 40 минут...', 'До центра 40 минут...'), { size: 38, tail: -90 }); ctx.restore(); }
}

// ── 9.5–20.5 · nearest list + map ─────────────────────────────────────────
q6(9.5, 'whoosh', 0.8); q6(10.2, 'pop', 0.5); q6(10.35, 'pop', 0.5); q6(10.5, 'pop', 0.5); q6(12.8, 'tap', 0.8); q6(13.0, 'swish', 0.6); q6(14.6, 'ding', 0.9);
function s6Find(ctx, u) {
  ctx.fillStyle = '#E8F0F6'; ctx.fillRect(0, 0, W, H);
  snow(ctx, u + 20, 30, 0.5);
  const mapMode = u > 3.3;
  ctx.save(); ctx.translate(W / 2, 1060); ctx.rotate(Math.sin(u * 0.6) * 0.01);
  phone(ctx, 0, 0, 600, 0, (c, w, h) => ui(c, w, c => {
    if (!mapMode) {
      appBar(c, T('Жақын дүкендер', 'Магазины рядом'));
      STORES.forEach(([n, d, hit], i) => {
        const a = E.outBack(seg(u, 0.6 + i * 0.15, 0.95 + i * 0.15)); if (a <= 0) return;
        c.save(); c.translate(0, (1 - clamp(a)) * 40); c.globalAlpha = clamp(a);
        const y = 150 + i * 160; appCard(c, 20, y, 360, 140);
        if (hit) { c.strokeStyle = C.green; c.lineWidth = 4; rr(c, 20, y, 360, 140, 18); c.stroke(); }
        fillRR(c, 36, y + 20, 100, 100, 16, hit ? C.greenTint : '#f1f3f2'); text(c, '🧥', 86, y + 72, font(500, 50), C.ink);
        text(c, n, 152, y + 46, font(800, 26), C.ink, 'left');
        text(c, '📍 ' + d, 152, y + 88, font(800, 24), hit ? C.greenDeep : C.ink2, 'left');
        if (hit) pill(c, 316, y + 112, T('Куртка бар', 'Есть куртка'), { size: 16, pad: 10, bg: C.green, shadow: false });
        c.restore();
      });
      if (u > 3.0 && u < 3.35) { const p = seg(u, 3.0, 3.35); c.save(); c.globalAlpha = 1 - p; circle(c, 200, 220, 20 + p * 80, null, C.green, 8); c.restore(); }
    } else {
      cityMap(c, 400, 1000, u, { route: E.ioC(seg(u, 3.6, 5.0)) });
      fillRR(c, 20, 30, 360, 70, 35, '#fff'); text(c, T('🔎 Куртка', '🔎 Куртка'), 50, 66, font(700, 24), C.ink, 'left');
      if (u > 5.0) { const p = E.outBack(seg(u, 5.0, 5.35)); c.save(); c.translate(200, 640); c.scale(p, p); appCard(c, -170, -70, 340, 140); text(c, 'Street Style', -140, -26, font(800, 26), C.ink, 'left'); text(c, T('200 м · 2 мин жаяу', '200 м · 2 мин пешком'), -140, 20, font(700, 22), C.greenDeep, 'left'); c.restore(); }
    }
  }));
  ctx.restore();
  headline(ctx, u, 0.3, 10, [T('Ең жақын дүкен —', 'Ближайший магазин —'), T('*бірінші тұрады*', '*первым в списке*')], { y: 260, size: 80 });
}

// ── 20.5–29.6 · walk instead of bus ───────────────────────────────────────
q6(20.5, 'swish', 0.7); q6(21.0, 'whoosh', 0.9); q6(22.3, 'steps', 0.8); q6(24.5, 'door', 0.5); q6(25.6, 'bag', 0.7); q6(26.4, 'chime', 0.7);
function s6Walk(ctx, u) {
  if (u < 3.6) {
    const cam = { x: 500 + u * 60, y: 990, z: 1.0, r: 0.01 };
    layer(ctx, cam, 1, c => {
      busStop(c, u);
      const bx = lerp(-900, 1900, E.inQ(seg(u, 0.3, 2.6)));
      c.save(); c.translate(bx, FLOOR - 70); c.scale(0.72, 0.72); fillRR(c, 0, -420, 760, 400, 40, C.amber); for (let i = 0; i < 4; i++) fillRR(c, 60 + i * 170, -360, 130, 140, 12, '#cfe3f2'); circle(c, 150, -10, 50, C.ink); circle(c, 600, -10, 50, C.ink); text(c, '12', 680, -340, font(900, 50), C.ink); c.restore();
      const walk = E.ioQ(seg(u, 1.6, 3.6));
      person(c, 'timur', { x: 420 + walk * 520, y: FLOOR, s: 0.9, face: 'happy', walk: u * 11, moving: walk > 0 && walk < 1, armL: u < 1.4 ? -2.2 + Math.sin(u * 10) * 0.25 : undefined });
    });
    snow(ctx, u, 60);
    if (u > 1.6) { const p = E.outBack(seg(u, 1.6, 1.9)); ctx.save(); ctx.translate(540, 1720); ctx.scale(p, p); pill(ctx, 0, 0, T('🚶 2 минут', '🚶 2 минуты'), { size: 44, bg: C.ink }); ctx.restore(); }
  } else {
    const v = u - 3.6;
    const cam = { x: 560 + v * 10, y: 990, z: 1.05 + v * 0.02, r: lerp(-0.015, 0.015, seg(v, 0, 5.5)) };
    layer(ctx, cam, 1, c => {
      storeRoom(c, -1600, 2600); rack(c, -40, 640, 640, 61, v); shoeShelf(c, 640, 470, 420, 3, 62); lamp(c, 540, 240);
      const wear = v > 1.2;
      person(c, 'yeraly', { x: 760, y: FLOOR, s: 0.88, dir: -1, face: 'smile', armR: v < 1.2 ? 1.2 : 0.3, hold: v < 1.2 ? c2 => { fillRR(c2, -60, -120, 120, 150, 18, '#1d3557'); } : null });
      if (wear) PEOPLE.timur.body = '#1d3557';
      person(c, 'timur', { x: 360, y: FLOOR, s: 0.9, face: 'happy', armR: wear ? 2.5 : 0.9, armL: -0.2 });
      PEOPLE.timur.body = C.red;
      burst(c, 360, 760, v - 1.25, 14, C.green, 7, 240);
    });
    headline(ctx, v, 0.3, 9, [T('Автобус күтудің', 'Ждать автобус'), T('*қажеті болмады*', '*не пришлось*')], { y: 320 });
  }
}

const TL6 = [[0, 9.5, s6Open], [9.5, 20.5, s6Find], [20.5, 29.6, s6Walk], [29.6, T(35, 35.9), (c, u) => storyEnd(c, u)]];
q6(29.6, 'impact', 0.7); q6(29.9, 'pop', 0.9); q6(30.9, 'chime', 0.9);
const SCENE = storyScene({
  id: 'v6', dur: T(35, 35.9), cues: C6, tl: TL6,
  hook: T('Ол іздеген куртка 200 метр жерде екен', 'Куртка, которую он искал, была в 200 метрах'),
  vo: [['a', 3.5], ['b', 9.9], ['c', 21.0], ['end', 29.9]],
  music: [[0, 3.2, 'intro'], [3.2, 9.5, 'groove'], [9.5, 29.6, 'drop'], [29.6, T(35, 35.9), 'outro']],
});
