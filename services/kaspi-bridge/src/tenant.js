// QOIMA: multi-merchant support.
//
// Every shop owner (merchant) has an OWN Kaspi Pay "device" (ECDSA keypair + device/install ids) and an own
// cashier session, exactly as if each shop used a separate phone. Upstream modules read DEVICE / ecKeyPair as
// module-level values; config.js now resolves them through this AsyncLocalStorage, so every Kaspi call made
// inside runAsTenant(merchant, fn) is signed with that merchant's identity.
import { AsyncLocalStorage } from 'node:async_hooks';

const store = new AsyncLocalStorage();

/** Runs fn with `tenant` ({ id, dir, device, ecKeyPair, ... }) as the current merchant. */
export const runAsTenant = (tenant, fn) => store.run(tenant, fn);

/** Current merchant or null (outside a merchant context). */
export const currentTenant = () => store.getStore() ?? null;

// polling.js runs outside any request: it resolves the merchant of a tracked payment through this hook
// (set by qoima.mjs) to avoid a circular import.
let resolver = () => null;
export const setTenantResolver = (fn) => {
  resolver = typeof fn === 'function' ? fn : () => null;
};
export const tenantFor = (id) => (id ? resolver(String(id)) : null);
