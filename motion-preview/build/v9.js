// LONG 3 — «Аружанның туған күні» (клиентке: сыйлық, жазылу, сторис, досыңды шақыр)
'use strict';
const cam9 = (u, len, o = {}) => ({ x: (o.x || 540) + (o.dx || 12) * u, y: 990, z: (o.z || 1.03) + 0.016 * u, r: lerp(-0.015, 0.015, seg(u, 0, len)) });

const B9 = {
  // hook + gift idea
  s1(ctx, u, len) {
    blurLayer(ctx, cam9(u, len), 1, c => { cafe2(c); person(c, 'madina', { x: 420, y: FLOOR, s: 0.9, face: u > 3.2 ? 'worried' : 'smile', armL: u > 3.4 ? -2.5 : -0.2, armR: 0.3, headTilt: u > 3.4 ? 0.08 : 0 }); }, u < 3.2 ? 0 : 2);
    if (u > 3.4) {
      const p = E.outBack(seg(u, 3.4, 3.8)); ctx.save(); ctx.translate(780, 720); ctx.scale(p, p);
      shadowOn(ctx, 30, 10, 0.2); fillRR(ctx, -200, -170, 400, 320, 30, '#fff'); shadowOff(ctx);
      fillRR(ctx, -200, -170, 400, 80, 30, C.red); text(ctx, 'ҚАРАША', 0, -130, font(900, 34), '#fff'); text(ctx, '15', 0, -10, font(900, 110), C.ink); text(ctx, '🎂 Аружанның туған күні', 0, 100, font(700, 24), C.ink2);
      ctx.restore();
      const q = E.outBack(seg(u, 4.6, 4.9)); ctx.save(); ctx.translate(300, 620); ctx.scale(q, q); bubble(ctx, 0, 0, 'Размері қанша екен?..', { size: 36, tail: 40 }); ctx.restore();
    }
    headline(ctx, u, 3.5, len - 0.4, ['Размерін білмесең де —', '*сыйлай аласың*'], { y: 300, hcolor: C.red });
  },
  // gift send
  s2(ctx, u, len) {
    blurLayer(ctx, cam9(u, len), 1, c => { cafe2(c); person(c, 'madina', { x: 760, y: FLOOR, s: 0.88, dir: -1, face: 'happy', hold: 'phone', armR: 1.15 }); }, 7);
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Тауар');
      fillRR(c, 20, 140, 360, 260, 18, '#EEF4F1'); sneaker(c, 80, 350, 2.4, C.purple);
      text(c, 'Кроссовка · 32 000 ₸', 24, 440, font(800, 26), C.ink, 'left');
      fillRR(c, 20, 480, 360, 80, 40, uu > 0.9 ? '#b0182c' : C.red); text(c, '🎁 Сыйлау', 200, 521, font(800, 28), '#fff'); tapRing(c, uu, 0.8, 200, 520, C.red);
      if (uu > 1.2) { const p = E.outBack(seg(uu, 1.2, 1.5)); c.save(); c.translate(200, 700); c.scale(p, p); appCard(c, -170, -90, 340, 180); text(c, '🎁 Сыйлық сілтемесі', 0, -40, font(800, 24), C.ink); text(c, 'Размерді алушы таңдайды', 0, 0, font(600, 20), C.ink2); text(c, 'qoima.kz/gift/7Q2', 0, 46, font(800, 22), C.blue); c.restore(); }
    }, { x: 380, y: 1040, w: 500, rot: -0.04 });
    const d = u - 2.6; if (d > 0 && d < 1.2) { const p = E.ioC(d / 1.1); ctx.save(); ctx.translate(lerp(420, 1200, p), lerp(900, 500, p) - Math.sin(p * Math.PI) * 200); ctx.rotate(-0.4 + p * 0.5); plane(ctx, 0, 0, 0, C.red); ctx.restore(); }
    headline(ctx, u, 0.2, len - 0.4, ['«Сыйлау» —', '*сілтемемен*'], { y: 300, hcolor: C.red });
  },
  // gift receive + size + courier
  s3(ctx, u, len) {
    if (u < 3.6) {
      ctx.fillStyle = '#FFF2F4'; ctx.fillRect(0, 0, W, H);
      ctx.save(); ctx.translate(540, 1040);
      phone(ctx, 0, 0, 500, 0, (c, w, h) => ui(c, w, c => {
        appBar(c, 'Сізге сыйлық! 🎉', C.red);
        const op = E.outBack(seg(u, 0.3, 0.9)); c.save(); c.translate(200, 330); c.scale(op, op);
        fillRR(c, -110, -60, 220, 160, 16, C.red); c.save(); c.translate(0, -60 - E.outC(seg(u, 0.9, 1.4)) * 80); c.rotate(-E.outC(seg(u, 0.9, 1.4)) * 0.4); fillRR(c, -126, -30, 252, 46, 12, '#ff6b81'); c.restore(); c.fillStyle = '#FFD23F'; c.fillRect(-14, -60, 28, 160);
        if (u > 1.2) sneaker(c, -80, 20 - E.outC(seg(u, 1.2, 1.7)) * 70, 1.7, C.purple);
        c.restore();
        text(c, 'Мадинадан 💜', 200, 520, font(800, 26), C.ink);
        text(c, 'Размеріңізді таңдаңыз', 200, 580, font(700, 22), C.ink2);
        ['37', '38', '39'].forEach((s, i) => { const on = s === '38' && u > 2.3; fillRR(c, 60 + i * 100, 610, 84, 70, 16, on ? C.red : '#fff', on ? null : C.line, 2); text(c, s, 102 + i * 100, 646, font(800, 28), on ? '#fff' : C.ink); });
        tapRing(c, u, 2.3, 202, 645, C.red);
        if (u > 2.6) btn(c, 720, 'Қабылдау ✓', true);
      }));
      ctx.restore();
    } else {
      const v = u - 3.6;
      layer(ctx, cam9(v, len - 3.6, { x: 520 }), 1, c => {
        frontDoor(c, 760, 1);
        const w = E.ioQ(seg(v, 0, 1.1));
        person(c, 'courier', { x: lerp(-200, 420, w), y: FLOOR, s: 0.88, walk: v * 11, moving: w > 0 && w < 1, face: 'smile', hold: v < 1.4 ? 'box' : null, boxLabel: '38', armR: v < 1.4 ? 1.3 : 0.3, armL: v < 1.4 ? -1.2 : -0.2 });
        person(c, 'aru', { x: 720, y: FLOOR, s: 0.84, dir: -1, face: 'happy', hold: v > 1.4 ? 'box' : null, boxLabel: '38', armR: v > 1.4 ? 1.3 : 0.4, armL: v > 1.4 ? -1.2 : -0.2 });
      });
      burst(ctx, 640, 760, v - 1.5, 16, C.red, 12, 260);
    }
    headline(ctx, u, 0.2, len - 0.4, ['Размерді', '*Аружан өзі таңдады*'], { y: 300, hcolor: C.red });
  },
  // follow + stories
  s4(ctx, u, len) {
    ctx.fillStyle = '#F1ECFA'; ctx.fillRect(0, 0, W, H);
    const st = u > 3.0;
    ctx.save(); ctx.translate(540, 1040);
    phone(ctx, 0, 0, 500, 0, (c, w, h) => ui(c, w, c => {
      if (!st) {
        c.fillStyle = '#fff'; c.fillRect(0, 0, 400, 1000);
        fillRR(c, 0, 0, 400, 220, 0, C.purple); c.drawImage(LOGO, 150, 120, 100, 100);
        text(c, 'Street Style', 200, 270, font(900, 32), C.ink); text(c, '★ 4.9 · 2.1K жазылушы', 200, 310, font(600, 20), C.ink2);
        const on = u > 1.0; fillRR(c, 80, 340, 240, 70, 35, on ? '#fff' : C.purple, on ? C.purple : null, 3); text(c, on ? '✓ Жазылдыңыз' : '+ Жазылу', 200, 376, font(800, 26), on ? C.purple : '#fff'); tapRing(c, u, 0.9, 200, 375, C.purple);
        text(c, 'Сторис', 24, 460, font(800, 24), C.ink2, 'left');
        ['Street Style', 'Mode KZ', 'Urban'].forEach((n, i) => { const x = 70 + i * 120; c.strokeStyle = i === 0 ? C.green : '#ccc'; c.lineWidth = 6; c.beginPath(); c.arc(x, 540, 46, 0, 7); c.stroke(); circle(c, x, 540, 38, ['#7C5CFC', '#FFA51F', '#2F7DF6'][i]); text(c, n, x, 610, font(600, 16), C.ink); });
        tapRing(c, u, 2.6, 70, 540);
      } else {
        const v = u - 3.0;
        const g = c.createLinearGradient(0, 0, 0, 1000); g.addColorStop(0, '#2F7DF6'); g.addColorStop(1, '#7C5CFC'); c.fillStyle = g; c.fillRect(0, 0, 400, 1000);
        fillRR(c, 16, 20, 368 * clamp(v / 3), 6, 3, '#fff'); text(c, 'Street Style · 2 сағ', 24, 60, font(800, 20), '#fff', 'left');
        sneaker(c, 50, 560, 3.2, C.green); sneaker(c, 120, 720, 2.2, '#fff');
        text(c, 'Жаңа коллекция', 200, 800, font(900, 40), '#fff'); pill(c, 200, 880, 'Жазылушыларға −10%', { size: 24, bg: C.amber });
      }
    }));
    ctx.restore();
    headline(ctx, u, 0.2, len - 0.4, ['Дүкенге жазылу —', '*жаңалық стористе*'], { y: 300, hcolor: C.purple });
  },
  // referral code
  s5(ctx, u, len) {
    ctx.fillStyle = '#F4F1FA'; ctx.fillRect(0, 0, W, H);
    const swap = E.ioC(seg(u, 3.6, 4.3));
    phone(ctx, lerp(540, -800, swap), 1040, 500, lerp(-0.03, -0.3, swap), (c, w, h) => ui(c, w, c => {
      appBar(c, 'Тапсырыс'); row(c, 140, { title: 'Кроссовка · 32 000 ₸', icon: sneakIcon(C.purple), h: 100 });
      text(c, 'Промокод', 24, 290, font(700, 22), C.ink2, 'left'); fillRR(c, 20, 310, 360, 70, 16, '#fff', C.purple, 3);
      const code = 'MADINA10'; text(c, code.slice(0, Math.floor(clamp(seg(u, 0.5, 1.5)) * 8 + 0.001)), 44, 346, font(900, 30), C.ink, 'left');
      if (u > 1.6) { pill(c, 320, 345, '−10%', { size: 22, pad: 12, bg: C.purple, shadow: false, scale: E.outBack(seg(u, 1.6, 1.9)) }); text(c, '32 000 ₸', 24, 440, font(800, 28), '#aaa', 'left'); c.strokeStyle = C.red; c.lineWidth = 4; c.beginPath(); c.moveTo(22, 440); c.lineTo(22 + 140 * E.outC(seg(u, 1.6, 2.0)), 440); c.stroke(); text(c, '28 800 ₸', 190, 440, font(900, 32), C.greenDeep, 'left'); }
      btn(c, 500, u > 2.6 ? 'Тапсырыс берілді ✓' : 'Тапсырыс беру', u > 2.6); tapRing(c, u, 2.5, 200, 540);
    }));
    const mp = E.outC(seg(u, 3.6, 4.3));
    phone(ctx, lerp(1700, 540, mp), 1040, 500, lerp(0.3, 0.03, mp), (c, w, h) => ui(c, w, c => {
      c.fillStyle = '#2b2350'; c.fillRect(0, 0, 400, 1000); text(c, '18:40', 200, 200, font(700, 70), '#fff');
      if (u > 4.3) { const p = spring(u - 4.3, 1.5, 6); c.save(); c.translate(200, 360); c.scale(clamp(p, 0, 1.1), clamp(p, 0, 1.1)); fillRR(c, -180, -60, 360, 120, 26, 'rgba(255,255,255,0.96)'); c.drawImage(LOGO, -160, -40, 80, 80); text(c, 'Сізге сыйлық!', -64, -16, font(800, 26), C.ink, 'left'); text(c, 'Жеке промокод −10%', -64, 22, font(600, 20), C.ink2, 'left'); c.restore(); }
    }));
    burst(ctx, 540, 900, u - 4.4, 16, C.purple, 8, 300);
    headline(ctx, u, 0.2, len - 0.4, u < 3.8 ? ['Досына —', '*жеңілдік*'] : ['Мадинаға —', '*жеке промокод*'], { y: 300, hcolor: C.purple });
  },
  // my promo codes
  s6(ctx, u, len) {
    ctx.fillStyle = '#F4F1FA'; ctx.fillRect(0, 0, W, H);
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Менің промокодтарым', C.purple);
      [['Street Style', '−10% · MADINA-GIFT', '#7C5CFC'], ['Mode KZ', '−15% · AUTUMN15', '#FFA51F'], ['Urban Wear', '−5% · WELCOME', '#2F7DF6']].forEach(([n, s, col], i) => { const p = E.outBack(seg(uu, 0.3 + i * 0.25, 0.6 + i * 0.25)); if (p <= 0) return; c.save(); c.globalAlpha = clamp(p); c.translate((1 - clamp(p)) * 50, 0);
        row(c, 150 + i * 130, { title: n, sub: s, subc: col, h: 110, icon: (cc, x, y) => { fillRR(cc, x - 32, y - 32, 64, 64, 16, col); text(cc, '%', x, y + 2, font(900, 32), '#fff'); } }); c.restore(); });
    }, { x: 540, y: 1030 });
    headline(ctx, u, 0.2, len - 0.4, ['Промокодтар —', '*бір жерде*'], { y: 300, hcolor: C.purple });
  },
  // chain + friends
  s7(ctx, u, len) {
    if (u < 2.8) {
      const cam = { x: 540, y: 1000, z: lerp(1.2, 0.95, E.ioC(seg(u, 0, 2.6))), r: u * 0.02 - 0.03 };
      layer(ctx, cam, 1, c => {
        c.fillStyle = '#F4F1FA'; c.fillRect(-3000, -3000, 7000, 7000);
        const nodes = [[540, 1000, 'aru', 0], [300, 840, 'timur', 1], [800, 860, 'c1', 1], [540, 1260, 'c3', 1], [150, 660, 'c2', 2], [380, 600, 'c4', 2], [940, 660, 'madina', 2], [1000, 1080, 'c2', 2], [300, 1400, 'c1', 2], [780, 1430, 'timur', 2]];
        const par = [-1, 0, 0, 0, 1, 1, 2, 2, 3, 3], t0 = [0, 0.3, 1.2];
        nodes.forEach(([x, y, k, l], i) => { if (par[i] < 0) return; const [px, py] = nodes[par[i]]; const a = seg(u, t0[l] + (i % 4) * 0.08, t0[l] + 0.5 + (i % 4) * 0.08); if (a <= 0) return; c.strokeStyle = 'rgba(124,92,252,0.6)'; c.lineWidth = 5; c.setLineDash([14, 10]); c.lineDashOffset = -u * 40; c.beginPath(); c.moveTo(px, py); c.lineTo(lerp(px, x, a), lerp(py, y, a)); c.stroke(); c.setLineDash([]); });
        nodes.forEach(([x, y, k, l], i) => { const p = l === 0 ? 1 : spring(u - (t0[l] + 0.4 + (i % 4) * 0.08), 1.6, 6); if (p <= 0) return; c.save(); c.translate(x, y); c.scale(clamp(p, 0, 1.2), clamp(p, 0, 1.2)); face(c, 0, 0, [80, 58, 44][l], k); if (l === 1) pill(c, 0, 92, '−10%', { size: 24, pad: 12, bg: C.purple, shadow: false }); c.restore(); });
      });
      const g = ctx.createLinearGradient(0, 0, 0, 600); g.addColorStop(0, 'rgba(244,241,250,1)'); g.addColorStop(0.75, 'rgba(244,241,250,0.95)'); g.addColorStop(1, 'rgba(244,241,250,0)'); ctx.fillStyle = g; ctx.fillRect(0, 0, W, 600);
    } else {
      const v = u - 2.8; const fl = v > 0.6 ? Math.max(0, 1 - (v - 0.6) * 2.5) : 0;
      blurLayer(ctx, cam9(v, len - 2.8), 0.75, cafe2, 10);
      layer(ctx, cam9(v, len - 2.8), 1, c => { person(c, 'aru', { x: 290, y: FLOOR, s: 0.84, face: 'happy', armL: -2.6, armR: 0.3 }); person(c, 'madina', { x: 540, y: FLOOR + 10, s: 0.86, face: 'happy', armR: 2.5, armL: -2.5 }); person(c, 'timur', { x: 800, y: FLOOR, s: 0.86, dir: -1, face: 'happy', armL: -2.6, armR: 0.3 }); });
      if (fl > 0) { ctx.fillStyle = `rgba(255,255,255,${fl})`; ctx.fillRect(0, 0, W, H); }
    }
    headline(ctx, u, 0.2, len - 0.4, ['Жақсы дүкен туралы', '*достар айтады*'], { y: 300, hcolor: C.purple });
  },
};
const SCENE = story2({
  id: 'v9', beats: B9, tcol: C.red,
  hook: 'Аружан туған күніне сыйлық алды — размерін өзі таңдап',
  cues: {
    s1: [[3.4, 'pop', 0.7], [4.6, 'pop', 0.6]],
    s2: [[0.8, 'tap', 0.8], [1.2, 'chime', 0.6], [2.6, 'whoosh', 0.8]],
    s3: [[0.3, 'notif', 0.8], [0.9, 'pop', 0.6], [1.2, 'chime', 0.8], [2.3, 'tap', 0.7], [3.6, 'steps', 0.7], [5.0, 'bag', 0.7]],
    s4: [[0.9, 'tap', 0.8], [1.0, 'ding', 0.6], [2.6, 'tap', 0.7], [3.0, 'swish', 0.6]],
    s5: [[0.5, 'type', 0.6], [1.6, 'coin', 0.7], [2.5, 'tap', 0.8], [4.3, 'notif', 0.9], [4.5, 'chime', 0.7]],
    s6: [[0.3, 'pop', 0.5], [0.55, 'pop', 0.5], [0.8, 'pop', 0.5]],
    s7: [[0.2, 'whooshUp', 0.6], [0.6, 'pop', 0.4], [0.8, 'pop', 0.4], [1.5, 'pop', 0.3], [1.7, 'pop', 0.3], [3.4, 'tap', 0.8], [3.5, 'chime', 0.7]],
  },
});
