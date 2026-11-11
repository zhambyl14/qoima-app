// ─── Qoima: kaspi-bridge → төлем оқиғасы (webhook) ───────────────────────────
//
// POST /functions/v1/kaspi-webhook   (Verify JWT = OFF — оны bridge шақырады)
//   Header: X-Webhook-Signature: sha256=<HMAC-SHA256(KASPI_WEBHOOK_SECRET, raw body)>
//   Body:   { event, operationId, orderId(=kaspi_payments.id), merchantId, status, amount, ... }
//
// ҚАУІПСІЗДІК:
//   • Қолтаңба СЫРТҚЫ ДЕНЕ (raw body) бойынша, тұрақты уақытта салыстырылады.
//   • Төлем operation_id + merchantId + paymentId үшеуі сәйкес келгенде ғана
//     қолданылады; сома БД-дағы сомамен салыстырылады (kaspi_apply_event).
//   • Идемпотентті: қайталанған оқиға ештеңе өзгертпейді.
//   • БД қатесінде 5xx → bridge кейінірек қайта жібереді.
//
// Secret: KASPI_WEBHOOK_SECRET (bridge-тегімен бірдей)

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const SECRET = Deno.env.get("KASPI_WEBHOOK_SECRET") ?? "";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const EVENTS = new Set(["payment.success", "payment.failed", "payment.expired", "payment.lost"]);
const enc = new TextEncoder();

function safeEqual(a: string, b: string): boolean {
  const x = enc.encode(a);
  const y = enc.encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0 && x.length > 0;
}

async function hmacHex(message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw", enc.encode(SECRET), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(message));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== "POST") return reply({ error: "method_not_allowed" }, 405);
  if (SECRET.length < 32) {
    console.error("[kaspi-webhook] KASPI_WEBHOOK_SECRET is missing or too short");
    return reply({ error: "not_configured" }, 503);
  }

  const raw = await req.text();
  if (raw.length > 64_000) return reply({ error: "too_large" }, 413);
  const given = (req.headers.get("x-webhook-signature") ?? "").trim();
  const expected = "sha256=" + await hmacHex(raw);
  if (!safeEqual(given, expected)) {
    console.warn("[kaspi-webhook] bad signature");
    return reply({ error: "bad_signature" }, 401);
  }

  // deno-lint-ignore no-explicit-any
  let p: any;
  try {
    p = JSON.parse(raw);
  } catch {
    return reply({ error: "bad_json" }, 400);
  }

  const event = String(p?.event ?? "");
  const operationId = String(p?.operationId ?? p?.paymentId ?? "");
  const merchantId = String(p?.merchantId ?? "");
  const paymentId = typeof p?.orderId === "string" && UUID_RE.test(p.orderId) ? p.orderId : null;
  const amount = Number(p?.amount);
  if (!EVENTS.has(event) || !/^[0-9A-Za-z_-]{1,64}$/.test(operationId) || !UUID_RE.test(merchantId)) {
    return reply({ error: "bad_payload" }, 400);
  }

  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/kaspi_apply_event`, {
    method: "POST",
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      p_operation_id: operationId,
      p_merchant: merchantId,
      p_payment_id: paymentId,
      p_event: event,
      p_status: String(p?.status ?? "").slice(0, 80),
      p_amount: Number.isFinite(amount) && amount > 0 ? amount : null,
    }),
  });
  if (!res.ok) {
    console.error(`[kaspi-webhook] apply failed ${res.status}: ${(await res.text().catch(() => "")).slice(0, 200)}`);
    return reply({ error: "db_error" }, 500); // bridge қайта жібереді
  }
  const out = await res.json().catch(() => ({}));
  if (out?.ok === false) {
    console.warn(`[kaspi-webhook] not applied: ${out?.error} op=${operationId.slice(0, 12)}`);
    // operation_id әлі жазылмаған болуы мүмкін → 503, bridge кейін қайталайды.
    if (out?.error === "unknown_operation") return reply({ error: "unknown_operation" }, 503);
    return reply({ ok: false, error: out?.error ?? "rejected" }, 200);
  }
  console.log(`[kaspi-webhook] ${event} op=${operationId.slice(0, 12)} -> ${out?.status ?? "?"}`);
  return reply({ ok: true });
});
