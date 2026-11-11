// ─── Qoima: WhatsApp бот нөмірін қосымшадан басқару (тек superadmin) ─────────
//
// POST /functions/v1/whatsapp-admin   (Verify JWT = ON болуы мүмкін — JWT ішінде қайта тексеріледі)
//   { action: "status" }                → { ready, phone, pairing, expiresAt, pairingPhone, error, mode, qr }
//   { action: "pair", phone: "77…" }    → { code, expiresAt }   (код тек осы жауапта, ешқайда жазылмайды)
//   { action: "pair_qr" }               → { qr, expiresAt }     QR арқылы (WhatsApp код бермесе); жаңарған QR —
//                                          status → qr. QR де құпия: аудитке/логқа жазылмайды.
//   { action: "cancel" }                → ағымдағы ауыстыруды тоқтату (ескі нөмір қалады)
//   { action: "logout" }                → бот нөмірін ажырату
//
// ҚАУІПСІЗДІК:
//   • Кім екені — /auth/v1/user (JWT); суперадмин екені — SQL is_superadmin()
//     ҚОЛДАНУШЫНЫҢ ӨЗ JWT-імен шақырылады (клиент деректері / user_metadata емес).
//   • Бот токені (WHATSAPP_BOT_TOKEN) тек осы функцияның secrets-інде.
//   • pair/cancel/logout → admin_audit_log (0096): кім, қашан, әрекет, нәтиже;
//     нөмір маскаланады, pairing-код ЖАЗЫЛМАЙДЫ.
//   • Бот қатесі «өшірулі» деп жасырылмайды — код/статус логқа жазылып, клиентке қайтады.
//
// Secrets: WHATSAPP_BOT_URL, WHATSAPP_BOT_TOKEN

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const WA_URL = (Deno.env.get("WHATSAPP_BOT_URL") ?? "").replace(/\/+$/, "");
const WA_TOKEN = Deno.env.get("WHATSAPP_BOT_TOKEN") ?? "";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...CORS },
  });
}
const fail = (error: string, status = 400, extra: Record<string, unknown> = {}) =>
  json({ ok: false, error, ...extra }, status);

const maskPhone = (p: string) => (p.length >= 7 ? `${p.slice(0, 4)}***${p.slice(-2)}` : "***");

/** Қолданушының uid-і; JWT жарамсыз болса null. */
async function callerUid(auth: string): Promise<string | null> {
  const res = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: ANON_KEY || SERVICE_KEY, Authorization: auth },
  });
  if (!res.ok) return null;
  const u = await res.json().catch(() => null);
  return typeof u?.id === "string" ? u.id : null;
}

/** SQL is_superadmin() — қолданушының өз JWT-імен (auth.uid() = сол адам). */
async function isSuperadmin(auth: string): Promise<boolean> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/is_superadmin`, {
    method: "POST",
    headers: { apikey: ANON_KEY || SERVICE_KEY, Authorization: auth, "Content-Type": "application/json" },
    body: "{}",
  });
  if (!res.ok) {
    console.error(`[whatsapp-admin] is_superadmin failed ${res.status}: ${(await res.text().catch(() => "")).slice(0, 200)}`);
    return false;
  }
  return (await res.json().catch(() => false)) === true;
}

async function audit(actor: string, action: string, details: Record<string, unknown>): Promise<void> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/admin_audit_log`, {
    method: "POST",
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
      Prefer: "return=minimal",
    },
    body: JSON.stringify({ actor_uid: actor, action, details }),
  });
  if (!res.ok) {
    console.error(`[whatsapp-admin] audit insert failed ${res.status}: ${(await res.text().catch(() => "")).slice(0, 200)}`);
  }
}

// deno-lint-ignore no-explicit-any
async function bot(method: "GET" | "POST", path: string, body?: unknown, timeoutMs = 15000): Promise<{ status: number; data: any }> {
  const res = await fetch(`${WA_URL}${path}`, {
    method,
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${WA_TOKEN}` },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(timeoutMs),
  });
  const data = await res.json().catch(() => ({}));
  return { status: res.status, data };
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return fail("method_not_allowed", 405);

  const auth = req.headers.get("Authorization") ?? "";
  if (!/^Bearer\s+\S+/.test(auth)) return fail("not_authenticated", 401);
  const uid = await callerUid(auth);
  if (!uid) return fail("not_authenticated", 401);
  if (!(await isSuperadmin(auth))) return fail("forbidden", 403);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail("bad_request");
  }
  const action = typeof body.action === "string" ? body.action : "";
  if (!["status", "pair", "pair_qr", "cancel", "logout"].includes(action)) return fail("bad_action");
  if (!WA_URL || !WA_TOKEN) return fail("not_configured", 503);

  let phone = "";
  if (action === "pair") {
    const raw = typeof body.phone === "string" ? body.phone.replace(/\D/g, "") : "";
    phone = raw.length === 11 && raw.startsWith("8") ? "7" + raw.slice(1) : raw;
    if (!/^77\d{9}$/.test(phone)) return fail("invalid_phone");
  }

  let r;
  try {
    r = action === "status"
      ? await bot("GET", "/admin/status")
      : action === "pair"
      ? await bot("POST", "/admin/pair", { phone }, 70_000) // WhatsApp кодты 60 с дейін береді
      : action === "pair_qr"
      ? await bot("POST", "/admin/pair-qr", {}, 70_000) // алғашқы QR-ды 60 с дейін күтеді
      : await bot("POST", `/admin/${action}`, {});
  } catch (e) {
    console.error(`[whatsapp-admin] bot unreachable on ${action}: ${(e as Error).message}`);
    if (action !== "status") await audit(uid, `whatsapp_bot.${action}`, { phone: phone ? maskPhone(phone) : undefined, result: "bot_unavailable" });
    return fail("bot_unavailable", 502);
  }

  const ok = r.status >= 200 && r.status < 300;
  const botError = ok ? null : String(r.data?.error ?? `HTTP_${r.status}`);
  if (!ok) console.warn(`[whatsapp-admin] bot ${action} -> ${r.status} ${botError}`);

  if (action !== "status") {
    await audit(uid, `whatsapp_bot.${action}`, {
      ...(phone ? { phone: maskPhone(phone) } : {}),
      result: ok ? "ok" : botError,
    });
  }

  if (!ok) {
    return fail(botError!.toLowerCase(), r.status === 429 || r.status === 409 || r.status === 400 ? r.status : 502, {
      ...(r.data?.retryAfter ? { retryAfter: r.data.retryAfter } : {}),
    });
  }
  if (action === "pair") {
    return json({ ok: true, code: String(r.data?.code ?? ""), expiresAt: r.data?.expiresAt ?? null });
  }
  if (action === "pair_qr") {
    return json({ ok: true, qr: String(r.data?.qr ?? ""), expiresAt: r.data?.expiresAt ?? null });
  }
  return json({
    ok: true,
    ready: r.data?.ready === true,
    phone: r.data?.phone ?? null,
    pairing: r.data?.pairing ?? "idle",
    expiresAt: r.data?.expiresAt ?? null,
    pairingPhone: r.data?.pairingPhone ?? null,
    error: r.data?.error ?? null,
    mode: r.data?.mode ?? null,
    qr: typeof r.data?.qr === "string" && r.data.qr ? r.data.qr : null,
  });
});
