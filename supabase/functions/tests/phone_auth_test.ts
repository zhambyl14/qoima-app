import { assert, assertEquals, assertMatch } from "jsr:@std/assert@1";
import { BASE_ENV, type Call, hmacHex, jsonRes, loadHandler, mockFetch, post, rpcBody, sha256Hex } from "./harness.ts";

const OTP_SECRET = "otp-secret-otp-secret-otp-secret-0123456789";
const handler = await loadHandler("../phone-auth/index.ts", {
  ...BASE_ENV,
  OTP_HASH_SECRET: OTP_SECRET,
  TELEGRAM_BOT_TOKEN: "tg-token",
  TELEGRAM_BOT_USERNAME: "qoimashybot",
  WHATSAPP_BOT_URL: "https://wa.test",
  WHATSAPP_BOT_TOKEN: "wa-token-0123456789abcdef0123",
  TEST_OTP_PHONES: "",
  TEST_OTP_CODE: "",
});

const PHONE = "+77011234567";
const ok = (c: Call, fn: string) => c.url.endsWith(`/rest/v1/rpc/${fn}`);

Deno.test("phone-auth: тіркелген нөмірге register коды жіберілмейді", async () => {
  const m = mockFetch([(c) => ok(c, "phone_registered") ? jsonRes(true) : undefined]);
  try {
    const res = await handler(post({ action: "request", phone: "8 (701) 123-45-67", channel: "whatsapp", purpose: "register" }));
    assertEquals(res.status, 409);
    assertEquals((await res.json()).error, "phone_in_use");
    assertEquals(rpcBody(m.calls[0]).p_phone, PHONE);
    assertEquals(m.calls.some((c) => c.url.startsWith("https://wa.test")), false);
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: WhatsApp — код ашық сақталмайды, HMAC(id:код) БД-ға, код тек WhatsApp-қа", async () => {
  let sentText = "";
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => ok(c, "feature_enabled") ? jsonRes(true) : undefined,
    (c) => ok(c, "otp_issue") ? jsonRes({ ok: true, id: rpcBody(c).p_id }) : undefined,
    (c) => {
      if (c.url === "https://wa.test/send") {
        assertEquals(c.headers.get("Authorization"), "Bearer wa-token-0123456789abcdef0123");
        sentText = JSON.parse(c.body).message;
        return jsonRes({ ok: true });
      }
    },
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "whatsapp", purpose: "register" }));
    assertEquals(res.status, 200);
    const out = await res.json();
    assertEquals(out.status, "sent");
    assert(!("code" in out), "код жауапқа шықпауы керек");

    const issue = rpcBody(m.calls.find((c) => ok(c, "otp_issue"))!);
    const code = /\*(\d{6})\*/.exec(sentText)![1];
    assertEquals(issue.p_id, out.requestId);
    assertEquals(issue.p_code_hash, await hmacHex(OTP_SECRET, `${out.requestId}:${code}`));
    assert(!JSON.stringify(issue).includes(code), "код БД-ға ашық бармауы керек");
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: WhatsApp жіберілмесе — сұраныс өшеді (otp_discard)", async () => {
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => ok(c, "feature_enabled") ? jsonRes(true) : undefined,
    (c) => ok(c, "otp_issue") ? jsonRes({ ok: true }) : undefined,
    (c) => c.url === "https://wa.test/send" ? jsonRes({ error: "NOT_ON_WHATSAPP" }, 422) : undefined,
    (c) => ok(c, "otp_discard") ? jsonRes(null) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "whatsapp", purpose: "register" }));
    assertEquals((await res.json()).error, "not_on_whatsapp");
    assert(m.calls.some((c) => ok(c, "otp_discard")));
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: WhatsApp суперадминмен өшірілсе → 503", async () => {
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => ok(c, "feature_enabled") ? jsonRes(false) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "whatsapp", purpose: "register" }));
    assertEquals(res.status, 503);
    assertEquals(m.calls.some((c) => ok(c, "otp_issue")), false);
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: Telegram бірінші рет → need_link (код жоқ, deep link)", async () => {
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => c.url.includes("/rest/v1/telegram_links?phone=eq.") ? jsonRes([]) : undefined,
    (c) => ok(c, "otp_issue") ? jsonRes({ ok: true }) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "telegram", purpose: "register" }));
    const out = await res.json();
    assertEquals(out.status, "need_link");
    assertMatch(out.deepLink, /^https:\/\/t\.me\/qoimashybot\?start=v_[0-9a-f]{40}$/);
    const issue = rpcBody(m.calls.find((c) => ok(c, "otp_issue"))!);
    assertEquals(issue.p_code_hash, null);
    assertEquals(`v_${issue.p_link_token}`, out.deepLink.split("start=")[1]);
    assertEquals(m.calls.some((c) => c.url.includes("api.telegram.org")), false);
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: Telegram байланысқан → код бірден сол чатқа", async () => {
  let tgBody: Record<string, unknown> = {};
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(true) : undefined,
    (c) => c.url.includes("/rest/v1/telegram_links?phone=eq.") ? jsonRes([{ chat_id: 555 }]) : undefined,
    (c) => ok(c, "otp_issue") ? jsonRes({ ok: true }) : undefined,
    (c) => {
      if (c.url.includes("api.telegram.org/bottg-token/sendMessage")) {
        tgBody = JSON.parse(c.body);
        return jsonRes({ ok: true });
      }
    },
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "telegram", purpose: "reset" }));
    const out = await res.json();
    assertEquals(out.status, "sent");
    assertEquals(tgBody.chat_id, 555);
    const code = /<b>(\d{6})<\/b>/.exec(String(tgBody.text))![1];
    const issue = rpcBody(m.calls.find((c) => ok(c, "otp_issue"))!);
    assertEquals(issue.p_code_hash, await hmacHex(OTP_SECRET, `${out.requestId}:${code}`));
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: Telegram бот бұғатталған → байланыс өшіп, need_link-ке көшеді", async () => {
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => c.url.includes("/rest/v1/telegram_links?phone=eq.") && c.method === "GET" ? jsonRes([{ chat_id: 555 }]) : undefined,
    (c) => c.url.includes("/rest/v1/telegram_links?phone=eq.") && c.method === "DELETE" ? new Response(null, { status: 204 }) : undefined,
    (c) => ok(c, "otp_issue") ? jsonRes({ ok: true }) : undefined,
    (c) => ok(c, "otp_discard") ? jsonRes(null) : undefined,
    (c) => c.url.includes("api.telegram.org") ? jsonRes({ ok: false, description: "Forbidden: bot was blocked by the user" }, 403) : undefined,
  ]);
  try {
    const out = await (await handler(post({ action: "request", phone: PHONE, channel: "telegram", purpose: "register" }))).json();
    assertEquals(out.status, "need_link");
    assert(m.calls.some((c) => ok(c, "otp_discard")));
    assert(m.calls.some((c) => c.method === "DELETE"));
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: change_phone JWT-сіз → 401", async () => {
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => c.url.endsWith("/auth/v1/user") ? jsonRes({}, 401) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "whatsapp", purpose: "change_phone" }));
    assertEquals(res.status, 401);
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: verify — proof-тың тек sha256 хэші БД-ға барады", async () => {
  const id = "0b7f2b8e-1111-4c2d-9a3b-123456789abc";
  const m = mockFetch([(c) => ok(c, "otp_check") ? jsonRes({ ok: true, phone: PHONE, purpose: "register" }) : undefined]);
  try {
    const res = await handler(post({ action: "verify", requestId: id, code: "123 456" }));
    const out = await res.json();
    assertEquals(out.ok, true);
    assertMatch(out.proof, /^[0-9a-f]{64}$/);
    const args = rpcBody(m.calls[0]);
    assertEquals(args.p_code_hash, await hmacHex(OTP_SECRET, `${id}:123456`));
    assertEquals(args.p_proof_hash, await sha256Hex(out.proof));
    assert(!JSON.stringify(args).includes(out.proof));
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: verify — қате код саны қайтады, сұраныс id-сі тексеріледі", async () => {
  const m = mockFetch([(c) => ok(c, "otp_check") ? jsonRes({ ok: false, error: "wrong_code", attempts_left: 3 }) : undefined]);
  try {
    const bad = await handler(post({ action: "verify", requestId: "x", code: "123456" }));
    assertEquals(bad.status, 400);
    const res = await handler(post({ action: "verify", requestId: "0b7f2b8e-1111-4c2d-9a3b-123456789abc", code: "000000" }));
    const out = await res.json();
    assertEquals(out.error, "wrong_code");
    assertEquals(out.attemptsLeft, 3);
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: reset — proof-сыз пароль ауыспайды; дұрыс proof → admin API + consume", async () => {
  const uid = "22222222-2222-4222-8222-222222222222";
  const proof = "a".repeat(64);
  let peekPhone: string | null = null;
  const m = mockFetch([
    (c) => ok(c, "otp_peek") ? jsonRes(peekPhone) : undefined,
    (c) => ok(c, "account_id_for_phone") ? jsonRes(uid) : undefined,
    (c) => c.url.endsWith(`/auth/v1/admin/users/${uid}`) ? jsonRes({ id: uid }) : undefined,
    (c) => ok(c, "otp_consume") ? jsonRes({}) : undefined,
  ]);
  try {
    assertEquals((await (await handler(post({ action: "reset", proof: "short", newPassword: "secret1" }))).json()).error, "not_verified");
    assertEquals((await (await handler(post({ action: "reset", proof, newPassword: "secret1" }))).json()).error, "not_verified");
    assertEquals(m.calls.some((c) => c.url.includes("/admin/users/")), false);

    peekPhone = PHONE;
    assertEquals((await (await handler(post({ action: "reset", proof, newPassword: "123" }))).json()).error, "weak_password");
    const res = await handler(post({ action: "reset", proof, newPassword: "secret1" }));
    assertEquals((await res.json()).phone, PHONE);
    const admin = m.calls.find((c) => c.url.includes("/admin/users/"))!;
    assertEquals(JSON.parse(admin.body), { password: "secret1" });
    const consume = rpcBody(m.calls.find((c) => ok(c, "otp_consume"))!);
    assertEquals(consume, { p_proof_hash: await sha256Hex(proof), p_purpose: "reset" });
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: лимит қатесі клиентке дұрыс жетеді", async () => {
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => c.url.includes("/rest/v1/telegram_links") ? jsonRes([]) : undefined,
    (c) => ok(c, "otp_issue") ? jsonRes({ ok: false, error: "cooldown", retry_after: 42 }) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "telegram", purpose: "register" }));
    assertEquals(res.status, 429);
    assertEquals((await res.json()).retryAfter, 42);
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: бот нөмірі ауыстырылып жатса (switching) — WhatsApp жасырылады, Telegram қалады", async () => {
  const m = mockFetch([
    (c) => ok(c, "feature_enabled") ? jsonRes(true) : undefined,
    (c) => c.url === "https://wa.test/health" ? jsonRes({ ready: true, queue: 0, switching: true }) : undefined,
  ]);
  try {
    const out = await (await handler(post({ action: "channels" }))).json();
    assertEquals([out.telegram, out.whatsapp], [true, false]);
  } finally {
    m.restore();
  }
});

Deno.test("phone-auth: бот растамаса (502 SEND_UNCONFIRMED) → whatsapp_failed, код өшеді, Telegram-ға ауысуға болады", async () => {
  const m = mockFetch([
    (c) => ok(c, "phone_registered") ? jsonRes(false) : undefined,
    (c) => ok(c, "feature_enabled") ? jsonRes(true) : undefined,
    (c) => ok(c, "otp_issue") ? jsonRes({ ok: true }) : undefined,
    (c) => c.url === "https://wa.test/send" ? jsonRes({ error: "SEND_UNCONFIRMED" }, 502) : undefined,
    (c) => ok(c, "otp_discard") ? jsonRes(null) : undefined,
  ]);
  try {
    const res = await handler(post({ action: "request", phone: PHONE, channel: "whatsapp", purpose: "register" }));
    assertEquals(res.status, 502);
    assertEquals((await res.json()).error, "whatsapp_failed");
    assert(m.calls.some((c) => ok(c, "otp_discard")), "the unconfirmed code must not stay valid");
  } finally {
    m.restore();
  }
});
