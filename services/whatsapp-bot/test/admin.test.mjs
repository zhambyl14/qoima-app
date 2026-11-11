// Нөмірді қосымшадан ауыстыру: жалған whatsapp-web.js клиентімен (Chromium-сыз) тест.
import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createBot } from '../bot.mjs';

const TOKEN = 'test-wa-token-0123456789abcdef';
const OLD = '77011112233';
const NEW = '77024445566';
const CODE = 'QWER5678';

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
    fs.mkdirSync(this.sessionDir, { recursive: true });
    if (this.opts.pairWithPhoneNumber && !FakeClient.noCode) setImmediate(() => this.emit('code', CODE));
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
  async getChatById() {
    return null;
  }
  async sendMessage(chatId, body) {
    this.sent.push({ chatId, body });
    return { id: { id: `m${this.sent.length}` } };
  }
}
FakeClient.noCode = false;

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
    assert.deepEqual(s.body, { ready: true, phone: OLD, pairing: 'idle', expiresAt: null, pairingPhone: null, error: null });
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
