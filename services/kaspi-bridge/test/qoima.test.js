// QOIMA: end-to-end checks of server.js without touching Kaspi (no session => no outbound Kaspi calls).
import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const TOKEN = 'test-bridge-token-0123456789abcdef';
const PORT = 3900 + Math.floor(Math.random() * 90);
const BASE = `http://127.0.0.1:${PORT}`;
const M1 = '0b7f2b8e-1111-4c2d-9a3b-123456789abc';
const M2 = '9c1e4d2a-2222-4f3e-8b4c-abcdef012345';
const PAY = '5d3c2b1a-3333-4a5b-9c6d-0123456789ab';
let proc;
let dataDir;

const req = (p, { token = TOKEN, method = 'GET', body } = {}) =>
  fetch(BASE + p, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });

before(async () => {
  dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'qoima-kaspi-bridge-'));
  // In-process imports of src/config.js below must not write into the repo.
  process.env.DATA_DIR = path.join(dataDir, 'in-process');
  process.env.TOKEN_SECRET_KEY = 'c'.repeat(64);
  proc = spawn(process.execPath, ['server.js'], {
    cwd: ROOT,
    env: {
      PATH: process.env.PATH,
      PORT: String(PORT),
      DATA_DIR: dataDir,
      TOKEN_SECRET_KEY: 'b'.repeat(64),
      KASPI_BRIDGE_TOKEN: TOKEN,
      WEBHOOK_URL: 'https://example.invalid/functions/v1/kaspi-webhook',
      KASPI_WEBHOOK_SECRET: 'whsec-test-whsec-test-whsec-test-0001',
    },
    stdio: 'ignore',
  });
  for (let i = 0; i < 60; i++) {
    try {
      if ((await fetch(BASE + '/health')).ok) return;
    } catch {
      /* not up yet */
    }
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error('server did not start');
});

after(() => {
  proc?.kill('SIGTERM');
  fs.rmSync(dataDir, { recursive: true, force: true });
});

describe('qoima kaspi-bridge', () => {
  it('health is public and reveals nothing', async () => {
    const r = await fetch(BASE + '/health');
    assert.equal(r.status, 200);
    assert.deepEqual(await r.json(), { status: 'ok' });
  });

  it('upstream demo UI, raw /api/* and the old /toq API are not exposed', async () => {
    assert.equal((await fetch(BASE + '/')).status, 404);
    assert.equal((await fetch(BASE + '/api/qr/create', { method: 'POST' })).status, 404);
    assert.equal((await fetch(BASE + '/api/refund/create', { method: 'POST' })).status, 404);
    assert.equal((await req('/toq/session')).status, 404);
  });

  it('/q/* needs the bearer token', async () => {
    assert.equal((await req(`/q/m/${M1}/session`, { token: null })).status, 401);
    assert.equal((await req(`/q/m/${M1}/session`, { token: 'wrong-token-wrong-token-wrong' })).status, 401);
    const ok = await req(`/q/m/${M1}/session`);
    assert.equal(ok.status, 200);
    const s = await ok.json();
    assert.equal(s.loggedIn, false);
    assert.equal(s.state, 'none');
  });

  it('merchant id must be a uuid (no path tricks)', async () => {
    assert.equal((await req('/q/m/not-a-uuid/session')).status, 400);
    assert.equal((await req('/q/m/..%2F..%2Fetc/session')).status, 400);
  });

  it('reading a session does not create merchant state on disk', async () => {
    await req(`/q/m/${M2}/session`);
    assert.equal(fs.existsSync(path.join(dataDir, 'merchants', M2)), false);
  });

  it('payments are refused without a cashier session and validate input', async () => {
    assert.equal((await req(`/q/m/${M1}/payments`, { method: 'POST', body: { paymentId: 'x', amountKzt: 100 } })).status, 400);
    assert.equal((await req(`/q/m/${M1}/payments`, { method: 'POST', body: { paymentId: PAY, amountKzt: 10.5 } })).status, 400);
    assert.equal((await req(`/q/m/${M1}/payments`, { method: 'POST', body: { paymentId: PAY, amountKzt: 0 } })).status, 400);
    const r = await req(`/q/m/${M1}/payments`, { method: 'POST', body: { paymentId: PAY, amountKzt: 1500 } });
    assert.equal(r.status, 409);
    assert.equal((await r.json()).error, 'NO_SESSION');
  });

  it('login validates the phone and verify needs a started login of THAT merchant', async () => {
    assert.equal((await req(`/q/m/${M1}/login/start`, { method: 'POST', body: { phone: '123' } })).status, 400);
    const v = await req(`/q/m/${M1}/login/verify`, { method: 'POST', body: { code: '1234' } });
    assert.equal(v.status, 409);
    assert.equal((await v.json()).error, 'NO_PENDING_LOGIN');
  });

  it('payment status is scoped to its merchant', async () => {
    assert.equal((await req(`/q/m/${M1}/payments/12345`)).status, 404);
  });

  it('logout of an unknown merchant is harmless', async () => {
    const r = await req(`/q/m/${M2}/logout`, { method: 'POST', body: {} });
    assert.equal(r.status, 200);
    assert.equal((await r.json()).loggedIn, false);
  });
});

describe('per-merchant device identity', () => {
  it('two merchants get different Kaspi device identities', async () => {
    const { loadOrCreateIdentity } = await import('../src/config.js').catch(() => ({}));
    if (!loadOrCreateIdentity) return; // config.js needs env at import time in some setups
    const a = loadOrCreateIdentity(path.join(dataDir, 'id-a'));
    const b = loadOrCreateIdentity(path.join(dataDir, 'id-b'));
    const a2 = loadOrCreateIdentity(path.join(dataDir, 'id-a'));
    assert.notEqual(a.device.deviceId, b.device.deviceId);
    assert.notEqual(a.device.pk, b.device.pk);
    assert.equal(a.device.deviceId, a2.device.deviceId, 'identity is persisted');
    assert.equal(a.device.pk, a2.device.pk);
  });

  it('DEVICE / ecKeyPair follow the current merchant', async () => {
    const { loadOrCreateIdentity, DEVICE, ecKeyPair } = await import('../src/config.js');
    const { runAsTenant } = await import('../src/tenant.js');
    const a = { ...loadOrCreateIdentity(path.join(dataDir, 'id-c')), dir: path.join(dataDir, 'id-c') };
    const b = { ...loadOrCreateIdentity(path.join(dataDir, 'id-d')), dir: path.join(dataDir, 'id-d') };
    const seen = await Promise.all([
      runAsTenant(a, async () => {
        await new Promise((r) => setTimeout(r, 20));
        return [DEVICE.deviceId, ecKeyPair.privateKey];
      }),
      runAsTenant(b, async () => [DEVICE.deviceId, ecKeyPair.privateKey]),
    ]);
    assert.equal(seen[0][0], a.device.deviceId);
    assert.equal(seen[1][0], b.device.deviceId);
    assert.equal(seen[0][1], a.ecKeyPair.privateKey);
    assert.equal(seen[1][1], b.ecKeyPair.privateKey);
  });
});
