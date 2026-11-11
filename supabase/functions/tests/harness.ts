// Тест көмекшісі: edge function модулін Deno.serve-ті ұстап алып жүктейді және
// сыртқы HTTP-ны (Supabase REST/Auth, bridge, Telegram, WhatsApp) мок-пен ауыстырады.
// Іске қосу: deno test --allow-env supabase/functions/tests/

export type Handler = (req: Request) => Response | Promise<Response>;
export type Call = { url: string; method: string; headers: Headers; body: string };
export type Route = (call: Call) => Response | Promise<Response> | undefined;

export async function loadHandler(rel: string, env: Record<string, string>): Promise<Handler> {
  for (const [k, v] of Object.entries(env)) Deno.env.set(k, v);
  let captured: Handler | null = null;
  const d = Deno as unknown as { serve: unknown };
  const orig = d.serve;
  d.serve = (h: Handler) => {
    captured = h;
    return { finished: Promise.resolve(), shutdown: async () => {}, ref() {}, unref() {}, addr: {} };
  };
  try {
    const url = new URL(rel, import.meta.url);
    url.searchParams.set("t", crypto.randomUUID()); // әр жүктеу — жаңа env
    await import(url.href);
  } finally {
    d.serve = orig;
  }
  if (!captured) throw new Error("module did not call Deno.serve");
  return captured;
}

/** fetch-ті мок-пен ауыстырады; қайтарады: шақырулар тізімі + қалпына келтіру. */
export function mockFetch(routes: Route[]): { calls: Call[]; restore: () => void } {
  const calls: Call[] = [];
  const orig = globalThis.fetch;
  globalThis.fetch = (async (input: Request | URL | string, init?: RequestInit) => {
    const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
    const call: Call = {
      url,
      method: (init?.method ?? "GET").toUpperCase(),
      headers: new Headers(init?.headers),
      body: typeof init?.body === "string" ? init.body : "",
    };
    calls.push(call);
    for (const r of routes) {
      const res = await r(call);
      if (res) return res;
    }
    return new Response(JSON.stringify({ error: "unmocked", url }), { status: 599 });
  }) as typeof fetch;
  return { calls, restore: () => (globalThis.fetch = orig) };
}

export const jsonRes = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export const rpcBody = (c: Call) => JSON.parse(c.body || "{}");

export const post = (body: unknown, headers: Record<string, string> = {}) =>
  new Request("http://localhost/fn", {
    method: "POST",
    headers: { "Content-Type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });

export async function hmacHex(secret: string, message: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(message));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export async function sha256Hex(message: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(message));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export const BASE_ENV = {
  SUPABASE_URL: "https://sb.test",
  SUPABASE_SERVICE_ROLE_KEY: "service-role-test",
  SUPABASE_ANON_KEY: "anon-test",
};
