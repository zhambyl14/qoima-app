// shared scene pieces for both videos
'use strict';
const FLOOR = 1350;

function storeRoom(ctx, x0, x1, opt = {}) {
  // wall
  ctx.fillStyle = opt.wall || C.wall; ctx.fillRect(x0, -1400, x1 - x0, FLOOR + 1400);
  // wainscot stripe
  ctx.fillStyle = 'rgba(0,168,98,0.10)'; ctx.fillRect(x0, 1060, x1 - x0, 290);
  ctx.fillStyle = 'rgba(0,113,63,0.18)'; ctx.fillRect(x0, 1052, x1 - x0, 10);
  // floor
  const g = ctx.createLinearGradient(0, FLOOR, 0, FLOOR + 700);
  g.addColorStop(0, opt.floor || C.floor); g.addColorStop(1, '#c7b79d');
  ctx.fillStyle = g; ctx.fillRect(x0, FLOOR, x1 - x0, 1400);
  ctx.strokeStyle = 'rgba(0,0,0,0.05)'; ctx.lineWidth = 4;
  for (let x = Math.floor(x0 / 180) * 180; x < x1; x += 180) { ctx.beginPath(); ctx.moveTo(x, FLOOR); ctx.lineTo(x - 260, FLOOR + 700); ctx.stroke(); }
}
function warehouseRoom(ctx, x0, x1) {
  ctx.fillStyle = C.whWall; ctx.fillRect(x0, -1400, x1 - x0, FLOOR + 1400);
  ctx.fillStyle = 'rgba(0,0,0,0.05)';
  for (let x = x0; x < x1; x += 120) ctx.fillRect(x, -1400, 6, FLOOR + 1400);
  ctx.fillStyle = C.whFloor; ctx.fillRect(x0, FLOOR, x1 - x0, 1400);
  ctx.fillStyle = '#FFD23F'; for (let x = x0 + 40; x < x1; x += 160) ctx.fillRect(x, FLOOR + 90, 80, 14);
}
function lamp(ctx, x, y, on = 1) {
  ctx.strokeStyle = '#555'; ctx.lineWidth = 4; ctx.beginPath(); ctx.moveTo(x, y - 400); ctx.lineTo(x, y); ctx.stroke();
  ctx.fillStyle = '#2b2f3a'; ctx.beginPath(); ctx.moveTo(x - 60, y + 40); ctx.lineTo(x - 24, y); ctx.lineTo(x + 24, y); ctx.lineTo(x + 60, y + 40); ctx.fill();
  if (on) { const g = ctx.createRadialGradient(x, y + 40, 10, x, y + 300, 420); g.addColorStop(0, 'rgba(255,230,170,0.35)'); g.addColorStop(1, 'rgba(255,230,170,0)'); ctx.fillStyle = g; ctx.beginPath(); ctx.moveTo(x - 60, y + 40); ctx.lineTo(x + 60, y + 40); ctx.lineTo(x + 380, y + 900); ctx.lineTo(x - 380, y + 900); ctx.fill(); }
}
function plant(ctx, x, y, s = 1) {
  ctx.save(); ctx.translate(x, y); ctx.scale(s, s);
  ctx.fillStyle = '#2f8f5b';
  for (let i = 0; i < 7; i++) { ctx.save(); ctx.rotate(-1.1 + i * 0.37); ctx.beginPath(); ctx.ellipse(0, -150, 34, 140, 0, 0, 7); ctx.fill(); ctx.restore(); }
  fillRR(ctx, -70, -60, 140, 120, 18, '#e9e2d6', '#cdbfa8', 4);
  ctx.restore();
}
// screen-space wipe band. p: 0..1 (0.5 = fully covered)
function wipe(ctx, p, col = C.green, ang = -0.35, col2) {
  if (p <= 0 || p >= 1) return;
  ctx.save(); ctx.translate(W / 2, H / 2); ctx.rotate(ang);
  const span = 3400, w = 2600;
  const x = lerp(-span, span, E.ioC(p));
  ctx.fillStyle = col; ctx.fillRect(x - w / 2, -2200, w, 4400);
  if (col2) { ctx.fillStyle = col2; ctx.fillRect(x - w / 2 - 120, -2200, 120, 4400); ctx.fillRect(x + w / 2, -2200, 120, 4400); }
  ctx.restore();
}
function grade(ctx, warm = 0) {
  if (warm <= 0) return;
  ctx.save(); ctx.globalCompositeOperation = 'saturation'; ctx.fillStyle = `rgba(128,128,128,${0.45 * warm})`; ctx.fillRect(0, 0, W, H); ctx.restore();
  ctx.save(); ctx.globalAlpha = 0.08 * warm; ctx.fillStyle = '#7a2f2f'; ctx.fillRect(0, 0, W, H); ctx.restore();
}
function endCard(ctx, u, cues) {
  // u: local time
  const g = ctx.createLinearGradient(0, 0, 0, H); g.addColorStop(0, '#00B56A'); g.addColorStop(1, C.greenDeep);
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  const settle = E.outC(seg(u, 0, 2.2));
  // drifting sneaker pattern (depth)
  for (let i = 0; i < 14; i++) {
    const R = rng(i + 40); const d = 0.3 + R() * 0.7;
    const x = (R() * 1400 - 160) + Math.sin(u * 0.6 + i) * 18 * d - settle * 60 * d;
    const y = (R() * 2100 - 90) - u * 22 * d;
    ctx.save(); ctx.globalAlpha = 0.10 * d; ctx.translate(x, y); ctx.rotate(R() * 0.6 - 0.3);
    const s = 120 + d * 160; ctx.drawImage(LOGOW, -s / 2, -s / 2, s, s); ctx.restore();
  }
  // logo tile
  const ls = spring(u - 0.15, 1.3, 5);
  ctx.save(); ctx.translate(W / 2, 700); ctx.scale(ls, ls); ctx.rotate((1 - clamp(ls)) * -0.4);
  shadowOn(ctx, 70, 30, 0.35); fillRR(ctx, -170, -170, 340, 340, 80, '#fff'); shadowOff(ctx);
  ctx.save(); rr(ctx, -150, -150, 300, 300, 66); ctx.clip(); ctx.drawImage(LOGO, -150, -150, 300, 300); ctx.restore();
  ctx.restore();
  // wordmark
  const wm = spring(u - 0.45, 1.4, 6);
  ctx.save(); ctx.globalAlpha = clamp((u - 0.45) * 5); ctx.translate(W / 2, 1000 + (1 - wm) * 80);
  text(ctx, 'Qoima', 0, 0, font(900, 150), '#fff'); ctx.restore();
  headline(ctx, u, 0.85, 99, ['*Qoima-ны* тегін', 'қолданып көріңіз!'], { y: 1230, size: 84, color: '#fff', hcolor: '#fff', htext: C.greenDeep, rot: 0.1 });
  // underline sparkle
  const sp = seg(u, 1.6, 2.3);
  if (sp > 0 && sp < 1) burst(ctx, W / 2 + 330, 1200, sp * 1.1, 10, '#fff', 3, 160);
}

// ── story videos: hook title + end card with stores ───────────────────────
// hook: large kinetic title over a dimmed frame, first ~3 s
function hookTitle(ctx, u, text, t1 = 3.0) {
  text = L(text);
  if (u > t1 + 0.5) return;
  const a = E.outC(seg(u, 0, 0.25)) * (1 - E.inC(seg(u, t1, t1 + 0.45)));
  ctx.save(); ctx.globalAlpha = 0.55 * a;
  const g = ctx.createLinearGradient(0, 0, 0, 900); g.addColorStop(0, 'rgba(11,21,18,0.95)'); g.addColorStop(1, 'rgba(11,21,18,0)');
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, 900); ctx.restore();
  ctx.save(); ctx.globalAlpha = a;
  ctx.font = font(900, 84);
  // last line highlighted as a block
  const ls = wrap(ctx, text, 900);
  const hl = ls.map((l, i) => i === ls.length - 1 ? l.split(' ').map(w => '*' + w + '*').join(' ') : l);
  headline(ctx, u, 0.05, t1, hl, { y: 300, size: 84, color: '#fff', hcolor: C.green, htext: '#fff', stagger: 0.06 });
  ctx.restore();
}
function badge(ctx, x, y, label, icon) {
  ctx.save(); ctx.translate(x, y);
  shadowOn(ctx, 24, 10, 0.25); fillRR(ctx, -190, -56, 380, 112, 28, C.ink); shadowOff(ctx);
  // icon
  ctx.save(); ctx.translate(-130, 0);
  if (icon === 'play') { ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.moveTo(-22, -28); ctx.lineTo(28, 0); ctx.lineTo(-22, 28); ctx.closePath(); ctx.fill(); ctx.fillStyle = C.green; ctx.beginPath(); ctx.moveTo(-22, -28); ctx.lineTo(4, 0); ctx.lineTo(-22, 28); ctx.closePath(); ctx.fill(); }
  else { circle(ctx, 0, 0, 30, '#fff'); text(ctx, 'A', 0, 2, font(900, 38), C.ink); }
  ctx.restore();
  text(ctx, label, -80, 2, font(800, 40), '#fff', 'left');
  ctx.restore();
}
function storyEnd(ctx, u) {
  const g = ctx.createLinearGradient(0, 0, 0, H); g.addColorStop(0, '#00B56A'); g.addColorStop(1, C.greenDeep);
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  for (let i = 0; i < 12; i++) {
    const R = rng(i + 140); const d = 0.3 + R() * 0.7;
    const x = R() * 1400 - 160 + Math.sin(u * 0.6 + i) * 18 * d, y = R() * 2100 - 90 - u * 24 * d;
    ctx.save(); ctx.globalAlpha = 0.1 * d; ctx.translate(x, y); ctx.rotate(R() * 0.6 - 0.3);
    const s = 120 + d * 160; ctx.drawImage(LOGOW, -s / 2, -s / 2, s, s); ctx.restore();
  }
  const ls = spring(u - 0.1, 1.3, 5);
  ctx.save(); ctx.translate(W / 2, 600); ctx.scale(ls, ls); ctx.rotate((1 - clamp(ls)) * -0.4);
  shadowOn(ctx, 70, 30, 0.35); fillRR(ctx, -150, -150, 300, 300, 70, '#fff'); shadowOff(ctx);
  ctx.save(); rr(ctx, -132, -132, 264, 264, 58); ctx.clip(); ctx.drawImage(LOGO, -132, -132, 264, 264); ctx.restore(); ctx.restore();
  const wm = spring(u - 0.4, 1.4, 6);
  ctx.save(); ctx.globalAlpha = clamp((u - 0.4) * 5); ctx.translate(W / 2, 880 + (1 - wm) * 80);
  ctx.font = font(900, 140); ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillStyle = '#fff'; ctx.fillText('Qoima.kz', 0, 0); ctx.restore();
  headline(ctx, u, 0.75, 99, [T('*Тегін* қолданыңыз', 'Пользуйтесь *бесплатно*')], { y: 1060, size: 80, color: '#fff', hcolor: '#fff', htext: C.greenDeep, rot: 0.08 });
  const b1 = E.outBack(seg(u, 1.2, 1.55)), b2 = E.outBack(seg(u, 1.35, 1.7));
  ctx.save(); ctx.translate(W / 2, 1270); ctx.scale(b1, b1); badge(ctx, 0, 0, 'Play Market', 'play'); ctx.restore();
  ctx.save(); ctx.translate(W / 2, 1410); ctx.scale(b2, b2); badge(ctx, 0, 0, 'App Store', 'app'); ctx.restore();
  const sp = seg(u, 1.7, 2.4); if (sp > 0 && sp < 1) burst(ctx, W / 2 + 300, 1060, sp * 1.1, 10, '#fff', 3, 160);
}
// generic master for story videos
function storyScene(def) {
  const PFX = LANG === 'ru' ? 'ru_' : '';
  const vo = def.vo.map(([k, t]) => { const r = STORYVO[PFX + def.id + '_' + k]; return { key: PFX + def.id + '_' + k, t, dur: r.dur, text: r.text }; });
  const caps = vo.flatMap(v => chunkVO(v.text.replace(/Койма/g, 'Койма').replace(/Қойма/g, 'Qoima'), v.t, v.dur));
  return {
    dur: def.dur, sub: 3, cues: def.cues, vo: vo.map(v => ({ key: v.key, t: v.t })), music: def.music,
    draw(ctx, t) {
      ctx.save();
      for (const [a, b, fn] of def.tl) { if (t >= a && t < b) { fn(ctx, t - a); break; } }
      if (t >= def.tl[def.tl.length - 1][1]) def.tl[def.tl.length - 1][2](ctx, t - def.tl[def.tl.length - 1][0]);
      if (def.hook) hookTitle(ctx, t, def.hook);
      captions(ctx, t, caps, { y: 1560 });
      ctx.restore();
    }
  };
}
// avatar face in a circle (shared)
function face(c, x, y, r, k) {
  const P = PEOPLE[k]; circle(c, x, y, r + 6, '#fff'); circle(c, x, y, r, P.body);
  c.save(); c.beginPath(); c.arc(x, y, r, 0, 7); c.clip(); c.translate(x, y + r * 0.02); c.scale(r / 98, r / 98);
  head(c, k, P, 68, { face: 'smile' }); c.restore();
}
