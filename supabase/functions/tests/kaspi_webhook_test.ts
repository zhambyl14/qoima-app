import { assertEquals } from "jsr:@std/assert@1";
import { BASE_ENV, hmacHex, jsonRes, loadHandler, mockFetch, post, rpcBody } from "./harness.ts";

const SECRET = "whsec-test-whsec-test-whsec-test-0001";
const MERCHANT = "0b7f2b8e-1111-4c2d-9a3b-123456789abc";
const PAYMENT = "5d3c2b1a-3333-4a5b-9c6d-0123456789ab";

const handler = await loadHandler("../kaspi-webhook/index.ts", { ...BASE_ENV, KASPI_WEBHOOK_SECRET: SECRET });

const payload = (over: Record<string, unknown> = {}) =>
  JSON.stringify({
    event: "payment.success",
    operationId: "123456789",
    orderId: PAYMENT,
    merchantId: MERCHANT,
    status: "Processed",
    amount: 1500,
    ...over,
  });

const signed = async (raw: string) =>
  post(raw, { "X-Webhook-Signature": "sha256=" + await hmacHex(SECRET, raw) });

Deno.test("kaspi-webhook: қолтаңбасыз / қате қолтаңба → 401, БД-ға тимейді", async () => {
  const m = mockFetch([]);
  try {
    assertEquals((await handler(post(payload()))).status, 401);
    const bad = post(payload(), { "X-Webhook-Signature": "sha256=" + "0".repeat(64) });
    assertEquals((await handler(bad)).status, 401);
    // Дене өзгертілсе — бұрынғы қолтаңба жарамайды.
    const raw = payload();
    const sig = "sha256=" + await hmacHex(SECRET, raw);
    const tampered = post(payload({ amount: 1 }), { "X-Webhook-Signature": sig });
    assertEquals((await handler(tampered)).status, 401);
    assertEquals(m.calls.length, 0);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi-webhook: дұрыс қолтаңба → kaspi_apply_event дәл мәндермен", async () => {
  const m = mockFetch([
    (c) => c.url.endsWith("/rest/v1/rpc/kaspi_apply_event") ? jsonRes({ ok: true, status: "paid" }) : undefined,
  ]);
  try {
    const res = await handler(await signed(payload()));
    assertEquals(res.status, 200);
    assertEquals(m.calls.length, 1);
    const args = rpcBody(m.calls[0]);
    assertEquals(args, {
      p_operation_id: "123456789",
      p_merchant: MERCHANT,
      p_payment_id: PAYMENT,
      p_event: "payment.success",
      p_status: "Processed",
      p_amount: 1500,
    });
    assertEquals(m.calls[0].headers.get("Authorization"), "Bearer service-role-test");
  } finally {
    m.restore();
  }
});

Deno.test("kaspi-webhook: operation_id әлі жоқ → 503 (bridge қайталайды); БД қатесі → 500", async () => {
  let reply = jsonRes({ ok: false, error: "unknown_operation" });
  const m = mockFetch([(c) => c.url.includes("kaspi_apply_event") ? reply : undefined]);
  try {
    assertEquals((await handler(await signed(payload()))).status, 503);
    reply = new Response("db down", { status: 500 });
    assertEquals((await handler(await signed(payload()))).status, 500);
    reply = jsonRes({ ok: false, error: "ids_mismatch" });
    assertEquals((await handler(await signed(payload()))).status, 200);
  } finally {
    m.restore();
  }
});

Deno.test("kaspi-webhook: жарамсыз payload → 400", async () => {
  const m = mockFetch([]);
  try {
    assertEquals((await handler(await signed(payload({ event: "payment.refund" })))).status, 400);
    assertEquals((await handler(await signed(payload({ merchantId: "nope" })))).status, 400);
    assertEquals((await handler(await signed(payload({ operationId: "../x" })))).status, 400);
    assertEquals(m.calls.length, 0);
  } finally {
    m.restore();
  }
});
