import { assert, assertEquals } from "jsr:@std/assert@1";
import { BASE_ENV, type Call, jsonRes, loadHandler, mockFetch, post } from "./harness.ts";

const handler = await loadHandler("../whatsapp-admin/index.ts", {
  ...BASE_ENV,
  WHATSAPP_BOT_URL: "https://wa.test",
  WHATSAPP_BOT_TOKEN: "wa-token-0123456789abcdef0123",
});

const SUPER = "44444444-4444-4444-8444-444444444444";
const OWNER = "22222222-2222-4222-8222-222222222222";
const users: Record<string, { id: string; superadmin: boolean }> = {
  "Bearer jwt-super": { id: SUPER, superadmin: true },
  "Bearer jwt-owner": { id: OWNER, superadmin: false },
};

const authRoutes = (c: Call) => {
  if (c.url.endsWith("/auth/v1/user")) {
    const u = users[c.headers.get("Authorization") ?? ""];
    return u ? jsonRes({ id: u.id }) : jsonRes({ msg: "bad jwt" }, 401);
  }
  if (c.url.endsWith("/rest/v1/rpc/is_superadmin")) {
    // is_superadmin() қолданушының ӨЗ JWT-імен шақырылуы керек (service_role емес)
    const u = users[c.headers.get("Authorization") ?? ""];
    return jsonRes(u?.superadmin === true);
  }
  if (c.url.endsWith("/rest/v1/admin_audit_log")) return new Response(null, { status: 201 });
};
const audits = (calls: Call[]) => calls.filter((c) => c.url.endsWith("/admin_audit_log")).map((c) => JSON.parse(c.body));

Deno.test("whatsapp-admin: JWT жоқ / жарамсыз → 401, ботқа бармайды", async () => {
  const m = mockFetch([authRoutes]);
  try {
    assertEquals((await handler(post({ action: "status" }))).status, 401);
    assertEquals((await handler(post({ action: "status" }, { Authorization: "Bearer forged" }))).status, 401);
    assertEquals(m.calls.some((c) => c.url.startsWith("https://wa.test")), false);
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: суперадмин емес → 403, ботқа бармайды", async () => {
  const m = mockFetch([authRoutes]);
  try {
    for (const action of ["status", "pair", "pair_qr", "cancel", "logout"]) {
      const r = await handler(post({ action, phone: "77024445566" }, { Authorization: "Bearer jwt-owner" }));
      assertEquals(r.status, 403, action);
    }
    const rpc = m.calls.find((c) => c.url.endsWith("/rpc/is_superadmin"))!;
    assertEquals(rpc.headers.get("Authorization"), "Bearer jwt-owner");
    assertEquals(m.calls.some((c) => c.url.startsWith("https://wa.test")), false);
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: status проксиі (бот токенімен), аудитке жазылмайды", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url === "https://wa.test/admin/status"
      ? jsonRes({ ready: true, phone: "77011112233", pairing: "idle", expiresAt: null, pairingPhone: null, error: null })
      : undefined,
  ]);
  try {
    const r = await handler(post({ action: "status" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(r.status, 200);
    const b = await r.json();
    assertEquals([b.ready, b.phone, b.pairing], [true, "77011112233", "idle"]);
    const botCall = m.calls.find((c) => c.url.startsWith("https://wa.test"))!;
    assertEquals(botCall.headers.get("Authorization"), "Bearer wa-token-0123456789abcdef0123");
    assertEquals(audits(m.calls).length, 0);
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: pair — код тек жауапта; аудитте маскаланған нөмір, код ЖОҚ", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url === "https://wa.test/admin/pair"
      ? jsonRes({ code: "QWER5678", expiresAt: "2026-11-11T12:03:00Z" })
      : undefined,
  ]);
  try {
    const r = await handler(post({ action: "pair", phone: "8 702 444 55 66" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(r.status, 200);
    assertEquals(r.headers.get("Cache-Control"), "no-store");
    assertEquals((await r.json()).code, "QWER5678");
    const botCall = m.calls.find((c) => c.url === "https://wa.test/admin/pair")!;
    assertEquals(JSON.parse(botCall.body), { phone: "77024445566" });
    const a = audits(m.calls);
    assertEquals(a.length, 1);
    assertEquals(a[0].actor_uid, SUPER);
    assertEquals(a[0].action, "whatsapp_bot.pair");
    assertEquals(a[0].details, { phone: "7702***66", result: "ok" });
    assert(!JSON.stringify(a).includes("QWER5678"));
    assert(!JSON.stringify(a).includes("77024445566"));
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: жарамсыз нөмір → 400, ботқа бармайды", async () => {
  const m = mockFetch([authRoutes]);
  try {
    const r = await handler(post({ action: "pair", phone: "79991234567" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(r.status, 400);
    assertEquals(m.calls.some((c) => c.url.startsWith("https://wa.test")), false);
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: бот қатесі жасырылмайды (429 retryAfter) және аудитке түседі", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url === "https://wa.test/admin/pair" ? jsonRes({ error: "TOO_SOON", retryAfter: 17 }, 429) : undefined,
  ]);
  try {
    const r = await handler(post({ action: "pair", phone: "77024445566" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(r.status, 429);
    const b = await r.json();
    assertEquals([b.error, b.retryAfter], ["too_soon", 17]);
    assertEquals(audits(m.calls)[0].details.result, "TOO_SOON");
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: logout/cancel проксиі + аудит; бот қолжетімсіз → 502", async () => {
  let down = false;
  const m = mockFetch([
    authRoutes,
    (c) => {
      if (!c.url.startsWith("https://wa.test")) return;
      if (down) throw new TypeError("connection refused");
      return jsonRes({ ok: true, ready: false, phone: null, pairing: "idle" });
    },
  ]);
  try {
    assertEquals((await handler(post({ action: "logout" }, { Authorization: "Bearer jwt-super" }))).status, 200);
    assertEquals((await handler(post({ action: "cancel" }, { Authorization: "Bearer jwt-super" }))).status, 200);
    assertEquals(audits(m.calls).map((a) => a.action), ["whatsapp_bot.logout", "whatsapp_bot.cancel"]);
    down = true;
    const r = await handler(post({ action: "status" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(r.status, 502);
    assertEquals((await r.json()).error, "bot_unavailable");
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: pair_qr — QR тек жауапта және status-та; аудитте QR ЖОҚ", async () => {
  const QR = "2@qr-ref-one,pubkey,secret";
  const m = mockFetch([
    authRoutes,
    (c) => c.url === "https://wa.test/admin/pair-qr"
      ? jsonRes({ qr: QR, expiresAt: "2026-11-11T12:03:00.000Z" })
      : undefined,
    (c) => c.url === "https://wa.test/admin/status"
      ? jsonRes({ ready: false, phone: null, pairing: "waiting", expiresAt: null, pairingPhone: null, error: null, mode: "qr", qr: QR })
      : undefined,
  ]);
  try {
    const r = await handler(post({ action: "pair_qr" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(r.status, 200);
    assertEquals((await r.json()).qr, QR);
    const botCall = m.calls.find((c) => c.url === "https://wa.test/admin/pair-qr")!;
    assertEquals(botCall.headers.get("Authorization"), "Bearer wa-token-0123456789abcdef0123");
    const a = audits(m.calls);
    assertEquals(a.length, 1);
    assertEquals(a[0].action, "whatsapp_bot.pair_qr");
    assert(!JSON.stringify(a).includes("qr-ref"), "QR must not be audited");

    const s = await (await handler(post({ action: "status" }, { Authorization: "Bearer jwt-super" }))).json();
    assertEquals([s.mode, s.qr, s.pairing], ["qr", QR, "waiting"]);
  } finally {
    m.restore();
  }
});

Deno.test("whatsapp-admin: pair_qr — бот QR бермесе 504 қатесі клиентке жетеді", async () => {
  const m = mockFetch([
    authRoutes,
    (c) => c.url === "https://wa.test/admin/pair-qr" ? jsonRes({ error: "PAIR_QR_TIMEOUT" }, 504) : undefined,
  ]);
  try {
    const r = await handler(post({ action: "pair_qr" }, { Authorization: "Bearer jwt-super" }));
    assertEquals(r.status, 502);
    assertEquals((await r.json()).error, "pair_qr_timeout");
  } finally {
    m.restore();
  }
});
