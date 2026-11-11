import { assert, assertEquals } from "jsr:@std/assert@1";
import { BASE_ENV, type Call, hmacHex, jsonRes, loadHandler, mockFetch, post, rpcBody } from "./harness.ts";

const OTP_SECRET = "otp-secret-otp-secret-otp-secret-0123456789";
const WH = "tg-webhook-secret-0123456789";
const handler = await loadHandler("../telegram-webhook/index.ts", {
  ...BASE_ENV,
  TELEGRAM_BOT_TOKEN: "tg-token",
  TELEGRAM_WEBHOOK_SECRET: WH,
  OTP_HASH_SECRET: OTP_SECRET,
});

const tgReq = (update: unknown, secret = WH) => post(update, { "X-Telegram-Bot-Api-Secret-Token": secret });
const sent = (calls: Call[]) =>
  calls.filter((c) => c.url.includes("api.telegram.org")).map((c) => JSON.parse(c.body));
const tgOk = (c: Call) => c.url.includes("api.telegram.org") ? jsonRes({ ok: true }) : undefined;

const contactMsg = (userId: number, fromId: number, phone = "77011234567") => ({
  message: {
    chat: { id: 900, type: "private" },
    from: { id: fromId },
    contact: { phone_number: phone, user_id: userId },
  },
});

Deno.test("tg-webhook: құпия header-сіз → 401", async () => {
  const m = mockFetch([]);
  try {
    assertEquals((await handler(post({ message: {} }))).status, 401);
    assertEquals((await handler(tgReq({ message: {} }, "wrong"))).status, 401);
    assertEquals(m.calls.length, 0);
  } finally {
    m.restore();
  }
});

Deno.test("tg-webhook: БӨГДЕ контакт қабылданбайды (forward)", async () => {
  const m = mockFetch([tgOk]);
  try {
    const res = await handler(tgReq(contactMsg(111, 222)));
    assertEquals(res.status, 200);
    assertEquals(m.calls.some((c) => c.url.includes("/rest/v1/")), false);
    assert(String(sent(m.calls)[0].text).includes("ӨЗ нөміріңізді"));
  } finally {
    m.restore();
  }
});

Deno.test("tg-webhook: өз контактісі + сәйкес нөмір → код осы чатқа, БД-да тек HMAC", async () => {
  const reqId = "0b7f2b8e-1111-4c2d-9a3b-123456789abc";
  const m = mockFetch([
    tgOk,
    (c) => c.url.endsWith("/rpc/otp_tg_contact")
      ? jsonRes({ ok: true, pending: true, id: reqId, requested_phone: "+77011234567", matches: true })
      : undefined,
    (c) => c.url.endsWith("/rpc/otp_tg_set_code") ? jsonRes(true) : undefined,
  ]);
  try {
    await handler(tgReq(contactMsg(222, 222, "+7 701 123 45 67")));
    const contact = rpcBody(m.calls.find((c) => c.url.endsWith("/rpc/otp_tg_contact"))!);
    assertEquals(contact, { p_chat_id: 900, p_tg_user_id: 222, p_phone: "+77011234567" });
    const msg = sent(m.calls).at(-1)!;
    assertEquals(msg.chat_id, 900);
    const code = /<b>(\d{6})<\/b>/.exec(String(msg.text))![1];
    const set = rpcBody(m.calls.find((c) => c.url.endsWith("/rpc/otp_tg_set_code"))!);
    assertEquals(set.p_code_hash, await hmacHex(OTP_SECRET, `${reqId}:${code}`));
  } finally {
    m.restore();
  }
});

Deno.test("tg-webhook: нөмір сәйкес келмесе — код ЖІБЕРІЛМЕЙДІ", async () => {
  const m = mockFetch([
    tgOk,
    (c) => c.url.endsWith("/rpc/otp_tg_contact")
      ? jsonRes({ ok: true, pending: true, id: "x", requested_phone: "+77770000000", matches: false })
      : undefined,
  ]);
  try {
    await handler(tgReq(contactMsg(222, 222)));
    assertEquals(m.calls.some((c) => c.url.endsWith("/rpc/otp_tg_set_code")), false);
    assert(!/\d{6}<\/b>/.test(String(sent(m.calls).at(-1)!.text)));
  } finally {
    m.restore();
  }
});

Deno.test("tg-webhook: /start v_<токен> → чат байланады және контакт сұралады", async () => {
  const token = "ab".repeat(20);
  const m = mockFetch([
    tgOk,
    (c) => c.url.endsWith("/rpc/otp_tg_bind") ? jsonRes({ ok: true, phone: "+77011234567" }) : undefined,
  ]);
  try {
    await handler(tgReq({ message: { chat: { id: 900, type: "private" }, from: { id: 222 }, text: `/start v_${token}` } }));
    assertEquals(rpcBody(m.calls.find((c) => c.url.endsWith("/rpc/otp_tg_bind"))!), { p_link_token: token, p_chat_id: 900 });
    const msg = sent(m.calls)[0];
    assertEquals(msg.reply_markup.keyboard[0][0].request_contact, true);
  } finally {
    m.restore();
  }
});

Deno.test("tg-webhook: топ чаттары еленбейді", async () => {
  const m = mockFetch([tgOk]);
  try {
    await handler(tgReq({ message: { chat: { id: -100, type: "group" }, from: { id: 1 }, text: "/start" } }));
    assertEquals(m.calls.length, 0);
  } finally {
    m.restore();
  }
});
