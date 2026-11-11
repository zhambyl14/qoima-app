// Нөмірді қосымшадан ауыстыру: жалған whatsapp-web.js клиентімен (Chromium-сыз) тест.
import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createBot, clearChromiumLocks, CHROMIUM_LOCK_FILES } from '../bot.mjs';

const TOKEN = 'test-wa-token-0123456789abcdef';
const OLD = '77011112233';
const NEW = '77024445566';
const CODE = 'QWER5678';
const QR1 = '2@qr-ref-one,pubkey,secret';
const QR2 = '2@qr-ref-two,pubkey,secret';

// ── жалған клиент ───────────────────────────────────────────────────────────
const clients = [];
class FakeLocalAuth {
  constructor(opts) {
    this.opts = opts;
  }
}
class FakeClient extends EventEmitter {
  constructor(opts) {
    super();
    this.opts = opts;
    this.clientId = opts.authStrategy.opts.clientId ?? null;
    this.destroyed = false;
    this.loggedOut = false;
    this.sent = [];
    clients.push(this);
  }
  get sessionDir() {
    const a = this.opts.authStrategy.opts;
    return path.join(a.dataPath, this.clientId ? `session-${this.clientId}` : 'session');
  }
  async initialize() {
    // what Chromium would see at launch: any lock left here means «profile in use» (Code 21)
    this.locksAtInit = CHROMIUM_LOCK_FILES.filter((n) => {
      try {
        fs.lstatSync(path.join(this.sessionDir, n)); // lstat: a dangling symlink still counts as a lock
        return true;
      } catch {
        return false;
      }
    });
    fs.mkdirSync(this.sessionDir, { recursive: true });
    if (this.opts.pairWithPhoneNumber && !FakeClient.noCode) setImmediate(() => this.emit('code', CODE));
    if (!this.opts.pairWithPhoneNumber && FakeClient.qrOnInit) setImmediate(() => this.emit('qr', QR1));
  }
  async destroy() {
    this.destroyed = true;
  }
  async logout() {
    this.loggedOut = true;
  }
  async getNumberId(d) {
    return { _serialized: `${d}@c.us` };
  }
  async sendMessage(chatId, body) {
    this.sent.push({ chatId, body });
    const n = this.sent.length;
    const mode = FakeClient.sendMode;
    const msg = { id: { id: `m${n}`, _serialized: `true_${chatId}_m${n}` }, body, fromMe: true, timestamp: Math.floor(Date.now() / 1000) };
    // what WhatsApp would later report for this message
    msg.ack = { ok: 1, pending_then_ok: 0, error: -1, pending_forever: 0, no_object: 1, no_object_lost: 0 }[mode] ?? 1;
    this.history.push({ ...msg, ack: mode === 'pending_then_ok' ? 1 : msg.ack });
    if (mode === 'no_object' || mode === 'no_object_lost') {
      if (mode === 'no_object_lost') this.history.pop(); // nothing reached the chat
      return undefined; // whatsapp-web.js 1.34.7 on 2026-07+ WhatsApp Web builds
    }
    return msg;
  }
  async getMessageById(id) {
    return this.history.find((m) => m.id._serialized === id) ?? null;
  }
}
FakeClient.noCode = false;
FakeClient.qrOnInit = false;
FakeClient.sendMode = 'ok';
FakeClient.withChat = true;
FakeClient.prototype.history = null;
// per-instance history + chat (getChatById returns null for brand new chats unless withChat)
const _origInit = FakeClient.prototype.initialize;
FakeClient.prototype.initialize = async function () {
  this.history = [];
  return _origInit.call(this);
};
FakeClient.prototype.getChatById = async function () {
  if (!FakeClient.withChat) return null;
  const client = this;
  return {
    sendSeen: async () => {},
    sendStateTyping: async () => {},
    clearState: async () => {},
    fetchMessages: async ({ limit = 10, fromMe } = {}) =>
      client.history.filter((m) => fromMe === undefined || m.fromMe === fromMe).slice(-limit),
  };
};

let dir;
let bot;
let server;
let base;
let logs;

const req = (p, { token = TOKEN, method = 'GET', body } = {}) =>
  fetch(base + p, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
const json = async (r) => ({ status: r.status, body: await r.json() });
const tick = (ms = 20) => new Promise((r) => setTimeout(r, ms));
const lastClient = () => clients[clients.length - 1];

async function boot(extraEnv = {}, state = { clientId: 'old1', phone: OLD, configured: true }) {
  dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qoima-wa-'));
  const sessionDir = path.join(dir, '.wwebjs_auth');
  if (state) fs.writeFileSync(path.join(dir, 'wa-bot-state.json'), JSON.stringify(state));
  clients.length = 0;
  logs = [];
  bot = createBot({
    Client: FakeClient,
    LocalAuth: FakeLocalAuth,
    logger: (...a) => logs.push(a.join(' ')),
    env: {
      WHATSAPP_BOT_TOKEN: TOKEN,
      SESSION_DIR: sessionDir,
      PAIR_TTL_MS: '300',
      PAIR_RETRY_MS: '200',
      CODE_WAIT_MS: '200',
      RETIRE_WAIT_MS: '50',
      GAP_MIN_MS: '1',
      GAP_MAX_MS: '2',
      TYPING_MAX_MS: '1',
      SEND_TIMEOUT_MS: '500',
      CONFIRM_WAIT_MS: '300',
      CONFIRM_POLL_MS: '20',
      RECONNECT_BASE_MS: '10',
      RECONNECT_JITTER_MS: '1',
      ...extraEnv,
    },
  });
  await bot.start();
  if (clients[0]) clients[0].emit('ready'); // the restored session comes up
  server = bot.app.listen(0, '127.0.0.1');
  await new Promise((r) => server.once('listening', r));
  base = `http://127.0.0.1:${server.address().port}`;
}

async function stop() {
  server?.close();
  await bot?.shutdown();
  fs.rmSync(dir, { recursive: true, force: true });
}

describe('whatsapp-bot admin: number change', () => {
  beforeEach(async () => {
    FakeClient.noCode = false;
    FakeClient.sendMode = 'ok';
    FakeClient.withChat = true;
    await stop().catch(() => {});
    await boot();
  });
  after(stop);

  it('admin endpoints need the bearer token (constant-time compare)', async () => {
    for (const [p, m] of [['/admin/status', 'GET'], ['/admin/pair', 'POST'], ['/admin/cancel', 'POST'], ['/admin/logout', 'POST']]) {
      assert.equal((await req(p, { method: m, token: null })).status, 401);
      assert.equal((await req(p, { method: m, token: 'wrong-token-wrong-token-wrong' })).status, 401);
    }
    assert.equal(clients.length, 1, 'no new session started');
  });

  it('status shows the active number', async () => {
    const s = await json(await req('/admin/status'));
    assert.deepEqual(s.body, { ready: true, phone: OLD, pairing: 'idle', expiresAt: null, pairingPhone: null, error: null, mode: null, qr: null });
  });

  it('validates the new number (77XXXXXXXXX)', async () => {
    for (const phone of ['123', '79991234567', '7701111223', 'abc']) {
      assert.equal((await req('/admin/pair', { method: 'POST', body: { phone } })).status, 400, phone);
    }
    assert.equal((await req('/admin/pair', { method: 'POST', body: { phone: OLD } })).status, 409, 'already active');
  });

  it('success: code returned, old keeps sending until new is ready, then switch + old destroyed and removed', async () => {
    const old = clients[0];
    const r = await json(await req('/admin/pair', { method: 'POST', body: { phone: '8 702 444 55 66' } }));
    assert.equal(r.status, 200);
    assert.equal(r.body.code, CODE);
    assert.ok(Date.parse(r.body.expiresAt) > Date.now());
    const cand = lastClient();
    assert.notEqual(cand, old);
    assert.equal(cand.opts.pairWithPhoneNumber.phoneNumber, NEW);
    assert.notEqual(cand.clientId, old.clientId, 'separate LocalAuth session');

    let s = (await json(await req('/admin/status'))).body;
    assert.equal(s.pairing, 'waiting');
    assert.equal(s.phone, OLD);
    assert.equal((await json(await fetch(base + '/health'))).body.switching, true);

    // during the change OTPs still go through the OLD number
    assert.equal((await req('/send', { method: 'POST', body: { phone: '+77075550000', message: 'QOIMA 123456' } })).status, 200);
    assert.equal(old.sent.length, 1);
    assert.equal(cand.sent.length, 0);

    cand.emit('ready');
    await tick(120);
    s = (await json(await req('/admin/status'))).body;
    assert.deepEqual([s.ready, s.phone, s.pairing], [true, NEW, 'idle']);
    assert.equal(old.destroyed, true);
    assert.equal(fs.existsSync(old.sessionDir), false, 'old session dir removed');
    assert.equal(fs.existsSync(cand.sessionDir), true);
    const state = JSON.parse(fs.readFileSync(path.join(dir, 'wa-bot-state.json'), 'utf8'));
    assert.deepEqual(state, { clientId: cand.clientId, phone: NEW, configured: true });

    assert.equal((await req('/send', { method: 'POST', body: { phone: '+77075550001', message: 'QOIMA 654321' } })).status, 200);
    assert.equal(cand.sent.length, 1, 'sending switched to the new number');
    assert.equal(old.sent.length, 1);
  });

  it('timeout: the change is dropped, old number untouched', async () => {
    const old = clients[0];
    await req('/admin/pair', { method: 'POST', body: { phone: NEW } });
    const cand = lastClient();
    await tick(400); // PAIR_TTL_MS = 300
    const s = (await json(await req('/admin/status'))).body;
    assert.deepEqual([s.ready, s.phone, s.pairing, s.error], [true, OLD, 'failed', 'TIMEOUT']);
    assert.equal(cand.destroyed, true);
    assert.equal(fs.existsSync(cand.sessionDir), false);
    assert.equal(old.destroyed, false);
    assert.equal(fs.existsSync(old.sessionDir), true);
    cand.emit('ready'); // late ready must not switch anything
    await tick();
    assert.equal((await json(await req('/admin/status'))).body.phone, OLD);
  });

  it('no code from WhatsApp → 504, old number untouched', async () => {
    FakeClient.noCode = true;
    const r = await req('/admin/pair', { method: 'POST', body: { phone: NEW } });
    assert.equal(r.status, 504);
    assert.equal(clients[0].destroyed, false);
    assert.equal((await json(await req('/admin/status'))).body.phone, OLD);
  });

  it('cancel: candidate destroyed, old stays', async () => {
    await req('/admin/pair', { method: 'POST', body: { phone: NEW } });
    const cand = lastClient();
    const r = await json(await req('/admin/cancel', { method: 'POST' }));
    assert.equal(r.body.pairing, 'idle');
    assert.equal(r.body.phone, OLD);
    assert.equal(cand.destroyed, true);
    assert.equal(fs.existsSync(cand.sessionDir), false);
    assert.equal(clients[0].destroyed, false);
  });

  it('a second /admin/pair within the retry window → 429, only one change at a time', async () => {
    assert.equal((await req('/admin/pair', { method: 'POST', body: { phone: NEW } })).status, 200);
    const r = await json(await req('/admin/pair', { method: 'POST', body: { phone: '77027778899' } }));
    assert.equal(r.status, 429);
    assert.equal(r.body.error, 'TOO_SOON');
    assert.ok(r.body.retryAfter >= 1);
    assert.equal(clients.length, 2, 'no extra session');
    await tick(250); // after the window a new request replaces the pending one
    const first = lastClient();
    assert.equal((await req('/admin/pair', { method: 'POST', body: { phone: '77027778899' } })).status, 200);
    assert.equal(first.destroyed, true);
    assert.equal(clients.length, 3);
  });

  it('logout: device unlinked, session removed, nothing active, survives restart', async () => {
    const old = clients[0];
    const r = await json(await req('/admin/logout', { method: 'POST' }));
    assert.deepEqual([r.body.ready, r.body.phone], [false, null]);
    assert.equal(old.loggedOut, true);
    assert.equal(old.destroyed, true);
    assert.equal(fs.existsSync(old.sessionDir), false);
    assert.equal((await req('/send', { method: 'POST', body: { phone: '+77075550000', message: 'QOIMA 123456' } })).status, 503);
    const state = JSON.parse(fs.readFileSync(path.join(dir, 'wa-bot-state.json'), 'utf8'));
    assert.deepEqual(state, { clientId: null, phone: '', configured: true });
  });

  it('the pairing code never reaches the logs or the disk', async () => {
    await req('/admin/pair', { method: 'POST', body: { phone: NEW } });
    lastClient().emit('ready');
    await tick(120);
    assert.equal(logs.some((l) => l.includes(CODE)), false, 'code in logs');
    const files = fs.readdirSync(dir, { recursive: true }).map((f) => path.join(dir, f)).filter((f) => fs.statSync(f).isFile());
    for (const f of files) assert.equal(fs.readFileSync(f, 'utf8').includes(CODE), false, `code in ${f}`);
  });
});

describe('whatsapp-bot startup', () => {
  after(stop);

  it('env PAIR_PHONE is used only when there is no state yet', async () => {
    await stop().catch(() => {});
    await boot({ PAIR_PHONE: '77019998877' }, null);
    assert.equal(clients[0].opts.pairWithPhoneNumber.phoneNumber, '77019998877');
    await stop();
    await boot({ PAIR_PHONE: '77019998877' }, { clientId: null, phone: '', configured: true });
    assert.equal(clients.length, 0, 'after logout PAIR_PHONE does not re-link');
  });
});

// ── Баг 1: Chromium singleton lock-тары редеплойдан кейін қалып қояды ────────
function makeLink(target, at) {
  try {
    fs.symlinkSync(target, at); // Chromium: SingletonLock -> «hostname-pid» (usually dangling)
    return 'symlink';
  } catch {
    fs.writeFileSync(at, ''); // Windows without symlink rights: a plain file still tests the logic
    return 'file';
  }
}

describe('Chromium profile locks (Code 21 after SIGTERM/redeploy)', () => {
  after(stop);

  it('clearChromiumLocks removes Singleton* recursively, keeps session data, ignores a missing dir', () => {
    const d = fs.mkdtempSync(path.join(os.tmpdir(), 'qoima-lock-'));
    try {
      fs.mkdirSync(path.join(d, 'Default', 'IndexedDB'), { recursive: true });
      fs.writeFileSync(path.join(d, 'Default', 'Cookies'), 'data');
      fs.writeFileSync(path.join(d, 'Default', 'IndexedDB', 'wa.ldb'), 'data');
      fs.writeFileSync(path.join(d, 'Local State'), '{}');
      makeLink('old-host-12345', path.join(d, 'SingletonLock'));
      makeLink('/tmp/gone/SingletonSocket', path.join(d, 'SingletonSocket'));
      fs.writeFileSync(path.join(d, 'SingletonCookie'), '');
      makeLink('old-host-1', path.join(d, 'Default', 'SingletonLock'));

      const removed = clearChromiumLocks(d);
      assert.equal(removed.length, 4);
      for (const n of CHROMIUM_LOCK_FILES) {
        assert.throws(() => fs.lstatSync(path.join(d, n)), /ENOENT/, `${n} still there`);
      }
      assert.throws(() => fs.lstatSync(path.join(d, 'Default', 'SingletonLock')), /ENOENT/);
      assert.equal(fs.readFileSync(path.join(d, 'Default', 'Cookies'), 'utf8'), 'data');
      assert.equal(fs.readFileSync(path.join(d, 'Default', 'IndexedDB', 'wa.ldb'), 'utf8'), 'data');
      assert.ok(fs.existsSync(path.join(d, 'Local State')));
      assert.deepEqual(clearChromiumLocks(d), [], 'second run is a no-op');
      assert.deepEqual(clearChromiumLocks(path.join(d, 'no-such-dir')), []);
    } finally {
      fs.rmSync(d, { recursive: true, force: true });
    }
  });

  it('locks are cleared before the first start AND before every reconnect', async () => {
    await stop().catch(() => {});
    // a session left by a killed container
    const pre = fs.mkdtempSync(path.join(os.tmpdir(), 'qoima-wa-pre-'));
    const sess = path.join(pre, '.wwebjs_auth', 'session-old1');
    fs.mkdirSync(path.join(sess, 'Default'), { recursive: true });
    fs.writeFileSync(path.join(sess, 'Default', 'Cookies'), 'keep');
    for (const n of CHROMIUM_LOCK_FILES) makeLink('dead-host-1', path.join(sess, n));
    fs.writeFileSync(path.join(pre, 'wa-bot-state.json'), JSON.stringify({ clientId: 'old1', phone: OLD, configured: true }));

    clients.length = 0;
    logs = [];
    dir = pre;
    bot = createBot({
      Client: FakeClient,
      LocalAuth: FakeLocalAuth,
      logger: (...a) => logs.push(a.join(' ')),
      env: { WHATSAPP_BOT_TOKEN: TOKEN, SESSION_DIR: path.join(pre, '.wwebjs_auth'), RECONNECT_BASE_MS: '10', RECONNECT_JITTER_MS: '1' },
    });
    server = null;
    await bot.start();
    assert.deepEqual(clients[0].locksAtInit, [], 'Chromium saw a lock on first start');
    assert.equal(fs.readFileSync(path.join(sess, 'Default', 'Cookies'), 'utf8'), 'keep', 'session data kept');
    assert.ok(logs.some((l) => l.includes('stale Chromium lock')));

    // the browser crashes and leaves its locks again → reconnect must clear them too
    clients[0].emit('ready');
    for (const n of CHROMIUM_LOCK_FILES) makeLink('dead-host-2', path.join(sess, n));
    clients[0].emit('disconnected', 'NAVIGATION');
    await tick(150);
    assert.equal(clients.length, 2, 'reconnect created a new client');
    assert.equal(clients[0].destroyed, true);
    assert.deepEqual(clients[1].locksAtInit, [], 'Chromium saw a lock on reconnect');
    assert.equal(clients[1].clientId, 'old1', 'same session reused');
  });
});

// ── Баг 2: «sent» без подтверждения больше не считается успехом ─────────────
describe('send confirmation (ack)', () => {
  beforeEach(async () => {
    FakeClient.noCode = false;
    FakeClient.sendMode = 'ok';
    FakeClient.withChat = true;
    await stop().catch(() => {});
    await boot();
  });
  after(stop);

  const send = (phone = '+77075550000', message = 'QOIMA 123456') => req('/send', { method: 'POST', body: { phone, message } });
  const noSecrets = () => {
    for (const l of logs.filter((x) => x.startsWith('[wa]'))) {
      assert.equal(/7707555\d{4}/.test(l), false, `phone in log: ${l}`);
      assert.equal(/\d{6}/.test(l.replace(/ack=-?\d/, '')), false, `code in log: ${l}`);
      assert.equal(l.includes('QOIMA'), false, `text in log: ${l}`);
    }
  };

  it('message object with ack >= 1 → 200 with its id', async () => {
    const r = await json(await send());
    assert.equal(r.status, 200);
    assert.match(r.body.id, /^true_77075550000@c\.us_m1$/);
  });

  it('ack pending, confirmed a moment later → 200', async () => {
    FakeClient.sendMode = 'pending_then_ok';
    assert.equal((await send()).status, 200);
  });

  it('ack never leaves pending → 502 SEND_UNCONFIRMED (logged without number/text)', async () => {
    FakeClient.sendMode = 'pending_forever';
    const r = await json(await send());
    assert.deepEqual([r.status, r.body.error], [502, 'SEND_UNCONFIRMED']);
    assert.ok(logs.some((l) => l.includes('[wa] send unconfirmed: reason=no_ack ack=0 msgObject=yes')), logs.join('\n'));
    noSecrets();
  });

  it('ack = -1 (WhatsApp error) → 502 SEND_UNCONFIRMED immediately', async () => {
    FakeClient.sendMode = 'error';
    const t0 = Date.now();
    const r = await json(await send());
    assert.deepEqual([r.status, r.body.error], [502, 'SEND_UNCONFIRMED']);
    assert.ok(Date.now() - t0 < 250, 'did not wait for the full confirmation window');
    assert.ok(logs.some((l) => l.includes('reason=ack_error ack=-1')));
  });

  it('no message object, but the message is in the chat with ack >= 1 → 200 (confirmed via history)', async () => {
    FakeClient.sendMode = 'no_object';
    const r = await json(await send());
    assert.equal(r.status, 200);
    assert.ok(logs.some((l) => l.includes('confirmed via chat history')));
    noSecrets();
  });

  it('no message object and nothing in the chat → 502 SEND_UNCONFIRMED (the old bug answered 2xx)', async () => {
    FakeClient.sendMode = 'no_object_lost';
    const r = await json(await send());
    assert.deepEqual([r.status, r.body.error], [502, 'SEND_UNCONFIRMED']);
    assert.ok(logs.some((l) => l.includes('reason=not_found ack=none msgObject=no chat=yes')), logs.join('\n'));
    assert.equal(logs.some((l) => l.includes('the library returned no message object')), false);
    noSecrets();
  });

  it('no message object and the chat cannot be opened → 502, chat=no in the log', async () => {
    FakeClient.sendMode = 'no_object';
    FakeClient.withChat = false;
    const r = await json(await send());
    assert.deepEqual([r.status, r.body.error], [502, 'SEND_UNCONFIRMED']);
    assert.ok(logs.some((l) => l.includes('msgObject=no chat=no')));
  });

  it('an older message with the same text does not count as confirmation', async () => {
    FakeClient.sendMode = 'no_object_lost';
    const c = clients[0];
    c.history.push({ id: { _serialized: 'old' }, body: 'QOIMA 123456', fromMe: true, ack: 3, timestamp: Math.floor(Date.now() / 1000) - 3600 });
    assert.equal((await send()).status, 502);
  });

  it('an unconfirmed send still counts toward the per-recipient limit', async () => {
    FakeClient.sendMode = 'no_object_lost';
    for (let i = 0; i < 3; i++) assert.equal((await send()).status, 502);
    const r = await json(await send());
    assert.deepEqual([r.status, r.body.error], [429, 'RECIPIENT_LIMIT_10MIN']);
  });
});

// ── initialize timeout: longer wait + the reason is visible in the log ──────
describe('WhatsApp Web init timeout (Railway: «Waiting failed: 30000ms exceeded»)', () => {
  after(stop);

  it('authTimeoutMs is raised (default 50 s, below CODE_WAIT_MS)', async () => {
    await stop().catch(() => {});
    await boot();
    assert.equal(clients[0].opts.authTimeoutMs, 180, 'capped at 90% of CODE_WAIT_MS (200) in tests');
    await stop();
    await boot({ CODE_WAIT_MS: '60000' });
    assert.equal(clients[0].opts.authTimeoutMs, 50000);
  });

  it('pair init failure → 502 PAIR_FAILED at once, log has the error text and the socket state', async () => {
    await stop().catch(() => {});
    await boot();
    const origInit = FakeClient.prototype.initialize;
    FakeClient.prototype.initialize = async function () {
      this.pupPage = { evaluate: async () => 'OPENING' };
      throw 'auth timeout'; // whatsapp-web.js throws plain strings here
    };
    try {
      const t0 = Date.now();
      const r = await json(await req('/admin/pair', { method: 'POST', body: { phone: NEW } }));
      assert.deepEqual([r.status, r.body.error], [502, 'PAIR_FAILED']);
      assert.ok(Date.now() - t0 < 150, 'did not wait for CODE_WAIT_MS');
      assert.ok(logs.some((l) => l.includes('[pair] initialize failed: auth timeout (socket=OPENING)')), logs.join('\n'));
      const s = (await json(await req('/admin/status'))).body;
      assert.deepEqual([s.pairing, s.error, s.phone], ['failed', 'INIT_FAILED', OLD]);
    } finally {
      FakeClient.prototype.initialize = origInit;
    }
  });
});

// ── QR арқылы байланыстыру (pairing code-ты WhatsApp бермегенде) ────────────
describe('whatsapp-bot admin: link by QR', () => {
  beforeEach(async () => {
    FakeClient.noCode = false;
    FakeClient.qrOnInit = false;
    FakeClient.sendMode = 'ok';
    FakeClient.withChat = true;
    await stop().catch(() => {});
    await boot();
    FakeClient.qrOnInit = true; // only the candidate (no pairWithPhoneNumber) shows a QR
  });
  after(async () => {
    FakeClient.qrOnInit = false;
    await stop();
  });

  it('needs the token', async () => {
    assert.equal((await req('/admin/pair-qr', { method: 'POST', token: null })).status, 401);
  });

  it('QR returned without a number, rotates in /admin/status, old number keeps sending', async () => {
    const old = clients[0];
    const r = await json(await req('/admin/pair-qr', { method: 'POST' }));
    assert.equal(r.status, 200);
    assert.equal(r.body.qr, QR1);
    assert.ok(Date.parse(r.body.expiresAt) > Date.now());
    const cand = lastClient();
    assert.equal(cand.opts.pairWithPhoneNumber, undefined, 'QR mode must not request a pairing code');
    assert.notEqual(cand.clientId, old.clientId);

    let s = (await json(await req('/admin/status'))).body;
    assert.deepEqual([s.pairing, s.mode, s.qr, s.phone], ['waiting', 'qr', QR1, OLD]);
    cand.emit('qr', QR2); // WhatsApp rotates the QR
    s = (await json(await req('/admin/status'))).body;
    assert.equal(s.qr, QR2);

    assert.equal((await req('/send', { method: 'POST', body: { phone: '+77075550000', message: 'QOIMA 123456' } })).status, 200);
    assert.equal(old.sent.length, 1);
  });

  it('scan → the number is learned from the session, sending switches, old removed', async () => {
    const old = clients[0];
    await req('/admin/pair-qr', { method: 'POST' });
    const cand = lastClient();
    cand.info = { wid: { user: NEW, _serialized: `${NEW}@c.us` } };
    cand.emit('ready');
    await tick(120);
    const s = (await json(await req('/admin/status'))).body;
    assert.deepEqual([s.ready, s.phone, s.pairing, s.qr], [true, NEW, 'idle', null]);
    assert.equal(old.destroyed, true);
    assert.equal(fs.existsSync(old.sessionDir), false);
    const state = JSON.parse(fs.readFileSync(path.join(dir, 'wa-bot-state.json'), 'utf8'));
    assert.deepEqual(state, { clientId: cand.clientId, phone: NEW, configured: true });
    assert.equal((await req('/send', { method: 'POST', body: { phone: '+77075550001', message: 'QOIMA 654321' } })).status, 200);
    assert.equal(cand.sent.length, 1);
  });

  it('not scanned in time → failed QR, QR gone from status, old number untouched', async () => {
    await req('/admin/pair-qr', { method: 'POST' });
    const cand = lastClient();
    await tick(400); // PAIR_TTL_MS = 300
    const s = (await json(await req('/admin/status'))).body;
    assert.deepEqual([s.ready, s.phone, s.pairing, s.error, s.qr, s.mode], [true, OLD, 'failed', 'TIMEOUT', null, 'qr']);
    assert.equal(cand.destroyed, true);
    assert.equal(clients[0].destroyed, false);
  });

  it('no QR from WhatsApp → 504 PAIR_QR_TIMEOUT', async () => {
    FakeClient.qrOnInit = false;
    const r = await json(await req('/admin/pair-qr', { method: 'POST' }));
    assert.deepEqual([r.status, r.body.error], [504, 'PAIR_QR_TIMEOUT']);
    assert.equal((await json(await req('/admin/status'))).body.error, 'QR_TIMEOUT');
  });

  it('shares the retry window with /admin/pair; cancel drops the QR', async () => {
    assert.equal((await req('/admin/pair-qr', { method: 'POST' })).status, 200);
    assert.equal((await req('/admin/pair', { method: 'POST', body: { phone: NEW } })).status, 429);
    const cand = lastClient();
    const c = await json(await req('/admin/cancel', { method: 'POST' }));
    assert.deepEqual([c.body.pairing, c.body.qr], ['idle', null]);
    assert.equal(cand.destroyed, true);
  });

  it('the QR never reaches the logs or the disk', async () => {
    await req('/admin/pair-qr', { method: 'POST' });
    const cand = lastClient();
    cand.emit('qr', QR2);
    cand.info = { wid: { user: NEW } };
    cand.emit('ready');
    await tick(120);
    for (const q of [QR1, QR2]) assert.equal(logs.some((l) => l.includes(q) || l.includes('qr-ref')), false, 'QR in logs');
    const files = fs.readdirSync(dir, { recursive: true }).map((f) => path.join(dir, f)).filter((f) => fs.statSync(f).isFile());
    for (const f of files) assert.equal(fs.readFileSync(f, 'utf8').includes('qr-ref'), false, `QR in ${f}`);
  });
});

// ── шығып кеткен сессияны Railway логындағы QR-мен басқа нөмірге қайта байланыстыру ──
describe('whatsapp-bot: re-linked from the log QR with another phone', () => {
  beforeEach(async () => {
    FakeClient.noCode = false;
    FakeClient.qrOnInit = false;
    FakeClient.sendMode = 'ok';
    FakeClient.withChat = true;
    await stop().catch(() => {});
    await boot();
  });
  after(stop);

  it('ready with a different account → status, state file and later restarts use the real number', async () => {
    const active = clients[0];
    active.emit('disconnected', 'LOGOUT');
    active.emit('qr', QR1); // the session waits for a scan (GET /qr / Railway logs)
    active.info = { wid: { user: NEW, _serialized: `${NEW}@c.us` } };
    active.emit('ready');
    const s = (await json(await req('/admin/status'))).body;
    assert.deepEqual([s.ready, s.phone], [true, NEW]);
    const saved = JSON.parse(fs.readFileSync(path.join(dir, 'wa-bot-state.json'), 'utf8'));
    assert.deepEqual([saved.clientId, saved.phone], ['old1', NEW], 'same session dir, new number');
    assert.ok(logs.some((l) => l.includes('linked number changed: 7701***33 -> 7702***66')), logs.join('\n'));
    assert.ok(!logs.join('\n').includes(NEW) && !logs.join('\n').includes(OLD), 'numbers are masked in logs');
  });

  it('same account (or no info yet) → nothing rewritten', async () => {
    const before = fs.readFileSync(path.join(dir, 'wa-bot-state.json'), 'utf8');
    clients[0].info = { wid: { user: OLD } };
    clients[0].emit('ready');
    assert.equal(fs.readFileSync(path.join(dir, 'wa-bot-state.json'), 'utf8'), before);
    assert.equal((await json(await req('/admin/status'))).body.phone, OLD);
    assert.ok(!logs.some((l) => l.includes('linked number changed')));
  });
});
