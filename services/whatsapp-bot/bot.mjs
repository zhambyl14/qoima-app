// QOIMA — WhatsApp OTP bot core (whatsapp-web.js), separated from index.mjs so it can be tested with a fake client.
//
// Contract (all endpoints except /health require `Authorization: Bearer <WHATSAPP_BOT_TOKEN>`):
//   GET  /health                   -> { ready, queue, switching }            (public, used by phone-auth)
//   POST /send  { phone, message } -> 2xx only if WhatsApp CONFIRMED the message (ack >= 1, server received it);
//                                     502 SEND_UNCONFIRMED when no confirmation arrives in time
//   GET  /qr                       -> PNG of the current login QR
//   GET  /pair-code                -> { code } of the env PAIR_PHONE first-time setup
//   GET  /admin/status             -> { ready, phone, pairing: idle|waiting|failed, expiresAt, pairingPhone, error }
//   POST /admin/pair { phone }     -> { code, expiresAt }   start linking a NEW number (old one keeps working)
//   POST /admin/pair-qr            -> { qr, expiresAt }     same, but by scanning a QR (no number needed; the
//                                     number is learned when it links). The QR rotates ~every 20 s: the latest one
//                                     is in GET /admin/status → qr. Fallback when WhatsApp refuses pairing codes.
//   POST /admin/cancel             -> cancel the number change, old number stays
//   POST /admin/logout             -> unlink the bot number
//
// Number change without downtime: the new number gets its own LocalAuth session (clientId) next to the active
// one. Messages keep going through the old session until the new one is `ready`; then sending switches over
// atomically, the old client is destroyed and its session directory removed. If the new number does not link in
// time (or is cancelled), the old session is not touched.
//
// NOTE: whatsapp-web.js is an UNOFFICIAL client. WhatsApp can restrict or ban the sender number.
// This service is deliberately slow and polite to reduce that risk.
// Never log OTP codes, pairing codes, pairing QRs or message bodies, and never write them to disk.

import express from 'express';
import QRCode from 'qrcode';
import fs from 'node:fs';
import path from 'node:path';
import { timingSafeEqual, createHash, randomInt, randomBytes } from 'node:crypto';

// Chromium's profile lock. When the container is killed (SIGTERM/redeploy) these stay on the /data volume, and
// the next start fails with «The profile appears to be in use by another process» (Code 21). They are symlinks
// whose target (hostname-pid) is usually dangling, so they are found with readdir + lstat semantics, never stat.
export const CHROMIUM_LOCK_FILES = Object.freeze(['SingletonLock', 'SingletonCookie', 'SingletonSocket']);

/**
 * Removes Chromium singleton lock files anywhere inside [dir] (recursively), leaving session data untouched.
 * Missing directory/files are ignored. Symlinked directories are not followed. Returns the removed paths.
 */
export function clearChromiumLocks(dir) {
  const removed = [];
  const walk = (d) => {
    let entries;
    try {
      entries = fs.readdirSync(d, { withFileTypes: true });
    } catch (e) {
      if (e.code === 'ENOENT' || e.code === 'ENOTDIR') return;
      throw e;
    }
    for (const ent of entries) {
      const full = path.join(d, ent.name);
      if (CHROMIUM_LOCK_FILES.includes(ent.name)) {
        try {
          fs.rmSync(full, { force: true }); // rm works on the link itself (dangling or not)
          removed.push(full);
        } catch (e) {
          if (e.code !== 'ENOENT') throw e;
        }
      } else if (ent.isDirectory()) {
        walk(full); // Dirent.isDirectory() is false for symlinks → links are never followed
      }
    }
  };
  walk(dir);
  return removed;
}

export function createBot({ Client, LocalAuth, env: ENV = process.env, onQrTerminal = null, logger = null } = {}) {
  // ---------------- config ----------------
  const env = (k, d) => (ENV[k] ?? '').toString().trim() || d;
  const num = (k, d) => {
    const v = Number(ENV[k]);
    return Number.isFinite(v) && v > 0 ? v : d;
  };
  const TOKEN = env('WHATSAPP_BOT_TOKEN', '');
  const GAP_MIN_MS = num('GAP_MIN_MS', 2000);
  const GAP_MAX_MS = num('GAP_MAX_MS', 6000);
  const PER_RECIPIENT_10MIN = num('PER_RECIPIENT_10MIN', 3);
  const PER_RECIPIENT_DAY = num('PER_RECIPIENT_DAY', 8);
  const GLOBAL_PER_HOUR = num('GLOBAL_PER_HOUR', 120);
  const GLOBAL_PER_DAY = num('GLOBAL_PER_DAY', 600);
  const QUEUE_MAX = num('QUEUE_MAX', 50);
  const SEND_TIMEOUT_MS = num('SEND_TIMEOUT_MS', 45000);
  const TYPING_MAX_MS = num('TYPING_MAX_MS', 4000);
  const AUTO_REPLY = env(
    'AUTO_REPLY_TEXT',
    'Сәлеметсіз бе! Бұл — QOIMA растау кодтарының автоматты нөмірі, жауап бере алмаймыз. Сұрақтар болса — қосымшадағы «Қолдау» бөлімі.\n' +
      'Здравствуйте! Это автоматический номер QOIMA для кодов подтверждения, ответить не сможем. Вопросы — в разделе «Поддержка» в приложении.',
  );
  // Set AUTO_REPLY_ENABLED=false when the linked number is a personal one (inbound chats must not get the bot's answer).
  const AUTO_REPLY_ENABLED = !/^(0|false|off|no)$/i.test(env('AUTO_REPLY_ENABLED', 'true'));
  const SESSION_DIR = path.resolve(env('SESSION_DIR', './.wwebjs_auth'));
  // Active number + session id survive restarts here (next to the sessions, i.e. on the /data volume).
  const STATE_FILE = path.resolve(env('BOT_STATE_FILE', path.join(path.dirname(SESSION_DIR), 'wa-bot-state.json')));
  // Only for the very first setup (no state file and no session yet). Later the number is changed from the app.
  const PAIR_PHONE = (env('PAIR_PHONE', '') || '').replace(/\D/g, '');
  // Optional outbound HTTP(S) proxy for the headless browser (e.g. http://127.0.0.1:3128).
  const PROXY_URL = env('PROXY_URL', '');
  const PAIR_TTL_MS = num('PAIR_TTL_MS', 180_000); // the user has 3 minutes to enter the code
  const PAIR_RETRY_MS = num('PAIR_RETRY_MS', 30_000); // min gap between /admin/pair requests
  const CODE_WAIT_MS = num('CODE_WAIT_MS', 60_000); // how long to wait for WhatsApp to issue the code
  // whatsapp-web.js waits only 30 s (twice) for WhatsApp Web to load and for its socket to leave OPENING.
  // On Railway that is sometimes not enough («Waiting failed: 30000ms exceeded»). Keep it below CODE_WAIT_MS.
  const AUTH_TIMEOUT_MS = Math.min(num('AUTH_TIMEOUT_MS', 50_000), Math.floor(CODE_WAIT_MS * 0.9));
  const RETIRE_WAIT_MS = num('RETIRE_WAIT_MS', 20_000); // let an in-flight send on the old session finish
  const RECONNECT_BASE_MS = num('RECONNECT_BASE_MS', 5000);
  const RECONNECT_JITTER_MS = num('RECONNECT_JITTER_MS', 3000);
  // Delivery confirmation: after sendMessage we wait until WhatsApp reports ack >= 1 (server received it).
  const CONFIRM_WAIT_MS = num('CONFIRM_WAIT_MS', 8000);
  const CONFIRM_POLL_MS = num('CONFIRM_POLL_MS', 1000);
  // phone-auth gives a /send call 50 s; the whole job (typing + send + confirmation) must finish before that,
  // otherwise phone-auth discards the code while the user may still receive it.
  const SEND_BUDGET_MS = num('SEND_BUDGET_MS', 47_000);
  // Optional: pin the WhatsApp Web build (see README). Off by default — WhatsApp rejects outdated builds.
  const WA_WEB_VERSION = env('WA_WEB_VERSION', '');
  const WA_WEB_VERSION_URL = env(
    'WA_WEB_VERSION_URL',
    'https://raw.githubusercontent.com/wppconnect-team/wa-version/main/html/{version}.html',
  );

  if (!TOKEN || TOKEN.length < 24) throw new Error('WHATSAPP_BOT_TOKEN is missing or too short (min 24 chars)');

  // ---------------- helpers ----------------
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const jitter = (a, b) => randomInt(Math.min(a, b), Math.max(a, b) + 1);
  const mask = (p) => (p && p.length > 6 ? `${p.slice(0, 4)}***${p.slice(-2)}` : '***');
  const log = logger ?? ((...a) => console.log(new Date().toISOString(), ...a));
  const tokenHash = createHash('sha256').update(TOKEN).digest();

  function authorized(req) {
    const h = req.get('authorization') || '';
    const m = /^Bearer\s+(.+)$/i.exec(h);
    if (!m) return false;
    const given = createHash('sha256').update(m[1].trim()).digest();
    return timingSafeEqual(given, tokenHash);
  }

  /** +7XXXXXXXXXX (Kazakhstan mobile). Returns digits for WhatsApp id or null. */
  function normalizePhone(p) {
    if (typeof p !== 'string') return null;
    const d = p.replace(/\D/g, '');
    let ten = null;
    if (d.length === 10) ten = d;
    else if (d.length === 11 && (d[0] === '7' || d[0] === '8')) ten = d.slice(1);
    if (!ten || !/^7\d{9}$/.test(ten)) return null;
    return '7' + ten;
  }

  // OTP text: the code stands alone in bold (*...* is WhatsApp bold) so it is impossible to miss.
  // A few wordings rotate (less identical traffic); every one has the code, the 5-minute validity and the warning. No links.
  const OTP_TEMPLATES = [
    (c) => `*QOIMA*

Растау коды: *${c}*
Код подтверждения: *${c}*

Кодты ешкімге айтпаңыз — 5 минут жарамды.
Никому не сообщайте код — он действует 5 минут.`,
    (c) => `*QOIMA* · кіру / вход

Сіздің кодыңыз: *${c}*
Ваш код: *${c}*

Ешкімге айтпаңыз. Код 5 минут жарамды.
Никому не сообщайте. Код действует 5 минут.`,
    (c) => `*QOIMA*

Кіру коды: *${c}*
Код для входа: *${c}*

Код 5 минут жарамды, ешкімге айтпаңыз.
Код действует 5 минут, никому не сообщайте.`,
  ];
  function varyMessage(message) {
    const m = /\b(\d{6})\b/.exec(message);
    if (!m || !/QOIMA/i.test(message)) return message; // not an OTP message: send as is
    return OTP_TEMPLATES[randomInt(0, OTP_TEMPLATES.length)](m[1]);
  }

  // ---------------- rate limits (in memory) ----------------
  const recipientLog = new Map(); // digits -> number[] timestamps
  const globalLog = []; // timestamps
  const autoReplied = new Map(); // chatId -> day string

  function prune(now) {
    const day = 24 * 3600e3;
    while (globalLog.length && now - globalLog[0] > day) globalLog.shift();
    for (const [k, arr] of recipientLog) {
      const kept = arr.filter((t) => now - t < day);
      if (kept.length) recipientLog.set(k, kept);
      else recipientLog.delete(k);
    }
  }
  function limitReason(digits, now) {
    prune(now);
    const arr = recipientLog.get(digits) ?? [];
    if (arr.filter((t) => now - t < 10 * 60e3).length >= PER_RECIPIENT_10MIN) return 'RECIPIENT_LIMIT_10MIN';
    if (arr.length >= PER_RECIPIENT_DAY) return 'RECIPIENT_LIMIT_DAY';
    if (globalLog.filter((t) => now - t < 3600e3).length >= GLOBAL_PER_HOUR) return 'GLOBAL_LIMIT_HOUR';
    if (globalLog.length >= GLOBAL_PER_DAY) return 'GLOBAL_LIMIT_DAY';
    return null;
  }
  function recordSend(digits, now) {
    globalLog.push(now);
    const arr = recipientLog.get(digits) ?? [];
    arr.push(now);
    recipientLog.set(digits, arr);
  }

  // ---------------- persisted state: which session/number is active ----------------
  function readState() {
    try {
      return JSON.parse(fs.readFileSync(STATE_FILE, 'utf8'));
    } catch (e) {
      if (e.code !== 'ENOENT') log('[state] cannot read state file:', e.message.slice(0, 80));
      return null;
    }
  }
  function writeState(s) {
    fs.mkdirSync(path.dirname(STATE_FILE), { recursive: true });
    const tmp = `${STATE_FILE}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify({ clientId: s.clientId ?? null, phone: s.phone ?? '', configured: true }), {
      mode: 0o600,
    });
    fs.renameSync(tmp, STATE_FILE);
  }
  const sessionDirOf = (clientId) => path.join(SESSION_DIR, clientId ? `session-${clientId}` : 'session');
  async function removeSessionDir(clientId) {
    try {
      await fs.promises.rm(sessionDirOf(clientId), { recursive: true, force: true, maxRetries: 5, retryDelay: 300 });
    } catch (e) {
      log('[wa] could not remove old session dir:', e.message.slice(0, 80));
    }
  }

  // ---------------- WhatsApp clients ----------------
  // slot = { client, clientId, phone, role: 'active'|'candidate'|'retired', ready, reconnectAttempt }
  let active = null;
  let candidate = null; // { ...slot, expiresAt, ttlTimer, codeTimer }
  let pairing = { status: 'idle', expiresAt: null, phone: '', error: null };
  let lastPairRequestAt = 0;
  let lastQr = null;
  let setupPairCode = null; // only for the env PAIR_PHONE first-time setup (served by GET /pair-code, never logged)
  let shuttingDown = false;
  let lastSendAt = 0;
  let lastRecipient = null;

  const puppeteerOptions = () => ({
    headless: true,
    args: [
      '--no-sandbox',
      '--disable-setuid-sandbox',
      '--disable-dev-shm-usage',
      '--disable-gpu',
      '--no-first-run',
      '--no-zygote',
      '--disable-extensions',
      // memory savers (Railway: two browsers run side by side only while a number change is pending)
      '--js-flags=--max-old-space-size=256',
      '--renderer-process-limit=1',
      '--disable-background-networking',
      '--disable-background-timer-throttling',
      '--disable-component-update',
      '--disable-default-apps',
      '--disable-sync',
      '--disable-translate',
      '--metrics-recording-only',
      '--mute-audio',
      '--no-default-browser-check',
      ...(PROXY_URL ? [`--proxy-server=${PROXY_URL}`] : []),
    ],
    ...(ENV.PUPPETEER_EXECUTABLE_PATH ? { executablePath: ENV.PUPPETEER_EXECUTABLE_PATH } : {}),
  });

  function makeClient(clientId, pairPhone) {
    return new Client({
      authStrategy: new LocalAuth({ dataPath: SESSION_DIR, ...(clientId ? { clientId } : {}) }),
      authTimeoutMs: AUTH_TIMEOUT_MS,
      ...(pairPhone
        ? { pairWithPhoneNumber: { phoneNumber: pairPhone, showNotification: true, intervalMs: PAIR_TTL_MS } }
        : {}),
      puppeteer: puppeteerOptions(),
      ...(WA_WEB_VERSION
        ? { webVersion: WA_WEB_VERSION, webVersionCache: { type: 'remote', remotePath: WA_WEB_VERSION_URL } }
        : {}),
    });
  }

  // whatsapp-web.js sometimes throws plain strings ('auth timeout', 'ready timeout', 't').
  const errText = (e) => String(typeof e === 'string' ? e : (e?.message ?? e ?? 'unknown')).slice(0, 160);

  /** WhatsApp Web socket state (OPENING / PAIRING / UNPAIRED / CONNECTED …) for diagnostics; never throws. */
  async function socketState(client) {
    try {
      const st = await Promise.race([
        client?.pupPage?.evaluate(() => window.require?.('WAWebSocketModel')?.Socket?.state ?? null),
        sleep(3000).then(() => 'timeout'),
      ]);
      return st ? String(st).slice(0, 30) : 'none';
    } catch {
      return 'no-page';
    }
  }

  /** Every (re)start of a Chromium profile goes through here: stale singleton locks are cleared first. */
  async function initClient(client, clientId) {
    try {
      const removed = clearChromiumLocks(sessionDirOf(clientId));
      if (removed.length) log(`[wa] removed ${removed.length} stale Chromium lock file(s) before start`);
    } catch (e) {
      log('[wa] could not clear Chromium locks:', e?.message?.slice(0, 80));
    }
    await client.initialize();
  }

  async function destroyClient(client) {
    if (!client) return;
    try {
      await client.destroy();
    } catch {
      /* already gone */
    }
  }

  // ---- active session ----
  function wireActive(slot) {
    const c = slot.client;
    c.on('qr', (qr) => {
      if (slot.role !== 'active') return;
      lastQr = qr;
      slot.ready = false;
      log('[wa] login QR available at GET /qr (token protected)');
      onQrTerminal?.(qr);
    });
    c.on('code', (code) => {
      if (slot.role !== 'active') return;
      setupPairCode = code; // never logged
      slot.ready = false;
      log(`[wa] pairing code for ${mask(slot.phone)} is ready: GET /pair-code or the app (Platform settings)`);
    });
    c.on('authenticated', () => slot.role === 'active' && log('[wa] authenticated'));
    c.on('auth_failure', (m) => slot.role === 'active' && log('[wa] auth failure:', String(m).slice(0, 120)));
    c.on('ready', () => {
      if (slot.role !== 'active') return;
      slot.ready = true;
      slot.reconnectAttempt = 0;
      lastQr = null;
      setupPairCode = null;
      // The real number is whatever account is logged in. After a logout the session can be re-linked
      // from the Railway log QR (GET /qr) with a different phone: trust WhatsApp, not the stored state.
      const actual = String(c.info?.wid?.user ?? '').replace(/\D/g, '');
      if (actual && actual !== slot.phone) {
        log(`[wa] linked number changed: ${mask(slot.phone)} -> ${mask(actual)}`);
        slot.phone = actual;
        try {
          writeState({ clientId: slot.clientId, phone: actual });
        } catch (e) {
          log('[state] cannot save the linked number:', e?.message?.slice(0, 80));
        }
      }
      log(`[wa] ready (${mask(slot.phone)})`);
    });
    c.on('change_state', (s) => slot.role === 'active' && log('[wa] state:', s));
    c.on('disconnected', (reason) => {
      if (slot.role !== 'active') return;
      slot.ready = false;
      log('[wa] disconnected:', String(reason).slice(0, 120));
      scheduleReconnect(slot);
    });
    // Polite one-time-per-day auto reply to inbound personal messages (improves sender reputation).
    c.on('message', async (msg) => {
      if (!AUTO_REPLY_ENABLED || slot.role !== 'active') return;
      try {
        if (msg.fromMe || msg.isStatus || msg.from.endsWith('@g.us') || msg.from === 'status@broadcast') return;
        const today = new Date().toISOString().slice(0, 10);
        if (autoReplied.get(msg.from) === today) return;
        autoReplied.set(msg.from, today);
        if (autoReplied.size > 5000) autoReplied.delete(autoReplied.keys().next().value);
        const chat = await msg.getChat();
        await chat.sendSeen().catch(() => {});
        await sleep(jitter(3000, 9000));
        await chat.sendStateTyping().catch(() => {});
        await sleep(jitter(1500, 3500));
        await chat.sendMessage(AUTO_REPLY);
        await chat.clearState().catch(() => {});
        log('[wa] auto-replied to', mask(msg.from.replace(/@.*/, '')));
      } catch (e) {
        log('[wa] auto-reply failed:', e?.message?.slice(0, 120));
      }
    });
  }

  async function startActive({ clientId, phone, pairPhone = null }) {
    const slot = { client: null, clientId, phone, role: 'active', ready: false, reconnectAttempt: 0 };
    slot.client = makeClient(clientId, pairPhone);
    wireActive(slot);
    active = slot;
    try {
      await initClient(slot.client, clientId);
    } catch (e) {
      log(`[wa] initialize failed: ${errText(e)} (socket=${await socketState(slot.client)})`);
      scheduleReconnect(slot);
    }
    return slot;
  }

  function scheduleReconnect(slot) {
    if (shuttingDown || slot.role !== 'active') return;
    slot.reconnectAttempt++;
    const delay =
      Math.min(5 * 60e3, RECONNECT_BASE_MS * 2 ** Math.min(slot.reconnectAttempt - 1, 6)) + jitter(0, RECONNECT_JITTER_MS);
    log(`[wa] reconnect #${slot.reconnectAttempt} in ${Math.round(delay / 1000)}s`);
    setTimeout(async () => {
      if (shuttingDown || slot.role !== 'active' || active !== slot) return;
      await destroyClient(slot.client);
      if (shuttingDown || slot.role !== 'active' || active !== slot) return;
      slot.client = makeClient(slot.clientId, null);
      wireActive(slot);
      try {
        await initClient(slot.client, slot.clientId);
      } catch (e) {
        log(`[wa] initialize failed: ${errText(e)} (socket=${await socketState(slot.client)})`);
        scheduleReconnect(slot);
      }
    }, delay).unref?.();
  }

  // ---- number change (candidate session) ----
  function clearCandidateTimers(c) {
    clearTimeout(c.ttlTimer);
    clearTimeout(c.codeTimer);
  }

  async function dropCandidate(c, status, error) {
    if (candidate !== c) return;
    candidate = null;
    c.role = 'retired';
    c.qr = null;
    clearCandidateTimers(c);
    pairing = { status, expiresAt: null, phone: c.phone, error: error ?? null, mode: c.mode };
    log(`[pair] ${status === 'idle' ? 'cancelled' : `failed (${error})`} for ${mask(c.phone)} — the current number stays`);
    await destroyClient(c.client);
    await removeSessionDir(c.clientId);
  }

  async function waitQueueIdle(ms) {
    const until = Date.now() + ms;
    while ((working || queue.length) && Date.now() < until) await sleep(100);
  }

  async function promote(c) {
    if (candidate !== c) return;
    candidate = null;
    clearCandidateTimers(c);
    c.qr = null;
    // QR mode: the number is known only now — it is the account that scanned the QR.
    if (!c.phone) c.phone = String(c.client?.info?.wid?.user ?? '').replace(/\D/g, '');
    const old = active;
    // Atomic switch: from now on every queued send uses the new session.
    c.role = 'active';
    c.ready = true;
    c.reconnectAttempt = 0;
    active = c;
    writeState({ clientId: c.clientId, phone: c.phone });
    pairing = { status: 'idle', expiresAt: null, phone: '', error: null };
    lastQr = null;
    setupPairCode = null;
    log(`[pair] new number ${mask(c.phone)} is ready — switched sending over`);
    if (old) {
      await waitQueueIdle(RETIRE_WAIT_MS); // a send already running on the old session may finish
      old.role = 'retired';
      old.ready = false;
      await destroyClient(old.client);
      if (old.clientId !== c.clientId) await removeSessionDir(old.clientId);
      log(`[pair] old session ${mask(old.phone)} closed and removed`);
    }
  }

  function wireCandidate(c, onFirst) {
    const cl = c.client;
    cl.on('code', (code) => {
      if (candidate !== c || c.mode !== 'code') return;
      onFirst({ code }); // handed to the HTTP response only — never logged, never stored
    });
    cl.on('qr', (qr) => {
      if (candidate !== c || c.mode !== 'qr') return;
      c.qr = qr; // memory only; the app polls GET /admin/status for the rotated one
      onFirst({ qr });
    });
    cl.on('ready', () => {
      if (candidate === c) promote(c).catch((e) => log('[pair] promote failed:', e?.message?.slice(0, 120)));
    });
    cl.on('auth_failure', () => {
      if (candidate === c) dropCandidate(c, 'failed', 'AUTH_FAILURE');
    });
    cl.on('disconnected', () => {
      if (candidate === c) dropCandidate(c, 'failed', 'DISCONNECTED');
    });
    // After promotion the same client behaves as the active one.
    wireActive(c);
  }

  function beginPair(phone, mode = 'code') {
    return new Promise((resolve, reject) => {
      const clientId = `wa${Date.now().toString(36)}${randomBytes(3).toString('hex')}`;
      const c = {
        client: null,
        clientId,
        phone,
        mode,
        qr: null,
        role: 'candidate',
        ready: false,
        reconnectAttempt: 0,
        expiresAt: null,
        ttlTimer: null,
        codeTimer: null,
      };
      let answered = false;
      const fail = (status, code) => {
        if (answered) return;
        answered = true;
        reject(Object.assign(new Error(code), { status }));
      };
      candidate = c;
      pairing = { status: 'waiting', expiresAt: null, phone, error: null, mode };
      // QR mode: no pairWithPhoneNumber → whatsapp-web.js emits 'qr' instead of requesting a pairing code.
      c.client = makeClient(clientId, mode === 'code' ? phone : null);
      wireCandidate(c, (first) => {
        if (answered) return; // a refreshed code/QR is not re-sent through this response
        answered = true;
        clearTimeout(c.codeTimer);
        c.expiresAt = Date.now() + PAIR_TTL_MS;
        pairing.expiresAt = c.expiresAt;
        c.ttlTimer = setTimeout(() => dropCandidate(c, 'failed', 'TIMEOUT'), PAIR_TTL_MS);
        c.ttlTimer.unref?.();
        log(
          mode === 'qr'
            ? `[pair] QR issued, waiting up to ${Math.round(PAIR_TTL_MS / 1000)}s for a scan`
            : `[pair] code issued for ${mask(phone)}, waiting up to ${Math.round(PAIR_TTL_MS / 1000)}s`,
        );
        resolve({ ...first, expiresAt: new Date(c.expiresAt).toISOString() });
      });
      c.codeTimer = setTimeout(() => {
        dropCandidate(c, 'failed', mode === 'qr' ? 'QR_TIMEOUT' : 'CODE_TIMEOUT');
        fail(504, mode === 'qr' ? 'PAIR_QR_TIMEOUT' : 'PAIR_CODE_TIMEOUT');
      }, CODE_WAIT_MS);
      c.codeTimer.unref?.();
      Promise.resolve()
        .then(() => initClient(c.client, clientId))
        .catch(async (e) => {
          // read the socket state before the browser is destroyed: OPENING = cannot reach WhatsApp servers
          log(`[pair] initialize failed: ${errText(e)} (socket=${await socketState(c.client)})`);
          dropCandidate(c, 'failed', 'INIT_FAILED');
          fail(502, 'PAIR_FAILED');
        });
    });
  }

  async function logoutActive() {
    if (candidate) await dropCandidate(candidate, 'idle');
    const old = active;
    active = null;
    lastQr = null;
    setupPairCode = null;
    writeState({ clientId: null, phone: '' });
    if (!old) return;
    old.role = 'retired';
    old.ready = false;
    try {
      await old.client.logout(); // unlinks the device on the phone as well
    } catch {
      /* session may already be dead */
    }
    await destroyClient(old.client);
    await removeSessionDir(old.clientId);
    log(`[wa] bot number ${mask(old.phone)} unlinked`);
  }

  // ---------------- send queue (one at a time) ----------------
  const queue = [];
  let working = false;

  function enqueue(job) {
    return new Promise((resolve, reject) => {
      if (queue.length >= QUEUE_MAX) return reject(Object.assign(new Error('QUEUE_FULL'), { status: 503 }));
      queue.push({ job, resolve, reject });
      pump();
    });
  }
  async function pump() {
    if (working) return;
    working = true;
    while (queue.length) {
      const { job, resolve, reject } = queue.shift();
      try {
        resolve(await job());
      } catch (e) {
        reject(e);
      }
    }
    working = false;
  }

  const ACK_ERROR = -1;
  const ACK_SERVER = 1; // the WhatsApp server received the message (1 tick)
  const serializedId = (m) => m?.id?._serialized || m?.id?.$1 || null;
  const ackOf = (m) => (typeof m?.ack === 'number' ? m.ack : null);

  /**
   * Confirms that WhatsApp really accepted the message: ack >= 1.
   * With a message object we re-read it by id; without one (some WhatsApp Web builds) we look for our own
   * fresh message with the same text in the chat history. Never logs numbers or the text.
   * Returns { ok, id, why } where why = { reason, ack, msgObject, chat }.
   */
  async function confirmSent(client, chatId, body, msg, sentAfterMs, deadline) {
    const why = { reason: 'no_ack', ack: ackOf(msg), msgObject: !!msg, chat: null };
    let id = serializedId(msg);
    for (let first = true; ; first = false) {
      if (!first) {
        if (Date.now() + CONFIRM_POLL_MS > deadline) break;
        await sleep(CONFIRM_POLL_MS);
      }
      let found = first && msg ? msg : null;
      if (!found && id) {
        found = await client.getMessageById(id).catch(() => null);
      } else if (!found) {
        const chat = await client.getChatById(chatId).catch(() => null);
        why.chat = !!chat;
        if (chat) {
          const recent = await chat.fetchMessages({ limit: 10, fromMe: true }).catch(() => []);
          found =
            [...(recent ?? [])]
              .reverse()
              .find(
                (m) =>
                  m?.body === body &&
                  // the message timestamp (seconds) must belong to this send (30 s clock-skew tolerance)
                  (typeof m.timestamp !== 'number' || m.timestamp * 1000 >= sentAfterMs - 30_000),
              ) ?? null;
          if (found) id = serializedId(found) ?? id;
        }
      }
      if (found) {
        why.reason = 'no_ack';
        why.ack = ackOf(found);
        if (why.ack !== null && why.ack >= ACK_SERVER) return { ok: true, id: id ?? 'confirmed', why };
        if (why.ack === ACK_ERROR) {
          why.reason = 'ack_error';
          return { ok: false, id, why };
        }
      } else if (!msg) {
        why.reason = 'not_found';
      }
    }
    return { ok: false, id, why };
  }

  async function humanSend(digits, text) {
    const jobStart = Date.now();
    // The session is picked when the job starts: after a number change the next job already uses the new one.
    const slot = active;
    if (!slot?.ready || !slot.client) throw Object.assign(new Error('NOT_READY'), { status: 503 });
    const client = slot.client;

    const now = Date.now();
    const reason = limitReason(digits, now);
    if (reason) throw Object.assign(new Error(reason), { status: 429 });

    // gap between messages to different recipients
    const wait = lastRecipient && lastRecipient !== digits ? lastSendAt + jitter(GAP_MIN_MS, GAP_MAX_MS) - Date.now() : 0;
    if (wait > 0) await sleep(wait);

    const numberId = await client.getNumberId(digits);
    if (!numberId) throw Object.assign(new Error('NOT_ON_WHATSAPP'), { status: 422 });
    const chatId = numberId._serialized;

    const body = varyMessage(text);
    const chat = await client.getChatById(chatId).catch(() => null);
    if (chat) {
      await chat.sendSeen().catch(() => {});
      await chat.sendStateTyping().catch(() => {});
    }
    // typing time roughly proportional to length (bounded)
    await sleep(Math.min(TYPING_MAX_MS, 600 + body.length * jitter(15, 30)));

    // waitUntilMsgSent alone is not proof: whatsapp-web.js (≤ 1.34.7 and current main) drops the send result,
    // and on WhatsApp Web builds from 2026-07 the 1.34.7 release returns no message object at all.
    // So a 2xx is returned only after confirmSent() sees ack >= 1.
    const sentAfter = Date.now();
    const outcome = await Promise.race([
      client.sendMessage(chatId, body, { linkPreview: false, waitUntilMsgSent: true }).then((m) => ({ m })),
      sleep(SEND_TIMEOUT_MS).then(() => null),
    ]);
    if (chat) await chat.clearState().catch(() => {});
    if (!outcome) throw Object.assign(new Error('SEND_TIMEOUT'), { status: 504 });

    // Something may have left: count it for the anti-spam limits whatever the confirmation says.
    lastSendAt = Date.now();
    lastRecipient = digits;
    recordSend(digits, lastSendAt);

    const deadline = Math.min(Date.now() + CONFIRM_WAIT_MS, jobStart + SEND_BUDGET_MS);
    const r = await confirmSent(client, chatId, body, outcome.m ?? null, sentAfter, Math.max(deadline, Date.now()));
    const w = r.why;
    const detail = `reason=${w.reason} ack=${w.ack ?? 'none'} msgObject=${w.msgObject ? 'yes' : 'no'} chat=${
      w.chat === null ? 'n/a' : w.chat ? 'yes' : 'no'
    }`;
    if (!r.ok) {
      log(`[wa] send unconfirmed: ${detail}`);
      throw Object.assign(new Error('SEND_UNCONFIRMED'), { status: 502 });
    }
    if (!w.msgObject) log(`[wa] send confirmed via chat history (no message object): ack=${w.ack}`);
    return { id: r.id };
  }

  // ---------------- HTTP ----------------
  const app = express();
  app.disable('x-powered-by');
  app.use(express.json({ limit: '4kb' }));

  const requireToken = (req, res, next) => {
    if (!authorized(req)) return res.status(401).json({ error: 'UNAUTHORIZED' });
    res.set('Cache-Control', 'no-store');
    next();
  };

  app.get('/health', (_req, res) =>
    res.json({ ready: !!active?.ready, queue: queue.length, switching: pairing.status === 'waiting' }),
  );

  app.get('/qr', requireToken, async (req, res) => {
    if (active?.ready) return res.status(409).json({ error: 'ALREADY_LOGGED_IN' });
    if (!lastQr) return res.status(404).json({ error: 'NO_QR_YET' });
    res.type('png').send(await QRCode.toBuffer(lastQr, { width: 360, margin: 2 }));
  });

  app.get('/pair-code', requireToken, (req, res) => {
    if (active?.ready) return res.status(409).json({ error: 'ALREADY_LOGGED_IN' });
    if (!setupPairCode) return res.status(404).json({ error: 'NO_CODE_YET' });
    res.json({ code: setupPairCode });
  });

  app.post('/send', requireToken, async (req, res) => {
    const { phone, message } = req.body ?? {};
    const digits = normalizePhone(phone);
    if (!digits) return res.status(400).json({ error: 'INVALID_PHONE' });
    if (typeof message !== 'string' || !message.trim() || message.length > 1000)
      return res.status(400).json({ error: 'INVALID_MESSAGE' });
    if (/https?:\/\/|www\./i.test(message)) return res.status(400).json({ error: 'LINKS_NOT_ALLOWED' });

    try {
      const r = await enqueue(() => humanSend(digits, message));
      log('[send] ok ->', mask(digits));
      res.json({ ok: true, id: r.id });
    } catch (e) {
      const status = e?.status ?? 502;
      log('[send] fail ->', mask(digits), e?.message?.slice(0, 80));
      res.status(status).json({ error: e?.status ? e.message : 'SEND_FAILED' });
    }
  });

  // ---- admin (number change) ----
  const adminStatus = () => ({
    ready: !!active?.ready,
    phone: active?.phone || null,
    pairing: pairing.status,
    expiresAt: pairing.expiresAt ? new Date(pairing.expiresAt).toISOString() : null,
    pairingPhone: pairing.phone || null,
    error: pairing.error,
    mode: pairing.mode ?? null,
    // the latest (rotated) QR while a QR link is pending — token-protected, never logged
    qr: pairing.status === 'waiting' && candidate?.mode === 'qr' ? candidate.qr : null,
  });

  app.get('/admin/status', requireToken, (_req, res) => res.json(adminStatus()));

  app.post('/admin/pair', requireToken, async (req, res) => {
    const raw = typeof req.body?.phone === 'string' ? req.body.phone.replace(/\D/g, '') : '';
    const phone = raw.length === 11 && raw.startsWith('8') ? '7' + raw.slice(1) : raw;
    if (!/^77\d{9}$/.test(phone)) return res.status(400).json({ error: 'INVALID_PHONE' });

    const now = Date.now();
    if (now - lastPairRequestAt < PAIR_RETRY_MS) {
      return res
        .status(429)
        .json({ error: 'TOO_SOON', retryAfter: Math.ceil((PAIR_RETRY_MS - (now - lastPairRequestAt)) / 1000) });
    }
    if (active?.ready && active.phone === phone) return res.status(409).json({ error: 'ALREADY_ACTIVE' });
    lastPairRequestAt = now;

    // Only one change at a time: a pending one (older than PAIR_RETRY_MS) is replaced.
    if (candidate) await dropCandidate(candidate, 'idle');
    try {
      const r = await beginPair(phone);
      res.json(r);
    } catch (e) {
      res.status(e?.status ?? 502).json({ error: e?.message ?? 'PAIR_FAILED' });
    }
  });

  app.post('/admin/pair-qr', requireToken, async (_req, res) => {
    const now = Date.now();
    if (now - lastPairRequestAt < PAIR_RETRY_MS) {
      return res
        .status(429)
        .json({ error: 'TOO_SOON', retryAfter: Math.ceil((PAIR_RETRY_MS - (now - lastPairRequestAt)) / 1000) });
    }
    lastPairRequestAt = now;
    if (candidate) await dropCandidate(candidate, 'idle');
    try {
      res.json(await beginPair('', 'qr'));
    } catch (e) {
      res.status(e?.status ?? 502).json({ error: e?.message ?? 'PAIR_FAILED' });
    }
  });

  app.post('/admin/cancel', requireToken, async (_req, res) => {
    if (candidate) await dropCandidate(candidate, 'idle');
    else pairing = { status: 'idle', expiresAt: null, phone: '', error: null };
    res.json({ ok: true, ...adminStatus() });
  });

  app.post('/admin/logout', requireToken, async (_req, res) => {
    await logoutActive();
    res.json({ ok: true, ...adminStatus() });
  });

  app.use((_req, res) => res.status(404).json({ error: 'NOT_FOUND' }));

  // ---------------- lifecycle ----------------
  async function start() {
    const state = readState();
    if (state?.configured) {
      if (state.clientId !== undefined && (state.clientId || state.phone)) {
        await startActive({ clientId: state.clientId || null, phone: state.phone || '' });
      } else {
        log('[wa] no bot number linked — link one from the app (Platform settings → WhatsApp bot)');
      }
      return;
    }
    // No state yet. An older deployment kept its session in SESSION_DIR/session (default clientId).
    if (fs.existsSync(sessionDirOf(null))) {
      writeState({ clientId: null, phone: PAIR_PHONE });
      await startActive({ clientId: null, phone: PAIR_PHONE });
      return;
    }
    if (PAIR_PHONE) {
      // First-time setup from env: the code is served by GET /pair-code (token protected), never logged.
      writeState({ clientId: 'main', phone: PAIR_PHONE });
      await startActive({ clientId: 'main', phone: PAIR_PHONE, pairPhone: PAIR_PHONE });
      return;
    }
    log('[wa] no bot number linked — link one from the app (Platform settings → WhatsApp bot)');
  }

  async function shutdown() {
    shuttingDown = true;
    const deadline = Date.now() + 20000;
    while ((working || queue.length) && Date.now() < deadline) await sleep(250);
    if (candidate) {
      clearCandidateTimers(candidate);
      await destroyClient(candidate.client);
    }
    await destroyClient(active?.client);
  }

  return { app, start, shutdown, _state: () => ({ active, candidate, pairing }) };
}
