// QOIMA — WhatsApp OTP bot entry point. All logic lives in bot.mjs (testable with a fake client).
// Contract: see the header of bot.mjs. Every endpoint except /health requires Bearer WHATSAPP_BOT_TOKEN.
//
// NOTE: whatsapp-web.js is an UNOFFICIAL client. WhatsApp can restrict or ban the sender number.
// Never log OTP codes, pairing codes or message bodies.

import qrcodeTerminal from 'qrcode-terminal';
import wweb from 'whatsapp-web.js';
import { createBot } from './bot.mjs';

const { Client, LocalAuth } = wweb;
const log = (...a) => console.log(new Date().toISOString(), ...a);

const PORT = Number(process.env.PORT) > 0 ? Number(process.env.PORT) : 3001;
const HOST = (process.env.HOST ?? '').trim() || '0.0.0.0';

let bot;
try {
  bot = createBot({
    Client,
    LocalAuth,
    onQrTerminal: (qr) => qrcodeTerminal.generate(qr, { small: true }),
  });
} catch (e) {
  console.error(`[fatal] ${e.message}. See .env.example`);
  process.exit(1);
}

const server = bot.app.listen(PORT, HOST, () => log(`[http] listening on ${HOST}:${PORT}`));
bot.start().catch((e) => log('[wa] start failed:', e?.message?.slice(0, 160)));

let shuttingDown = false;
async function shutdown(sig) {
  if (shuttingDown) return;
  shuttingDown = true;
  log(`[sys] ${sig}: shutting down`);
  server.close();
  await bot.shutdown().catch(() => {});
  process.exit(0);
}
process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('unhandledRejection', (e) => log('[sys] unhandledRejection:', e?.message?.slice(0, 160)));
