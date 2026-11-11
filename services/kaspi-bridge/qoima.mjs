// QOIMA multi-merchant wrapper around kaspi-pos-automation.
// Only the Supabase Edge Function `kaspi` talks to these endpoints; Kaspi tokens never leave this service.
//
// Every shop owner = merchant (Qoima owner uuid). Each merchant has its own Kaspi "device" identity and cashier
// session under DATA_DIR/merchants/<uuid>/ (session.json is AES-256-GCM encrypted with TOKEN_SECRET_KEY).
//
//   GET  /q/m/:mid/session[?check=1]             -> { loggedIn, state, phoneMasked, orgName, ... }
//   POST /q/m/:mid/login/start  { phone }        -> SMS code goes to the cashier number
//   POST /q/m/:mid/login/verify { code }         -> session saved
//   POST /q/m/:mid/logout
//   POST /q/m/:mid/payments { paymentId, amountKzt } -> { operationId, payUrl, qrUrl, expiresAt, amount }
//   GET  /q/m/:mid/payments/:operationId         -> stored status
//
// Every /q/* call needs `Authorization: Bearer <KASPI_BRIDGE_TOKEN>`. Never log codes, tokens or secrets.
// Final payment events are POSTed to WEBHOOK_URL (signed, see src/webhookStore.js + src/polling.js) with
// { event, operationId, orderId: <paymentId>, merchantId, status, amount }.

import { Router } from 'express';
import fs from 'node:fs';
import path from 'node:path';
import { createHash, timingSafeEqual } from 'node:crypto';
import { DATA_DIR, loadOrCreateIdentity } from './src/config.js';
import { encryptSecret, decryptSecret } from './src/crypto.js';
import { normalizePhone } from './src/helpers.js';
import { initHandler, sendPhoneHandler, verifyOtpHandler } from './src/routes/auth.js';
import { createQrHandler } from './src/routes/qr.js';
import { checkSessionHandler } from './src/routes/session.js';
import { annotatePayment, getTrackedPayments, onPaymentEvent } from './src/polling.js';
import { runAsTenant, setTenantResolver } from './src/tenant.js';

const MERCHANTS_DIR = path.join(DATA_DIR, 'merchants');
const PAYMENTS_FILE = path.join(DATA_DIR, 'qoima-payments.json');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const MAX_QR_PER_PAYMENT_HOUR = 6;
const PENDING_LOGIN_TTL_MS = 10 * 60e3;
const KEEP_PAYMENTS_MS = 14 * 24 * 3600e3;
const LOGIN_WINDOW_MS = 15 * 60e3;
const LOGIN_PER_MERCHANT = 5;
const LOGIN_GLOBAL = 40;

const log = (...a) => console.log(new Date().toISOString(), '[qoima]', ...a);
export const maskPhone = (p) => (p && p.length >= 6 ? `+7 ${p.slice(0, 3)} *** ** ${p.slice(-2)}` : null);
const short = (id) => String(id).slice(0, 8);

// ---------------------------------------------------------------- files (atomic writes)
const writeJson = (file, value) => {
  const tmp = `${file}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(value), { mode: 0o600 });
  fs.renameSync(tmp, file);
};
const readJson = (file, fallback) => {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (e) {
    if (e.code !== 'ENOENT') log('cannot read', path.basename(file), e.message);
    return fallback;
  }
};

// ---------------------------------------------------------------- merchants
// merchant = { id, dir, device, ecKeyPair, session, pending, loginStarts[], busy }
// `device`, `ecKeyPair` and `dir` make the object usable as the tenant of src/tenant.js.
const merchants = new Map();

const loadSession = (dir) => {
  const raw = readJson(path.join(dir, 'session.json'), null);
  if (!raw?.enc) return null;
  try {
    return JSON.parse(decryptSecret(raw.enc).toString('utf8'));
  } catch {
    log('session.json cannot be decrypted (TOKEN_SECRET_KEY changed?) — cashier must log in again');
    return null;
  }
};

const getMerchant = (id, create) => {
  const mid = String(id).toLowerCase();
  if (!UUID.test(mid)) return null;
  let m = merchants.get(mid);
  if (m) return m;
  const dir = path.join(MERCHANTS_DIR, mid);
  if (!create && !fs.existsSync(dir)) return null;
  const identity = loadOrCreateIdentity(dir);
  m = { id: mid, dir, ...identity, session: loadSession(dir), pending: null, loginStarts: [], busy: false };
  merchants.set(mid, m);
  return m;
};

const saveSession = (m, s) => {
  m.session = s;
  const file = path.join(m.dir, 'session.json');
  if (!s) {
    fs.rmSync(file, { force: true });
    return;
  }
  writeJson(file, { enc: encryptSecret(Buffer.from(JSON.stringify(s), 'utf8')) });
};

const markExpired = (m, reason) => {
  if (!m?.session || m.session.state === 'expired') return;
  log(`cashier session of ${short(m.id)} expired:`, String(reason || '').slice(0, 120));
  saveSession(m, { ...m.session, state: 'expired', expiredReason: String(reason || 'SessionExpired').slice(0, 200) });
};

const publicSession = (m) => {
  const s = m?.session;
  return s
    ? {
        loggedIn: s.state === 'active',
        state: s.state,
        phoneMasked: maskPhone(s.phone),
        orgName: s.orgName ?? null,
        loggedInAt: s.loggedInAt,
        profileMissing: s.profileId == null,
        expiredReason: s.state === 'expired' ? s.expiredReason : null,
      }
    : { loggedIn: false, state: 'none', phoneMasked: null, orgName: null };
};

// ---------------------------------------------------------------- payments store (operationId -> payment)
let payments = {};
const savePayments = () => {
  const cutoff = Date.now() - KEEP_PAYMENTS_MS;
  for (const [id, p] of Object.entries(payments)) if (p.createdAt < cutoff) delete payments[id];
  writeJson(PAYMENTS_FILE, payments);
};

// ---------------------------------------------------------------- call an upstream express handler in-process
const call = (handler, req) =>
  new Promise((resolve, reject) => {
    let status = 200;
    const res = {
      status(c) {
        status = c;
        return res;
      },
      json(body) {
        resolve({ status, body });
        return res;
      },
    };
    Promise.resolve(handler({ headers: {}, query: {}, ...req }, res)).catch(reject);
  });

// ---------------------------------------------------------------- auth
const bearerGuard = (token) => {
  const expected = createHash('sha256').update(token).digest();
  return (req, res, next) => {
    const m = /^Bearer\s+(.+)$/i.exec(req.get('authorization') || '');
    const given = createHash('sha256').update(m ? m[1].trim() : '').digest();
    if (!m || !timingSafeEqual(given, expected)) return res.status(401).json({ error: 'UNAUTHORIZED' });
    next();
  };
};

const wrap = (fn) => (req, res) =>
  fn(req, res).catch((e) => {
    log('error:', e?.message?.slice(0, 160));
    if (!res.headersSent) res.status(502).json({ error: 'KASPI_UNAVAILABLE' });
  });

// ---------------------------------------------------------------- router
export function createQoimaRouter({ token }) {
  fs.mkdirSync(MERCHANTS_DIR, { recursive: true, mode: 0o700 });
  payments = readJson(PAYMENTS_FILE, {});
  setTenantResolver((id) => getMerchant(id, false));

  let restored = 0;
  for (const name of fs.readdirSync(MERCHANTS_DIR)) if (getMerchant(name, false)?.session) restored++;
  if (restored) log(`restored ${restored} merchant session(s)`);

  onPaymentEvent((event, payload) => {
    const p = payments[payload.operationId];
    if (p) {
      payload.orderId = p.paymentId;
      payload.merchantId = p.merchantId;
      // Kaspi status responses carry no usable amount (0 / missing): use the amount the QR was created for.
      if (!(Number(payload.amount) > 0)) payload.amount = p.amount;
      p.status = payload.status;
      p.event = event;
      p.updatedAt = Date.now();
      savePayments();
    }
    if (payload.status === 'SessionExpired') markExpired(getMerchant(payload.merchantId, false), payload.statusDesc);
  });

  const globalLoginStarts = [];

  const r = Router();
  r.use(bearerGuard(token));

  r.param('mid', (req, res, next, mid) => {
    const id = String(mid).toLowerCase();
    if (!UUID.test(id)) return res.status(400).json({ error: 'BAD_MERCHANT' });
    req.merchantId = id;
    next();
  });

  r.get(
    '/m/:mid/session',
    wrap(async (req, res) => {
      const m = getMerchant(req.merchantId, false);
      if (req.query.check === '1' && m?.session?.state === 'active') {
        const s = m.session;
        const out = await runAsTenant(m, () =>
          call(checkSessionHandler, {
            headers: {
              'x-token-sn': s.tokenSN,
              'x-profile-id': s.profileId != null ? String(s.profileId) : '',
              'x-vtoken-secret': s.vtokenSecret,
            },
          }),
        );
        if (out.status === 401) markExpired(m, out.body?.error || 'Session rejected by Kaspi');
        return res.json({ ...publicSession(m), checked: out.status === 200 || out.status === 401 });
      }
      res.json(publicSession(m));
    }),
  );

  r.post(
    '/m/:mid/login/start',
    wrap(async (req, res) => {
      const phone = normalizePhone(req.body?.phone);
      if (!/^7\d{9}$/.test(phone)) return res.status(400).json({ error: 'BAD_PHONE' });

      const now = Date.now();
      while (globalLoginStarts.length && now - globalLoginStarts[0] > LOGIN_WINDOW_MS) globalLoginStarts.shift();
      if (globalLoginStarts.length >= LOGIN_GLOBAL) return res.status(429).json({ error: 'TOO_MANY_ATTEMPTS' });

      const m = getMerchant(req.merchantId, true);
      while (m.loginStarts.length && now - m.loginStarts[0] > LOGIN_WINDOW_MS) m.loginStarts.shift();
      if (m.loginStarts.length >= LOGIN_PER_MERCHANT) return res.status(429).json({ error: 'TOO_MANY_ATTEMPTS' });
      if (m.busy) return res.status(409).json({ error: 'BUSY' });
      m.loginStarts.push(now);
      globalLoginStarts.push(now);

      m.busy = true;
      try {
        await runAsTenant(m, async () => {
          const init = await call(initHandler, { body: {} });
          if (!init.body?.success) return res.status(502).json({ error: 'KASPI_INIT_FAILED' });
          const sent = await call(sendPhoneHandler, { body: { processId: init.body.processId, phoneNumber: phone } });
          if (!sent.body?.success) {
            log(`phone step declined for ${short(m.id)}:`, sent.body?.errorCode ?? sent.body?.view ?? sent.status);
            return res.status(400).json({
              error: sent.body?.errorCode || 'KASPI_REJECTED',
              message: sent.body?.errorMessage || sent.body?.desc || null,
            });
          }
          m.pending = { processId: init.body.processId, phone, at: now, tries: 0 };
          log(`SMS code requested for ${short(m.id)} ${maskPhone(phone)}`);
          res.json({ ok: true, phoneMasked: maskPhone(phone) });
        });
      } finally {
        m.busy = false;
      }
    }),
  );

  r.post(
    '/m/:mid/login/verify',
    wrap(async (req, res) => {
      const m = getMerchant(req.merchantId, false);
      const code = String(req.body?.code ?? '').replace(/\D/g, '');
      if (!m?.pending || Date.now() - m.pending.at > PENDING_LOGIN_TTL_MS) {
        if (m) m.pending = null;
        return res.status(409).json({ error: 'NO_PENDING_LOGIN' });
      }
      if (!/^\d{4,8}$/.test(code)) return res.status(400).json({ error: 'BAD_CODE' });
      if (m.busy) return res.status(409).json({ error: 'BUSY' });
      if (++m.pending.tries > 5) {
        m.pending = null;
        return res.status(429).json({ error: 'TOO_MANY_ATTEMPTS' });
      }

      m.busy = true;
      try {
        const pending = m.pending;
        const out = await runAsTenant(m, () =>
          call(verifyOtpHandler, { body: { otp: code, processId: pending.processId } }),
        );
        if (out.status >= 500) return res.status(502).json({ error: 'KASPI_FINISH_FAILED' });
        const b = out.body ?? {};
        if (!b.success) return res.status(400).json({ error: 'CODE_REJECTED' });
        if (!b.tokenSN || !b.vtokenSecret) return res.status(502).json({ error: 'KASPI_FINISH_FAILED' });
        if (b.profileId == null) log(`warning: ${short(m.id)} has no ProfileId — is this number a cashier of the shop?`);
        saveSession(m, {
          tokenSN: b.tokenSN,
          vtokenSecret: b.vtokenSecret,
          profileId: b.profileId ?? null,
          phone: pending.phone,
          orgName: b.orgName ?? null,
          loggedInAt: new Date().toISOString(),
          state: 'active',
          expiredReason: null,
        });
        m.pending = null;
        log(`cashier logged in for ${short(m.id)}:`, maskPhone(pending.phone));
        res.json(publicSession(m));
      } finally {
        m.busy = false;
      }
    }),
  );

  r.post('/m/:mid/logout', (req, res) => {
    const m = getMerchant(req.merchantId, false);
    if (m) {
      m.pending = null;
      saveSession(m, null);
      log(`cashier logged out for ${short(m.id)}`);
    }
    res.json(publicSession(m));
  });

  r.post(
    '/m/:mid/payments',
    wrap(async (req, res) => {
      const paymentId = String(req.body?.paymentId ?? '').toLowerCase();
      const amount = Number(req.body?.amountKzt);
      if (!UUID.test(paymentId)) return res.status(400).json({ error: 'BAD_PAYMENT' });
      if (!Number.isInteger(amount) || amount < 1 || amount > 5_000_000) return res.status(400).json({ error: 'BAD_AMOUNT' });
      const m = getMerchant(req.merchantId, false);
      if (!m?.session) return res.status(409).json({ error: 'NO_SESSION' });
      if (m.session.state !== 'active') return res.status(409).json({ error: 'SESSION_EXPIRED' });

      const hourAgo = Date.now() - 3600e3;
      const recent = Object.values(payments).filter((p) => p.paymentId === paymentId && p.createdAt > hourAgo).length;
      if (recent >= MAX_QR_PER_PAYMENT_HOUR) return res.status(429).json({ error: 'TOO_MANY_QR' });

      const s = m.session;
      let decryptedSecret;
      try {
        decryptedSecret = decryptSecret(s.vtokenSecret);
      } catch {
        markExpired(m, 'vtokenSecret cannot be decrypted');
        return res.status(409).json({ error: 'SESSION_EXPIRED' });
      }

      const out = await runAsTenant(m, () =>
        call(createQrHandler, {
          body: { amount },
          session: { tokenSN: s.tokenSN, profileId: s.profileId, decryptedSecret },
          headers: { 'x-vtoken-secret': s.vtokenSecret },
        }),
      );
      const d = out.body?.Data;
      if (!d?.QrOperationId || !d.QrToken) {
        const code = out.body?.StatusCode;
        log(`QR create failed for ${short(m.id)}:`, code ?? out.status, String(out.body?.Message ?? out.body?.error ?? '').slice(0, 120));
        if (code === -101001 || out.status === 401) {
          markExpired(m, out.body?.Message || 'Session evicted');
          return res.status(409).json({ error: 'SESSION_EXPIRED' });
        }
        return res.status(502).json({ error: 'KASPI_QR_FAILED', code: code ?? null });
      }

      const operationId = String(d.QrOperationId);
      annotatePayment(operationId, { orderId: paymentId, merchantId: m.id });
      // Kaspi's qr-token/create answers Amount: 0, so keep the amount we asked for (the QR is fixed to it).
      const qrAmount = Number(d.Amount) > 0 ? Number(d.Amount) : amount;
      payments[operationId] = {
        merchantId: m.id,
        paymentId,
        amount: qrAmount,
        createdAt: Date.now(),
        status: 'QrTokenCreated',
        event: null,
      };
      savePayments();
      log(`QR ${operationId} for ${short(m.id)} payment ${short(paymentId)} amount ${amount}`);

      res.json({
        operationId,
        payUrl: d.QrToken,
        qrUrl: d.QrOriginalToken,
        expiresAt: d.ExpireDate ?? null,
        amount: qrAmount,
      });
    }),
  );

  r.get('/m/:mid/payments/:operationId', (req, res) => {
    const id = String(req.params.operationId);
    const p = payments[id];
    if (!p || p.merchantId !== req.merchantId) return res.status(404).json({ error: 'NOT_FOUND' });
    const live = getTrackedPayments()[id];
    res.json({
      operationId: id,
      paymentId: p.paymentId,
      amount: p.amount,
      status: live?.status ?? p.status,
      event: p.event,
      tracking: !!live,
      createdAt: new Date(p.createdAt).toISOString(),
      updatedAt: p.updatedAt ? new Date(p.updatedAt).toISOString() : null,
    });
  });

  return r;
}
