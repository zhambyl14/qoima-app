# Телефон коды (Telegram + WhatsApp) және Kaspi автотөлем — орнату

Бұл құжат 0094/0095 миграцияларын, 4 edge function-ды және Railway-дегі екі сервисті
іске қосуға арналған. Код `main`-да тұр; Vercel веб-нұсқасы өзі жаңарады.

> **Қауіпсіз рет:** веб-нұсқа backend-тен бұрын жаңарса да сынбайды — `phone-auth`
> табылмаса тіркелу ескі Telegram ағынымен жүре береді. Бірақ төмендегі **ретті сақтаңыз**:
> алдымен миграция, сосын функциялар.

---

## 0. Кілттер жасау (PowerShell)

Әрқайсысына бөлек жасаңыз, TOQ BURGER кілттерін ҚАЙТАЛАМАҢЫЗ:

```powershell
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

| Атауы | Қайда |
|---|---|
| `OTP_HASH_SECRET` | Supabase secrets |
| `WHATSAPP_BOT_TOKEN` | Supabase secrets **және** Railway (whatsapp-bot) — бірдей мән |
| `KASPI_BRIDGE_TOKEN` | Supabase secrets **және** Railway (kaspi-bridge) — бірдей мән |
| `KASPI_WEBHOOK_SECRET` | Supabase secrets **және** Railway (kaspi-bridge) — бірдей мән |
| `TOKEN_SECRET_KEY` | тек Railway (kaspi-bridge) — кассир сессияларын шифрлайды |

---

## 1. Supabase: миграциялар (SQL Editor, реті бойынша)

1. `supabase/migrations/0094_phone_otp.sql`
2. `supabase/migrations/0095_kaspi_autopay.sql`

Тексеру (SQL Editor). `list_migrations`-қа сенбеңіз, тірі БД-дан қараңыз:

```sql
-- объектілер бар ма
select proname from pg_proc where proname in
  ('otp_issue','otp_check','otp_consume','guard_verified_signup','change_phone_verified',
   'kaspi_payment_begin','kaspi_apply_event','kaspi_autopay_owners');
select tgname from pg_trigger where tgname in
  ('on_auth_user_guard_verified','trg_guard_users_phone','trg_guard_clients_phone');

-- Тек серверге арналған функцияны клиент шақыра алмай ма (нәтиже БОС болуы керек)
select p.proname, r.rolname from pg_proc p cross join (values ('anon'),('authenticated')) r(rolname)
 where p.pronamespace = 'public'::regnamespace
   and p.proname in ('otp_issue','otp_discard','otp_tg_bind','otp_tg_contact','otp_tg_set_code',
                     'otp_check','otp_consume','otp_peek','phone_registered','account_id_for_phone',
                     'kaspi_payment_begin','kaspi_apply_event','kaspi_mark_expired')
   and has_function_privilege(r.rolname, p.oid, 'EXECUTE');
```

**Апаттық өшіргіш.** Тіркелу кенет сынса (мысалы, ескі нұсқадағы шет жағдай):

```sql
update app_settings set value = 'off' where key = 'signup_guard';  -- уақытша
-- түзеткен соң міндетті түрде қайтару:
update app_settings set value = 'on'  where key = 'signup_guard';
```

---

## 2. Supabase: secrets

Dashboard → Edge Functions → **Secrets** (немесе CLI):

```bash
supabase secrets set \
  OTP_HASH_SECRET=... \
  TELEGRAM_BOT_USERNAME=qoimashybot \
  WHATSAPP_BOT_URL=https://<whatsapp-bot>.up.railway.app \
  WHATSAPP_BOT_TOKEN=... \
  KASPI_BRIDGE_URL=https://<kaspi-bridge>.up.railway.app \
  KASPI_BRIDGE_TOKEN=... \
  KASPI_WEBHOOK_SECRET=...
```

`TELEGRAM_BOT_TOKEN` пен `TELEGRAM_WEBHOOK_SECRET` бұрыннан бар, оларды өзгертпеңіз.
WhatsApp/Kaspi сервистері әлі дайын болмаса, олардың секреттерін кейін қосуға болады:
WhatsApp түймесі бот дайын болғанша сұр тұрады, ал Kaspi жалаушасы өшік қалады.

---

## 3. Supabase: edge functions (төртеуі де **Verify JWT = OFF**)

```bash
supabase functions deploy phone-auth       --no-verify-jwt
supabase functions deploy telegram-webhook --no-verify-jwt   # жаңартылды
supabase functions deploy kaspi            --no-verify-jwt
supabase functions deploy kaspi-webhook    --no-verify-jwt
supabase functions deploy whatsapp-admin                     # JWT қосулы қала береді (§4.3)
```

Dashboard-тан деплой жасасаңыз: әр функция бір ғана `index.ts` файлынан тұрады, мазмұнын
сол күйі қойыңыз да, **Enforce JWT verification** өшіріңіз (`kaspi` JWT-ті ішінде өзі тексереді).

Telegram webhook URL-і өзгерген жоқ, `setWebhook`-ты қайта шақыру қажет емес.

---

## 4. Railway (Qoima үшін бөлек project, TOQ BURGER-ге қоспаңыз)

Railway → **New Project** → **Deploy from GitHub repo** → `qoima-app`. Екі сервис:

### 4.1 whatsapp-bot

| Баптау | Мәні |
|---|---|
| Root Directory | `services/whatsapp-bot` |
| Railway Config File | `/services/whatsapp-bot/railway.json` |
| Volume | `/data` (міндетті, WhatsApp сессиясы сонда сақталады) |
| Replicas | **1** |
| Variables | `WHATSAPP_BOT_TOKEN=...`, `AUTO_REPLY_ENABLED=true` (`PAIR_PHONE` міндетті емес, §4.3 қараңыз) |

**Generate Domain** басып, URL-ді `WHATSAPP_BOT_URL`-ге қойыңыз. Нөмірді қосымшадан байланыстырыңыз (§4.3).
Тексеру: `https://<домен>/health` адресі `{"ready":true}` қайтаруы керек.

### 4.3 Бот нөмірін қосымшадан ауыстыру

Railway логтары енді керек емес. Платформа баптаулары → **WhatsApp бот**:

1. Күйі көрінеді: «Жұмыс істеп тұр» / «Қосылмаған» / «Нөмір ауыстырылуда» және ағымдағы нөмір.
2. **Нөмірді ауыстыру** (бірінші рет болса **Нөмір қосу**) → жаңа нөмір `77XXXXXXXXX` → **Код алу**.
3. Экранда 8 таңбалы код шығады, оны WhatsApp өзі береді. Жаңа нөмірдің WhatsApp-ында:
   Параметрлер → Байланысқан құрылғылар → Құрылғы байланыстыру → Телефон нөмірімен байланыстыру → кодты енгізіңіз.
4. Қосымша 2,5 секунд сайын тексереді. Жаңа нөмір қосылғанда «Дайын» деп жазады.
   Код 3 минутта енгізілмесе, ауыстыру тоқтайды да, ескі нөмір қалады.
5. **Бас тарту** ауыстыруды тоқтатады. **Ажырату** ботты мүлде ажыратады (растау сұралады), сонда тек Telegram қалады.

Қалай жұмыс істейді:
- Жаңа нөмір бөлек сессияда (`/data/.wwebjs_auth/session-<id>`) қосылады. Ол дайын болғанша кодтар **ескі** нөмірден кете береді.
  Дайын болған сәтте жіберу жаңа нөмірге ауысады, ескі сессия жабылып, папкасы өшіріледі.
- Ауыстыру жүріп жатқанда тіркелу экранындағы **WhatsApp түймесі жасырылады**, Telegram қалады.
  `phone-auth` бот `/health`-тегі `switching` белгісін көреді, бұл 30 секундқа дейін кэштеледі.
- Белсенді нөмір `/data/wa-bot-state.json`-да сақталады, рестарттан кейін де сол нөмір тұрады.
  `PAIR_PHONE` env тек бірінші рет, `/data`-да ешнәрсе жоқ кезде қолданылады. Ол жағдайда код логқа шықпайды,
  оны `GET /pair-code` (токенмен) немесе қосымшадан аласыз.
- Бір уақытта бір ғана ауыстыру жүреді. `/admin/pair`-ды 30 секундтан ерте қайталауға болмайды (429).
- Pairing-код логқа да, дискіге де жазылмайды. Әр әрекет (pair / cancel / logout) `admin_audit_log`-қа жазылады:
  кім, қашан, нөмір маскаланған, код жоқ.
- ⚠️ Ауыстыру кезінде (ең көбі 3 минут) Railway-де **екі Chromium** қатар жұмыс істейді, жады уақытша өседі.
  Тегін 0,5 GB жоспарда сервис құлап қалса, Railway → Settings → Resources-тен жадты 1 GB-қа көтеріңіз.

Орнату (бір рет):
1. `supabase/migrations/0096_admin_audit_log.sql` → SQL Editor → Run.
2. `supabase functions deploy whatsapp-admin`. Verify JWT **қосулы** қалуы мүмкін: функция JWT-ті және
   `is_superadmin()`-ді ішінде қайта тексереді. Secrets ортақ: `WHATSAPP_BOT_URL`, `WHATSAPP_BOT_TOKEN`.
3. `supabase functions deploy phone-auth --no-verify-jwt`, ол `switching` белгісін көру үшін жаңартылды.
4. Railway-де whatsapp-bot сервисін қайта деплой жасаңыз. Ескі сессия (`/data/.wwebjs_auth/session`) автоматты
   танылады, нөмірді қайта байланыстыру керек емес.

### 4.2 kaspi-bridge (барлық дүкенге бір сервис)

| Баптау | Мәні |
|---|---|
| Root Directory | `services/kaspi-bridge` |
| Railway Config File | `/services/kaspi-bridge/railway.json` |
| Volume | `/data` (міндетті: әр дүкеннің құрылғы кілті мен шифрланған сессиясы) |
| Replicas | **1** |
| Variables | `TOKEN_SECRET_KEY`, `KASPI_BRIDGE_TOKEN`, `KASPI_WEBHOOK_SECRET`, `WEBHOOK_URL=https://ujpcdfgwxdholsepioji.supabase.co/functions/v1/kaspi-webhook` |

**Generate Domain** басып, URL-ді `KASPI_BRIDGE_URL`-ге қойыңыз. Тексеру: `/health` адресі `{"status":"ok"}` қайтаруы керек.

> `TOKEN_SECRET_KEY` ауыстырылса, барлық дүкеннің Kaspi сессиясы үзіледі (қайта кіру керек).
> Kaspi кіруде `OldVersionToUpdate` десе, Railway Variables-та `APP_VERSION`/`APP_BUILD`
> мәндерін Kaspi Pay-дің жаңа нұсқасына сәйкес жаңартыңыз.

---

## 5. Суперадмин баптаулары (қосымшада)

Платформа баптаулары → Функциялар:

- **WhatsApp арқылы код** (`otp_whatsapp`): әдепкіде қосулы, бірақ бот `ready` болғанда ғана көрінеді.
  Нөмір бұғатталса, осы жерден өшіріңіз (Telegram бәрібір жұмыс істейді).
- **Kaspi автотөлем** (`kaspi_autopay`): әдепкіде **өшік**. Bridge дайын болғанда қосыңыз.
- Kaspi тек **«әр дүкенге бөлек төлем»** (`payment_mode = store`) режимінде клиентке көрінеді
  (Төлем баптаулары бетінде). «Бір карта» режимінде ақша модераторға түсетіндіктен, Kaspi жасырылады.

Платформа баптаулары → **Дүкендердің Kaspi автотөлемі**: барлық қосылым, бұғаттау/ашу,
**«Иесінің атынан қосу»** (SMS коды кассир нөміріне келеді, иесі айтып береді).

---

## 6. Дүкен иесіне нұсқау (Kaspi)

1. Kaspi Pay (Бизнес) қосымшасында **бөлек нөмірмен кассир** қосыңыз (мысалы, екінші SIM).
2. Qoima → Менің дүкенім → **Kaspi автотөлем** → кассир нөмірі → SMS коды → «Қосу».
3. Сол кассир нөмірімен телефондағы Kaspi Pay-ге **кірмеңіз**, әйтпесе сессия үзіліп, иесіне push келеді.
4. Код расталған соң күй **«Модератор тексеруде»** болады — клиенттерге Kaspi әлі көрінбейді.

### WhatsApp бот: QR арқылы қосу

WhatsApp 8 таңбалы код бермесе (логта `unhandledRejection: t`, сосын `CODE_TIMEOUT`): Платформа баптаулары →
WhatsApp бот → «Нөмір қосу» → **«QR арқылы қосу»**. Бетті компьютерде ашып, бот нөмірі тұрған телефонда
WhatsApp → Байланысқан құрылғылар → Құрылғы байланыстыру → QR-ды сканерлеңіз (3 минут; QR өзі жаңарады).
Деплой: Railway (whatsapp-bot) + `supabase functions deploy whatsapp-admin`.

### 6.1 Модератор рұқсаты (0097)

Орнату: `supabase/migrations/0097_kaspi_moderation.sql` → SQL Editor → Run (0095-тен кейін), сосын
`supabase functions deploy kaspi --no-verify-jwt`. 0095-пен иесі өзі қосқан `active` қосылымдар
миграция кезінде `review`-ға ауысады (модератор бір рет растайды).

Платформа баптаулары → **Дүкендердің Kaspi автотөлемі**: тексеруді күтетіндер жоғарыда.
«Тексеру» ашылғанда: дүкен, иесі, кассирдің толық нөмірі, Kaspi-дегі ұйым атауы, кім/қашан қосқаны
және тарих (қай нөмірге SMS сұралды, кім, қашан). **Рұқсат беру** — Kaspi сессиясы тірі болса ғана;
**Бас тарту** — себебімен, bridge сессиясы жабылады, иесіне push. Superadmin иесінің атынан қосса —
бірден рұқсат. Бұрын рұқсат етілген сол нөмірмен қайта кіру — қайта тексерусіз.

---

## 7. Тексеру (E2E)

**Код:**
1. Тіркелу → нөмір → **WhatsApp** → код келеді → енгізу → «Нөмір расталды» → тіркелу аяқталады.
2. Басқа нөмір → **Telegram** (бірінші рет): «Telegram-ды ашу» → ботта «Нөмірімді бөлісу» → бот кодты жібереді → енгізу.
3. Сол нөмірмен «Құпиясөзді ұмыттым» → Telegram: бұл жолы бот кодты **бірден** жібереді (бөлісу сұралмайды).
4. Жеке деректер → телефонды ауыстыру → жаңа нөмір кодпен расталады.
5. Қауіпсіздік: дәлелсіз тіркелу сәтсіз болуы керек. Мысалы, curl-мен `POST /auth/v1/signup`
   жіберсеңіз, «Database error saving new user» қайтады.

**Kaspi (100–200 ₸ тестпен):**
1. Иесі кассирді қосады → күйі «Жұмыс істеп тұр».
2. Клиент тапсырыс береді → «Kaspi-де төлеу» → Kaspi ашылады → төлейді.
3. 5–10 секундта тапсырыс өзі «расталды» болады; клиент пен иесіне push келеді.
4. Ақшаны Kaspi Pay-ден қайтарыңыз.

---

## 8. Не қайда (файлдар)

| Бөлік | Файл |
|---|---|
| SQL: кодтар, тіркелу күзеті, нөмір ауыстыру | `supabase/migrations/0094_phone_otp.sql` |
| SQL: Kaspi қосылымдары мен төлемдер | `supabase/migrations/0095_kaspi_autopay.sql` |
| Код жіберу/тексеру, құпиясөз | `supabase/functions/phone-auth/index.ts` |
| Telegram боты (жаңа + ескі ағын) | `supabase/functions/telegram-webhook/index.ts` |
| Kaspi: иесі қосу, клиент төлеу | `supabase/functions/kaspi/index.ts` |
| Kaspi вебхук (HMAC) | `supabase/functions/kaspi-webhook/index.ts` |
| WhatsApp бот (Railway) | `services/whatsapp-bot/` (`bot.mjs` — логика, `index.mjs` — іске қосу) |
| Бот нөмірін қосымшадан ауыстыру | `supabase/functions/whatsapp-admin/index.ts`, `supabase/migrations/0096_admin_audit_log.sql`, `lib/ui/superadmin/whatsapp_bot_card.dart`, `lib/data/services/whatsapp_admin_service.dart` |
| Kaspi bridge, көп дүкенге (Railway) | `services/kaspi-bridge/` (`qoima.mjs`, `src/tenant.js`) |
| Flutter: код виджеті | `lib/ui/auth/phone_verify_field.dart`, `lib/data/services/phone_otp_service.dart` |
| Flutter: Kaspi | `lib/data/services/kaspi_service.dart`, `lib/ui/admin/my_store/kaspi_autopay_screen.dart`, `lib/ui/superadmin/kaspi_merchants_screen.dart`, `lib/ui/client/kaspi_pay_sheet.dart` |
| Тесттер | `supabase/functions/tests/` (Deno), `services/kaspi-bridge/test/`, `supabase/tests/sql/` (PGlite) |

## 9. Қауіптер

- `whatsapp-web.js` пен Kaspi bridge **ресми емес**. WhatsApp нөмірді бұғаттауы, Kaspi API-ді
  өзгертуі мүмкін. Сондықтан резерв жолдар қалдырылған: Telegram коды әрқашан жұмыс істейді,
  Kaspi істемесе клиент бұрынғыдай аударым жасап, чек тіркей алады.
- Барлық дүкеннің Kaspi сессиясы бір Railway сервисінде тұрады. Бірақ әр дүкеннің құрылғы
  кілті бөлек, сессиясы `TOKEN_SECRET_KEY`-пен шифрланған. Volume-ды ешкімге бермеңіз.
- Upstream: https://github.com/tapter-dev/kaspi-pos-automation. Маңызды түзетулерді `services/kaspi-bridge/src/`-ке қолмен көшіріңіз.
