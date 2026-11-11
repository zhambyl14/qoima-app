// 0094 (телефон коды) және 0095 (Kaspi автотөлем) миграцияларының SQL сценарий тесттері.
// PGlite (WASM Postgres) + Supabase-қа ұқсас минимал схема-стабтар. Іске қосу:
//   cd supabase/tests/sql && npm ci && npm test
import { PGlite } from '@electric-sql/pglite';
import fs from 'node:fs';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';

const MIG = process.argv[2] ?? fileURLToPath(new URL('../../migrations', import.meta.url));
const db = new PGlite();
const q = (sql, params) => db.query(sql, params);
const exec = (sql) => db.exec(sql);
let passed = 0;
const t = async (name, fn) => {
  try {
    await fn();
    passed++;
    console.log('  ✔', name);
  } catch (e) {
    console.log('  ✘', name, '\n     ', e.message);
    process.exitCode = 1;
  }
};
const expectErr = async (p, re) => {
  try {
    await p;
  } catch (e) {
    if (re && !re.test(e.message)) throw new Error(`wrong error: ${e.message}`);
    return;
  }
  throw new Error('expected error');
};
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');
const uuid = () => crypto.randomUUID();
const asUser = async (uid) => exec(`select set_config('request.jwt.sub', '${uid ?? ''}', false)`);

await exec(`
create role anon; create role authenticated; create role service_role bypassrls; -- Supabase-те де BYPASSRLS
create schema auth;
grant usage on schema auth to anon, authenticated, service_role;
create table auth.users (id uuid primary key default gen_random_uuid(), email text, raw_user_meta_data jsonb,
  raw_app_meta_data jsonb, email_confirmed_at timestamptz);
create function auth.uid() returns uuid language sql stable as
  $$ select nullif(current_setting('request.jwt.sub', true), '')::uuid $$;
grant execute on function auth.uid() to public;
create table public.app_settings (key text primary key, value text not null default '', updated_at timestamptz default now());
create table public.users (id uuid primary key, name text, email text, phone text, role text, owner_id uuid,
  blocked boolean default false, city text);
create table public.clients (id uuid primary key, phone text, email text, name text, city text, email_verified boolean);
create table public.telegram_verifications (token text primary key, telegram_chat_id bigint, telegram_user_id bigint,
  phone text, verified boolean not null default false, created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '15 minutes');
create table public.orders (id uuid primary key default gen_random_uuid(), admin_uid uuid, client_uid uuid,
  status text not null default 'pending', order_type text not null default 'click_collect',
  deposit_amount double precision not null default 0, receipt_url text default '', payment_bank text default '',
  payment_confirmed_by text default '', payment_confirmed_at timestamptz, rejection_reason text default '',
  rejected_at timestamptz, deadline_at timestamptz, order_number int not null default 0,
  courier_uid uuid, courier_status text default '');
create table public.push_log (uids uuid[], title text, body text, data jsonb);
alter table public.users enable row level security;
alter table public.clients enable row level security;
create policy users_rw on public.users for all using (id = auth.uid()) with check (id = auth.uid());
create policy clients_rw on public.clients for all using (id = auth.uid()) with check (id = auth.uid());
grant select, update on public.users, public.clients to authenticated;

create function public.app_owner_uid() returns uuid language sql stable security definer set search_path = public as
  $$ select coalesce(u.owner_id, u.id) from public.users u where u.id = auth.uid() $$;
create function public.is_superadmin() returns boolean language sql stable security definer set search_path = public as
  $$ select exists(select 1 from public.users where id = auth.uid() and role = 'superadmin') $$;
create function public.feature_enabled(p_name text) returns boolean language sql stable security definer set search_path = public as
  $$ select coalesce((select value = 'true' from public.app_settings where key = 'feature_' || p_name), false) $$;
create function public.notify_push(p_uids uuid[], p_title text, p_body text, p_data jsonb) returns void
  language sql security definer set search_path = public as
  $$ insert into public.push_log values (p_uids, p_title, p_body, p_data) $$;
revoke execute on function public.notify_push(uuid[], text, text, jsonb) from public;

create function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare v_role text := coalesce(new.raw_user_meta_data->>'role', 'client');
begin
  if v_role = 'client' then
    insert into public.clients (id, phone, email, name) values (new.id, new.raw_user_meta_data->>'phone', new.email, new.raw_user_meta_data->>'name');
  else
    insert into public.users (id, phone, email, role) values (new.id, new.raw_user_meta_data->>'phone', new.email, v_role);
  end if;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();
create publication supabase_realtime;
`);

// Тірі Supabase сияқты: ЖАҢА кесте мен функцияларға anon/authenticated-ке ЖЕКЕ
// грант беріледі (pg_default_acl). `revoke … from public` оны жаппайды —
// миграция `from anon, authenticated`-ті де өзі жазуы керек (0073b/0075 сабағы).
await exec(`
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
`);

await exec(fs.readFileSync(`${MIG}/0094_phone_otp.sql`, 'utf8'));
await exec(fs.readFileSync(`${MIG}/0095_kaspi_autopay.sql`, 'utf8'));
const HAS_0096 = fs.existsSync(`${MIG}/0096_admin_audit_log.sql`);
if (HAS_0096) await exec(fs.readFileSync(`${MIG}/0096_admin_audit_log.sql`, 'utf8'));
// Қолмен қайта қолданылса да (SQL editor) құламауы керек.
await exec(fs.readFileSync(`${MIG}/0094_phone_otp.sql`, 'utf8'));
await exec(fs.readFileSync(`${MIG}/0095_kaspi_autopay.sql`, 'utf8'));
if (HAS_0096) await exec(fs.readFileSync(`${MIG}/0096_admin_audit_log.sql`, 'utf8'));
console.log('migrations applied (twice — idempotent)');

// helper: full OTP flow → proof
async function makeProof(phone, purpose, requester = null) {
  const id = uuid();
  const r = await q(`select public.otp_issue($1,$2,'whatsapp',$3,$4,null,null,$5,300) as r`, [id, phone, purpose, 'h-' + id, requester]);
  assert.equal(r.rows[0].r.ok, true, JSON.stringify(r.rows[0].r));
  const proof = crypto.randomBytes(32).toString('hex');
  const c = await q(`select public.otp_check($1,$2,$3) as r`, [id, 'h-' + id, sha(proof)]);
  assert.equal(c.rows[0].r.ok, true, JSON.stringify(c.rows[0].r));
  // bypass cooldown for the next helper call on the same phone
  await q(`update public.phone_otp_requests set created_at = created_at - interval '2 minutes' where id = $1`, [id]);
  return proof;
}
const signup = (email, meta) =>
  q(`insert into auth.users (email, raw_user_meta_data) values ($1, $2::jsonb) returning id, raw_user_meta_data`, [email, JSON.stringify(meta)]);

console.log('\n0094 phone OTP');
await t('signUp without proof is rejected', async () => {
  await expectErr(signup('77010000001@qoima.app', { role: 'admin', phone: '+77010000001' }), /phone_not_verified/);
  await expectErr(signup('random@gmail.com', { role: 'client' }), /phone_not_verified/);
});

await t('cooldown / attempts / wrong code', async () => {
  const phone = '+77010000002';
  const id = uuid();
  assert.equal((await q(`select otp_issue($1,$2,'telegram','register','hash1',null,'ip1',null,300) r`, [id, phone])).rows[0].r.ok, true);
  const cd = (await q(`select otp_issue($1,$2,'telegram','register','hash2',null,'ip1',null,300) r`, [uuid(), phone])).rows[0].r;
  assert.equal(cd.error, 'cooldown');
  assert.ok(cd.retry_after > 0 && cd.retry_after <= 60);
  const w = (await q(`select otp_check($1,'bad',$2) r`, [id, sha('x')])).rows[0].r;
  assert.equal(w.error, 'wrong_code');
  assert.equal(w.attempts_left, 4);
  for (let i = 0; i < 3; i++) await q(`select otp_check($1,'bad',$2)`, [id, sha('x' + i)]);
  const last = (await q(`select otp_check($1,'bad',$2) r`, [id, sha('y')])).rows[0].r;
  assert.equal(last.error, 'too_many_attempts');
  const right = (await q(`select otp_check($1,'hash1',$2) r`, [id, sha('z')])).rows[0].r;
  assert.equal(right.error, 'too_many_attempts', 'correct code after 5 failures must still fail');
});

await t('hourly limit per phone', async () => {
  const phone = '+77010000003';
  for (let i = 0; i < 5; i++) {
    const r = (await q(`select otp_issue($1,$2,'whatsapp','register','h',null,null,null,300) r`, [uuid(), phone])).rows[0].r;
    assert.equal(r.ok, true, `#${i} ${JSON.stringify(r)}`);
    await q(`update phone_otp_requests set created_at = created_at - interval '61 seconds' where phone = $1`, [phone]);
  }
  assert.equal((await q(`select otp_issue($1,$2,'whatsapp','register','h',null,null,null,300) r`, [uuid(), phone])).rows[0].r.error, 'rate_limited');
});

await t('a new code cancels the previous one', async () => {
  const phone = '+77010000004';
  const a = uuid();
  await q(`select otp_issue($1,$2,'whatsapp','register','ha',null,null,null,300)`, [a, phone]);
  await q(`update phone_otp_requests set created_at = created_at - interval '2 minutes' where id = $1`, [a]);
  await q(`select otp_issue($1,$2,'whatsapp','register','hb',null,null,null,300)`, [uuid(), phone]);
  assert.equal((await q(`select otp_check($1,'ha',$2) r`, [a, sha('p')])).rows[0].r.error, 'expired');
});

await t('register with proof → account created, proof stripped, one-time', async () => {
  const phone = '+77010000005';
  const proof = await makeProof(phone, 'register');
  const r = await signup('77010000005@qoima.app', { role: 'client', phone, name: 'A', otp_proof: proof });
  assert.equal(r.rows[0].raw_user_meta_data.otp_proof, undefined);
  assert.equal((await q(`select count(*)::int n from clients where phone = $1`, [phone])).rows[0].n, 1);
  await expectErr(signup('77010000005.abcd@qoima.app', { role: 'client', phone, otp_proof: proof }), /phone_not_verified/);
});

await t('proof for one phone cannot register another phone or email', async () => {
  const phone = '+77010000006';
  const proof = await makeProof(phone, 'register');
  await expectErr(signup('77019999999@qoima.app', { role: 'client', phone: '+77019999999', otp_proof: proof }), /phone_mismatch/);
  const proof2 = await makeProof(phone, 'register');
  await expectErr(signup('77019999999@qoima.app', { role: 'client', phone, otp_proof: proof2 }), /email_mismatch/);
  const proof3 = await makeProof(phone, 'register');
  const ok = await signup('77010000006.x9k2@qoima.app', { role: 'admin', phone, otp_proof: proof3 });
  assert.ok(ok.rows[0].id);
});

await t('reset/change_phone proof cannot be used to register', async () => {
  const phone = '+77010000007';
  const proof = await makeProof(phone, 'reset');
  await expectErr(signup('77010000007@qoima.app', { role: 'client', phone, otp_proof: proof }), /phone_not_verified/);
});

await t('already registered phone cannot register again even with a fresh proof', async () => {
  const phone = '+77010000005';
  const proof = await makeProof(phone, 'register');
  await expectErr(signup('77010000005.zz11@qoima.app', { role: 'client', phone, otp_proof: proof }), /phone_in_use/);
});

await t('legacy Telegram (old app) verified row → one signup', async () => {
  const phone = '+77010000008';
  await q(`insert into telegram_verifications (token, phone, verified) values ('t1', $1, true)`, [phone]);
  await signup('77010000008@qoima.app', { role: 'seller', phone });
  assert.equal((await q(`select count(*)::int n from telegram_verifications where token = 't1'`)).rows[0].n, 0);
  await q(`insert into telegram_verifications (token, phone, verified) values ('t2', '+77010000009', false)`);
  await expectErr(signup('77010000009@qoima.app', { role: 'client', phone: '+77010000009' }), /phone_not_verified/);
});

await t('kill switch signup_guard=off lets inserts through', async () => {
  await q(`update app_settings set value = 'off' where key = 'signup_guard'`);
  await signup('admin@example.com', {});
  await q(`update app_settings set value = 'on' where key = 'signup_guard'`);
});

await t('phone change: direct update blocked, RPC with own proof works', async () => {
  const uid = (await q(`select id from clients where phone = '+77010000005'`)).rows[0].id;
  await asUser(uid);
  await exec('set role authenticated');
  await expectErr(q(`update clients set phone = '+77010000099' where id = $1`, [uid]), /phone_change_requires_verification/);
  await q(`update clients set name = 'Renamed' where id = $1`, [uid]); // other columns still editable
  await exec('reset role');
  const proof = await makeProof('+77010000010', 'change_phone', uid);
  await exec('set role authenticated');
  const r = await q(`select change_phone_verified($1) p`, [proof]);
  assert.equal(r.rows[0].p, '+77010000010');
  await exec('reset role');
  assert.equal((await q(`select phone from clients where id = $1`, [uid])).rows[0].phone, '+77010000010');
});

await t('phone change: proof of another user is useless', async () => {
  const victim = (await q(`select id from users where phone = '+77010000008'`)).rows[0].id;
  const attacker = (await q(`select id from clients where phone = '+77010000010'`)).rows[0].id;
  const proof = await makeProof('+77010000011', 'change_phone', victim);
  await asUser(attacker);
  await exec('set role authenticated');
  await expectErr(q(`select change_phone_verified($1)`, [proof]), /phone_not_verified/);
  await exec('reset role');
});

await t('phone change to a taken number is refused', async () => {
  const uid = (await q(`select id from clients where phone = '+77010000010'`)).rows[0].id;
  const proof = await makeProof('+77010000008', 'change_phone', uid);
  await asUser(uid);
  await exec('set role authenticated');
  await expectErr(q(`select change_phone_verified($1)`, [proof]), /phone_in_use/);
  await exec('reset role');
});

await t('client roles cannot call service-only functions or read OTP tables', async () => {
  for (const role of ['anon', 'authenticated']) {
    await exec(`set role ${role}`);
    await expectErr(q(`select otp_issue($1,'+77010000012','whatsapp','register','h',null,null,null,300)`, [uuid()]), /permission denied/);
    await expectErr(q(`select otp_consume('x','register')`), /permission denied/);
    await expectErr(q(`select * from phone_otp_requests`), /permission denied/);
    await expectErr(q(`select * from telegram_links`), /permission denied/);
    await exec('reset role');
  }
  await exec('set role service_role');
  await q(`select otp_peek('x','reset')`);
  await exec('reset role');
});

await t('telegram contact links phone and matches pending request', async () => {
  const phone = '+77010000013';
  const id = uuid();
  await q(`select otp_issue($1,$2,'telegram','register',null,'linktok1',null,null,600)`, [id, phone]);
  assert.equal((await q(`select otp_tg_bind('linktok1', 555) r`)).rows[0].r.ok, true);
  const wrong = (await q(`select otp_tg_contact(555, 777, '+77019990000') r`)).rows[0].r;
  assert.equal(wrong.matches, false);
  const ok = (await q(`select otp_tg_contact(555, 777, $1) r`, [phone])).rows[0].r;
  assert.equal(ok.matches, true);
  assert.equal(ok.id, id);
  assert.equal((await q(`select count(*)::int n from telegram_links where tg_user_id = 777`)).rows[0].n, 1, 'one phone per TG account');
  assert.equal((await q(`select otp_tg_set_code($1, 'tgh') r`, [id])).rows[0].r, true);
  assert.equal((await q(`select otp_tg_set_code($1, 'tgh2') r`, [id])).rows[0].r, false, 'code set only once');
  assert.equal((await q(`select otp_check($1,'tgh',$2) r`, [id, sha('pp')])).rows[0].r.ok, true);
});

console.log('\n0095 Kaspi');
const OWNER = uuid(), OWNER2 = uuid(), CLIENT = uuid(), OTHER = uuid(), SUPER = uuid();
await q(`update app_settings set value = 'off' where key = 'signup_guard'`);
for (const [id, role, phone] of [[OWNER, 'admin', '+77015550010'], [OWNER2, 'admin', '+77015550011'],
  [SUPER, 'superadmin', '+77015550012'], [CLIENT, 'client', '+77015550000'], [OTHER, 'client', '+77015550001']]) {
  await q(`insert into auth.users (id, email, raw_user_meta_data) values ($1, $2, $3::jsonb)`,
    [id, phone.slice(1) + '@qoima.app', JSON.stringify({ role, phone })]);
}
await q(`update app_settings set value = 'on' where key = 'signup_guard'`);
const order = async (over = {}) => {
  const o = { admin_uid: OWNER, client_uid: CLIENT, status: 'pending', order_type: 'click_collect', deposit_amount: 1000, receipt_url: '', ...over };
  return (await q(`insert into orders (admin_uid, client_uid, status, order_type, deposit_amount, receipt_url, order_number)
    values ($1,$2,$3,$4,$5,$6, (select count(*)+1 from orders)) returning id`,
    [o.admin_uid, o.client_uid, o.status, o.order_type, o.deposit_amount, o.receipt_url])).rows[0].id;
};
const begin = async (client, ids) => (await q(`select kaspi_payment_begin($1, $2::uuid[]) r`, [client, ids])).rows[0].r;
const apply = async (op, merchant, pid, event, amount, status = 'Processed') =>
  (await q(`select kaspi_apply_event($1,$2,$3,$4,$5,$6) r`, [op, merchant, pid, event, status, amount])).rows[0].r;

await t('disabled until feature flag + store mode + active merchant', async () => {
  const a = await order();
  assert.equal((await begin(CLIENT, [a])).error, 'disabled');
  await q(`update app_settings set value='true' where key='feature_kaspi_autopay'`);
  await q(`insert into app_settings (key, value) values ('payment_mode','store') on conflict (key) do update set value='store'`);
  assert.equal((await begin(CLIENT, [a])).error, 'merchant_unavailable');
  await q(`insert into kaspi_merchants (owner_uid, status) values ($1,'active')`, [OWNER]);
});

let PAY1, O1, O2;
await t('amount comes from DB (ceil), orders locked & validated', async () => {
  O1 = await order({ deposit_amount: 1000.4 });
  O2 = await order({ order_type: 'smart_reservation', deposit_amount: 500 });
  const r = await begin(CLIENT, [O2, O1, O1]);
  assert.equal(r.ok, true, JSON.stringify(r));
  assert.equal(r.amount, 1501);
  assert.equal(r.reuse, false);
  PAY1 = r.id;
});

await t('foreign / mixed / submitted-receipt / closed orders are refused', async () => {
  const mine = await order();
  const foreign = await order({ client_uid: OTHER });
  assert.equal((await begin(CLIENT, [foreign])).error, 'not_your_order');
  const other = await order({ admin_uid: OWNER2 });
  assert.equal((await begin(CLIENT, [mine, other])).error, 'mixed_stores');
  const rec = await order({ receipt_url: 'https://x/receipt.jpg' });
  assert.equal((await begin(CLIENT, [rec])).error, 'receipt_already_submitted');
  const done = await order({ status: 'confirmed' });
  assert.equal((await begin(CLIENT, [done])).error, 'order_state_changed');
  assert.equal((await begin(CLIENT, [uuid()])).error, 'bad_orders');
  const zero = await order({ deposit_amount: 0 });
  assert.equal((await begin(CLIENT, [zero])).error, 'nothing_to_pay');
});

await t('blocked / paused merchant is unavailable', async () => {
  const a = await order();
  await q(`update kaspi_merchants set blocked = true where owner_uid = $1`, [OWNER]);
  assert.equal((await begin(CLIENT, [a])).error, 'merchant_unavailable');
  await q(`update kaspi_merchants set blocked = false, enabled = false where owner_uid = $1`, [OWNER]);
  assert.equal((await begin(CLIENT, [a])).error, 'merchant_unavailable');
  await q(`update kaspi_merchants set enabled = true where owner_uid = $1`, [OWNER]);
});

await t('valid QR is reused instead of creating a new one', async () => {
  await q(`update kaspi_payments set status='created', operation_id='op1', pay_url='https://pay', expires_at = now() + interval '5 minutes' where id = $1`, [PAY1]);
  const r = await begin(CLIENT, [O1, O2]);
  assert.equal(r.reuse, true);
  assert.equal(r.id, PAY1);
});

await t('webhook: wrong merchant or payment id is ignored', async () => {
  assert.equal((await apply('op1', OWNER2, PAY1, 'payment.success', 1501)).error, 'ids_mismatch');
  assert.equal((await apply('op1', OWNER, uuid(), 'payment.success', 1501)).error, 'ids_mismatch');
  assert.equal((await apply('nope', OWNER, null, 'payment.success', 1501)).error, 'unknown_operation');
});

await t('webhook: amount mismatch → NOT confirmed', async () => {
  const a = await order({ deposit_amount: 700 });
  const r = await begin(CLIENT, [a]);
  await q(`update kaspi_payments set status='created', operation_id='op2' where id=$1`, [r.id]);
  assert.equal((await apply('op2', OWNER, r.id, 'payment.success', 1)).status, 'mismatch');
  assert.equal((await q(`select status from orders where id=$1`, [a])).rows[0].status, 'pending');
  assert.equal((await begin(CLIENT, [a])).error, 'already_paid');
});

await t('webhook: success confirms orders (reservation → reserved + deadline), idempotent', async () => {
  const r = await apply('op1', OWNER, PAY1, 'payment.success', 1501);
  assert.equal(r.status, 'paid');
  assert.equal(r.confirmed, 2);
  const rows = (await q(`select id, status, payment_bank, payment_confirmed_by, deadline_at from orders where id = any($1::uuid[])`, [[O1, O2]])).rows;
  const o1 = rows.find((x) => x.id === O1), o2 = rows.find((x) => x.id === O2);
  assert.equal(o1.status, 'confirmed');
  assert.equal(o1.deadline_at, null);
  assert.equal(o2.status, 'reserved');
  assert.ok(o2.deadline_at);
  assert.equal(o1.payment_bank, 'kaspi');
  assert.equal(o1.payment_confirmed_by, 'kaspi');
  const again = await apply('op1', OWNER, PAY1, 'payment.success', 1501);
  assert.equal(again.duplicate, true);
  const pushes = (await q(`select count(*)::int n from push_log where data->>'paymentId' = $1`, [PAY1])).rows[0].n;
  assert.equal(pushes, 2, 'client + owner notified once');
});

await t('webhook: paid after the order was cancelled → paid_late, owner + superadmin alerted', async () => {
  const a = await order({ deposit_amount: 300 });
  const r = await begin(CLIENT, [a]);
  await q(`update kaspi_payments set status='created', operation_id='op3' where id=$1`, [r.id]);
  await q(`update orders set status='cancelled' where id=$1`, [a]);
  assert.equal((await apply('op3', OWNER, r.id, 'payment.success', 300)).status, 'paid_late');
  const p = (await q(`select uids from push_log where data->>'type'='kaspi_paid_owner' and data->>'paymentId'=$1`, [r.id])).rows[0];
  assert.ok(p.uids.includes(SUPER));
});

await t('webhook before operation_id is stored still matches by payment id', async () => {
  const a = await order({ deposit_amount: 250 });
  const r = await begin(CLIENT, [a]);
  assert.equal((await apply('op4', OWNER, r.id, 'payment.success', 250)).status, 'paid');
  assert.equal((await q(`select operation_id from kaspi_payments where id=$1`, [r.id])).rows[0].operation_id, 'op4');
});

await t('session expired event marks the merchant expired + push', async () => {
  const a = await order({ deposit_amount: 100 });
  const r = await begin(CLIENT, [a]);
  await q(`update kaspi_payments set status='created', operation_id='op5' where id=$1`, [r.id]);
  assert.equal((await apply('op5', OWNER, r.id, 'payment.lost', null, 'SessionExpired')).status, 'payment.lost');
  assert.equal((await q(`select status from kaspi_merchants where owner_uid=$1`, [OWNER])).rows[0].status, 'expired');
  assert.equal((await q(`select status from kaspi_payments where id=$1`, [r.id])).rows[0].status, 'lost');
  await q(`update kaspi_merchants set status='active' where owner_uid=$1`, [OWNER]);
});

await t('RLS: client sees own payments, owner sees shop payments, others nothing; no writes', async () => {
  await exec('set role authenticated');
  await asUser(CLIENT);
  const mine = (await q(`select count(*)::int n from kaspi_payments`)).rows[0].n;
  assert.ok(mine > 0);
  await asUser(OTHER);
  assert.equal((await q(`select count(*)::int n from kaspi_payments`)).rows[0].n, 0);
  assert.equal((await q(`select count(*)::int n from kaspi_merchants`)).rows[0].n, 0);
  await asUser(OWNER);
  assert.equal((await q(`select count(*)::int n from kaspi_payments`)).rows[0].n, mine);
  assert.equal((await q(`select count(*)::int n from kaspi_merchants`)).rows[0].n, 1);
  await expectErr(q(`update kaspi_merchants set blocked=false`), /permission denied/);
  await expectErr(q(`update kaspi_payments set status='paid'`), /permission denied/);
  await expectErr(q(`select kaspi_payment_begin($1, $2::uuid[])`, [OWNER, [O1]]), /permission denied/);
  await expectErr(q(`select kaspi_apply_event('op1',$1,null,'payment.success','x',1)`, [OWNER]), /permission denied/);
  await exec('reset role');
});

await t('owner toggles, only superadmin blocks; availability RPC', async () => {
  await exec('set role authenticated');
  await asUser(OWNER);
  await q(`select kaspi_set_enabled(false)`);
  await expectErr(q(`select kaspi_set_blocked($1, true, 'x')`, [OWNER]), /only_superadmin/);
  await asUser(CLIENT);
  await expectErr(q(`select kaspi_set_enabled(true)`), /only_owner/);
  assert.deepEqual((await q(`select kaspi_autopay_owners($1::uuid[]) a`, [[OWNER, OWNER2]])).rows[0].a, []);
  await asUser(OWNER);
  await q(`select kaspi_set_enabled(true)`);
  await asUser(CLIENT);
  assert.deepEqual((await q(`select kaspi_autopay_owners($1::uuid[]) a`, [[OWNER, OWNER2]])).rows[0].a, [OWNER]);
  await asUser(SUPER);
  await q(`select kaspi_set_blocked($1, true, 'fraud')`, [OWNER]);
  await asUser(CLIENT);
  assert.deepEqual((await q(`select kaspi_autopay_owners($1::uuid[]) a`, [[OWNER]])).rows[0].a, []);
  await asUser(null);
  await exec('set role anon');
  await expectErr(q(`select kaspi_autopay_owners($1::uuid[])`, [[OWNER]]), /permission denied/);
  await exec('reset role');
});

await t('no function is executable by PUBLIC (proacl has no "=X/")', async () => {
  const rows = (await q(`select proname, proacl::text acl from pg_proc where pronamespace = 'public'::regnamespace
     and (proname like 'otp_%' or proname like 'kaspi_%' or proname in ('guard_verified_signup','guard_phone_change',
          'change_phone_verified','phone_registered','account_id_for_phone'))`)).rows;
  assert.ok(rows.length >= 15, `found ${rows.length}`);
  for (const r of rows) assert.ok(r.acl && !/(^|[{,])=X/.test(r.acl), `${r.proname}: ${r.acl}`);
});

await t('Supabase default privileges: server-only functions closed to anon AND authenticated', async () => {
  const serverOnly = ['otp_issue', 'otp_discard', 'otp_tg_bind', 'otp_tg_contact', 'otp_tg_set_code', 'otp_check',
    'otp_consume', 'otp_peek', 'phone_registered', 'account_id_for_phone', 'guard_verified_signup', 'guard_phone_change',
    'kaspi_payment_begin', 'kaspi_apply_event', 'kaspi_mark_expired'];
  const forUsers = ['change_phone_verified', 'kaspi_autopay_owners', 'kaspi_set_enabled', 'kaspi_set_blocked'];
  const priv = async (role, fn) => (await q(
    `select bool_or(has_function_privilege($1, p.oid, 'EXECUTE')) ok from pg_proc p
      where p.pronamespace = 'public'::regnamespace and p.proname = $2`, [role, fn])).rows[0].ok;
  for (const fn of serverOnly) {
    assert.equal(await priv('anon', fn), false, `anon → ${fn}`);
    assert.equal(await priv('authenticated', fn), false, `authenticated → ${fn}`);
  }
  for (const fn of ['otp_issue', 'otp_check', 'otp_consume', 'kaspi_payment_begin', 'kaspi_apply_event']) {
    assert.equal(await priv('service_role', fn), true, `service_role → ${fn}`);
  }
  for (const fn of forUsers) {
    assert.equal(await priv('anon', fn), false, `anon → ${fn}`);
    assert.equal(await priv('authenticated', fn), true, `authenticated → ${fn}`);
  }
  for (const [tbl, role, p] of [['phone_otp_requests', 'authenticated', 'SELECT'], ['telegram_links', 'anon', 'SELECT'],
    ['kaspi_payments', 'authenticated', 'TRUNCATE'], ['kaspi_merchants', 'authenticated', 'INSERT'],
    ['kaspi_payments', 'anon', 'SELECT']]) {
    const ok = (await q(`select has_table_privilege($1, $2, $3) ok`, [role, `public.${tbl}`, p])).rows[0].ok;
    assert.equal(ok, false, `${role} ${p} ${tbl}`);
  }
});

if (HAS_0096) {
  console.log('\n0096 admin audit log');
  await t('audit log: service_role writes, only superadmin reads, nobody else writes', async () => {
    await exec('set role service_role');
    await q(`insert into admin_audit_log (actor_uid, action, details) values ($1, 'whatsapp_bot.pair', '{"phone":"7702***66"}')`, [SUPER]);
    await exec('reset role');
    await exec('set role authenticated');
    await asUser(SUPER);
    assert.equal((await q(`select count(*)::int n from admin_audit_log`)).rows[0].n, 1);
    await asUser(OWNER);
    assert.equal((await q(`select count(*)::int n from admin_audit_log`)).rows[0].n, 0, 'owner sees nothing');
    await expectErr(q(`insert into admin_audit_log (action) values ('x')`), /permission denied/);
    await asUser(SUPER);
    await expectErr(q(`delete from admin_audit_log`), /permission denied/);
    await expectErr(q(`update admin_audit_log set action = 'y'`), /permission denied/);
    await exec('reset role');
    await exec('set role anon');
    await expectErr(q(`select * from admin_audit_log`), /permission denied/);
    await exec('reset role');
  });
}

console.log('\n0097 Kaspi moderation');
await exec(`create table if not exists public.stores (admin_uid uuid, store_name text default '')`);
await q(`insert into stores (admin_uid, store_name) values ($1, 'Тест дүкен')`, [OWNER]);
await q(`update kaspi_merchants set status = 'active', updated_by = null, enabled = true, blocked = false where owner_uid = $1`, [OWNER]);
await exec(fs.readFileSync(`${MIG}/0097_kaspi_moderation.sql`, 'utf8'));
await exec(fs.readFileSync(`${MIG}/0097_kaspi_moderation.sql`, 'utf8'));
console.log('0097 applied (twice — idempotent)');

await t('owner-connected (unreviewed) merchant moves to review → no Kaspi payments', async () => {
  const st = (await q(`select status, submitted_at from kaspi_merchants where owner_uid = $1`, [OWNER])).rows[0];
  assert.equal(st.status, 'review');
  assert.ok(st.submitted_at);
  const a = await order();
  assert.equal((await begin(CLIENT, [a])).error, 'merchant_unavailable');
  await asUser(CLIENT);
  const owners = (await q(`select kaspi_autopay_owners($1::uuid[]) r`, [[OWNER]])).rows[0].r;
  assert.deepEqual(owners, []);
  await asUser(null);
});

await t('after approval (active) payments work again', async () => {
  await q(`update kaspi_merchants set status = 'active', approved_phone = '+77015550099' where owner_uid = $1`, [OWNER]);
  const a = await order();
  const r = await begin(CLIENT, [a]);
  assert.equal(r.ok, true, JSON.stringify(r));
});

await t('status check accepts review/rejected, refuses junk', async () => {
  await q(`update kaspi_merchants set status = 'rejected' where owner_uid = $1`, [OWNER]);
  await q(`update kaspi_merchants set status = 'active' where owner_uid = $1`, [OWNER]);
  await expectErr(q(`update kaspi_merchants set status = 'bogus' where owner_uid = $1`, [OWNER]), /check/i);
});

await t('superadmin block/unblock is logged in kaspi_merchant_events', async () => {
  await asUser(SUPER);
  await q(`select kaspi_set_blocked($1, true, 'тест')`, [OWNER]);
  await q(`select kaspi_set_blocked($1, false, '')`, [OWNER]);
  await asUser(null);
  const ev = (await q(`select action, actor_role, note from kaspi_merchant_events where owner_uid = $1 order by id`, [OWNER])).rows;
  assert.deepEqual(ev.map((e) => e.action), ['blocked', 'unblocked']);
  assert.equal(ev[0].actor_role, 'superadmin');
  assert.equal(ev[0].note, 'тест');
  await asUser(OWNER);
  await expectErr(q(`select kaspi_set_blocked($1, false, '')`, [OWNER]), /only_superadmin/);
  await asUser(null);
});

await t('kaspi_review_notify: submitted → superadmins, approved/rejected → owner', async () => {
  await q(`delete from push_log`);
  await q(`select kaspi_review_notify($1, 'submitted', '')`, [OWNER]);
  await q(`select kaspi_review_notify($1, 'rejected', 'Ұйым сәйкес емес')`, [OWNER]);
  const log = (await q(`select uids, body, data from push_log`)).rows;
  assert.deepEqual(log[0].uids, [SUPER]);
  assert.match(log[0].body, /Тест дүкен/);
  assert.deepEqual(log[1].uids, [OWNER]);
  assert.equal(log[1].body, 'Ұйым сәйкес емес');
});

await t('0097 privileges: notify is server-only, events not writable by users', async () => {
  const priv = async (role, fn) => (await q(
    `select bool_or(has_function_privilege($1, p.oid, 'EXECUTE')) ok from pg_proc p
      where p.pronamespace = 'public'::regnamespace and p.proname = $2`, [role, fn])).rows[0].ok;
  assert.equal(await priv('anon', 'kaspi_review_notify'), false);
  assert.equal(await priv('authenticated', 'kaspi_review_notify'), false);
  assert.equal(await priv('service_role', 'kaspi_review_notify'), true);
  assert.equal(await priv('anon', 'kaspi_set_blocked'), false);
  assert.equal(await priv('authenticated', 'kaspi_set_blocked'), true);
  for (const [role, p] of [['authenticated', 'INSERT'], ['authenticated', 'UPDATE'], ['authenticated', 'DELETE'], ['anon', 'SELECT']]) {
    const ok = (await q(`select has_table_privilege($1, 'public.kaspi_merchant_events', $2) ok`, [role, p])).rows[0].ok;
    assert.equal(ok, false, `${role} ${p} kaspi_merchant_events`);
  }
  const acl = (await q(`select proacl::text a from pg_proc where proname = 'kaspi_set_blocked'`)).rows[0].a;
  assert.ok(!/(^|[{,])=X\//.test(acl), `PUBLIC execute left on kaspi_set_blocked: ${acl}`);
});

console.log(`\n${passed} passed${process.exitCode ? ', SOME FAILED' : ''}`);
