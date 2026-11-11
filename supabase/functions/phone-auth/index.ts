// ─── Qoima: телефонды КОДПЕН растау (Telegram + WhatsApp) ────────────────────
//
// POST /functions/v1/phone-auth      (Verify JWT = OFF — тіркелуге дейін шақырылады)
//   { action: "channels" }
//   { action: "request", phone, channel: "telegram"|"whatsapp", purpose: "register"|"reset"|"change_phone" }
//   { action: "verify",  requestId, code }          → { proof, phone }
//   { action: "reset",   proof, newPassword }       → { phone }
//
// proof қолданылуы:
//   register     → signUp метадеректерінде `otp_proof` (auth.users триггері тексереді, 0094)
//   reset        → осы функцияның "reset" әрекеті
//   change_phone → RPC change_phone_verified(p_proof) (сұраған қолданушыға ғана жарамды)
//
// ҚАУІПСІЗДІК:
//   • Код ашық сақталмайды: HMAC-SHA256(OTP_HASH_SECRET, "<requestId>:<код>").
//   • proof → кестеде тек sha256 хэші; бір рет қолданылады; 30 минут.
//   • Лимиттер БД-да (otp_issue, advisory lock): 60 с, 5/сағ, 12/тәулік, IP 20/сағ;
//     әр кодқа 5 әрекет.
//   • Telegram: код тек нөмір иесі ӨЗ контактісін бөліскен чатқа барады.
//   • Бот токендері, service_role — тек серверде (Supabase secrets).
//
// Secrets: OTP_HASH_SECRET (≥32), TELEGRAM_BOT_TOKEN, TELEGRAM_BOT_USERNAME,
//          WHATSAPP_BOT_URL, WHATSAPP_BOT_TOKEN, [TEST_OTP_PHONES, TEST_OTP_CODE]

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const OTP_SECRET = Deno.env.get("OTP_HASH_SECRET") ?? "";
const TG_TOKEN = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const TG_BOT = (Deno.env.get("TELEGRAM_BOT_USERNAME") ?? "qoimashybot").replace(/^@/, "");
const WA_URL = (Deno.env.get("WHATSAPP_BOT_URL") ?? "").replace(/\/+$/, "");
const WA_TOKEN = Deno.env.get("WHATSAPP_BOT_TOKEN") ?? "";
const TEST_CODE = Deno.env.get("TEST_OTP_CODE") ?? "";
const TEST_PHONES = (Deno.env.get("TEST_OTP_PHONES") ?? "")
  .split(",").map((s) => s.trim()).filter(Boolean);

const CODE_TTL = 300; // 5 минут
const LINK_TTL = 600; // Telegram-да нөмір бөлісуге 10 минут

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...CORS },
  });
}
const fail = (error: string, status = 400, extra: Record<string, unknown> = {}) =>
  json({ ok: false, error, ...extra }, status);

// ── крипто көмекшілері (Web Crypto) ──────────────────────────────────────────
const enc = new TextEncoder();
const hex = (buf: ArrayBuffer) =>
  [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");

async function hmacHex(message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw", enc.encode(OTP_SECRET), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  return hex(await crypto.subtle.sign("HMAC", key, enc.encode(message)));
}
async function sha256Hex(message: string): Promise<string> {
  return hex(await crypto.subtle.digest("SHA-256", enc.encode(message)));
}
function randomHex(bytes: number): string {
  const a = new Uint8Array(bytes);
  crypto.getRandomValues(a);
  return [...a].map((b) => b.toString(16).padStart(2, "0")).join("");
}
/** Біркелкі 6 таңбалы код (rejection sampling — модуль бұрмалауы жоқ). */
function randomCode(): string {
  const max = Math.floor(0xffffffff / 1_000_000) * 1_000_000;
  const a = new Uint32Array(1);
  do crypto.getRandomValues(a); while (a[0] >= max);
  return (a[0] % 1_000_000).toString().padStart(6, "0");
}

// ── нөмір ────────────────────────────────────────────────────────────────────
function normalizePhone(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  let d = raw.replace(/\D/g, "");
  if (d.length === 11 && d.startsWith("8")) d = "7" + d.slice(1);
  if (d.length === 10) d = "7" + d;
  return /^7\d{10}$/.test(d) ? "+" + d : null;
}
const maskPhone = (p: string) => p.length > 6 ? `${p.slice(0, 5)}***${p.slice(-2)}` : "***";
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// ── Supabase (service_role) ──────────────────────────────────────────────────
function svcHeaders(extra: Record<string, string> = {}): Record<string, string> {
  return {
    apikey: SERVICE_KEY,
    Authorization: `Bearer ${SERVICE_KEY}`,
    "Content-Type": "application/json",
    ...extra,
  };
}

class DbError extends Error {}

async function rpc<T = unknown>(fn: string, args: Record<string, unknown>): Promise<T> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: svcHeaders(),
    body: JSON.stringify(args),
  });
  if (!res.ok) {
    const t = await res.text().catch(() => "");
    console.error(`[phone-auth] rpc ${fn} failed ${res.status}: ${t.slice(0, 300)}`);
    throw new DbError(fn);
  }
  return await res.json() as T;
}

async function userFromJwt(req: Request): Promise<string | null> {
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return null;
  const res = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: ANON_KEY || SERVICE_KEY, Authorization: auth },
  });
  if (!res.ok) return null;
  const u = await res.json().catch(() => null);
  return typeof u?.id === "string" ? u.id : null;
}

async function featureOn(name: string): Promise<boolean> {
  try {
    return (await rpc<boolean>("feature_enabled", { p_name: name })) === true;
  } catch {
    return false;
  }
}

async function clientIpHash(req: Request): Promise<string | null> {
  // cf-connecting-ip-ті Cloudflare өзі қояды (клиент жалғай алмайды); болмаса XFF-тің біріншісі.
  const xf = req.headers.get("x-forwarded-for");
  const ip = (req.headers.get("cf-connecting-ip") ?? (xf ? xf.split(",")[0] : req.headers.get("x-real-ip")))?.trim();
  if (!ip || !/^[0-9a-fA-F:.]{3,45}$/.test(ip)) return null;
  return await hmacHex(`ip:${ip}`);
}

// ── Telegram ─────────────────────────────────────────────────────────────────
function tgCodeText(code: string): string {
  return `🔐 <b>QOIMA</b>\n\n` +
    `Растау коды: <b>${code}</b>\nКод подтверждения: <b>${code}</b>\n\n` +
    `Кодты ешкімге айтпаңыз — 5 минут жарамды.\n` +
    `Никому не сообщайте код — он действует 5 минут.`;
}

/** true — жіберілді; false — чат қолжетімсіз (бот бұғатталған т.б.). */
async function tgSend(chatId: number, code: string): Promise<boolean> {
  try {
    const res = await fetch(`https://api.telegram.org/bot${TG_TOKEN}/sendMessage`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ chat_id: chatId, text: tgCodeText(code), parse_mode: "HTML" }),
      signal: AbortSignal.timeout(10000),
    });
    const body = await res.json().catch(() => ({}));
    if (!body?.ok) {
      console.warn(`[phone-auth] telegram send failed: ${res.status} ${String(body?.description ?? "").slice(0, 120)}`);
      return false;
    }
    return true;
  } catch (e) {
    console.warn(`[phone-auth] telegram send error: ${(e as Error).message}`);
    return false;
  }
}

async function tgLinkFor(phone: string): Promise<number | null> {
  const res = await fetch(
    `${SUPABASE_URL}/rest/v1/telegram_links?phone=eq.${encodeURIComponent(phone)}&select=chat_id&limit=1`,
    { headers: svcHeaders() },
  );
  if (!res.ok) {
    console.error(`[phone-auth] telegram_links read failed ${res.status}`);
    throw new DbError("telegram_links");
  }
  const rows = await res.json().catch(() => []);
  const id = Array.isArray(rows) ? rows[0]?.chat_id : null;
  return typeof id === "number" ? id : null;
}

async function tgUnlink(phone: string): Promise<void> {
  await fetch(`${SUPABASE_URL}/rest/v1/telegram_links?phone=eq.${encodeURIComponent(phone)}`, {
    method: "DELETE",
    headers: svcHeaders(),
  }).catch(() => {});
}

// ── WhatsApp (өз ботымыз, Railway) ───────────────────────────────────────────
function waText(code: string): string {
  // Бот QOIMA + 6 таңбаны танып, мәтінді өзі ауыстырып жібереді (бірдей трафик азаяды).
  return `*QOIMA*\n\nРастау коды: *${code}*\nКод подтверждения: *${code}*\n\n` +
    `Кодты ешкімге айтпаңыз — 5 минут жарамды.\nНикому не сообщайте код — он действует 5 минут.`;
}

let waHealth: { at: number; ready: boolean } | null = null;
async function waReady(): Promise<boolean> {
  if (!WA_URL || !WA_TOKEN) return false;
  if (waHealth && Date.now() - waHealth.at < 30_000) return waHealth.ready;
  let ready = false;
  try {
    const res = await fetch(`${WA_URL}/health`, { signal: AbortSignal.timeout(4000) });
    const h = res.ok ? await res.json().catch(() => ({})) : {};
    // Суперадмин нөмірді ауыстырып жатқанда (switching) WhatsApp уақытша жасырылады — Telegram қалады.
    ready = h?.ready === true && h?.switching !== true;
    if (!res.ok) console.warn(`[phone-auth] whatsapp health ${res.status}`);
  } catch {
    ready = false;
  }
  waHealth = { at: Date.now(), ready };
  return ready;
}

/** null — жіберілді; әйтпесе қате коды. */
async function waSend(phone: string, code: string): Promise<string | null> {
  try {
    const res = await fetch(`${WA_URL}/send`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${WA_TOKEN}` },
      body: JSON.stringify({ phone, message: waText(code) }),
      // Бот «адамша» баяу жібереді (кезек + жазу анимациясы) — 50 с дейін.
      signal: AbortSignal.timeout(50_000),
    });
    if (res.ok) return null;
    const body = await res.json().catch(() => ({}));
    const err = String(body?.error ?? "");
    console.warn(`[phone-auth] whatsapp send failed ${res.status} ${err} -> ${maskPhone(phone)}`);
    if (err === "NOT_ON_WHATSAPP") return "not_on_whatsapp";
    if (res.status === 429) return "rate_limited";
    return "whatsapp_failed";
  } catch (e) {
    console.warn(`[phone-auth] whatsapp error: ${(e as Error).message}`);
    return "whatsapp_failed";
  }
}

// ── әрекеттер ────────────────────────────────────────────────────────────────
type Issue = { ok: boolean; error?: string; retry_after?: number };

function issueError(r: Issue): Response {
  if (r.error === "cooldown") return fail("cooldown", 429, { retryAfter: r.retry_after ?? 60 });
  if (r.error === "rate_limited") return fail("rate_limited", 429);
  return fail(r.error ?? "bad_request", 400);
}

async function handleChannels(): Promise<Response> {
  const whatsapp = (await featureOn("otp_whatsapp")) && (await waReady());
  return json({ ok: true, telegram: !!TG_TOKEN, whatsapp, botUsername: TG_BOT });
}

async function handleRequest(req: Request, body: Record<string, unknown>): Promise<Response> {
  const phone = normalizePhone(body.phone);
  const channel = body.channel;
  const purpose = body.purpose;
  if (!phone) return fail("bad_phone");
  if (channel !== "telegram" && channel !== "whatsapp") return fail("bad_channel");
  if (purpose !== "register" && purpose !== "reset" && purpose !== "change_phone") {
    return fail("bad_purpose");
  }

  // Мақсатқа сай тексеріс (код бекер жіберілмеуі үшін).
  let requester: string | null = null;
  const registered = await rpc<boolean>("phone_registered", { p_phone: phone });
  if (purpose === "register" && registered) return fail("phone_in_use", 409);
  if (purpose === "reset" && !registered) return fail("no_account", 404);
  if (purpose === "change_phone") {
    requester = await userFromJwt(req);
    if (!requester) return fail("not_authenticated", 401);
    if (registered) {
      const owner = await rpc<string | null>("account_id_for_phone", { p_phone: phone });
      return fail(owner === requester ? "same_phone" : "phone_in_use", 409);
    }
  }

  const ipHash = await clientIpHash(req);
  const testCode = TEST_CODE && /^\d{6}$/.test(TEST_CODE) && TEST_PHONES.includes(phone) ? TEST_CODE : null;
  const id = crypto.randomUUID();

  // ── WhatsApp ──
  if (channel === "whatsapp") {
    if (!testCode && !((await featureOn("otp_whatsapp")) && WA_URL && WA_TOKEN)) {
      return fail("channel_unavailable", 503);
    }
    const code = testCode ?? randomCode();
    const r = await rpc<Issue>("otp_issue", {
      p_id: id, p_phone: phone, p_channel: "whatsapp", p_purpose: purpose,
      p_code_hash: await hmacHex(`${id}:${code}`), p_link_token: null,
      p_ip_hash: ipHash, p_requester: requester, p_ttl_seconds: CODE_TTL,
    });
    if (!r.ok) return issueError(r);
    if (!testCode) {
      const err = await waSend(phone, code);
      if (err) {
        await rpc("otp_discard", { p_id: id }).catch(() => {});
        return fail(err, err === "rate_limited" ? 429 : 502);
      }
    }
    return json({ ok: true, requestId: id, status: "sent", channel, resendIn: 60, expiresIn: CODE_TTL });
  }

  // ── Telegram ──
  if (!TG_TOKEN) return fail("channel_unavailable", 503);
  const chatId = testCode ? null : await tgLinkFor(phone);
  if (testCode || chatId != null) {
    const code = testCode ?? randomCode();
    const r = await rpc<Issue>("otp_issue", {
      p_id: id, p_phone: phone, p_channel: "telegram", p_purpose: purpose,
      p_code_hash: await hmacHex(`${id}:${code}`), p_link_token: null,
      p_ip_hash: ipHash, p_requester: requester, p_ttl_seconds: CODE_TTL,
    });
    if (!r.ok) return issueError(r);
    if (testCode || await tgSend(chatId!, code)) {
      return json({ ok: true, requestId: id, status: "sent", channel, resendIn: 60, expiresIn: CODE_TTL });
    }
    // Бот бұғатталған / чат жоқ → байланысты өшіріп, нөмірді қайта бөлістіреміз.
    await rpc("otp_discard", { p_id: id }).catch(() => {});
    await tgUnlink(phone);
  }

  const linkToken = randomHex(20);
  const r = await rpc<Issue>("otp_issue", {
    p_id: id, p_phone: phone, p_channel: "telegram", p_purpose: purpose,
    p_code_hash: null, p_link_token: linkToken,
    p_ip_hash: ipHash, p_requester: requester, p_ttl_seconds: LINK_TTL,
  });
  if (!r.ok) return issueError(r);
  const start = `v_${linkToken}`;
  return json({
    ok: true, requestId: id, status: "need_link", channel, resendIn: 60, expiresIn: LINK_TTL,
    botUsername: TG_BOT,
    deepLink: `https://t.me/${TG_BOT}?start=${start}`,
    appLink: `tg://resolve?domain=${TG_BOT}&start=${start}`,
    startCommand: `/start ${start}`,
  });
}

async function handleVerify(body: Record<string, unknown>): Promise<Response> {
  const id = typeof body.requestId === "string" ? body.requestId : "";
  const code = typeof body.code === "string" ? body.code.replace(/\D/g, "") : "";
  if (!UUID_RE.test(id)) return fail("bad_request");
  if (!/^\d{6}$/.test(code)) return fail("wrong_code", 400, { attemptsLeft: null });

  const proof = randomHex(32);
  const r = await rpc<{ ok: boolean; error?: string; attempts_left?: number; phone?: string }>(
    "otp_check",
    { p_id: id, p_code_hash: await hmacHex(`${id}:${code}`), p_proof_hash: await sha256Hex(proof) },
  );
  if (!r.ok) {
    if (r.error === "wrong_code") return fail("wrong_code", 400, { attemptsLeft: r.attempts_left ?? 0 });
    return fail(r.error ?? "expired", r.error === "too_many_attempts" ? 429 : 400);
  }
  return json({ ok: true, proof, phone: r.phone });
}

async function handleReset(body: Record<string, unknown>): Promise<Response> {
  const proof = typeof body.proof === "string" ? body.proof : "";
  const password = typeof body.newPassword === "string" ? body.newPassword : "";
  if (!/^[0-9a-f]{64}$/.test(proof)) return fail("not_verified");
  if (password.length < 6 || password.length > 72) return fail("weak_password");

  const proofHash = await sha256Hex(proof);
  const phone = await rpc<string | null>("otp_peek", { p_proof_hash: proofHash, p_purpose: "reset" });
  if (!phone) return fail("not_verified");
  const uid = await rpc<string | null>("account_id_for_phone", { p_phone: phone });
  if (!uid) return fail("no_account", 404);

  const res = await fetch(`${SUPABASE_URL}/auth/v1/admin/users/${uid}`, {
    method: "PUT",
    headers: svcHeaders(),
    body: JSON.stringify({ password }),
  });
  if (!res.ok) {
    const t = await res.text().catch(() => "");
    console.error(`[phone-auth] password update failed ${res.status}: ${t.slice(0, 200)}`);
    return fail(/weak|short|password/i.test(t) ? "weak_password" : "update_failed", 400);
  }
  // Пароль ауысты — proof-ты жабамыз (қайта қолданылмайды).
  await rpc("otp_consume", { p_proof_hash: proofHash, p_purpose: "reset" }).catch(() => {});
  return json({ ok: true, phone });
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return fail("method_not_allowed", 405);
  if (OTP_SECRET.length < 32) {
    console.error("[phone-auth] OTP_HASH_SECRET is missing or shorter than 32 chars");
    return fail("not_configured", 503);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail("bad_request");
  }

  try {
    switch (body.action) {
      case "channels": return await handleChannels();
      case "request": return await handleRequest(req, body);
      case "verify": return await handleVerify(body);
      case "reset": return await handleReset(body);
      default: return fail("bad_action");
    }
  } catch (e) {
    if (!(e instanceof DbError)) console.error(`[phone-auth] unexpected: ${(e as Error).message}`);
    return fail("server_error", 500);
  }
});
