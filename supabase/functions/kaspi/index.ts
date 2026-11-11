// ─── Qoima: Kaspi автотөлем (әр дүкен иесінің өз кассирі) ────────────────────
//
// POST /functions/v1/kaspi   (Verify JWT = OFF — JWT-ті өзіміз тексереміз)
//
// Дүкен иесі (role=admin) немесе superadmin (body.ownerUid — иесінің атынан):
//   { action: "owner_status",       ownerUid? }        → merchant + bridge сессиясы
//   { action: "owner_check",        ownerUid? }        → Kaspi-ден сессияны тексеру
//   { action: "owner_login_start",  ownerUid?, phone } → Kaspi кассир нөміріне SMS
//   { action: "owner_login_verify", ownerUid?, code }  → сессия bridge-те сақталады
//   { action: "owner_logout",       ownerUid? }
// Клиент:
//   { action: "pay", orderIds: [...] }                 → { paymentId, payUrl, qrUrl, amount, expiresAt }
//
// ҚАУІПСІЗДІК:
//   • Кім екені — тек JWT-тен (/auth/v1/user); рөл — users кестесінен (service_role).
//   • Seller/курьер/клиент Kaspi қоса алмайды; superadmin ғана басқаның атынан.
//   • Сома ТЕК БД-дан: kaspi_payment_begin (тапсырыстар `for update` құлпымен).
//   • Bridge-ке Bearer KASPI_BRIDGE_TOKEN; Kaspi токендері bridge-тен шықпайды.
//   • SMS кодтары мен токендер логқа жазылмайды.
//
// Secrets: KASPI_BRIDGE_URL, KASPI_BRIDGE_TOKEN

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const BRIDGE_URL = (Deno.env.get("KASPI_BRIDGE_URL") ?? "").replace(/\/+$/, "");
const BRIDGE_TOKEN = Deno.env.get("KASPI_BRIDGE_TOKEN") ?? "";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...CORS },
  });
}
const fail = (error: string, status = 400, extra: Record<string, unknown> = {}) =>
  json({ ok: false, error, ...extra }, status);

class HttpError extends Error {
  constructor(public code: string, public status = 400) {
    super(code);
  }
}

// ── Supabase (service_role) ──────────────────────────────────────────────────
function svcHeaders(extra: Record<string, string> = {}): Record<string, string> {
  return {
    apikey: SERVICE_KEY,
    Authorization: `Bearer ${SERVICE_KEY}`,
    "Content-Type": "application/json",
    ...extra,
  };
}

// deno-lint-ignore no-explicit-any
async function rpc<T = any>(fn: string, args: Record<string, unknown>): Promise<T> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: svcHeaders(),
    body: JSON.stringify(args),
  });
  if (!res.ok) {
    console.error(`[kaspi] rpc ${fn} failed ${res.status}: ${(await res.text().catch(() => "")).slice(0, 300)}`);
    throw new HttpError("server_error", 500);
  }
  return await res.json() as T;
}

// deno-lint-ignore no-explicit-any
async function selectOne(path: string): Promise<any | null> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, { headers: svcHeaders() });
  if (!res.ok) {
    console.error(`[kaspi] select ${path.split("?")[0]} failed ${res.status}`);
    throw new HttpError("server_error", 500);
  }
  const rows = await res.json().catch(() => []);
  return Array.isArray(rows) && rows.length ? rows[0] : null;
}

async function upsertMerchant(owner: string, fields: Record<string, unknown>, actor: string): Promise<void> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/kaspi_merchants?on_conflict=owner_uid`, {
    method: "POST",
    headers: svcHeaders({ Prefer: "resolution=merge-duplicates,return=minimal" }),
    body: JSON.stringify({
      owner_uid: owner,
      ...fields,
      updated_at: new Date().toISOString(),
      updated_by: actor,
    }),
  });
  if (!res.ok) {
    console.error(`[kaspi] merchant upsert failed ${res.status}: ${(await res.text().catch(() => "")).slice(0, 200)}`);
    throw new HttpError("server_error", 500);
  }
}

async function patchPayment(id: string, fields: Record<string, unknown>, onlyStatus?: string): Promise<void> {
  const filter = `id=eq.${id}` + (onlyStatus ? `&status=eq.${onlyStatus}` : "");
  const res = await fetch(`${SUPABASE_URL}/rest/v1/kaspi_payments?${filter}`, {
    method: "PATCH",
    headers: svcHeaders({ Prefer: "return=minimal" }),
    body: JSON.stringify({ ...fields, updated_at: new Date().toISOString() }),
  });
  if (!res.ok) {
    console.error(`[kaspi] payment patch failed ${res.status}`);
    throw new HttpError("server_error", 500);
  }
}

async function callerUid(req: Request): Promise<string> {
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) throw new HttpError("not_authenticated", 401);
  const res = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: ANON_KEY || SERVICE_KEY, Authorization: auth },
  });
  if (!res.ok) throw new HttpError("not_authenticated", 401);
  const u = await res.json().catch(() => null);
  if (typeof u?.id !== "string") throw new HttpError("not_authenticated", 401);
  return u.id;
}

/** Иесінің uid-і: admin → өзі; superadmin → body.ownerUid (role=admin болуы шарт). */
async function resolveOwner(uid: string, body: Record<string, unknown>): Promise<{ owner: string; isSuper: boolean }> {
  const me = await selectOne(`users?id=eq.${uid}&select=id,role,blocked`);
  if (!me) throw new HttpError("forbidden", 403);
  if (me.blocked === true) throw new HttpError("blocked", 403);
  if (me.role === "admin") return { owner: uid, isSuper: false };
  if (me.role === "superadmin") {
    const target = typeof body.ownerUid === "string" ? body.ownerUid : "";
    if (!UUID_RE.test(target)) throw new HttpError("owner_required", 400);
    const t = await selectOne(`users?id=eq.${target}&select=id,role`);
    if (!t || t.role !== "admin") throw new HttpError("owner_not_found", 404);
    return { owner: target, isSuper: true };
  }
  throw new HttpError("only_owner", 403);
}

// ── kaspi-bridge ─────────────────────────────────────────────────────────────
// deno-lint-ignore no-explicit-any
async function bridge(method: "GET" | "POST", path: string, body?: unknown, timeoutMs = 25000): Promise<{ status: number; data: any }> {
  if (!BRIDGE_URL || !BRIDGE_TOKEN) throw new HttpError("not_configured", 503);
  try {
    const res = await fetch(`${BRIDGE_URL}${path}`, {
      method,
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${BRIDGE_TOKEN}` },
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: AbortSignal.timeout(timeoutMs),
    });
    const data = await res.json().catch(() => ({}));
    return { status: res.status, data };
  } catch (e) {
    console.error(`[kaspi] bridge ${path.replace(/\/m\/[^/]+/, "/m/:id")} unreachable: ${(e as Error).message}`);
    throw new HttpError("bridge_unavailable", 502);
  }
}

const mPath = (owner: string, rest: string) => `/q/m/${owner}${rest}`;

// ── иесінің әрекеттері ───────────────────────────────────────────────────────
async function ownerAction(action: string, uid: string, body: Record<string, unknown>): Promise<Response> {
  const { owner, isSuper } = await resolveOwner(uid, body);
  const merchant = await selectOne(`kaspi_merchants?owner_uid=eq.${owner}&select=*`);

  if (!isSuper && action !== "owner_status") {
    const on = await rpc<boolean>("feature_enabled", { p_name: "kaspi_autopay" });
    if (on !== true) throw new HttpError("disabled", 403);
    if (merchant?.blocked === true) throw new HttpError("merchant_blocked", 403);
  }

  if (action === "owner_status") {
    let session = null;
    try {
      const r = await bridge("GET", mPath(owner, "/session"), undefined, 8000);
      if (r.status === 200) session = r.data;
    } catch {
      session = null;
    }
    return json({ ok: true, merchant, session, bridge: session != null });
  }

  if (action === "owner_check") {
    const r = await bridge("GET", mPath(owner, "/session?check=1"), undefined, 20000);
    if (r.status !== 200) throw new HttpError("bridge_error", 502);
    if (r.data?.state === "expired" && merchant?.status === "active") {
      await upsertMerchant(owner, { status: "expired", last_error: "Kaspi сессиясы үзілді" }, uid);
    }
    return json({ ok: true, session: r.data });
  }

  if (action === "owner_login_start") {
    const digits = typeof body.phone === "string" ? body.phone.replace(/\D/g, "") : "";
    const ten = digits.length === 11 && /^[78]/.test(digits) ? digits.slice(1) : digits;
    if (!/^7\d{9}$/.test(ten)) throw new HttpError("bad_phone");
    const r = await bridge("POST", mPath(owner, "/login/start"), { phone: ten }, 30000);
    if (r.status !== 200) {
      const code = String(r.data?.error ?? "kaspi_rejected");
      return fail(code === "TOO_MANY_ATTEMPTS" ? "too_many_attempts" : code.toLowerCase(),
        r.status === 429 ? 429 : 400, { message: r.data?.message ?? null });
    }
    if (merchant?.status !== "active") {
      await upsertMerchant(owner, { status: "pending_sms", last_error: "" }, uid);
    }
    return json({ ok: true, phoneMasked: r.data?.phoneMasked ?? null });
  }

  if (action === "owner_login_verify") {
    const code = typeof body.code === "string" ? body.code.replace(/\D/g, "") : "";
    if (!/^\d{4,8}$/.test(code)) throw new HttpError("bad_code");
    const r = await bridge("POST", mPath(owner, "/login/verify"), { code }, 45000);
    if (r.status !== 200 || r.data?.loggedIn !== true) {
      const err = String(r.data?.error ?? "kaspi_rejected");
      const map: Record<string, string> = {
        CODE_REJECTED: "wrong_code",
        NO_PENDING_LOGIN: "expired",
        TOO_MANY_ATTEMPTS: "too_many_attempts",
        BAD_CODE: "bad_code",
      };
      return fail(map[err] ?? err.toLowerCase(), r.status === 429 ? 429 : 400);
    }
    await upsertMerchant(owner, {
      status: "active",
      phone_masked: String(r.data?.phoneMasked ?? "").slice(0, 40),
      org_name: String(r.data?.orgName ?? "").slice(0, 200),
      connected_at: new Date().toISOString(),
      last_error: r.data?.profileMissing ? "Бұл нөмір дүкеннің кассирі емес сияқты" : "",
    }, uid);
    return json({ ok: true, session: r.data });
  }

  if (action === "owner_logout") {
    const r = await bridge("POST", mPath(owner, "/logout"), {}, 15000);
    if (r.status !== 200) throw new HttpError("bridge_error", 502);
    await upsertMerchant(owner, { status: "none", phone_masked: "", org_name: "", last_error: "" }, uid);
    return json({ ok: true });
  }

  throw new HttpError("bad_action");
}

// ── клиент: төлем бастау ─────────────────────────────────────────────────────
async function pay(uid: string, body: Record<string, unknown>): Promise<Response> {
  const raw = Array.isArray(body.orderIds) ? body.orderIds : [];
  const ids = [...new Set(raw.filter((x): x is string => typeof x === "string" && UUID_RE.test(x)))];
  if (!ids.length || ids.length !== raw.length || ids.length > 20) throw new HttpError("bad_orders");

  const begin = await rpc<{
    ok: boolean; error?: string; reuse?: boolean; id?: string; owner_uid?: string; amount?: number;
    pay_url?: string; qr_url?: string; expires_at?: string;
  }>("kaspi_payment_begin", { p_client: uid, p_order_ids: ids });
  if (!begin.ok) {
    const status = begin.error === "rate_limited" ? 429
      : begin.error === "not_your_order" ? 403
      : begin.error === "merchant_unavailable" || begin.error === "disabled" ? 409 : 400;
    return fail(begin.error ?? "bad_request", status);
  }
  if (begin.reuse) {
    return json({
      ok: true, paymentId: begin.id, payUrl: begin.pay_url, qrUrl: begin.qr_url,
      amount: begin.amount, expiresAt: begin.expires_at,
    });
  }

  const paymentId = begin.id!;
  const owner = begin.owner_uid!;
  const amount = begin.amount!;
  let r;
  try {
    r = await bridge("POST", mPath(owner, "/payments"), { paymentId, amountKzt: amount }, 30000);
  } catch (e) {
    await patchPayment(paymentId, { status: "error", note: "bridge_unavailable" }, "creating").catch(() => {});
    throw e;
  }

  if (r.status !== 200 || !r.data?.operationId || !r.data?.payUrl) {
    const err = String(r.data?.error ?? "kaspi_qr_failed");
    await patchPayment(paymentId, { status: "error", note: err.slice(0, 80) }, "creating").catch(() => {});
    if (err === "SESSION_EXPIRED" || err === "NO_SESSION") {
      await rpc("kaspi_mark_expired", { p_owner: owner, p_reason: err }).catch(() => {});
      return fail("merchant_unavailable", 409);
    }
    return fail(err === "TOO_MANY_QR" ? "rate_limited" : "kaspi_unavailable", err === "TOO_MANY_QR" ? 429 : 502);
  }
  // QR сомасы БД сомасымен тең болуы шарт.
  if (Number(r.data.amount) !== amount) {
    console.error(`[kaspi] QR amount mismatch for payment ${paymentId.slice(0, 8)}`);
    await patchPayment(paymentId, { status: "error", note: "qr_amount_mismatch" }, "creating").catch(() => {});
    return fail("kaspi_unavailable", 502);
  }

  const expiresAt = typeof r.data.expiresAt === "string" && !Number.isNaN(Date.parse(r.data.expiresAt))
    ? new Date(r.data.expiresAt).toISOString()
    : new Date(Date.now() + 5 * 60_000).toISOString();
  await patchPayment(paymentId, {
    status: "created",
    operation_id: String(r.data.operationId),
    pay_url: String(r.data.payUrl),
    qr_url: String(r.data.qrUrl ?? ""),
    expires_at: expiresAt,
  }, "creating");

  return json({
    ok: true, paymentId, payUrl: r.data.payUrl, qrUrl: r.data.qrUrl ?? "",
    amount, expiresAt,
  });
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return fail("method_not_allowed", 405);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail("bad_request");
  }

  try {
    const uid = await callerUid(req);
    const action = typeof body.action === "string" ? body.action : "";
    if (action === "pay") return await pay(uid, body);
    if (action.startsWith("owner_")) return await ownerAction(action, uid, body);
    return fail("bad_action");
  } catch (e) {
    if (e instanceof HttpError) return fail(e.code, e.status);
    console.error(`[kaspi] unexpected: ${(e as Error).message}`);
    return fail("server_error", 500);
  }
});
