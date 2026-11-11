# QOIMA kaspi-bridge (көп дүкенге)

Әр дүкен иесінің **өз** Kaspi Pay кассирі. Ақша тікелей иенің Kaspi-іне түседі.
Негізі: [tapter-dev/kaspi-pos-automation](https://github.com/tapter-dev/kaspi-pos-automation) (MIT, ресми емес API).

- `qoima.mjs`: `/q/m/<owner-uuid>/...` API. Тек Supabase edge `kaspi` шақырады (`Bearer KASPI_BRIDGE_TOKEN`).
- `src/tenant.js`: әр дүкеннің жеке «құрылғысы» (ECDSA кілт + device id), сұранысқа AsyncLocalStorage арқылы беріледі.
- Төлем аяқталса, HMAC-SHA256 қолтаңбасымен `WEBHOOK_URL`-ге хабар кетеді (edge `kaspi-webhook`).
- Upstream demo UI мен шикі `/api/*` маршруттары **қосылмаған**.

Деректер (`DATA_DIR=/data`, Railway Volume):

```
/data/merchants/<owner-uuid>/keypair.json, device.json, session.json (AES-256-GCM)
/data/qoima-payments.json, tracked-payments.json, webhook-retries.json
```

Орнату мен айнымалылар: [`docs/OTP_KASPI_DEPLOY.md`](../../docs/OTP_KASPI_DEPLOY.md), §4.2.

```bash
npm ci && npm test     # Kaspi-ге шықпайтын тесттер
```
