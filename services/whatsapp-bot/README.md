# QOIMA whatsapp-bot

Тіркелу мен құпиясөзді қалпына келтіру кодтарын WhatsApp арқылы жібереді. Тек Supabase edge
`phone-auth` (жіберу) және `whatsapp-admin` (нөмірді басқару) шақырады. Екеуі де `Bearer WHATSAPP_BOT_TOKEN` жібереді.

- `GET /health` → `{ ready, queue, switching }` (ашық)
- `POST /send { phone, message }`: WhatsApp қабылдағанда ғана 2xx қайтарады
- `GET /admin/status` → `{ ready, phone, pairing: idle|waiting|failed, expiresAt, pairingPhone, error }`
- `POST /admin/pair { phone }` → `{ code, expiresAt }`: жаңа нөмірді бөлек сессияда байланыстыру
- `POST /admin/cancel`, `POST /admin/logout`
- `GET /pair-code`, `GET /qr`: тек бірінші орнатуға арналған (токенмен)

Код: `bot.mjs` (логика, жалған клиентпен тестіленеді), `index.mjs` (whatsapp-web.js-ті қосып, іске қосады).

```bash
npm ci --ignore-scripts && npm test   # Chromium керек емес
```

`whatsapp-web.js` — **ресми емес** клиент. Нөмір бұғатталмауы үшін бот әдейі баяу жібереді:
кезек, үзіліс, лимиттер. Ботқа жеке емес, **бөлек** нөмір қолданыңыз.
Бұғатталса, суперадмин нөмірді қосымшадан ауыстырады немесе «WhatsApp арқылы код» жалаушасын өшіреді.

Орнату және нөмірді ауыстыру: [`docs/OTP_KASPI_DEPLOY.md`](../../docs/OTP_KASPI_DEPLOY.md), §4.1 және §4.3.
