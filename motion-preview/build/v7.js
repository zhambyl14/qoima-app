// LONG 1 — «Марат дүкенінің бір аптасы» (дүкен иесіне)
'use strict';
const camOf = (u, len, o = {}) => ({ x: (o.x || 540) + (o.dx || 14) * u, y: (o.y || 990) + (o.dy || 0) * u, z: (o.z || 1.03) + (o.dz || 0.018) * u, r: lerp(o.r0 === undefined ? -0.018 : o.r0, o.r1 === undefined ? 0.016 : o.r1, seg(u, 0, len)) });
const chip = (ctx, u, s, t0 = 0.25) => { const p = E.outBack(seg(u, t0, t0 + 0.35)); if (p <= 0) return; ctx.save(); ctx.translate(540, 175); ctx.scale(p, p); pill(ctx, 0, 0, s, { size: 34, bg: C.ink }); ctx.restore(); };

const B7 = {
  // hook + day 1: fast add + 2 warehouses
  s1(ctx, u, len) {
    if (u < 3.2) {
      const cam = { x: 540, y: 1040, z: 1.5 - u * 0.08, r: 0.03 };
      layer(ctx, cam, 1, c => {
        storeRoom(c, -1600, 2600); shoeShelf(c, 40, 460, 980, 3, 711); lamp(c, 520, 220);
        person(c, 'marat', { x: 520, y: FLOOR, s: 0.92, face: 'worried', armR: 2.55, armL: -0.25, headTilt: -0.08 });
        counter(c, 230, 1130, 620);
        notebook(c, 440, 1085, 270, 170, { rot: -0.05, title: 'Сатылымдар', lines: ['Кросс. 42 — ?', 'Кеды 39 — ?'] });
        for (let i = 0; i < 5; i++) { const R = rng(i + 9); c.save(); c.translate(300 + R() * 560, 1100); c.rotate(R() - 0.5); fillRR(c, -26, -40, 52, 80, 4, '#fff', '#ddd', 2); c.restore(); }
      });
      ctx.save(); ctx.globalAlpha = 0.4; ctx.fillStyle = '#0a1426'; ctx.fillRect(0, 0, W, H); ctx.restore(); vignette(ctx, 0.5);
      return;
    }
    const v = u - 3.2;
    blurLayer(ctx, camOf(v, len), 1, c => { shopBg(c, v); person(c, 'marat', { x: 230, y: FLOOR, s: 0.92, face: 'smile', hold: 'phone', armR: 1.05 }); }, 6);
    const rows = ['Кроссовка Nike', 'Кеды Converse', 'Етік Ecco', 'Куртка Columbia', 'Жейде Zara', 'Шалбар Levi\'s'];
    bigPhone(ctx, v, (c, uu) => {
      if (uu < 3.6) {
        appBar(c, 'Жылдам қосу');
        rows.forEach((s, i) => { const a = E.outBack(seg(uu, 0.5 + i * 0.32, 0.8 + i * 0.32)); if (a <= 0) return; c.save(); c.globalAlpha = clamp(a); c.translate((1 - clamp(a)) * 60, 0);
          row(c, 140 + i * 104, { title: s, sub: '38 · 39 · 40 · 41 · 42', icon: sneakIcon([C.green, C.blue, C.amber, C.purple, C.red, C.ink][i]), h: 92, right: '+' + (12 + i * 5) }); c.restore(); });
        const n = Math.round(lerp(0, 100, clamp(seg(uu, 0.5, 3.2)))); fillRR(c, 20, 790, 360, 80, 40, C.ink); text(c, n + T(' тауар қосылды', ' товаров добавлено'), 200, 831, font(800, 26), '#fff');
      } else {
        appBar(c, 'Қоймалар');
        [['Қойма 1 · Орталық', '64 тауар'], ['Қойма 2 · Базар', '36 тауар']].forEach(([a, b], i) => { const p = E.outBack(seg(uu, 3.7 + i * 0.3, 4.05 + i * 0.3)); if (p <= 0) return; c.save(); c.translate(200, 230 + i * 170); c.scale(p, p); c.translate(-200, -60);
          row(c, 0, { title: a, sub: b, h: 120, icon: (cc, x, y) => { circle(cc, x, y - 6, 26, C.green); circle(cc, x, y - 6, 10, '#fff'); }, hl: true }); c.restore(); });
      }
    }, { x: 640, y: 1030, w: 500 });
    chip(ctx, v, '1-күн');
    headline(ctx, v, 0.2, len - 3.6, ['Тауар мен қойма —', '*бір экранда*'], { y: 300 });
  },
  // sellers by business code + push per sale
  s2(ctx, u, len) {
    blurLayer(ctx, camOf(u, len, { dx: -10 }), 1, c => {
      shopBg(c, u, 721);
      const w1 = E.outC(seg(u, 1.4, 2.6)), w2 = E.outC(seg(u, 1.8, 3.0));
      person(c, 'yeraly', { x: lerp(1300, 760, w1), y: FLOOR, s: 0.84, dir: -1, walk: u * 11, moving: w1 > 0 && w1 < 1, face: 'smile' });
      person(c, 'seller3', { x: lerp(1500, 960, w2), y: FLOOR, s: 0.84, dir: -1, walk: u * 11 + 1, moving: w2 > 0 && w2 < 1, face: 'smile' });
      person(c, 'marat', { x: 220, y: FLOOR, s: 0.92, face: 'happy', hold: 'phone', armR: 1.05 });
    }, 5);
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Сатушылар');
      fillRR(c, 20, 140, 360, 120, 20, C.greenTint, C.green, 3); text(c, 'Бизнес-код', 200, 172, font(700, 22), C.ink2); text(c, 'QM-4821', 200, 222, font(900, 44), C.greenDeep);
      [['yeraly', 'Ералы', 'Қойма 1'], ['seller3', 'Айдос', 'Қойма 2']].forEach(([k, n, w], i) => { const p = E.outBack(seg(uu, 1.6 + i * 0.4, 1.95 + i * 0.4)); if (p <= 0) return; c.save(); c.globalAlpha = clamp(p);
        row(c, 290 + i * 116, { title: n, sub: 'Сатушы', icon: avatarIcon(k), h: 100, right: w }); c.restore(); });
    }, { x: 380, y: 1040, w: 470, rot: -0.06 });
    const N = [['Сатылым · Ералы', 'Кроссовка · 42 · 38 000 ₸', 3.6], ['Сатылым · Айдос', 'Куртка · L · 45 000 ₸', 4.9], ['Сатылым · Ералы', 'Кеды · 39 · 22 000 ₸', 6.1]];
    N.forEach(([a, b, t0], i) => { const d = u - t0; if (d < 0) return; const n = N.filter(x => u > x[2]).length; const pos = n - 1 - i; const sp = spring(d, 1.5, 6);
      notif(ctx, 560, 640 + pos * 170 - (1 - clamp(sp)) * 240, 900, a, b, { logo: LOGO, time: 'қазір', scale: lerp(0.85, 0.95, clamp(sp)) * (1 - pos * 0.04), alpha: clamp(d * 5) * (1 - pos * 0.2) }); });
    chip(ctx, u, '2-күн');
    headline(ctx, u, 0.2, len - 0.4, ['Әр сатылым —', '*сізге хабарлама*'], { y: 300 });
  },
  // quick code search + QR receipt
  s3(ctx, u, len) {
    layer(ctx, camOf(u, len, { z: 1.12 }), 1, c => {
      shopBg(c, u, 731);
      person(c, 'yeraly', { x: 640, y: FLOOR, s: 0.88, face: 'smile', hold: 'phone', armR: u < 2.6 ? 1.1 : 0.4, armL: u > 2.6 ? -1.0 : -0.2 });
      person(c, 'c1', { x: 180, y: FLOOR, s: 0.86, face: u > 3 ? 'happy' : 'smile', armR: u > 3.2 ? 1.0 : 0.2 });
      counter(c, 330, 1130, 560);
      const rp = E.outC(seg(u, 2.6, 3.4)); if (rp > 0) { c.save(); c.translate(lerp(560, 330, rp), lerp(1060, 960, rp)); c.rotate(-0.08); fillRR(c, -80, -120, 160, 240, 8, '#fff', '#ddd', 2); for (let i = 0; i < 4; i++) { c.fillStyle = '#bbb'; c.fillRect(-60, -100 + i * 22, 120 - i * 18, 8); } qr(c, -42, 6, 84, 31); c.restore(); }
    });
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Іздеу');
      fillRR(c, 20, 140, 360, 70, 35, '#fff', C.green, 3); const code = '4821'; const n = Math.floor(clamp(seg(uu, 0.4, 1.1)) * 4 + 0.001); text(c, '# ' + code.slice(0, n), 50, 176, font(900, 30), C.ink, 'left');
      if (uu > 1.2) { const p = E.outBack(seg(uu, 1.2, 1.5)); c.save(); c.globalAlpha = clamp(p); row(c, 240, { title: 'Кроссовка · 42', sub: 'Сөре B-3 · 3 дана', icon: sneakIcon(C.green), h: 110, hl: true }); c.restore(); }
      if (uu > 2.0) { btn(c, 390, uu > 2.4 ? 'Сатылды ✓' : 'Сату', uu > 2.4); tapRing(c, uu, 2.3, 200, 430); }
    }, { x: 800, y: 1110, w: 370, rot: 0.05 });
    headline(ctx, u, 0.2, len - 0.4, ['Кодпен іздеу ·', '*QR чек*'], { y: 300 });
  },
  // revision in minutes
  s4(ctx, u, len) {
    blurLayer(ctx, camOf(u, len), 0.85, c => { warehouseRoom(c, -1600, 2800); whShelf(c, -300, 480, 600, 840, ['42', '41', '40', '39'], 741); whShelf(c, 760, 480, 600, 840, ['M', 'L', 'S'], 742); }, 7);
    layer(ctx, camOf(u, len), 1, c => { c.fillStyle = C.whFloor; c.fillRect(-1600, FLOOR, 4400, 1000); person(c, 'marat', { x: 180, y: FLOOR, s: 0.9, face: u > 3 ? 'happy' : 'smile', armR: u > 3.4 ? 2.6 : 0.3 }); });
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Ревизия');
      const prog = clamp(seg(uu, 0.6, 3.0)); text(c, 'Тексерілді', 24, 170, font(700, 24), C.ink2, 'left'); text(c, Math.round(prog * 100) + '/100', 376, 170, font(900, 28), C.ink, 'right');
      fillRR(c, 24, 194, 352, 16, 8, C.line); fillRR(c, 24, 194, Math.max(16, 352 * prog), 16, 8, C.green);
      ['Кроссовка 42', 'Кроссовка 41', 'Кеды 39', 'Куртка L', 'Жейде M', 'Етік 40'].forEach((s, i) => { const y = 236 + i * 84; appCard(c, 20, y, 360, 72); text(c, s, 40, y + 36, font(700, 24), C.ink, 'left');
        const ck = seg(uu, 0.7 + i * 0.35, 0.95 + i * 0.35); if (i === 3) { if (ck > 0) pill(c, 320, y + 36, '−1', { size: 20, pad: 12, bg: C.amber, shadow: false, scale: E.outBack(ck) }); } else if (ck > 0) check(c, 340, y + 36, 20 * E.outBack(ck), ck); });
    }, { x: 640, y: 1030 });
    if (u > 3.2) { const p = E.outBack(seg(u, 3.2, 3.5)); ctx.save(); ctx.translate(820, 1480); ctx.scale(p, p); pill(ctx, 0, 0, '⏱ 4 минут', { size: 40, bg: C.ink }); ctx.restore(); }
    chip(ctx, u, '3-күн');
    headline(ctx, u, 0.2, len - 0.4, ['Ревизия —', '*бірнеше минутта*'], { y: 300 });
  },
  // online: share link · stories · live
  s5(ctx, u, len) {
    ctx.fillStyle = '#EEF6F2'; ctx.fillRect(0, 0, W, H);
    for (let i = 0; i < 14; i++) { const R = rng(i + 50); circle(ctx, R() * W, (R() * H + u * 30) % H, 30 + R() * 60, `rgba(0,168,98,${0.05 + R() * 0.06})`); }
    const mode = u < 2.4 ? 0 : u < 4.6 ? 1 : 2;
    const mu = mode === 0 ? u : mode === 1 ? u - 2.4 : u - 4.6;
    ctx.save(); ctx.translate(540, 1050); ctx.rotate(Math.sin(u * 0.7) * 0.012);
    phone(ctx, 0, 0, 480, 0, (c, w, h) => ui(c, w, c => {
      if (mode === 0) {
        appBar(c, 'Тауар'); fillRR(c, 20, 140, 360, 280, 18, '#EEF4F1'); sneaker(c, 70, 360, 2.6, '#fff');
        text(c, 'Ақ кроссовка · 38 000 ₸', 24, 460, font(800, 26), C.ink, 'left');
        btn(c, 500, '↗ Бөлісу', mu > 0.8); tapRing(c, mu, 0.7, 200, 540);
        if (mu > 1.0) { const p = E.outBack(seg(mu, 1.0, 1.3)); c.save(); c.translate(200, 700); c.scale(p, p); fillRR(c, -170, -50, 340, 100, 22, '#fff', C.line, 2); text(c, 'qoima.kz/p/4821', 0, 2, font(800, 26), C.blue); c.restore(); }
      } else if (mode === 1) {
        c.fillStyle = '#222'; c.fillRect(0, 0, 400, 1000);
        const g = c.createLinearGradient(0, 0, 0, 1000); g.addColorStop(0, '#7C5CFC'); g.addColorStop(1, '#00A862'); c.fillStyle = g; c.fillRect(0, 0, 400, 1000);
        fillRR(c, 16, 20, 368 * clamp(mu / 2.2), 6, 3, '#fff'); face(c, 50, 70, 24, 'marat'); text(c, 'Marat Shoes', 86, 72, font(800, 22), '#fff', 'left');
        sneaker(c, 60, 600, 3.0, '#fff'); text(c, 'Жаңа коллекция', 200, 760, font(900, 40), '#fff'); pill(c, 200, 840, '−15% тек бүгін', { size: 26, bg: C.red });
      } else {
        c.fillStyle = '#1b2230'; c.fillRect(0, 0, 400, 1000);
        c.save(); c.translate(200, 820); c.scale(1.2, 1.2); person(c, 'marat', { x: 0, y: 0, s: 0.62, face: 'happy', armR: 1.6, hold: 'box', boxLabel: '42' }); c.restore();
        pill(c, 60, 50, '● LIVE', { size: 20, pad: 12, bg: C.red, shadow: false }); text(c, '👁 1 240', 380, 50, font(800, 20), '#fff', 'right');
        ['Размер 40 бар ма?', 'Керемет!', 'Алдым 🔥'].forEach((s, i) => { if (mu > 0.3 + i * 0.5) { c.save(); c.globalAlpha = 0.9; fillRR(c, 16, 600 + i * 56, 230, 46, 18, 'rgba(0,0,0,0.45)'); text(c, s, 30, 623 + i * 56, font(600, 18), '#fff', 'left'); c.restore(); } });
        fillRR(c, 20, 880, 360, 90, 20, '#fff'); sneaker(c, 34, 950, 0.6, C.green); text(c, 'Кроссовка · 42', 110, 912, font(800, 20), C.ink, 'left'); pill(c, 320, 925, '+ Себет', { size: 18, pad: 10, shadow: false });
        for (let i = 0; i < 6; i++) { const d = (mu * 1.5 + i * 0.3) % 1.6; c.save(); c.globalAlpha = 1 - d / 1.6; text(c, '❤', 350 + Math.sin(d * 5 + i) * 20, 800 - d * 300, font(900, 34), C.red); c.restore(); }
      }
    }));
    ctx.restore();
    ['Сілтеме', 'Сторис', 'Эфир'].forEach((s, i) => pill(ctx, 230 + i * 310, 470, s, { size: 30, bg: i === mode ? C.green : 'rgba(11,21,18,0.35)', shadow: false }));
    chip(ctx, u, '4-күн', 99);
    headline(ctx, u, 0.2, len - 0.4, ['Онлайн дүкен —', '*клиент телефонында*'], { y: 260 });
  },
  // promo + broadcast → orders flood
  s6(ctx, u, len) {
    const shake = u > 2.6 ? 5 : 0;
    const cam = { x: 560 + noise1(u * 9, 4) * shake, y: 990 + noise1(u * 9, 5) * shake, z: 1.0 + u * 0.02, r: 0 };
    layer(ctx, cam, 1, c => {
      shopBg(c, u, 761);
      const nb = Math.min(9, Math.max(0, Math.floor((u - 2.4) * 2.2)));
      for (let i = 0; i < nb; i++) box3(c, 760 + (i % 3) * 120, FLOOR - Math.floor(i / 3) * 86, 110, 82, ['42', '40', 'L', '39', 'M', '41', '38', 'XL', '43'][i]);
      const run = x0 => x0 + Math.sin(u * 2.2) * 220;
      if (u > 2.4) { person(c, 'marat', { x: run(360), y: FLOOR, s: 0.86, dir: Math.cos(u * 2.2) > 0 ? 1 : -1, walk: u * 15, run: 1, moving: true, face: 'happy', sweat: true, hold: 'box', armR: 1.3, armL: -1.2 }); person(c, 'yeraly', { x: run(620), y: FLOOR + 6, s: 0.82, dir: Math.cos(u * 2.2 + 2) > 0 ? 1 : -1, walk: u * 15 + 1, run: 1, moving: true, face: 'worried', hold: 'bag', armR: 0.9 }); }
      else person(c, 'marat', { x: 300, y: FLOOR, s: 0.9, face: 'smile', hold: 'phone', armR: 1.05 });
    });
    if (u < 2.6) bigPhone(ctx, u, (c, uu) => { appBar(c, 'Промокод'); fillRR(c, 20, 150, 360, 80, 18, '#fff', C.green, 4); const code = 'MARAT15'; text(c, code.slice(0, Math.floor(clamp(seg(uu, 0.3, 1.0)) * 7 + 0.001)), 44, 192, font(900, 36), C.ink, 'left'); pill(c, 110, 290, '−15%', { size: 32, bg: C.red, shadow: false }); btn(c, 360, uu > 1.6 ? 'Хабарлама жіберілді ✓' : 'Клиенттерге хабарлау', uu > 1.6); tapRing(c, uu, 1.5, 200, 400); }, { x: 600, y: 1030 });
    for (let i = 0; i < 6; i++) { const d = u - (1.7 + i * 0.1); if (d < 0 || d > 1.2) continue; const p = E.ioC(clamp(d / 1.1)); ctx.save(); ctx.globalAlpha = 1 - seg(d, 0.9, 1.2); ctx.translate(lerp(560, 1200, p), lerp(900, 300 + i * 200, p)); fillRR(ctx, -90, -32, 180, 64, 20, '#fff'); fillRR(ctx, -80, -22, 44, 44, 10, C.green); text(ctx, '−15%', 26, 2, font(900, 26), C.red); ctx.restore(); }
    if (u > 2.6) { const n = Math.round(lerp(4, 63, E.inQ(clamp((u - 2.6) / (len - 3))))); ctx.save(); ctx.translate(800, 680); const cp = E.outBack(seg(u, 2.6, 2.9)); ctx.scale(cp, cp); shadowOn(ctx, 30, 12, 0.2); fillRR(ctx, -180, -95, 360, 190, 30, '#fff'); shadowOff(ctx); text(ctx, 'Тапсырыстар', 0, -46, font(800, 30), C.ink2); text(ctx, String(n), 0, 30, font(900, 84), C.greenDeep); ctx.restore();
      for (let i = 0; i < 6; i++) { const d = u - (2.8 + i * 0.45); if (d < 0 || d > 1.6) continue; ctx.save(); ctx.globalAlpha = clamp(d * 6) * (1 - seg(d, 1.2, 1.6)); notif(ctx, 380 + (i * 170) % 360, 900 + d * 300, 560, 'Жаңа тапсырыс', ['Кроссовка · 42', 'Кеды · 40', 'Куртка · L'][i % 3], { logo: LOGO, h: 130, scale: 0.75 }); ctx.restore(); } }
    chip(ctx, u, '5-күн');
    headline(ctx, u, 0.2, len - 0.4, ['Промокод —', '*тапсырыс ағыны*'], { y: 300 });
  },
  // courier to the door + Kazpost
  s7(ctx, u, len) {
    if (u < 3.4) {
      layer(ctx, camOf(u, 3.4, { x: 500, dx: 30 }), 1, c => {
        frontDoor(c, 700, E.ioC(seg(u, 1.9, 2.3)));
        const w = E.ioQ(seg(u, 0.1, 1.8));
        person(c, 'courier', { x: lerp(-200, 420, w), y: FLOOR, s: 0.9, walk: u * 11, moving: w > 0 && w < 1, face: 'smile', hold: u < 2.6 ? 'box' : null, boxLabel: '42', armR: u < 2.6 ? 1.3 : 0.3, armL: u < 2.6 ? -1.2 : -0.2 });
        if (u > 2.1) person(c, 'madina', { x: 720, y: FLOOR, s: 0.86, dir: -1, face: 'happy', hold: u > 2.6 ? 'box' : null, boxLabel: '42', armR: u > 2.6 ? 1.3 : 0.4, armL: u > 2.6 ? -1.2 : -0.2 });
      });
    } else {
      const v = u - 3.4;
      ctx.fillStyle = '#EAF0EC'; ctx.fillRect(0, 0, W, H);
      ctx.save(); ctx.translate(540, 1040);
      const pts = [[-260, 140, 'Алматы'], [280, -260, 'Ақтөбе'], [320, 220, 'Шымкент']];
      ctx.fillStyle = '#d7e8dc'; ctx.beginPath(); ctx.ellipse(0, 0, 470, 380, 0.1, 0, 7); ctx.fill();
      pts.forEach(([x, y, n], i) => { if (i > 0) { const p = E.ioC(seg(v, 0.2 + (i - 1) * 0.5, 1.4 + (i - 1) * 0.5)); ctx.strokeStyle = C.amber; ctx.lineWidth = 8; ctx.setLineDash([18, 12]); ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1]); ctx.lineTo(lerp(pts[0][0], x, p), lerp(pts[0][1], y, p)); ctx.stroke(); ctx.setLineDash([]); if (p > 0 && p < 1) { ctx.save(); ctx.translate(lerp(pts[0][0], x, p), lerp(pts[0][1], y, p)); fillRR(ctx, -40, -26, 80, 52, 10, '#1a4f9c'); text(ctx, '📦', 0, 2, font(500, 30), '#fff'); ctx.restore(); } }
        circle(ctx, x, y, 22, i === 0 ? C.green : C.amber, '#fff', 6); text(ctx, n, x, y + 50, font(800, 34), C.ink); });
      ctx.restore();
      pill(ctx, 540, 560 + 200, 'Қазпочта · трек нөмірі', { size: 32, bg: '#1a4f9c' });
    }
    headline(ctx, u, 0.2, len - 0.4, u < 3.4 ? ['Курьер —', '*есікке дейін*'] : ['Басқа қалаға —', '*Қазпочтамен*'], { y: 300 });
  },
  // analytics
  s8(ctx, u, len) {
    const cam = { x: lerp(420, 660, E.ioQ(seg(u, 0, len))), y: 980, z: lerp(0.95, 1.1, E.ioQ(seg(u, 0, len))), r: lerp(-0.03, 0.03, E.ioQ(seg(u, 0, len))) };
    blurLayer(ctx, cam, 0.6, c => { c.fillStyle = '#E7F4EE'; c.fillRect(-3000, -3000, 7000, 7000); for (let i = 0; i < 16; i++) { const R = rng(i + 90); circle(c, R() * 2200 - 600, R() * 2400 - 300, 40 + R() * 90, `rgba(0,168,98,${0.06 + R() * 0.08})`); } }, 10);
    const card = (d, blur, x, y, t0, w, h, draw) => { const p = spring(u - t0, 1.4, 5.5); if (p <= 0) return; blurLayer(ctx, cam, d, c => { c.save(); c.translate(x, y); c.scale(clamp(p, 0, 1.2), clamp(p, 0, 1.2)); shadowOn(c, 40, 18, 0.18); fillRR(c, -w / 2, -h / 2, w, h, 30, '#fff'); shadowOff(c); draw(c, w, h); c.restore(); }, blur); };
    layer(ctx, cam, 1, c => person(c, 'marat', { x: 540, y: FLOOR + 40, s: 1.0, face: 'happy', hold: 'phone', armR: 1.0 }));
    card(1.0, 0, 860, 700, 0.4, 400, 320, (c, w, h) => { text(c, 'Сатылым', -w / 2 + 30, -h / 2 + 46, font(800, 32), C.ink, 'left'); [0.35, 0.5, 0.45, 0.7, 0.8, 1].forEach((b, i) => { const p = E.outC(seg(u, 0.8 + i * 0.12, 1.5 + i * 0.12)); const bh = 190 * b * p; fillRR(c, -w / 2 + 36 + i * 58, h / 2 - 30 - bh, 40, Math.max(bh, 1), 8, i === 5 ? C.green : '#bfe8d3'); }); });
    card(1.2, 5, 180, 1290, 0.8, 430, 190, (c, w) => { circle(c, -w / 2 + 70, 0, 42, C.amber); text(c, '1', -w / 2 + 70, 2, font(900, 42), '#fff'); text(c, 'Топ-1: Ералы', -w / 2 + 130, -22, font(800, 32), C.ink, 'left'); text(c, '52 сатылым', -w / 2 + 130, 24, font(600, 26), C.ink2, 'left'); });
    card(1.1, 2, 860, 1240, 1.4, 420, 200, (c, w) => { text(c, '❤ 48 · Қоймада жоқ', 0, -40, font(800, 28), C.red); fillRR(c, -120, 0, 240, 64, 32, C.green); text(c, 'Әкелу →', 0, 32, font(800, 28), '#fff'); });
    headline(ctx, u, 0.2, len - 0.4, ['Аналитика —', '*не әкелу керек*'], { y: 300 });
  },
};
const SCENE = story2({
  id: 'v7', beats: B7, tcol: C.green,
  hook: 'Марат 6 жыл дәптерге жазды. Бір аптада бәрі өзгерді',
  cues: {
    s1: [[0.2, 'paper', 0.8], [3.8, 'pop', 0.4], [4.1, 'pop', 0.4], [4.4, 'pop', 0.4], [4.7, 'pop', 0.4], [5.0, 'pop', 0.4], [7.0, 'ding', 0.6], [7.3, 'ding', 0.5]],
    s2: [[1.6, 'pop', 0.6], [2.0, 'pop', 0.6], [3.6, 'notif', 0.9], [4.9, 'notif', 0.8], [6.1, 'notif', 0.8]],
    s3: [[0.5, 'type', 0.6], [1.3, 'ding', 0.6], [2.3, 'tap', 0.8], [2.5, 'print', 0.7], [3.3, 'cash', 0.7]],
    s4: [[0.8, 'tick', 0.5], [1.15, 'tick', 0.5], [1.5, 'tick', 0.5], [1.85, 'pop', 0.6], [2.2, 'tick', 0.5], [2.55, 'tick', 0.5], [3.2, 'ding', 0.8]],
    s5: [[0.7, 'tap', 0.8], [1.0, 'pop', 0.7], [2.4, 'swish', 0.6], [4.6, 'swish', 0.6], [5.0, 'pop', 0.4], [5.5, 'pop', 0.4]],
    s6: [[0.4, 'type', 0.6], [1.5, 'tap', 0.8], [1.7, 'whoosh', 0.9], [2.8, 'notif', 0.5], [3.25, 'notif', 0.5], [3.7, 'notif', 0.5], [4.15, 'notif', 0.5], [4.6, 'notif', 0.5]],
    s7: [[0.2, 'steps', 0.8], [1.9, 'door', 0.7], [2.6, 'bag', 0.7], [3.4, 'whoosh', 0.8], [3.8, 'pop', 0.5], [4.3, 'pop', 0.5]],
    s8: [[0.4, 'pop', 0.6], [0.8, 'pop', 0.6], [1.4, 'pop', 0.6], [2.2, 'chime', 0.6]],
  },
});
