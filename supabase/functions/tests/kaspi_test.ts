import { assertEquals } from "jsr:@std/assert@1";
import { BASE_ENV, type Call, jsonRes, loadHandler, mockFetch, post, rpcBody } from "./harness.ts";

const handler = await loadHandler("../kaspi/index.ts", {
  ...BASE_ENV,
  KASPI_BRIDGE_URL: "https://bridge.test",
  KASPI_BRIDGE_TOKEN: "bridge-token-0123456789abcdef",
});

const CLIENT = "11111111-1111-4111-8111-111111111111";
const OWNER = "22222222-2222-4222-8222-222222222222";
const SELLER = "33333333-3333-4333-8333-333333333333";
const SUPER = "44444444-4444-4444-8444-444444444444";
const ORDER_A = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const ORDER_B = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const PAYMENT = "5d3c2b1a-3333-4a5b-9c6d-0123456789ab";

const roles: Record<string, string> = { [OWNER]: "admin", [SELLER]: "seller", [SUPER]: "superadmin" };
const tokens: Record<string, string> = {
  "Bearer jwt-client": CLIENT,
  "Bearer jwt-owner": OWNER,
  "Bearer jwt-seller": SELLER,
  "Bearer jwt-super": SUPER,
};

/** Supabase Auth + users кестесі (рөлдер) моктары. */
const authRoutes = (c: Call) => {
  if (c.url.endsWith("/auth/v1/user")) {
    const uid = tokens[c.headers.get("Authorization") ?? ""];
    return uid ? jsonRes({ id: uid }) : jsonRes({ msg: "bad jwt" }, 401);
  }
  const m = /\/rest\/v1\/users\?id=eq\.([0-9a-f-]+)/.exec(c.url);
  if (m) return jsonRes(roles[m[1]] ? [{ id: m[1], role: roles[m[1]], blocked: false }] : []);
  if (c.url.includes("/rest/v1/kaspi_merchants?owner_uid=eq.")) return jsonRes([]);
  if (c.url.endsWith("/rest/v1/rpc/feature_enabled")) return jsonRes(true);
  return undefined;
};

Deno.test("kaspi pay: JWT жоқ → 401", async () => {
  const m = mockFetch([authRoutes]);
  try {
    assertEquals((await handler(post({ action: "pay", orderIds: [ORDER_A] }))).status, 401);
    assertEquals((await handler(post({ action: "pay", orderIds: [ORDER_A] }, { Authorization: "Bearer forged" }))).status, 401);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi pay: клиент берген сома/клиент id ЕЛЕНБЕЙДІ — тек JWT және БД сомасы", async () => {
  let bridgeBody: Record<string, unknown> | null = null;
  const m = mockFetch([
    authRoutes,
    (c) => c.url.endsWith("/rpc/kaspi_payment_begin")
      ? jsonRes({ ok: true, reuse: false, id: PAYMENT, owner_uid: OWNER, amount: 15000 })
      : undefined,
    (c) => {
      if (c.url === `https://bridge.test/q/m/${OWNER}/payments`) {
        bridgeBody = JSON.parse(c.body);
        return jsonRes({ operationId: "777", payUrl: "https://pay.kaspi.kz/pay/x", qrUrl: "https://qr.kaspi.kz/x", amount: 15000, expiresAt: "2026-11-11T12:00:00+05:00" });
      }
    },
    (c) => c.url.includes("/rest/v1/kaspi_payments?id=eq.") && c.method === "PATCH" ? new Response(null, { status: 204 }) : undefined,
  ]);
  try {
    const res = await handler(post(
      { action: "pay", orderIds: [ORDER_A, ORDER_B], amount: 1, clientUid: OWNER },
      { Authorization: "Bearer jwt-client" },
    ));
    assertEquals(res.status, 200);
    const out = await res.json();
    assertEquals(out.amount, 15000);
    assertEquals(out.paymentId, PAYMENT);

    const begin = m.calls.find((c) => c.url.endsWith("/rpc/kaspi_payment_begin"))!;
    assertEquals(rpcBody(begin), { p_client: CLIENT, p_order_ids: [ORDER_A, ORDER_B] });
    assertEquals(bridgeBody, { paymentId: PAYMENT, amountKzt: 15000 });
    const bridgeCall = m.calls.find((c) => c.url.startsWith("https://bridge.test"))!;
    assertEquals(bridgeCall.headers.get("Authorization"), "Bearer bridge-token-0123456789abcdef");
    const patch = m.calls.find((c) => c.method === "PATCH")!;
    assertEquals(patch.url.includes("status=eq.creating"), true);
    assertEquals(JSON.parse(patch.body).operation_id, "777");
  } finally {
    m.restore();
  }
});

Deno.test("kaspi pay: QR сомасы БД-дан өзгеше → төлем қабылданбайды", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url.endsWith("/rpc/kaspi_payment_begin")
      ? jsonRes({ ok: true, reuse: false, id: PAYMENT, owner_uid: OWNER, amount: 15000 })
      : undefined,
    (c) => c.url.startsWith("https://bridge.test")
      ? jsonRes({ operationId: "777", payUrl: "https://pay.kaspi.kz/pay/x", qrUrl: "q", amount: 100 })
      : undefined,
    (c) => c.method === "PATCH" ? new Response(null, { status: 204 }) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "pay", orderIds: [ORDER_A] }, { Authorization: "Bearer jwt-client" }));
    assertEquals(res.status, 502);
    const patch = m.calls.find((c) => c.method === "PATCH")!;
    assertEquals(JSON.parse(patch.body).status, "error");
  } finally {
    m.restore();
  }
});

Deno.test("kaspi pay: жарамсыз orderIds → 400, БД шақырылмайды", async () => {
  const m = mockFetch([authRoutes]);
  try {
    for (const orderIds of [[], ["x"], [ORDER_A, "1 or 1=1"], "abc"]) {
      const res = await handler(post({ action: "pay", orderIds }, { Authorization: "Bearer jwt-client" }));
      assertEquals(res.status, 400);
    }
    assertEquals(m.calls.some((c) => c.url.includes("kaspi_payment_begin")), false);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi pay: сессия үзілген → merchant_unavailable + kaspi_mark_expired", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url.endsWith("/rpc/kaspi_payment_begin")
      ? jsonRes({ ok: true, reuse: false, id: PAYMENT, owner_uid: OWNER, amount: 500 })
      : undefined,
    (c) => c.url.startsWith("https://bridge.test") ? jsonRes({ error: "SESSION_EXPIRED" }, 409) : undefined,
    (c) => c.method === "PATCH" ? new Response(null, { status: 204 }) : undefined,
    (c) => c.url.endsWith("/rpc/kaspi_mark_expired") ? jsonRes(null) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "pay", orderIds: [ORDER_A] }, { Authorization: "Bearer jwt-client" }));
    assertEquals(res.status, 409);
    assertEquals((await res.json()).error, "merchant_unavailable");
    const mark = m.calls.find((c) => c.url.endsWith("/rpc/kaspi_mark_expired"))!;
    assertEquals(rpcBody(mark).p_owner, OWNER);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi owner: сатушы мен клиент Kaspi қоса алмайды", async () => {
  const m = mockFetch([authRoutes]);
  try {
    for (const jwt of ["Bearer jwt-seller", "Bearer jwt-client"]) {
      const res = await handler(post({ action: "owner_login_start", phone: "+77011234567" }, { Authorization: jwt }));
      assertEquals(res.status, 403);
    }
    assertEquals(m.calls.some((c) => c.url.startsWith("https://bridge.test")), false);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi owner: иесі тек ӨЗ дүкеніне қосылады (ownerUid елемейді)", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url.startsWith("https://bridge.test") ? jsonRes({ ok: true, phoneMasked: "+7 701 *** ** 67" }) : undefined,
    (c) => c.url.includes("/rest/v1/kaspi_merchants?on_conflict") ? new Response(null, { status: 201 }) : undefined,
  ]);
  try {
    const res = await handler(post(
      { action: "owner_login_start", phone: "8 701 123 45 67", ownerUid: SELLER },
      { Authorization: "Bearer jwt-owner" },
    ));
    assertEquals(res.status, 200);
    const b = m.calls.find((c) => c.url.startsWith("https://bridge.test"))!;
    assertEquals(b.url, `https://bridge.test/q/m/${OWNER}/login/start`);
    assertEquals(JSON.parse(b.body), { phone: "7011234567" });
  } finally {
    m.restore();
  }
});

Deno.test("kaspi owner: superadmin басқа иенің атынан — ownerUid міндетті әрі admin болуы шарт", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url.startsWith("https://bridge.test") ? jsonRes({ ok: true, phoneMasked: "x" }) : undefined,
    (c) => c.url.includes("on_conflict") ? new Response(null, { status: 201 }) : undefined,
  ]);
  try {
    const noOwner = await handler(post({ action: "owner_login_start", phone: "7011234567" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(noOwner.status, 400);
    const notAdmin = await handler(post(
      { action: "owner_login_start", phone: "7011234567", ownerUid: SELLER },
      { Authorization: "Bearer jwt-super" },
    ));
    assertEquals(notAdmin.status, 404);
    const ok = await handler(post(
      { action: "owner_login_start", phone: "7011234567", ownerUid: OWNER },
      { Authorization: "Bearer jwt-super" },
    ));
    assertEquals(ok.status, 200);
    assertEquals(m.calls.filter((c) => c.url.startsWith("https://bridge.test")).length, 1);
  } finally {
    m.restore();
  }
});

// ── 0097: модератор рұқсаты ──────────────────────────────────────────────────

/** kaspi_merchants?owner_uid=eq.… → берілген жол; upsert-тердің денесін жинайды. */
function merchantRoutes(row: Record<string, unknown> | null, upserts: Record<string, unknown>[]) {
  return (c: Call) => {
    if (c.url.includes("/rest/v1/kaspi_merchants?owner_uid=eq.")) return jsonRes(row ? [row] : []);
    if (c.url.includes("/rest/v1/kaspi_merchants?on_conflict")) {
      upserts.push(JSON.parse(c.body));
      return new Response(null, { status: 201 });
    }
    if (c.url.endsWith("/rest/v1/kaspi_merchant_events")) return new Response(null, { status: 201 });
    if (c.url.endsWith("/rest/v1/rpc/kaspi_review_notify")) return jsonRes(null);
    return undefined;
  };
}

Deno.test("kaspi 0097: иесі SMS-пен растаса → 'review' (бірден active ЕМЕС), модераторға хабар", async () => {
  const upserts: Record<string, unknown>[] = [];
  const m = mockFetch([
    merchantRoutes({ owner_uid: OWNER, status: "pending_sms", pending_phone: "+77011234567", approved_phone: "" }, upserts),
    authRoutes,
    (c) => c.url === `https://bridge.test/q/m/${OWNER}/login/verify`
      ? jsonRes({ loggedIn: true, phoneMasked: "+7 701 *** ** 67", orgName: "ИП Тест" })
      : undefined,
  ]);
  try {
    const res = await handler(post({ action: "owner_login_verify", code: "1234" }, { Authorization: "Bearer jwt-owner" }));
    assertEquals(res.status, 200);
    assertEquals((await res.json()).status, "review");
    assertEquals(upserts.at(-1)?.status, "review");
    assertEquals(upserts.at(-1)?.cashier_phone, "+77011234567");
    assertEquals(m.calls.filter((c) => c.url.endsWith("/rpc/kaspi_review_notify")).length, 1);
    assertEquals(rpcBody(m.calls.find((c) => c.url.endsWith("/rpc/kaspi_review_notify"))!).p_kind, "submitted");
  } finally {
    m.restore();
  }
});

Deno.test("kaspi 0097: бұрын рұқсат етілген СОЛ нөмір қайта кірсе → тексерусіз active", async () => {
  const upserts: Record<string, unknown>[] = [];
  const m = mockFetch([
    merchantRoutes({
      owner_uid: OWNER, status: "expired", pending_phone: "+77011234567",
      approved_phone: "+77011234567", reviewed_at: "2026-11-01T00:00:00Z",
    }, upserts),
    authRoutes,
    (c) => c.url.startsWith("https://bridge.test") ? jsonRes({ loggedIn: true, orgName: "ИП Тест" }) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "owner_login_verify", code: "1234" }, { Authorization: "Bearer jwt-owner" }));
    assertEquals((await res.json()).status, "active");
    assertEquals(m.calls.some((c) => c.url.endsWith("/rpc/kaspi_review_notify")), false);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi 0097: superadmin иесінің атынан қосса → бірден active", async () => {
  const upserts: Record<string, unknown>[] = [];
  const m = mockFetch([
    merchantRoutes({ owner_uid: OWNER, status: "pending_sms", pending_phone: "+77011234567" }, upserts),
    authRoutes,
    (c) => c.url.startsWith("https://bridge.test") ? jsonRes({ loggedIn: true }) : undefined,
  ]);
  try {
    const res = await handler(post(
      { action: "owner_login_verify", code: "1234", ownerUid: OWNER },
      { Authorization: "Bearer jwt-super" },
    ));
    assertEquals((await res.json()).status, "active");
    assertEquals(upserts.at(-1)?.approved_phone, "+77011234567");
    assertEquals(upserts.at(-1)?.reviewed_by, SUPER);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi 0097: owner_review — иесі өзіне рұқсат бере алмайды", async () => {
  const m = mockFetch([merchantRoutes({ owner_uid: OWNER, status: "review" }, []), authRoutes]);
  try {
    const res = await handler(post({ action: "owner_review", approve: true }, { Authorization: "Bearer jwt-owner" }));
    assertEquals(res.status, 403);
    assertEquals(m.calls.some((c) => c.url.includes("on_conflict")), false);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi 0097: модератор рұқсаты — Kaspi сессиясы тірі болса ғана active", async () => {
  const upserts: Record<string, unknown>[] = [];
  let state = "expired";
  const m = mockFetch([
    merchantRoutes({ owner_uid: OWNER, status: "review", cashier_phone: "+77011234567" }, upserts),
    authRoutes,
    (c) => c.url.startsWith(`https://bridge.test/q/m/${OWNER}/session`) ? jsonRes({ state }) : undefined,
  ]);
  try {
    const dead = await handler(post({ action: "owner_review", ownerUid: OWNER, approve: true }, { Authorization: "Bearer jwt-super" }));
    assertEquals(dead.status, 409);
    assertEquals(upserts.at(-1)?.status, "expired");
    state = "active";
    const ok = await handler(post({ action: "owner_review", ownerUid: OWNER, approve: true }, { Authorization: "Bearer jwt-super" }));
    assertEquals(ok.status, 200);
    assertEquals(upserts.at(-1)?.status, "active");
    assertEquals(upserts.at(-1)?.approved_phone, "+77011234567");
  } finally {
    m.restore();
  }
});

Deno.test("kaspi 0097: бас тарту себепсіз болмайды; себеппен → rejected + bridge logout", async () => {
  const upserts: Record<string, unknown>[] = [];
  const m = mockFetch([
    merchantRoutes({ owner_uid: OWNER, status: "review", cashier_phone: "+77011234567" }, upserts),
    authRoutes,
    (c) => c.url.startsWith("https://bridge.test") ? jsonRes({ ok: true }) : undefined,
  ]);
  try {
    const noNote = await handler(post({ action: "owner_review", ownerUid: OWNER, approve: false }, { Authorization: "Bearer jwt-super" }));
    assertEquals(noNote.status, 400);
    const res = await handler(post(
      { action: "owner_review", ownerUid: OWNER, approve: false, note: "Ұйым атауы дүкенге сәйкес емес" },
      { Authorization: "Bearer jwt-super" },
    ));
    assertEquals(res.status, 200);
    assertEquals(upserts.at(-1)?.status, "rejected");
    assertEquals(m.calls.some((c) => c.url === `https://bridge.test/q/m/${OWNER}/logout`), true);
  } finally {
    m.restore();
  }
});
