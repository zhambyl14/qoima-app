// ─── Qoima: сыртқы есеп жүйесімен байланыс API-і (1С т.б.) ───────────────────
//
// Мекенжай: https://<project>.supabase.co/functions/v1/integration-api/<жол>
// Деплой:   supabase functions deploy integration-api --no-verify-jwt
//           (Verify JWT = OFF: сұранысты Supabase JWT емес, дүкеннің API кілті
//           растайды.)
//
// Авторизация: `Authorization: Bearer qmk_…` (не `X-Api-Key: qmk_…`).
// Кілтті дүкен иесі қосымшада жасайды: Дүкенім → Интеграция → «Жаңа кілт».
// Базада кілттің өзі емес, sha256 хэші ғана сақталады (0091).
//
// Жолдар:
//   GET  /ping                → байланысты тексеру
//   GET  /warehouses          → Qoima қоймалары (id, аты, сыртқы код)
//   POST /items               → тауар, баға, қалдық жіберу (≤500 жол)
//         { "items": [...], "options": {...} }
//   POST /sales               → сыртқы жүйедегі сатылым/қайтаруды жіберу (≤500)
//         { "sales": [...] }
//   GET  /events?after=0      → Qoima-да болған сатылым/қайтаруларды алу
//   POST /events/ack          → { "up_to": <seq> } — «мен бұларды жаздым»
//   GET  /stock?after=<id>    → Qoima-дағы ағымдағы қалдық (салыстыру үшін)
//
// Толық сипаттама мен 1С үлгі коды: docs/integration/1c-integration.md
//
// ҚАУІПСІЗДІК:
//  • service_role кілті тек осы серверде; барлық дерек p_owner-мен шектеледі,
//    ал p_owner тек кілт хэшінен шығады (сұраныс денесінен ЕМЕС).
//  • Минутына 120 сұраныс (integration_resolve_key ішінде).
//  • Дене көлемі 2 МБ-пен шектелген; массив — 500 жол.
//  • Ішкі қате мәтіні сыртқа шықпайды — тек белгілі қате кодтары.

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const MAX_BODY_BYTES = 2 * 1024 * 1024;
const MAX_ROWS = 500;
const UUID_RE =
  /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;
const KEY_RE = /^qmk_[0-9a-f]{64}$/;

// Сыртқа көрсетуге болатын қате кодтары (RPC-тен келген хабардан ізделеді).
const KNOWN_ERRORS = [
  "rate_limited",
  "too_many_items",
  "invalid_items",
  "invalid_sales",
  "invalid_stock_mode",
  "warehouse_not_found",
];

class HttpError extends Error {
  status: number;
  code: string;
  hint: string;
  constructor(status: number, code: string, hint = "") {
    super(code);
    this.status = status;
    this.code = code;
    this.hint = hint;
  }
}

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
    },
  });
}

async function sha256Hex(text: string): Promise<string> {
  const buf = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text),
  );
  return [...new Uint8Array(buf)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/** PostgREST RPC-ін service_role-мен шақырады. */
async function rpc(fn: string, args: Record<string, unknown>): Promise<unknown> {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: {
      apikey: SERVICE_KEY,
      authorization: `Bearer ${SERVICE_KEY}`,
      "content-type": "application/json",
    },
    body: JSON.stringify(args),
  });
  const text = await r.text();
  if (!r.ok) {
    const known = KNOWN_ERRORS.find((c) => text.includes(c));
    if (known === "rate_limited") throw new HttpError(429, known);
    if (known) throw new HttpError(400, known);
    console.error(`rpc ${fn} failed: ${r.status} ${text.slice(0, 500)}`);
    throw new HttpError(500, "internal_error");
  }
  return text ? JSON.parse(text) : null;
}

function apiKeyOf(req: Request): string {
  const auth = req.headers.get("authorization") ?? "";
  const m = /^Bearer\s+(.+)$/i.exec(auth.trim());
  return (m ? m[1] : req.headers.get("x-api-key") ?? "").trim();
}

/** Кілт → дүкен иесінің uid-і. Жарамсыз болса 401. */
async function authenticate(req: Request): Promise<string> {
  const key = apiKeyOf(req);
  if (!KEY_RE.test(key)) throw new HttpError(401, "invalid_api_key");
  const owner = await rpc("integration_resolve_key", {
    p_hash: await sha256Hex(key),
  });
  if (typeof owner !== "string" || !UUID_RE.test(owner)) {
    throw new HttpError(401, "invalid_api_key");
  }
  return owner;
}

async function readJson(req: Request): Promise<Record<string, unknown>> {
  const len = Number(req.headers.get("content-length") ?? "0");
  if (len > MAX_BODY_BYTES) throw new HttpError(413, "body_too_large");
  const buf = await req.arrayBuffer();
  if (buf.byteLength > MAX_BODY_BYTES) throw new HttpError(413, "body_too_large");
  let text = new TextDecoder("utf-8").decode(buf);
  // 1С кейде UTF-8 BOM қосып жібереді.
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1);
  try {
    const v = JSON.parse(text);
    if (v === null || typeof v !== "object" || Array.isArray(v)) {
      throw new Error("not an object");
    }
    return v as Record<string, unknown>;
  } catch (_) {
    throw new HttpError(400, "invalid_json");
  }
}

function rowsOf(body: Record<string, unknown>, field: string): unknown[] {
  const rows = body[field];
  if (!Array.isArray(rows)) {
    throw new HttpError(400, "invalid_body", `"${field}" массив болуы керек`);
  }
  if (rows.length > MAX_ROWS) {
    throw new HttpError(400, "too_many_items", `бір сұраныста ≤ ${MAX_ROWS} жол`);
  }
  return rows;
}

// Сыртқы жүйе өзгерте алатын опциялар (ақ тізім). adjust_pending әдейі жоқ:
// расталмаған сатылымдарды есепке алу API үшін әрқашан қосулы.
const ITEM_OPTIONS = [
  "create_missing",
  "update_info",
  "update_price",
  "update_cost",
  "update_stock",
  "stock_mode",
  "zero_missing_sizes",
  "default_warehouse_id",
  "default_category_key",
  "default_category",
  "show_on_storefront",
];

function pickOptions(raw: unknown): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (raw && typeof raw === "object" && !Array.isArray(raw)) {
    for (const k of ITEM_OPTIONS) {
      const v = (raw as Record<string, unknown>)[k];
      if (v !== undefined && v !== null) out[k] = v;
    }
  }
  return out;
}

function sourceOf(body: Record<string, unknown>): string {
  const s = typeof body.source === "string" ? body.source.trim() : "";
  return /^[a-z0-9_-]{1,20}$/i.test(s) ? s.toLowerCase() : "1c";
}

Deno.serve(async (req) => {
  try {
    const url = new URL(req.url);
    // /functions/v1/integration-api/<route> не /integration-api/<route>
    const route = url.pathname
      .replace(/^.*\/integration-api/, "")
      .replace(/\/+$/, "") || "/";
    const method = req.method.toUpperCase();

    if (method === "OPTIONS") return new Response(null, { status: 204 });

    const owner = await authenticate(req);

    if (method === "GET" && (route === "/ping" || route === "/")) {
      return json(200, { ok: true, service: "qoima-integration", version: 1 });
    }

    if (method === "GET" && route === "/warehouses") {
      const rows = await rpc("integration_list_warehouses", { p_owner: owner });
      return json(200, { ok: true, warehouses: rows });
    }

    if (method === "POST" && route === "/items") {
      const body = await readJson(req);
      const result = await rpc("integration_apply_items", {
        p_owner: owner,
        p_items: rowsOf(body, "items"),
        p_source: sourceOf(body),
        p_opts: pickOptions(body.options),
      });
      return json(200, result);
    }

    if (method === "POST" && route === "/sales") {
      const body = await readJson(req);
      const result = await rpc("integration_record_sales", {
        p_owner: owner,
        p_sales: rowsOf(body, "sales"),
        p_source: sourceOf(body),
      });
      return json(200, result);
    }

    if (method === "GET" && route === "/events") {
      const after = Number(url.searchParams.get("after") ?? "0");
      const limit = Number(url.searchParams.get("limit") ?? "200");
      if (!Number.isSafeInteger(after) || after < 0) {
        throw new HttpError(400, "invalid_cursor");
      }
      const events = (await rpc("integration_pull_events", {
        p_owner: owner,
        p_after: after,
        p_limit: Number.isSafeInteger(limit) ? limit : 200,
      })) as Array<{ seq: number }>;
      const last = events.length ? events[events.length - 1].seq : after;
      return json(200, { ok: true, events, last_seq: last });
    }

    if (method === "POST" && route === "/events/ack") {
      const body = await readJson(req);
      const upTo = Number(body.up_to);
      if (!Number.isSafeInteger(upTo) || upTo < 0) {
        throw new HttpError(400, "invalid_cursor", '"up_to" бүтін сан болуы керек');
      }
      const n = await rpc("integration_ack_events", {
        p_owner: owner,
        p_up_to: upTo,
      });
      return json(200, { ok: true, acked: n });
    }

    if (method === "GET" && route === "/stock") {
      const after = url.searchParams.get("after") ?? "";
      if (after && !UUID_RE.test(after)) throw new HttpError(400, "invalid_cursor");
      const limit = Number(url.searchParams.get("limit") ?? "200");
      const products = (await rpc("integration_export_stock", {
        p_owner: owner,
        p_after: after || null,
        p_limit: Number.isSafeInteger(limit) ? limit : 200,
        p_linked_only: url.searchParams.get("linked_only") === "1",
      })) as Array<{ product_id: string }>;
      return json(200, {
        ok: true,
        products,
        next_after: products.length ? products[products.length - 1].product_id : null,
      });
    }

    throw new HttpError(404, "not_found");
  } catch (e) {
    if (e instanceof HttpError) {
      return json(e.status, {
        ok: false,
        error: e.code,
        ...(e.hint ? { hint: e.hint } : {}),
      });
    }
    console.error("integration-api unhandled:", e);
    return json(500, { ok: false, error: "internal_error" });
  }
});
