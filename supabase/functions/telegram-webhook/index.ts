// ─── Qoima: Telegram боты webhook (телефон растау) ───────────────────────────
//
// POST /functions/v1/telegram-webhook   (Verify JWT = OFF)
//
// ЕКІ АҒЫН қатар жұмыс істейді:
//
//  A) ЖАҢА (0094, phone-auth): қолданушы қосымшада нөмірін енгізеді.
//     • Нөмір бұрын бөлісілген болса — phone-auth кодты бұл чатқа ӨЗІ жібереді.
//     • Бірінші рет: `/start v_<токен>` → «📱 Нөмірімді бөлісу» → контакт келеді →
//       нөмір telegram_links-ке жазылады → енгізілген нөмірге сәйкес келсе
//       6 таңбалы КОД осы чатқа жіберіледі → қолданушы кодты қосымшаға енгізеді.
//
//  B) ЕСКІ (0013, App Store-дағы ескі нұсқалар): `/start <64 hex>` → контакт →
//     telegram_verifications.verified = true; қосымша polling жасайды.
//     Бұл жолда да нөмір telegram_links-ке жазылады (кейін кодпен кіре алады).
//
// ҚАУІПСІЗДІК:
//  • Тек Telegram: `X-Telegram-Bot-Api-Secret-Token` == TELEGRAM_WEBHOOK_SECRET
//    (тұрақты уақытта салыстыру).
//  • Контакт ИЕСІНІКІ болуы шарт: contact.user_id === message.from.id
//    (басқаның контактісін forward жасап растай алмайды).
//  • Код ашық сақталмайды (HMAC, OTP_HASH_SECRET); service_role тек серверде.
//
// Secrets: TELEGRAM_BOT_TOKEN, TELEGRAM_WEBHOOK_SECRET, OTP_HASH_SECRET

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const BOT_TOKEN = Deno.env.get("TELEGRAM_BOT_TOKEN")!;
const WEBHOOK_SECRET = Deno.env.get("TELEGRAM_WEBHOOK_SECRET") ?? "";
const OTP_SECRET = Deno.env.get("OTP_HASH_SECRET") ?? "";

const TG_API = `https://api.telegram.org/bot${BOT_TOKEN}`;
const LEGACY_REST = `${SUPABASE_URL}/rest/v1/telegram_verifications`;
const CONTACT_BUTTON_TEXT = "📱 Нөмірімді бөлісу / Поделиться номером";

// ── көмекшілер ───────────────────────────────────────────────────────────────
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
    "raw", enc.encode(OTP_SECRET), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(message));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function randomCode(): string {
  const max = Math.floor(0xffffffff / 1_000_000) * 1_000_000;
  const a = new Uint32Array(1);
  do crypto.getRandomValues(a); while (a[0] >= max);
  return (a[0] % 1_000_000).toString().padStart(6, "0");
}

async function tg(method: string, payload: unknown): Promise<void> {
  try {
    await fetch(`${TG_API}/${method}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(10000),
    });
  } catch (_) {
    // best-effort
  }
}

function svcHeaders(extra: Record<string, string> = {}): Record<string, string> {
  return {
    apikey: SERVICE_KEY,
    Authorization: `Bearer ${SERVICE_KEY}`,
    "Content-Type": "application/json",
    ...extra,
  };
}

// deno-lint-ignore no-explicit-any
async function rpc<T = any>(fn: string, args: Record<string, unknown>): Promise<T | null> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: svcHeaders(),
    body: JSON.stringify(args),
  });
  if (!res.ok) {
    console.error(`[tg-webhook] rpc ${fn} failed ${res.status}: ${(await res.text().catch(() => "")).slice(0, 200)}`);
    return null;
  }
  return await res.json() as T;
}

function normalizePhone(raw: string): string {
  let d = (raw || "").replace(/\D/g, "");
  if (d.length === 11 && d.startsWith("8")) d = "7" + d.slice(1);
  if (d.length === 10) d = "7" + d;
  return "+" + d;
}

const askContact = (chatId: number, text: string) =>
  tg("sendMessage", {
    chat_id: chatId,
    text,
    reply_markup: {
      keyboard: [[{ text: CONTACT_BUTTON_TEXT, request_contact: true }]],
      resize_keyboard: true,
      one_time_keyboard: true,
    },
  });

const say = (chatId: number, text: string, html = false) =>
  tg("sendMessage", {
    chat_id: chatId,
    text,
    ...(html ? { parse_mode: "HTML" } : {}),
    reply_markup: { remove_keyboard: true },
  });

// ── ескі (0013) ағын ─────────────────────────────────────────────────────────
async function legacyBind(token: string, chatId: number, fromId: number | null): Promise<boolean> {
  const res = await fetch(
    `${LEGACY_REST}?token=eq.${encodeURIComponent(token)}&verified=eq.false` +
      `&expires_at=gt.${encodeURIComponent(new Date().toISOString())}`,
    {
      method: "PATCH",
      headers: svcHeaders({ Prefer: "return=representation" }),
      body: JSON.stringify({ telegram_chat_id: chatId, telegram_user_id: fromId }),
    },
  );
  const rows = await res.json().catch(() => []);
  return Array.isArray(rows) && rows.length > 0;
}

async function legacyPendingToken(chatId: number): Promise<string | null> {
  const res = await fetch(
    `${LEGACY_REST}?telegram_chat_id=eq.${chatId}&verified=eq.false` +
      `&expires_at=gt.${encodeURIComponent(new Date().toISOString())}` +
      `&order=created_at.desc&limit=1&select=token`,
    { headers: svcHeaders() },
  );
  const rows = await res.json().catch(() => []);
  return (Array.isArray(rows) && rows[0]?.token) || null;
}

async function legacyVerify(token: string, phone: string): Promise<void> {
  // Ескі қосымша тіркелу формасын толтырғанша жеткілікті уақыт (1 сағат).
  await fetch(`${LEGACY_REST}?token=eq.${encodeURIComponent(token)}`, {
    method: "PATCH",
    headers: svcHeaders(),
    body: JSON.stringify({
      verified: true,
      phone,
      expires_at: new Date(Date.now() + 3600_000).toISOString(),
    }),
  });
}

const SESSION_GONE =
  "Сессия табылмады немесе мерзімі өтті. Қосымшадан қайта бастаңыз.\n" +
  "Сессия не найдена или истекла. Начните заново в приложении.";

// ── негізгі өңдеуші ──────────────────────────────────────────────────────────
Deno.serve(async (req: Request): Promise<Response> => {
  if (!WEBHOOK_SECRET || !safeEqual(req.headers.get("x-telegram-bot-api-secret-token") ?? "", WEBHOOK_SECRET)) {
    return new Response("forbidden", { status: 401 });
  }

  // deno-lint-ignore no-explicit-any
  let update: any;
  try {
    update = await req.json();
  } catch (_) {
    return new Response("ok");
  }

  try {
    // Қолданушы ботты бұғаттады → байланысты өшіреміз (код енді бармайды).
    const mcm = update?.my_chat_member;
    if (mcm?.chat?.id != null && mcm?.new_chat_member?.status === "kicked") {
      await fetch(`${SUPABASE_URL}/rest/v1/telegram_links?chat_id=eq.${Number(mcm.chat.id)}`, {
        method: "DELETE",
        headers: svcHeaders(),
      });
      return new Response("ok");
    }

    const msg = update?.message;
    const chatId: number | undefined = msg?.chat?.id;
    // Тек жеке чат (топта нөмір бөлісу/код жіберу болмайды).
    if (!msg || chatId == null || msg.chat?.type !== "private") return new Response("ok");
    const fromId: number | null = typeof msg.from?.id === "number" ? msg.from.id : null;

    // ── /start [параметр] ────────────────────────────────────────────────
    const text: string = typeof msg.text === "string" ? msg.text.trim() : "";
    if (text.startsWith("/start")) {
      const param = text.split(/\s+/)[1]?.trim() ?? "";

      if (/^v_[0-9a-f]{40}$/.test(param)) {
        const r = await rpc<{ ok: boolean }>("otp_tg_bind", { p_link_token: param.slice(2), p_chat_id: chatId });
        if (r?.ok) {
          await askContact(chatId,
            "Нөміріңізді растау үшін төмендегі түймені басыңыз 👇\n" +
              "Бір рет бөліссеңіз болды — келесі жолы код бірден осында келеді.\n\n" +
              "Чтобы подтвердить номер, нажмите кнопку ниже 👇\n" +
              "Достаточно один раз — дальше коды будут приходить сюда.");
        } else {
          await say(chatId, SESSION_GONE);
        }
        return new Response("ok");
      }

      if (/^[0-9a-f]{64}$/.test(param)) {
        if (await legacyBind(param, chatId, fromId)) {
          await askContact(chatId,
            "Нөміріңізді растау үшін төмендегі түймені басыңыз 👇\n\n" +
              "Чтобы подтвердить номер, нажмите кнопку ниже 👇");
        } else {
          await say(chatId, SESSION_GONE);
        }
        return new Response("ok");
      }

      await askContact(chatId,
        "Сәлеметсіз бе! Бұл — QOIMA растау боты.\n" +
          "Нөміріңізді бөлісіңіз — кейін тіркелу/кіру кодтары осында келеді.\n\n" +
          "Здравствуйте! Это бот подтверждения QOIMA.\n" +
          "Поделитесь номером — коды для регистрации/входа будут приходить сюда.");
      return new Response("ok");
    }

    // ── Контакт (нөмір бөлісу) ───────────────────────────────────────────
    const contact = msg.contact;
    if (contact?.phone_number) {
      // ҚАУІПСІЗДІК: тек ӨЗ нөмірі («Нөмірімді бөлісу» түймесі әрқашан user_id-мен келеді).
      if (!contact.user_id || contact.user_id !== fromId) {
        await say(chatId,
          "Тек «📱 Нөмірімді бөлісу» түймесі арқылы ӨЗ нөміріңізді жіберіңіз.\n" +
            "Отправьте СВОЙ номер только кнопкой «📱 Поделиться номером».");
        return new Response("ok");
      }

      const phone = normalizePhone(contact.phone_number);
      const r = await rpc<{
        ok: boolean; pending?: boolean; id?: string; requested_phone?: string; matches?: boolean;
      }>("otp_tg_contact", { p_chat_id: chatId, p_tg_user_id: fromId, p_phone: phone });

      // A) Жаңа ағын: күтіп тұрған сұраныс бар.
      if (r?.ok && r.pending && r.id) {
        if (!r.matches) {
          await say(chatId,
            `Telegram нөміріңіз (${phone}) қосымшаға енгізілген нөмірден (${r.requested_phone}) өзгеше.\n` +
              "Қосымшада осы Telegram нөмірін енгізіңіз немесе WhatsApp арқылы растаңыз.\n\n" +
              `Ваш номер в Telegram (${phone}) отличается от введённого в приложении (${r.requested_phone}).\n` +
              "Введите в приложении номер этого Telegram или подтвердите через WhatsApp.");
          return new Response("ok");
        }
        if (OTP_SECRET.length < 32) {
          console.error("[tg-webhook] OTP_HASH_SECRET is not set");
          await say(chatId, "Қызмет уақытша қолжетімсіз. / Сервис временно недоступен.");
          return new Response("ok");
        }
        const code = randomCode();
        const set = await rpc<boolean>("otp_tg_set_code", {
          p_id: r.id, p_code_hash: await hmacHex(`${r.id}:${code}`),
        });
        if (set === true) {
          await say(chatId,
            `✅ Нөмір байланыстырылды: ${phone}\n\n` +
              `🔐 <b>QOIMA</b> растау коды: <b>${code}</b>\n` +
              `Код подтверждения: <b>${code}</b>\n\n` +
              "Кодты қосымшаға енгізіңіз. Ешкімге айтпаңыз — 5 минут жарамды.\n" +
              "Введите код в приложении. Никому не сообщайте — действует 5 минут.",
            true);
        } else {
          await say(chatId, SESSION_GONE);
        }
        return new Response("ok");
      }

      // B) Ескі ағын.
      const legacy = await legacyPendingToken(chatId);
      if (legacy) {
        await legacyVerify(legacy, phone);
        await say(chatId,
          `✅ Нөмір расталды: ${phone}\nҚосымшаға оралыңыз.\n\n` +
            `✅ Номер подтверждён: ${phone}\nВернитесь в приложение.`);
        return new Response("ok");
      }

      await say(chatId,
        r?.ok
          ? `✅ Нөмір байланыстырылды: ${phone}\nЕнді растау кодтары осында келеді.\n\n` +
            `✅ Номер привязан: ${phone}\nТеперь коды подтверждения будут приходить сюда.`
          : "Қате болды, кейінірек қайталаңыз. / Ошибка, попробуйте позже.");
      return new Response("ok");
    }
  } catch (e) {
    console.error(`[tg-webhook] ${(e as Error).message}`);
    // Telegram қайта жібермеуі үшін бәрібір 200.
  }

  return new Response("ok");
});
