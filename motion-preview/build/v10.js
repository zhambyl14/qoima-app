// LONG 4 — «Тимур курткасын 15 минутта тапты» (жақын дүкен, бронь, эфир, жазылу)
'use strict';
const cam10 = (u, len, o = {}) => ({ x: (o.x || 520) + (o.dx || 10) * u, y: 990, z: (o.z || 1.04) + 0.016 * u, r: lerp(0.015, -0.012, seg(u, 0, len)) });

const B10 = {
  // hook (map) + cold bus stop
  s1(ctx, u, len) {
    if (u < 3.2) { ctx.save(); ctx.translate(W / 2, H / 2); ctx.scale(1.15 + u * 0.06, 1.15 + u * 0.06); ctx.rotate(-0.05 + u * 0.02); ctx.translate(-W / 2, -H / 2); cityMap(ctx, W, H, u, { route: E.ioC(seg(u, 0.8, 2.4)) }); ctx.restore(); return; }
    const v = u - 3.2;
    layer(ctx, cam10(v, len - 3.2), 1, c => { busStop(c, v); person(c, 'timur', { x: 520, y: FLOOR, s: 0.9, face: 'worried', armR: 0.15, armL: -0.15, bob: Math.sin(v * 14) * 2 }); });
    snow(ctx, u, 70);
    if (v > 1.6) { const p = E.outBack(seg(v, 1.6, 1.9)); ctx.save(); ctx.translate(700, 640); ctx.scale(p, p); bubble(ctx, 0, 0, 'Куртка қайдан табамын? 🥶', { size: 38, tail: -80 }); ctx.restore(); }
    headline(ctx, v, 0.2, len - 3.6, ['Суық түсті —', '*куртка керек*'], { y: 300, hcolor: C.blue });
  },
  // nearest list + map
  s2(ctx, u, len) {
    ctx.fillStyle = '#E8F0F6'; ctx.fillRect(0, 0, W, H); snow(ctx, u + 20, 30, 0.5);
    const mapMode = u > 3.0;
    ctx.save(); ctx.translate(W / 2, 1030); ctx.rotate(Math.sin(u * 0.6) * 0.01);
    phone(ctx, 0, 0, 500, 0, (c, w, h) => ui(c, w, c => {
      if (!mapMode) {
        appBar(c, 'Жақын дүкендер');
        [['Street Style', '200 м', true], ['Urban Wear', '1.2 км', false], ['Mode KZ', '3.5 км', false]].forEach(([n, d, hit], i) => { const a = E.outBack(seg(u, 0.4 + i * 0.15, 0.75 + i * 0.15)); if (a <= 0) return; c.save(); c.globalAlpha = clamp(a); c.translate(0, (1 - clamp(a)) * 40);
          row(c, 150 + i * 150, { title: n, sub: '📍 ' + d, subc: hit ? C.greenDeep : C.ink2, h: 130, hl: hit, right: hit ? 'Куртка бар' : null, icon: (cc, x, y) => { fillRR(cc, x - 36, y - 36, 72, 72, 16, hit ? C.greenTint : '#f1f3f2'); text(cc, '🧥', x, y + 2, font(500, 40), C.ink); } }); c.restore(); });
        tapRing(c, u, 2.7, 200, 215);
      } else {
        cityMap(c, 400, 1000, u, { route: E.ioC(seg(u, 3.3, 4.6)) });
        fillRR(c, 20, 30, 360, 70, 35, '#fff'); text(c, '🔎 Куртка · L', 50, 66, font(700, 24), C.ink, 'left');
        if (u > 4.6) { const p = E.outBack(seg(u, 4.6, 4.9)); c.save(); c.translate(200, 640); c.scale(p, p); appCard(c, -170, -70, 340, 140); text(c, 'Street Style', -140, -26, font(800, 26), C.ink, 'left'); text(c, '200 м · 2 мин жаяу', -140, 20, font(700, 22), C.greenDeep, 'left'); c.restore(); }
      }
    }));
    ctx.restore();
    headline(ctx, u, 0.2, len - 0.4, ['Ең жақын дүкен —', '*бірінші тұрады*'], { y: 300 });
  },
  // reserve with timer
  s3(ctx, u, len) {
    ctx.fillStyle = '#E8F0F6'; ctx.fillRect(0, 0, W, H); snow(ctx, u + 40, 30, 0.5);
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Street Style');
      fillRR(c, 20, 140, 360, 260, 18, '#EAF0F6'); c.save(); c.translate(200, 270); fillRR(c, -80, -100, 160, 200, 30, '#1d3557'); fillRR(c, -120, -90, 40, 170, 20, '#1d3557'); fillRR(c, 80, -90, 40, 170, 20, '#1d3557'); c.fillStyle = '#0f2440'; c.fillRect(-4, -100, 8, 200); c.restore();
      text(c, 'Қысқы куртка · 45 000 ₸', 24, 440, font(800, 24), C.ink, 'left');
      ['M', 'L', 'XL'].forEach((s, i) => { const on = s === 'L' && uu > 0.8; fillRR(c, 24 + i * 100, 470, 86, 64, 16, on ? C.ink : '#fff', on ? null : C.line, 2); text(c, s, 67 + i * 100, 502, font(800, 26), on ? '#fff' : C.ink); });
      text(c, 'L · 2 дана бар ✓', 340, 502, font(700, 18), C.greenDeep, 'right'); tapRing(c, uu, 0.8, 167, 502, C.ink);
      btn(c, 570, uu > 1.8 ? 'Брондалды ✓' : '📌 Брондау', uu > 1.8, C.blue); tapRing(c, uu, 1.7, 200, 610);
      if (uu > 2.1) { const left = Math.max(0, 7200 - (uu - 2.1) * 37); const hh = Math.floor(left / 3600), mm = Math.floor(left % 3600 / 60), ss = Math.floor(left % 60);
        appCard(c, 20, 680, 360, 120); text(c, 'Дүкен сақтап тұр', 200, 716, font(700, 22), C.ink2); text(c, `${hh}:${String(mm).padStart(2, '0')}:${String(ss).padStart(2, '0')}`, 200, 764, font(900, 42), C.blue); }
    }, { x: 540, y: 1030 });
    headline(ctx, u, 0.2, len - 0.4, ['Брондап қой —', '*дүкен сақтайды*'], { y: 300, hcolor: C.blue });
  },
  // live stream on the way, 2 taps to cart
  s4(ctx, u, len) {
    blurLayer(ctx, cam10(u, len), 1, c => { busStop(c, u); person(c, 'timur', { x: 300, y: FLOOR, s: 0.9, face: 'happy', hold: 'phone', armR: 1.15, walk: u * 9, moving: true }); }, 8);
    snow(ctx, u + 60, 40, 0.6);
    ctx.save(); ctx.translate(640, 1030); ctx.rotate(0.03);
    phone(ctx, 0, 0, 500, 0, (c, w, h) => ui(c, w, c => {
      c.fillStyle = '#E9E1D3'; c.fillRect(0, 0, 400, 1000); rack(c, -20, 260, 440, 41, u);
      c.save(); c.translate(200, 900); person(c, 'yeraly', { x: 0, y: 0, s: 0.62, face: 'happy', armR: 1.5, hold: c2 => { fillRR(c2, -50, -100, 100, 130, 16, '#1d3557'); } }); c.restore();
      pill(c, 64, 40, '● LIVE', { size: 20, pad: 12, bg: C.red, shadow: false }); text(c, '👁 860', 380, 40, font(800, 20), C.ink, 'right');
      ['L бар ма?', 'Түсі керемет', 'Алдым 🔥'].forEach((s, i) => { if (u > 0.4 + i * 0.6) { fillRR(c, 16, 560 + i * 56, 220, 46, 18, 'rgba(0,0,0,0.5)'); text(c, s, 30, 583 + i * 56, font(600, 18), '#fff', 'left'); } });
      fillRR(c, 20, 870, 360, 100, 20, '#fff'); text(c, '🧥 Куртка · 45 000 ₸', 36, 905, font(800, 20), C.ink, 'left');
      const added = u > 3.1; fillRR(c, 250, 925, 120, 36, 18, added ? C.greenDeep : C.green); text(c, added ? 'Себетте ✓' : '+ Себет', 310, 944, font(800, 18), '#fff');
      tapRing(c, u, 2.4, 310, 943); tapRing(c, u, 3.0, 310, 943);
      for (let i = 0; i < 6; i++) { const d = (u * 1.4 + i * 0.3) % 1.6; c.save(); c.globalAlpha = 1 - d / 1.6; text(c, '❤', 350 + Math.sin(d * 5 + i) * 20, 800 - d * 300, font(900, 34), C.red); c.restore(); }
    }));
    ctx.restore();
    if (u > 3.1) { const p = E.outBack(seg(u, 3.1, 3.4)); ctx.save(); ctx.translate(300, 1480); ctx.scale(p, p); pill(ctx, 0, 0, '2 басу — себетте', { size: 32, bg: C.ink }); ctx.restore(); }
    headline(ctx, u, 0.2, len - 0.4, ['Тікелей эфир —', '*екі басумен себетке*'], { y: 300, hcolor: C.red });
  },
  // pickup with QR
  s5(ctx, u, len) {
    layer(ctx, cam10(u, len, { x: 560 }), 1, c => {
      shopBg(c, u, 1051);
      person(c, 'yeraly', { x: 780, y: FLOOR, s: 0.88, dir: -1, face: 'smile', hold: u > 2.0 ? c2 => { fillRR(c2, -60, -120, 120, 150, 18, '#1d3557'); } : 'phone', armR: u > 2.0 ? 1.2 : 1.0 });
      counter(c, 560, 1130, 480);
      const wear = u > 3.2; if (wear) PEOPLE.timur.body = '#1d3557';
      person(c, 'timur', { x: 360, y: FLOOR, s: 0.9, face: 'happy', hold: u < 2.0 ? 'phone' : null, armR: u < 2.0 ? 1.4 : wear ? 2.5 : 0.4 }); PEOPLE.timur.body = C.red;
      if (u > 0.3 && u < 2.0) { const p = E.outBack(seg(u, 0.3, 0.6)) * (1 - E.inC(seg(u, 1.8, 2.0))); c.save(); c.translate(500, 760); c.scale(p, p); shadowOn(c, 30, 10, 0.2); fillRR(c, -120, -120, 240, 240, 28, '#fff'); shadowOff(c); qr(c, -95, -95, 190, 77); if (u > 1.2) check(c, 0, 0, 60 * E.outBack(seg(u, 1.2, 1.45)), seg(u, 1.2, 1.5)); c.restore(); }
      burst(c, 360, 760, u - 3.25, 14, C.green, 7, 240);
    });
    headline(ctx, u, 0.2, len - 0.4, ['QR көрсетті —', '*тауары дайын*'], { y: 300 });
  },
  // follow → push about live & promos
  s6(ctx, u, len) {
    blurLayer(ctx, cam10(u, len), 1, c => { busStop(c, u); PEOPLE.timur.body = '#1d3557'; person(c, 'timur', { x: 420, y: FLOOR, s: 0.9, face: 'happy', hold: 'phone', armR: 1.1 }); PEOPLE.timur.body = C.red; }, 6);
    snow(ctx, u + 80, 40, 0.6);
    bigPhone(ctx, u, (c, uu) => {
      c.fillStyle = '#fff'; c.fillRect(0, 0, 400, 1000);
      fillRR(c, 0, 0, 400, 200, 0, C.green); c.drawImage(LOGO, 150, 110, 100, 100);
      text(c, 'Street Style', 200, 250, font(900, 30), C.ink);
      const on = uu > 0.8; fillRR(c, 80, 280, 240, 66, 33, on ? '#fff' : C.green, on ? C.green : null, 3); text(c, on ? '✓ Жазылдыңыз' : '+ Жазылу', 200, 314, font(800, 24), on ? C.green : '#fff'); tapRing(c, uu, 0.7, 200, 313);
    }, { x: 660, y: 1030, w: 460 });
    const N = [['Street Style эфирде 🔴', 'Жаңа қысқы коллекция', 1.6], ['Street Style', 'Акция −20% · тек бүгін', 3.0]];
    N.forEach(([a, b, t0], i) => { const d = u - t0; if (d < 0) return; const sp = spring(d, 1.5, 6); notif(ctx, 540, 640 + i * 170 - (1 - clamp(sp)) * 240, 900, a, b, { logo: LOGO, time: 'қазір', scale: lerp(0.85, 0.95, clamp(sp)), alpha: clamp(d * 5) }); });
    headline(ctx, u, 0.2, len - 0.4, ['Жазылдың —', '*бірінші білесің*'], { y: 300 });
  },
  // punch: walking happy
  s7(ctx, u, len) {
    const cam = { x: 400 + u * 120, y: 990, z: 1.0, r: 0 };
    layer(ctx, cam, 0.6, c => { c.fillStyle = '#C7D3DE'; c.fillRect(-2000, -1400, 6000, 3000); c.fillStyle = '#9fb0c0'; for (let i = 0; i < 12; i++) c.fillRect(-600 + i * 380, 500 - (i % 2) * 120, 260, 900); });
    layer(ctx, cam, 1, c => { c.fillStyle = '#e9eef2'; c.fillRect(-2000, FLOOR, 6000, 900); PEOPLE.timur.body = '#1d3557'; person(c, 'timur', { x: 420 + u * 120, y: FLOOR, s: 0.9, face: 'happy', walk: u * 10, moving: true, armR: 0.3 }); PEOPLE.timur.body = C.red; });
    snow(ctx, u + 100, 60);
    headline(ctx, u, 0.2, len - 0.4, ['Бәрі —', '*жаныңызда*'], { y: 300 });
  },
};
const SCENE = story2({
  id: 'v10', beats: B10, tcol: C.blue,
  hook: 'Тимур курткасын 15 минутта тапты — қаланы аралаусыз',
  cues: {
    s1: [[0.4, 'pop', 0.6], [1.2, 'ding', 0.6], [3.2, 'whoosh', 0.7], [4.8, 'pop', 0.6]],
    s2: [[0.4, 'pop', 0.5], [0.55, 'pop', 0.5], [0.7, 'pop', 0.5], [2.7, 'tap', 0.8], [3.0, 'swish', 0.6], [4.6, 'ding', 0.8]],
    s3: [[0.8, 'tap', 0.7], [1.7, 'tap', 0.8], [1.9, 'ding', 0.8]],
    s4: [[0.4, 'pop', 0.4], [1.0, 'pop', 0.4], [1.6, 'pop', 0.4], [2.4, 'tap', 0.8], [3.0, 'tap', 0.8], [3.1, 'coin', 0.7]],
    s5: [[0.3, 'pop', 0.6], [0.9, 'beep', 0.9], [1.2, 'ding', 0.9], [2.0, 'bag', 0.7], [3.2, 'chime', 0.7]],
    s6: [[0.7, 'tap', 0.8], [0.9, 'ding', 0.6], [1.6, 'notif', 0.9], [3.0, 'notif', 0.9]],
    s7: [[0.2, 'steps', 0.6]],
  },
});
