# QOIMA whatsapp-bot

Тіркелу мен құпиясөзді қалпына келтіру кодтарын WhatsApp арқылы жібереді. Тек Supabase edge
`phone-auth` (жіберу) және `whatsapp-admin` (нөмірді басқару) шақырады. Екеуі де `Bearer WHATSAPP_BOT_TOKEN` жібереді.

- `GET /health` → `{ ready, queue, switching }` (ашық)
- `POST /send { phone, message }`: WhatsApp **растағанда** ғана (ack ≥ 1) 2xx; расталмаса `502 SEND_UNCONFIRMED`
- `GET /admin/status` → `{ ready, phone, pairing: idle|waiting|failed, expiresAt, pairingPhone, error }`
- `POST /admin/pair { phone }` → `{ code, expiresAt }`: жаңа нөмірді бөлек сессияда байланыстыру
- `POST /admin/pair-qr` → `{ qr, expiresAt }`: QR арқылы (WhatsApp код бермегенде). Нөмір керек емес — сканерлеген аккаунт болады; жаңарған QR `GET /admin/status` → `qr`. QR логқа/дискке жазылмайды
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

## Жіберуді растау (ack)

`sendMessage` нәтижесі жалғыз өзі дәлел емес: `whatsapp-web.js` `waitUntilMsgSent` нәтижесін лақтырып тастайды
(жабылмаған PR wwebjs#201933), ал 1.34.7 релизі 2026-07-ден кейінгі WhatsApp Web-те хабар объектісін мүлде
қайтармайды (wwebjs#201857). Сондықтан бот `CONFIRM_WAIT_MS` (әдепкі 8 с) ішінде хабардың ack ≥ 1 екенін өзі
тексереді: объект болса — id бойынша, болмаса — чат тарихынан (сол мәтін, осы жіберуден кейінгі уақыт).
Расталмаса `502 SEND_UNCONFIRMED`, phone-auth кодты өшіріп, `whatsapp_failed` қайтарады — қолданушы Telegram-ды таңдай алады.
Логқа тек себеп жазылады (`reason`, `ack`, `msgObject`, `chat`), нөмір мен мәтін жазылмайды.

## whatsapp-web.js нұсқасы

npm-дегі соңғы релиз `1.34.7` (2026-04) `MsgKey._serialized → $1` өзгерісін білмейді, сондықтан
`package.json`-да түзету кірген `main` коммиті бекітілген (wwebjs#201832, `064a3d5`), tarball URL арқылы —
Docker образына `git` керек емес. Жаңа релиз шыққанда `"whatsapp-web.js": "^1.34.8"` (немесе жаңасы) деп қайтарыңыз.

WhatsApp Web нұсқасы әдепкіде **бекітілмейді** (WhatsApp ескі build-терді біраз уақыттан кейін қабылдамайды).
Шұғыл жағдайда ғана: `WA_WEB_VERSION=2.3000.xxxxxxxxxx` (+ қажет болса `WA_WEB_VERSION_URL`, `{version}` үлгісі бар).

## Chromium «profile in use» (Code 21)

SIGTERM/редеплойдан кейін `/data` томында `SingletonLock/Cookie/Socket` қалып қояды. Бот әр клиентті
(бірінші іске қосу, reconnect, жаңа нөмір) бастар алдында оларды сессия папкасынан рекурсивті өшіреді,
сессия деректеріне тимейді.
