// LONG 2 — «Мадина диваннан тұрмады» (клиентке)
'use strict';
const cam8 = (u, len, o = {}) => ({ x: (o.x || 540) + (o.dx || 12) * u, y: 990, z: (o.z || 1.03) + 0.016 * u, r: lerp(-0.015, 0.015, seg(u, 0, len)) });
const SOFA = (ctx, u, len, face = 'smile', o = {}) => blurLayer(ctx, cam8(u, len), 1, c => { homeBg(c); person(c, 'madina', { x: o.x || 760, y: FLOOR - 40, s: 0.85, face, hold: 'phone', armR: 1.15, armL: o.armL === undefined ? -0.3 : o.armL, blink: (u % 2.9) < 0.1 }); }, o.blur === undefined ? 6 : o.blur);

const B8 = {
  // hook + AI assistant
  s1(ctx, u, len) {
    if (u < 3.2) { SOFA(ctx, u, len, 'neutral', { x: 540, blur: 0 }); return; }
    const v = u - 3.2;
    SOFA(ctx, v, len - 3.2, 'smile');
    bigPhone(ctx, v, (c, uu) => {
      appBar(c, '✨ AI-көмекші', C.purple);
      c.fillStyle = '#F4F1FA'; c.fillRect(0, 120, 400, 900);
      const msg = 'Күзге ақ кроссовка керек, 40 000 ₸ дейін';
      const n = Math.floor(clamp(seg(uu, 0.3, 2.2)) * msg.length);
      let y = 150;
      if (n > 0) y += chatB(c, y, msg.slice(0, n), true, { mec: C.purple }) + 16;
      if (uu > 2.4 && uu < 3.0) [0, 1, 2].forEach(i => circle(c, 44 + i * 22, y + 24 + Math.sin(uu * 12 + i) * 4, 8, '#bbb'));
      if (uu > 3.0) { y += chatB(c, y, 'Міне, сізге 3 нұсқа:', false) + 14;
        [['#ffffff', '34 900 ₸', '4.9'], [C.green, '38 000 ₸', '4.8'], ['#e9e3d6', '29 500 ₸', '4.7']].forEach(([col, pr, r], i) => { const p = E.outBack(seg(uu, 3.2 + i * 0.25, 3.5 + i * 0.25)); if (p <= 0) return;
          c.save(); c.translate(20 + i * 124, y); c.scale(clamp(p), clamp(p)); appCard(c, 0, 0, 112, 190); fillRR(c, 8, 8, 96, 90, 12, '#EEF4F1'); sneaker(c, 14, 84, 0.95, col); text(c, pr, 56, 124, font(800, 18), C.ink); text(c, '★ ' + r, 56, 156, font(700, 18), C.amber); c.restore(); }); }
    }, { x: 380, y: 1040, w: 500, rot: -0.04 });
    headline(ctx, v, 0.2, len - 3.6, ['*AI-көмекші*', 'таңдап береді'], { y: 300, hcolor: C.purple });
  },
  // reviews + question
  s2(ctx, u, len) {
    SOFA(ctx, u, len, 'smile', { blur: 8 });
    bigPhone(ctx, u, (c, uu) => {
      const sc = E.ioC(seg(uu, 2.6, 3.3)) * 300;
      c.save(); c.translate(0, -sc);
      appBar(c, 'Тауар'); fillRR(c, 20, 140, 360, 220, 18, '#EEF4F1'); sneaker(c, 80, 320, 2.1, '#fff');
      text(c, 'Ақ кроссовка · 34 900 ₸', 24, 395, font(800, 24), C.ink, 'left');
      for (let i = 0; i < 5; i++) star(c, 40 + i * 40, 440, 16, i < 5 ? C.amber : C.line); text(c, '4.9 · 128 пікір', 236, 442, font(700, 20), C.ink2, 'left');
      [['c1', 'Өте жеңіл, күні бойы кидім'], ['timur', 'Размері дәл келді'], ['aru', 'Сапасы керемет!']].forEach(([k, s], i) => { const p = E.outC(seg(uu, 0.5 + i * 0.4, 0.85 + i * 0.4)); if (p <= 0) return; c.save(); c.globalAlpha = p; row(c, 470 + i * 104, { title: s, sub: '★★★★★', subc: C.amber, icon: avatarIcon(k), h: 92 }); c.restore(); });
      text(c, 'Сұрақтар', 24, 820, font(800, 24), C.ink2, 'left');
      if (uu > 3.2) chatB(c, 850, '38 размер стандарт па?', true, { mec: C.blue });
      if (uu > 4.2) { chatB(c, 920, 'Иә, стандарт. 38 бар ✓', false); c.drawImage(LOGO, 340, 922, 40, 40); }
      c.restore();
    }, { x: 380, y: 1040, w: 500, rot: -0.04 });
    headline(ctx, u, 0.2, len - 0.4, ['Пікірлер ·', '*дүкенге сұрақ*'], { y: 300, hcolor: C.blue });
  },
  // try-on
  s3(ctx, u, len) {
    ctx.fillStyle = '#F3EEFF'; ctx.fillRect(0, 0, W, H);
    for (let i = 0; i < 16; i++) { const R = rng(i + 9); const d = 0.4 + R() * 0.6; star(ctx, R() * W, ((R() * H - u * 40 * d) % H + H) % H, 10 + 18 * d, `rgba(124,92,252,${0.08 + 0.12 * d})`); }
    ctx.save(); ctx.translate(W / 2, 1040); ctx.scale(1 + u * 0.01, 1 + u * 0.01);
    phone(ctx, 0, 0, 500, 0, (c, w, h) => ui(c, w, c => {
      appBar(c, 'Киіп көру', C.purple);
      const rev = E.ioC(seg(u, 1.0, 2.8));
      c.save(); c.translate(200, 460); c.scale(0.44, 0.44); footPhoto(c, 0, 0, 720, 900, rev); c.restore();
      if (u > 2.9) pill(c, 200, 760, 'Дайын ✓', { size: 30, bg: C.green, scale: E.outBack(seg(u, 2.9, 3.2)) });
    }));
    ctx.restore();
    burst(ctx, W / 2, 1000, u - 2.9, 18, C.purple, 4, 380);
    headline(ctx, u, 0.2, len - 0.4, ['Суретпен', '*киіп көру*'], { y: 300, hcolor: C.purple });
  },
  // fitting: two sizes
  s4(ctx, u, len) {
    SOFA(ctx, u, len, 'happy', { blur: 8 });
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Тапсырыс');
      row(c, 140, { title: 'Ақ кроссовка', sub: '34 900 ₸', icon: sneakIcon('#fff'), h: 100 });
      text(c, 'Алу тәсілі', 24, 290, font(800, 22), C.ink2, 'left');
      row(c, 310, { title: '🚚 Курьер', sub: 'Үйге жеткізу', h: 90, hl: uu > 0.8 });
      row(c, 412, { title: '👟 Өлшеп көру', sub: 'Екі размер әкеледі', h: 90, hl: uu > 1.6, hlc: C.purple });
      tapRing(c, uu, 0.8, 200, 355); tapRing(c, uu, 1.6, 200, 457, C.purple);
      if (uu > 1.9) { text(c, 'Размер', 24, 560, font(800, 22), C.ink2, 'left'); ['37', '38', '39', '40'].forEach((s, i) => { const on = (s === '38' && uu > 2.3) || (s === '39' && uu > 2.8); fillRR(c, 24 + i * 90, 585, 76, 66, 16, on ? C.purple : '#fff', on ? null : C.line, 2); text(c, s, 62 + i * 90, 619, font(800, 26), on ? '#fff' : C.ink); }); tapRing(c, uu, 2.3, 152, 618, C.purple); tapRing(c, uu, 2.8, 242, 618, C.purple);
        if (uu > 2.9) text(c, 'негізгі 38 + қосалқы 39', 200, 685, font(700, 20), C.purple); }
      if (uu > 3.5) { btn(c, 730, uu > 4.0 ? 'Тапсырыс берілді ✓' : 'Тапсырыс беру', uu > 4.0); tapRing(c, uu, 3.9, 200, 770); }
    }, { x: 380, y: 1040, w: 500, rot: -0.04 });
    headline(ctx, u, 0.2, len - 0.4, ['*Өлшеп көру*:', 'екі размер әкеледі'], { y: 300, hcolor: C.purple });
  },
  // courier with two boxes, keep 38, return 39
  s5(ctx, u, len) {
    layer(ctx, cam8(u, len, { x: 520, dx: 8 }), 1, c => {
      frontDoor(c, 760, 1);
      const w = E.ioQ(seg(u, 0.1, 1.4)), back = E.inQ(seg(u, 5.2, len));
      const cx = lerp(-200, 330, w) - back * 700;
      person(c, 'courier', { x: cx, y: FLOOR, s: 0.88, dir: back > 0 ? -1 : 1, walk: u * 11, moving: (w > 0 && w < 1) || back > 0, face: 'smile', hold: u < 2.0 || u > 4.4 ? 'box' : null, boxLabel: u < 2.0 ? '38·39' : '39', armR: u < 2.0 || u > 4.4 ? 1.3 : 0.3, armL: u < 2.0 || u > 4.4 ? -1.2 : -0.2 });
      const tryOn = u > 2.4 && u < 4.4;
      person(c, 'madina', { x: 700, y: FLOOR, s: 0.86, dir: -1, face: u > 3.6 ? 'happy' : 'smile', hold: u > 4.4 ? 'box' : null, boxLabel: '38', armR: u > 4.4 ? 1.3 : 0.3, armL: u > 4.4 ? -1.2 : -0.2, bob: tryOn ? Math.abs(Math.sin(u * 6)) * -10 : 0 });
      if (u > 2.0 && u < 4.6) { deliveryBox(c, 520, FLOOR, 0.8, '38'); deliveryBox(c, 400, FLOOR, 0.8, '39'); }
      if (tryOn) { sneaker(c, 640, FLOOR + 4, 0.8, '#fff'); }
    });
    if (u > 3.6 && u < 5.4) { const p = E.outBack(seg(u, 3.6, 3.9)); ctx.save(); ctx.translate(760, 600); ctx.scale(p, p); bubble(ctx, 0, 0, '38 дәл келді! 😍', { size: 40, tail: -40 }); ctx.restore(); }
    if (u > 4.6) { const p = E.outBack(seg(u, 4.6, 4.9)); ctx.save(); ctx.translate(320, 760); ctx.scale(p, p); pill(ctx, 0, 0, '39 → дүкенге қайтады', { size: 30, bg: C.ink }); ctx.restore(); }
    headline(ctx, u, 0.2, len - 0.4, ['Керегін алып қаласыз,', '*қалғанын курьер әкетеді*'], { y: 300 });
  },
  // order timeline
  s6(ctx, u, len) {
    SOFA(ctx, u, len, 'happy', { blur: 9 });
    bigPhone(ctx, u, (c, uu) => {
      appBar(c, 'Тапсырыс #2481');
      ['Қабылданды', 'Жиналды', 'Курьерде', 'Жеткізілді'].forEach((s, i) => { const on = uu > 0.4 + i * 0.6; const y = 190 + i * 150;
        if (i > 0) { c.fillStyle = on ? C.green : C.line; c.fillRect(56, y - 120, 8, 120); }
        circle(c, 60, y, 26, on ? C.green : '#fff', on ? null : C.line, 4); if (on) check(c, 60, y, 26, 1);
        text(c, s, 110, y - 10, font(800, 28), on ? C.ink : '#aaa', 'left'); text(c, ['10:02', '10:40', '11:15', '12:05'][i], 110, y + 26, font(600, 22), C.ink2, 'left'); });
    }, { x: 380, y: 1040, w: 500, rot: -0.04 });
    headline(ctx, u, 0.2, len - 0.4, ['Әр қадам —', '*телефонда*'], { y: 300 });
  },
  // return request + courier pickup
  s7(ctx, u, len) {
    if (u < 3.3) {
      SOFA(ctx, u, len, 'neutral', { blur: 8 });
      bigPhone(ctx, u, (c, uu) => {
        appBar(c, 'Қайтару');
        row(c, 140, { title: 'Ақ кроссовка · 38', sub: 'Қайтаруға болады · 14 күн', subc: C.greenDeep, icon: sneakIcon('#fff'), h: 100 });
        text(c, 'Себебі', 24, 290, font(800, 22), C.ink2, 'left');
        ['Размер', 'Түсі', 'Ұнамады'].forEach((s, i) => { const on = i === 1 && uu > 0.9; fillRR(c, 24 + i * 120, 310, 108, 60, 30, on ? C.ink : '#fff', on ? null : C.line, 2); text(c, s, 78 + i * 120, 341, font(700, 20), on ? '#fff' : C.ink); });
        tapRing(c, uu, 0.9, 198, 340, C.ink);
        row(c, 400, { title: '🚚 Курьер шақыру', sub: 'Үйден алып кетеді', h: 90, hl: uu > 1.6 }); tapRing(c, uu, 1.6, 200, 445);
        btn(c, 520, uu > 2.4 ? 'Өтініш жіберілді ✓' : 'Жіберу', uu > 2.4); tapRing(c, uu, 2.3, 200, 560);
      }, { x: 380, y: 1040, w: 500, rot: -0.04 });
    } else {
      const v = u - 3.3;
      layer(ctx, cam8(v, len - 3.3, { x: 520 }), 1, c => {
        frontDoor(c, 760, 1);
        const w = E.ioQ(seg(v, 0, 1.0)), back = E.inQ(seg(v, 1.6, len - 3.3));
        person(c, 'courier', { x: lerp(-200, 420, w) - back * 800, y: FLOOR, s: 0.88, dir: back > 0 ? -1 : 1, walk: v * 11, moving: (w > 0 && w < 1) || back > 0, face: 'smile', hold: v > 1.2 ? 'box' : null, boxLabel: '38', armR: v > 1.2 ? 1.3 : 0.3, armL: v > 1.2 ? -1.2 : -0.2 });
        person(c, 'madina', { x: 720, y: FLOOR, s: 0.86, dir: -1, face: 'happy', hold: v < 1.2 ? 'box' : null, boxLabel: '38', armR: v < 1.2 ? 1.3 : 0.4, armL: v < 1.2 ? -1.2 : -0.2 });
      });
    }
    headline(ctx, u, 0.2, len - 0.4, ['Қайтару да —', '*үйден*'], { y: 300 });
  },
};
const SCENE = story2({
  id: 'v8', beats: B8, tcol: C.purple,
  hook: 'Мадина диваннан тұрмай таңдады, киіп көрді, сатып алды',
  cues: {
    s1: [[3.5, 'type', 0.6], [4.5, 'type', 0.5], [5.6, 'pop', 0.5], [6.2, 'ding', 0.6], [6.4, 'pop', 0.5], [6.65, 'pop', 0.5], [6.9, 'pop', 0.5]],
    s2: [[0.5, 'pop', 0.4], [0.9, 'pop', 0.4], [1.3, 'pop', 0.4], [3.2, 'pop', 0.7], [4.2, 'notif', 0.8]],
    s3: [[0.3, 'tap', 0.7], [1.0, 'focus', 0.6], [2.9, 'chime', 0.9]],
    s4: [[0.8, 'tap', 0.7], [1.6, 'tap', 0.7], [2.3, 'tap', 0.6], [2.8, 'tap', 0.6], [3.9, 'tap', 0.8], [4.1, 'ding', 0.7]],
    s5: [[0.1, 'steps', 0.8], [2.0, 'thud', 0.6], [2.2, 'bag', 0.6], [3.6, 'pop', 0.7], [4.6, 'pop', 0.6], [5.3, 'steps', 0.6]],
    s6: [[0.4, 'tick', 0.6], [1.0, 'tick', 0.6], [1.6, 'tick', 0.6], [2.2, 'ding', 0.8]],
    s7: [[0.9, 'tap', 0.6], [1.6, 'tap', 0.6], [2.3, 'tap', 0.8], [2.5, 'ding', 0.6], [3.3, 'steps', 0.7], [4.5, 'bag', 0.6]],
  },
});
