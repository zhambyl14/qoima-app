// TOQ: the webhook is configured from the environment only (never from a committed file):
//   WEBHOOK_URL           -> POST to this exact URL (e.g. a Supabase Edge Function for a mobile app); wins over SITE_URL
//   SITE_URL              -> POST ${SITE_URL}/api/payments/kaspi/webhook
//   KASPI_WEBHOOK_SECRET  -> HMAC-SHA256 key for the X-Webhook-Signature header
// The upstream webhooks.json file is no longer read.

const EVENTS = ['payment.success', 'payment.failed', 'payment.expired', 'payment.lost'];

export const loadWebhooks = () => {
  const direct = (process.env.WEBHOOK_URL || '').trim();
  const site = (process.env.SITE_URL || '').trim().replace(/\/+$/, '');
  const secret = (process.env.KASPI_WEBHOOK_SECRET || '').trim();
  const url = direct || (site ? `${site}/api/payments/kaspi/webhook` : '');
  if (!url || !secret) return [];
  return [{ url, events: EVENTS, secret }];
};

/**
 * Возвращает вебхуки, подписанные на указанное событие.
 */
export const getWebhooksByEvent = (event) => {
  return loadWebhooks().filter((hook) => hook.url && Array.isArray(hook.events) && hook.events.includes(event));
};
