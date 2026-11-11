import 'dotenv/config';
import express from 'express';
import { PORT, DATA_DIR } from './src/config.js';
import { startPolling, stopPolling } from './src/polling.js';
import { loadWebhooks } from './src/webhookStore.js';
import { createQoimaRouter } from './qoima.mjs';

// ─── QOIMA kaspi-bridge: startup checks ───
const TOKEN = (process.env.KASPI_BRIDGE_TOKEN || '').trim();
if (!/^[0-9a-f]{64}$/i.test(process.env.TOKEN_SECRET_KEY || '')) {
  console.error('FATAL: TOKEN_SECRET_KEY must be 64 hex characters (32 bytes). See .env.example');
  process.exit(1);
}
if (TOKEN.length < 24) {
  console.error('FATAL: KASPI_BRIDGE_TOKEN is missing or too short (min 24 chars). See .env.example');
  process.exit(1);
}
if (!loadWebhooks().length) {
  console.warn('WARNING: WEBHOOK_URL / KASPI_WEBHOOK_SECRET not set — payments will NOT be reported to Qoima.');
}

const app = express();
app.disable('x-powered-by');
app.set('trust proxy', 1);
app.use(express.json({ limit: '16kb' }));

// Public: only the health check.
app.get('/health', (req, res) => res.json({ status: 'ok' }));

// QOIMA API (Bearer KASPI_BRIDGE_TOKEN). The upstream demo UI and raw /api/* routes are NOT mounted:
// they accept Kaspi tokens in headers and expose refunds.
app.use('/q', createQoimaRouter({ token: TOKEN }));

app.use((req, res) => res.status(404).json({ error: 'NOT_FOUND' }));

const server = app.listen(PORT, '0.0.0.0', () => {
  console.log(`\n  🟢 qoima kaspi-bridge listening on 0.0.0.0:${PORT} (data: ${DATA_DIR})\n`);
  startPolling();
});

let shuttingDown = false;
const shutdown = (sig) => {
  if (shuttingDown) return;
  shuttingDown = true;
  console.log(`[sys] ${sig}: shutting down`);
  stopPolling(); // persists tracked payments + pending webhook retries to DATA_DIR
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 8000).unref();
};
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
