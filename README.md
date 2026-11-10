<div align="center">

# Qoima App

![Version](https://img.shields.io/badge/version-1.0.0-brightgreen?style=flat-square)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20iOS-blue?style=flat-square&logo=flutter)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?style=flat-square&logo=dart&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-Postgres-3ECF8E?style=flat-square&logo=supabase&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)

**Киім дүкені мен қойма есебіне арналған мобильді маркетплейс платформасы**

*Sellers · Clients · Warehouse · Analytics · Marketplace*

</div>

---

## Жоба туралы

**Qoima** — киім және аяқ киім сататын дүкендерге арналған кешенді B2C мобильді платформа. Жүйе бір уақытта бірнеше рөлді қолдайды: **superadmin**, **admin (дүкен иесі)**, **seller (сатушы)**, **courier (курьер)**, **client (сатып алушы)** және **guest (қонақ)**. Supabase (Postgres + Realtime) негізіндегі нақты уақыттағы деректер синхронизациясы арқылы дүкен иесі қойманы, тапсырыстарды, аналитиканы және маркетплейс профилін бір қолданбадан басқарады.

---

## Технологиялық стек

| Технология | Рөлі |
|---|---|
| ![Flutter](https://img.shields.io/badge/-Flutter-02569B?logo=flutter&logoColor=white&style=flat-square) | Кросс-платформалы UI |
| ![Dart](https://img.shields.io/badge/-Dart-0175C2?logo=dart&logoColor=white&style=flat-square) | Бағдарламалау тілі |
| ![Supabase](https://img.shields.io/badge/-Supabase_Auth-3ECF8E?logo=supabase&logoColor=white&style=flat-square) | Аутентификация (телефон + құпиясөз, Telegram арқылы растау) |
| ![Postgres](https://img.shields.io/badge/-Postgres_+_RLS-4169E1?logo=postgresql&logoColor=white&style=flat-square) | Дерекқор, RLS саясаттары, RPC функциялары (`supabase/migrations`) |
| ![Edge](https://img.shields.io/badge/-Edge_Functions-3ECF8E?logo=deno&logoColor=white&style=flat-square) | AI, push, LiveKit, 1С интеграция API-і (`supabase/functions`) |
| ![FCM](https://img.shields.io/badge/-Firebase_Messaging-FFCA28?logo=firebase&logoColor=black&style=flat-square) | Тек push-хабарлама (FCM) |
| ![Cloudinary](https://img.shields.io/badge/-Cloudinary-3448C5?logo=cloudinary&logoColor=white&style=flat-square) | Сурет хостинг |
| ![Provider](https://img.shields.io/badge/-Provider-02569B?logo=flutter&logoColor=white&style=flat-square) | State management |

**Негізгі пакеттер:** `supabase_flutter` · `provider` · `firebase_messaging` · `livekit_client` · `mobile_scanner` · `flutter_map` · `pdf` · `printing` · `qr_flutter` · `image_picker` · `shimmer` · `google_fonts`

---

## Негізгі мүмкіндіктер

### Аутентификация және рөлдер
- Клиент тіркелуі — телефон + email + пароль жүйесі
- Seller/Admin — email + пароль
- Реактивті Auth Gate — Provider арқылы автоматты навигация
- Email верификациясы және парольді қалпына келтіру

### Дүкен иесі (Admin) панелі
- Қойма басқару: бірнеше қойма, тауар қалдықтары, партиялар (batch)
- 8 категориялы тауар каталогы: Аяқ киім, Футболкалар, Сыртқы киім, Бас киім, Шалбар, Көйлек, Аксессуарлар, Спорт
- Сатылым, қайтару және баланс жүйесі (PDF чек + QR)
- Жеңілдік және промо-код жүйесі
- Онлайн тапсырыстарды өңдеу
- Маркетплейсте дүкен ашу — модерациялы заявка жүйесі

### Клиент тәжірибесі
- Каталог шолу, іздеу, сүзгі (категория / мақсатты топ / қала)
- Себет және тапсырыс беру
- Тапсырыс тарихы мен қайтару сұраулары
- Таңдаулылар тізімі
- Бронь (резерв) функциясы

### Superadmin
- Маркетплейс дүкен заявкаларын бекіту / қабылдамау
- Дүкен деректерін өзгерту сұраулары (diff экраны)
- Дүкендерді блоктау / блоктан шығару
- Баннер басқару

### Аналитика мен есептер
- `fl_chart` негізіндегі сатылым графиктері
- PDF форматындағы чектер мен есептер (`pdf` + `printing`)
- Денормализацияланған счётчиктер арқылы жылдам статистика

### Есеп құралдары (Qoima 3.0 — Басты бет → Құралдар)
- **Excel / CSV импорты** — 1С не кез келген кестеден тауар, баға, қалдықты көшіру (бағандарды автоматты таниды)
- **1С-пен байланыс** — ортақ қойма: 1С тауар/қалдық/сатылым жібереді, Qoima сатылымдарын алады (`docs/integration/1c-integration.md`)
- **Штрих-код сканері** — кассада сканерлеп сату, тауарға/өлшемге код байлау
- **Шығын мен таза пайда** — айлық пайда-шығын есебі (жалға алу, жалақы, жарнама шегерілген)
- **Касса ауысымы** — ашу/жабу, қолма-қол ақшаны сервер есебімен салыстыру
- **Жеткізушілер** — кіріс, төлем және қарыз журналы
- **Сатушылар жалақысы** — сатылымнан пайыз және айлық есеп
- **Қайта әкелу керек** — сату қарқыны бойынша қор неше күнге жететіні

### Клиентке
- **Өлшем кестесі** — дене өлшемі бойынша «сізге 42 сәйкес келеді» ұсынысы

### Курьер
- Жеткізу тапсырмаларының тізімі мен күйін жаңарту
- Возврат тасымалы: клиенттен алып, дүкенге апару
- Табысының ашық жіктелуі (жеткізу / возврат / жиналмаған)

---

## Ақшаның бөлінуі

Клиент бір емес, **ЕКІ бөлек төлем** жасайды. Оларды қосып бір сан ретінде
көрсетуге болмайды — ақшаны әртүрлі адам алады:

| Не үшін | Кімге | Қалай |
|---|---|---|
| Тауар (промокодтан кейін) | **Дүкенге** | картаға аударым + чек |
| «Өлшеп көру» қызметі | **Дүкенге** | сол аударымның ішінде |
| Жеткізу | **Курьерге** | тапсырысты алғанда, тікелей |
| Возврат тасымалы | **Курьерге** | тауарды бергенде, тікелей |

Ережелер:

- Жеткізу ақысы дүкеннің кассасынан **өтпейді** әрі оның аналитикасына
  **кірмейді**. Аналитикада ол «клиенттер курьерлерге төледі» деген жеке
  ақпараттық жол болып қана көрінеді.
- «Өлшеп көру» ақысы дүкеннің қызмет кірісі: `sales_history`-ге `type='service'`
  жолы болып түседі (`quantity = 0` — «сатылған дана» санағына кірмейді).
- Возврат тасымалының ақысы клиентке қайтарылатын сомадан **шегерілмейді**.
- Себетте бірнеше дүкен болса, әрқайсысына **бөлек** аударым жасалады —
  біріктірілген жалпы сома әдейі көрсетілмейді.

### Курьерлік қызмет қай қалада бар

Модератор «Реквизиты» экранында қалалар тізімін басқарады
(`app_settings.delivery_courier_cities`).

- **Тізімде бар қалада** — жеткізуді де, возврат тасымалын да платформа
  курьері орындайды.
- **Тізімде жоқ қалада** — курьер мүлде көрінбейді: дүкен тауарды өзі
  жеткізеді немесе жөнелтеді, шартын клиентпен өзі келіседі; возратты да
  клиент өзі әкеледі. Мұндай тапсырыста `delivery_mode = 'store'`.
- **Тізім бос болса — шектеу жоқ**: курьерлер барлық қалада жұмыс істейді.

---

## Орнату нұсқаулығы

### Алғышарттар

- [Flutter SDK](https://flutter.dev/docs/get-started/install) >= 3.41 (Dart >= 3.11)
- Supabase жобасы: `supabase/migrations/` ішіндегі миграциялар ретімен қолданылған,
  `supabase/functions/` edge функциялары деплой етілген; URL мен publishable кілт —
  `lib/core/supabase_config.dart`
- Firebase жобасы — тек push-хабарлама (FCM) үшін
- Android Studio / VS Code

### 1. Репозиторийді клондау

```bash
git clone https://github.com/<your-username>/qoima.git
cd qoima
```

### 2. Тәуелділіктерді орнату

```bash
flutter pub get
```

### 3. Firebase конфигурациясы (тек push үшін)

Firebase консолінен жүктеп алынған файлдарды орналастырыңыз:

```
android/app/google-services.json    # Android үшін
ios/Runner/GoogleService-Info.plist  # iOS үшін
lib/firebase_options.dart            # FlutterFire CLI генерациясы
```

> **Назар аударыңыз:** Бұл файлдарды `.gitignore`-ға қосыңыз (төменде қараңыз).

### 4. Қолданбаны іске қосу

```bash
flutter run
```

### Тексеру

```bash
flutter analyze
flutter test
```

Дәл осы екеуі әр pull request-те GitHub Actions арқылы жүреді
(`.github/workflows/flutter.yml`).

### 5. Release build (Android)

```bash
flutter build apk --release
# немесе App Bundle үшін:
flutter build appbundle --release
```

---

## Security

> **МАҢЫЗДЫ ЕСКЕРТУ**

Жобада Firebase конфигурация файлдары мен басқа құпия деректер бар. Оларды **ешқашан** Git тарихына жүктемеңіз.

Келесі файлдар `.gitignore` ішінде болуы **міндетті**:

```gitignore
# Firebase — NEVER commit these
google-services.json
GoogleService-Info.plist
lib/firebase_options.dart

# Environment variables
.env
.env.local
*.env

# Signing keys
*.keystore
*.jks
key.properties
```

Егер осы файлдардың бірі кездейсоқ `git add` болып кетсе, Git кэшінен жойыңыз:

```bash
git rm --cached android/app/google-services.json
git commit -m "fix: remove sensitive file from tracking"
```

Содан кейін Firebase Console арқылы барлық API кілттерін ауыстырыңыз.

---

## Commit стилі — Semantic Commits

Бұл жоба **Semantic Commits** жүйесін қолданады. Барлық commit-тер келесі форматта жазылуы тиіс:

```
<type>(<scope>): <қысқаша сипаттама>
```

### Типтер

| Тип | Қашан қолданылады |
|---|---|
| `feat` | Жаңа мүмкіндік қосқанда |
| `fix` | Қатені түзеткенде |
| `docs` | Тек құжаттама өзгерткенде |
| `refactor` | Логиканы өзгертпей кодты қайта жазғанда |
| `style` | Форматтау, нүктелер, бос орындар (логика жоқ) |
| `test` | Тест қосқанда немесе өзгерткенде |
| `chore` | Build жүйесі, тәуелділіктер, CI |
| `perf` | Өнімділікті арттырғанда |

### Мысалдар

```bash
feat(auth): клиент тіркелуіне email верификациясы қосылды
fix(cart): себеттегі қайталанған тауарлар санауы дұрысталды
docs(readme): орнату нұсқаулығы жаңартылды
refactor(orders): PDF генерациясы жеке сервиске шығарылды
chore(deps): flutter pub upgrade
```

---

## Жоба құрылымы

```
lib/
├── core/            # Утилиттер, провайдерлер, конфигурация
├── data/
│   ├── models/      # Dart моделдері (Firestore маппинг)
│   ├── repositories/
│   └── services/    # Auth, Cloudinary
├── theme/           # AppTheme, дизайн токендері
├── ui/
│   ├── admin/       # Дүкен иесі панелі
│   ├── auth/        # Кіру / тіркелу экрандары
│   ├── client/      # Клиент каталогы, тапсырыстар
│   ├── courier/     # Жеткізу экрандары
│   ├── guest/       # Қонақ режимі
│   ├── onboarding/  # Дүкен ашу заявкасы
│   ├── profile/     # Профиль
│   ├── seller/      # Сатушы панелі
│   └── superadmin/  # Модерация
└── main.dart
```

---

## Лицензия

Copyright (c) 2026 Zhambyl Magzhan. Барлық құқықтар қорғалған.

Бұл бағдарламалық жасақтаманы иеленушінің жазбаша рұқсатынсыз көшіруге, таратуға немесе өзгертуге тыйым салынады.

---

<div align="center">
Made with Flutter &amp; Firebase
</div>
