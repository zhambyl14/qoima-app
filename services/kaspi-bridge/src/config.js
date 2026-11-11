import 'dotenv/config';
import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { currentTenant } from './tenant.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT_DIR = path.resolve(__dirname, '..');

// Every file that must survive a redeploy lives in DATA_DIR (Railway Volume mounted at /data).
export const DATA_DIR = path.resolve(process.env.DATA_DIR || path.join(ROOT_DIR, 'data'));
fs.mkdirSync(DATA_DIR, { recursive: true });

export const PORT = process.env.PORT || 3000;

// ─── Device identity: ECDSA P-256 keypair (keypair.json) + device/install ids (device.json) ───
// QOIMA: one identity PER MERCHANT (DATA_DIR/merchants/<uuid>/), like a separate phone for every shop.
// The identity in DATA_DIR itself is only a fallback for code running outside a merchant context.

const writePrivate = (file, value) => fs.writeFileSync(file, JSON.stringify(value, null, 2), { mode: 0o600 });

export const loadOrCreateIdentity = (dir) => {
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  const keypairFile = path.join(dir, 'keypair.json');
  const deviceFile = path.join(dir, 'device.json');

  let ecKeyPair;
  if (fs.existsSync(keypairFile)) {
    const saved = JSON.parse(fs.readFileSync(keypairFile, 'utf8'));
    ecKeyPair = {
      privateKey: crypto.createPrivateKey({ key: Buffer.from(saved.privateKey, 'base64'), format: 'der', type: 'pkcs8' }),
      publicKey: crypto.createPublicKey({ key: Buffer.from(saved.publicKey, 'base64'), format: 'der', type: 'spki' }),
    };
  } else {
    ecKeyPair = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
    writePrivate(keypairFile, {
      privateKey: ecKeyPair.privateKey.export({ type: 'pkcs8', format: 'der' }).toString('base64'),
      publicKey: ecKeyPair.publicKey.export({ type: 'spki', format: 'der' }).toString('base64'),
    });
  }

  // Uncompressed EC public key point (base64)
  const pubKeyDer = ecKeyPair.publicKey.export({ type: 'spki', format: 'der' });
  const x509B64 = pubKeyDer.toString('base64');
  const pkB64 = pubKeyDer.slice(pubKeyDer.length - 65).toString('base64');
  const pkTagHash = crypto.createHash('md5').update(pkB64).digest('hex');

  let deviceId, installId, pinHash;
  if (fs.existsSync(deviceFile)) {
    ({ deviceId, installId, pinHash } = JSON.parse(fs.readFileSync(deviceFile, 'utf8')));
  } else {
    deviceId = crypto.randomUUID().toUpperCase();
    installId = crypto.randomUUID().toUpperCase();
    pinHash = crypto.createHash('md5').update(crypto.randomBytes(16)).digest('hex');
    writePrivate(deviceFile, { deviceId, installId, pinHash });
  }

  return {
    ecKeyPair,
    device: Object.freeze({ deviceId, installId, pk: pkB64, pkTag: pkTagHash, pinHash, x509: x509B64 }),
  };
};

const fallbackIdentity = loadOrCreateIdentity(DATA_DIR);
const identity = () => currentTenant() ?? fallbackIdentity;

// Upstream modules import these as plain objects; they now resolve to the current merchant's identity.
export const ecKeyPair = Object.freeze({
  get privateKey() {
    return identity().ecKeyPair.privateKey;
  },
  get publicKey() {
    return identity().ecKeyPair.publicKey;
  },
});

export const DEVICE = new Proxy(
  {},
  {
    get: (_t, prop) => identity().device[prop],
    has: (_t, prop) => prop in identity().device,
    ownKeys: () => Reflect.ownKeys(identity().device),
    getOwnPropertyDescriptor: (_t, prop) => {
      const d = Object.getOwnPropertyDescriptor(identity().device, prop);
      return d ? { ...d, configurable: true } : undefined;
    },
  },
);

// ─── Kaspi Base URLs ───

export const KASPI_ENTRANCE_URL = 'https://entrance-pay.kaspi.kz';
export const KASPI_MTOKEN_URL = 'https://mtoken.kaspi.kz';
export const KASPI_QRPAY_URL = 'https://qrpay.kaspi.kz';

// ─── App version & device constants ───
// Defaults match a known-good Kaspi Pay client. Override via .env if needed.
// ⚠️ The Kaspi API validates these parameters. Kaspi raises the minimum app version periodically; when it does,
// login fails at the phone step with view.onOpenAlarm.error.code = "OldVersionToUpdate" ("Обновите приложение,
// чтобы войти") for EVERY cashier. Fix: set APP_VERSION/APP_BUILD to the current Kaspi Pay iOS release (App Store
// version + its iOS build number) and restart. Kaspi moved to date-based versions after 4.116 (26.0907, 26.0914, …).
export const APP = {
  version: process.env.APP_VERSION || '26.1029',
  build: process.env.APP_BUILD || '1128',
  platform: process.env.APP_PLATFORM || 'iOS',
  platformVer: process.env.APP_PLATFORM_VER || '18.4',
  locale: process.env.APP_LOCALE || 'ru-RU',
  model: process.env.APP_MODEL || 'iPhone16,2',
  brand: process.env.APP_BRAND || 'Apple',
  deviceName: process.env.APP_DEVICE_NAME || 'iPhone',
  screenW: process.env.APP_SCREEN_W || '430.0',
  screenH: process.env.APP_SCREEN_H || '932.0',
  cfNetwork: process.env.APP_CFNETWORK || 'CFNetwork/3826.400.120',
  darwin: process.env.APP_DARWIN || 'Darwin/24.4.0',
};

export const UA_NATIVE = `Kaspi%20Pay/${APP.build} ${APP.cfNetwork} ${APP.darwin}`;
export const UA_BROWSER = `Mozilla/5.0 (iPhone; CPU iPhone OS ${APP.platformVer.replace('.', '_')} like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148`;

export const ENTRANCE_HEADERS_BASE = {
  Accept: 'application/json, text/plain, */*',
  'Content-Type': 'application/json',
  'Accept-Language': 'ru',
  'Accept-Encoding': 'gzip, deflate, br',
  Origin: KASPI_ENTRANCE_URL,
  'Sec-Fetch-Site': 'same-origin',
  'Sec-Fetch-Mode': 'cors',
  'Sec-Fetch-Dest': 'empty',
  'User-Agent': UA_BROWSER,
};

export { ROOT_DIR };
