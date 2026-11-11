# QOIMA whatsapp-bot

Тіркелу мен құпиясөзді қалпына келтіру кодтарын WhatsApp арқылы жібереді. Тек Supabase edge
`phone-auth` шақырады (`Bearer WHATSAPP_BOT_TOKEN`).

- `GET /health` → `{ ready }` (ашық)
- `POST /send { phone, message }`: WhatsApp қабылдағанда ғана 2xx қайтарады
- `GET /pair-code`, `GET /qr`: нөмірді байланыстыру (токенмен)

`whatsapp-web.js` — **ресми емес** клиент. Нөмір бұғатталмауы үшін бот әдейі баяу жібереді:
кезек, үзіліс, лимиттер. Ботқа жеке емес, **бөлек** нөмір қолданыңыз.
Бұғатталса, суперадмин «WhatsApp арқылы код» жалаушасын өшіреді, ал Telegram жұмысын жалғастырады.

Орнату: [`docs/OTP_KASPI_DEPLOY.md`](../../docs/OTP_KASPI_DEPLOY.md), §4.1.
