-- ════════════════════════════════════════════════════════════════════════════
--  0094 · Телефонды КОДПЕН растау: Telegram + WhatsApp (тіркелу, парольді
--         қалпына келтіру, нөмірді ауыстыру) + серверлік тіркелу күзеті
-- ────────────────────────────────────────────────────────────────────────────
--  Ағын (edge function `phone-auth`, service_role):
--    1) request: қолданушы нөмірін енгізіп, арнаны таңдайды.
--       • WhatsApp → 6 таңбалы код whatsapp-bot арқылы жіберіледі.
--       • Telegram → нөмір telegram_links-те бар болса (бұрын бөліскен) код
--         ботқа бірден келеді; жоқ болса `need_link` → t.me/<bot>?start=v_<токен>
--         → ботта «Нөмірімді бөлісу» → нөмір сәйкес келсе код сол чатқа келеді.
--    2) verify: код дұрыс → бір реттік `proof` (дәлел) қайтады (кестеде тек
--       sha256 хэші сақталады).
--    3) proof қолданылады:
--       • register     → signUp метадеректерінде `otp_proof`; оны auth.users
--                        BEFORE INSERT триггері (guard_verified_signup) өзі
--                        тексеріп ӨШІРЕДІ. Дәлелсіз тіркелу МҮМКІН ЕМЕС.
--       • reset        → `phone-auth` (service_role) парольді жаңартады.
--       • change_phone → change_phone_verified(p_proof) RPC.
--
--  ҚАУІПСІЗДІК:
--    • Код ашық түрде САҚТАЛМАЙДЫ: HMAC-SHA256(OTP_HASH_SECRET, "<id>:<код>").
--    • Әр сұранысқа 5 әрекет; нөмірге 60 с cooldown, 5/сағ, 12/тәулік;
--      IP-ге 30/сағ (мобайл CGNAT ескерілген; IP де хэшпен сақталады).
--    • Кестелерде RLS қосулы, саясат ЖОҚ — тек service_role және төмендегі
--      SECURITY DEFINER функциялар.
--    • Ескі қосымша нұсқалары (App Store-дағы) үшін 0013 Telegram ағыны
--      сақталады: олар да тек РАСТАЛҒАН нөмірмен тіркеле алады (legacy жол).
--    • signup_guard = 'off' (app_settings) — апаттық өшіргіш (тек superadmin).
-- ════════════════════════════════════════════════════════════════════════════

-- ── 1) Код сұраныстары ───────────────────────────────────────────────────────
create table if not exists public.phone_otp_requests (
  id            uuid primary key,
  phone         text not null check (phone ~ '^\+7\d{10}$'),
  channel       text not null check (channel in ('whatsapp', 'telegram')),
  purpose       text not null check (purpose in ('register', 'reset', 'change_phone')),
  -- need_link: Telegram-да нөмір әлі бөлісілмеген; sent: код жіберілді;
  -- verified: код дұрыс, proof берілді; consumed: proof қолданылды.
  status        text not null default 'sent'
                check (status in ('need_link', 'sent', 'verified', 'consumed', 'cancelled')),
  code_hash     text,
  link_token    text unique,
  tg_chat_id    bigint,
  attempts      int not null default 0,
  ip_hash       text,
  proof_hash    text unique,
  requester_uid uuid,            -- change_phone: кім сұрады (proof соған ғана жарамды)
  created_at    timestamptz not null default now(),
  expires_at    timestamptz not null,
  verified_at   timestamptz,
  consumed_at   timestamptz
);
create index if not exists phone_otp_requests_phone_idx
  on public.phone_otp_requests (phone, created_at desc);
create index if not exists phone_otp_requests_ip_idx
  on public.phone_otp_requests (ip_hash, created_at desc) where ip_hash is not null;
create index if not exists phone_otp_requests_chat_idx
  on public.phone_otp_requests (tg_chat_id, created_at desc) where status = 'need_link';

alter table public.phone_otp_requests enable row level security;
-- Саясат ӘДЕЙІ жоқ.
revoke all on public.phone_otp_requests from anon, authenticated;
grant all on public.phone_otp_requests to service_role;

-- ── 2) Telegram: нөмір ↔ чат байланысы (бір рет бөліскен соң кодтар осында) ─
create table if not exists public.telegram_links (
  phone       text primary key check (phone ~ '^\+\d{10,15}$'),
  chat_id     bigint not null,
  tg_user_id  bigint not null,
  linked_at   timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
-- Бір Telegram аккаунтының бір уақытта бір ғана нөмірі болады.
create unique index if not exists telegram_links_user_uidx on public.telegram_links (tg_user_id);

alter table public.telegram_links enable row level security;
revoke all on public.telegram_links from anon, authenticated;
grant all on public.telegram_links to service_role;

-- ── 3) Код шығару (лимиттермен) ──────────────────────────────────────────────
--  p_code_hash null → Telegram need_link (код контакт бөліскен соң қойылады).
create or replace function public.otp_issue(
  p_id uuid,
  p_phone text,
  p_channel text,
  p_purpose text,
  p_code_hash text,
  p_link_token text,
  p_ip_hash text,
  p_requester uuid,
  p_ttl_seconds int
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_last timestamptz;
  v_hour int;
  v_day int;
  v_ip_hour int;
begin
  if p_phone is null or p_phone !~ '^\+7\d{10}$' then
    return jsonb_build_object('ok', false, 'error', 'bad_phone');
  end if;
  if p_channel not in ('whatsapp', 'telegram') or p_purpose not in ('register', 'reset', 'change_phone') then
    return jsonb_build_object('ok', false, 'error', 'bad_request');
  end if;

  -- Бір нөмірге параллель сұраныстарды тізбектейміз (лимит айналып өтілмеуі үшін).
  perform pg_advisory_xact_lock(hashtext('otp:' || p_phone));

  -- ескі жазбаларды тазалау (кесте өспес үшін)
  delete from public.phone_otp_requests where created_at < now() - interval '3 days';

  select max(created_at),
         count(*) filter (where created_at > now() - interval '1 hour'),
         count(*) filter (where created_at > now() - interval '1 day')
    into v_last, v_hour, v_day
    from public.phone_otp_requests
   where phone = p_phone and created_at > now() - interval '1 day';

  if v_last is not null and v_last > now() - interval '60 seconds' then
    return jsonb_build_object('ok', false, 'error', 'cooldown',
      'retry_after', greatest(1, 60 - extract(epoch from (now() - v_last))::int));
  end if;
  if v_hour >= 5 or v_day >= 12 then
    return jsonb_build_object('ok', false, 'error', 'rate_limited');
  end if;

  if p_ip_hash is not null then
    select count(*) into v_ip_hour from public.phone_otp_requests
     where ip_hash = p_ip_hash and created_at > now() - interval '1 hour';
    if v_ip_hour >= 30 then
      return jsonb_build_object('ok', false, 'error', 'rate_limited');
    end if;
  end if;

  -- Осы нөмірдің бұрынғы белсенді кодтары жарамсыз болады.
  update public.phone_otp_requests set status = 'cancelled'
   where phone = p_phone and status in ('need_link', 'sent');

  insert into public.phone_otp_requests
    (id, phone, channel, purpose, status, code_hash, link_token, ip_hash, requester_uid, expires_at)
  values
    (p_id, p_phone, p_channel, p_purpose,
     case when p_code_hash is null then 'need_link' else 'sent' end,
     p_code_hash, p_link_token, p_ip_hash, p_requester,
     now() + make_interval(secs => greatest(60, least(coalesce(p_ttl_seconds, 300), 900))));

  return jsonb_build_object('ok', true, 'id', p_id);
end;
$$;
revoke execute on function public.otp_issue(uuid, text, text, text, text, text, text, uuid, int) from public, anon, authenticated;
grant execute on function public.otp_issue(uuid, text, text, text, text, text, text, uuid, int) to service_role;

-- Жіберу сәтсіз болса — сұраныс өшеді (лимитке санамаймыз: код кетпеді).
create or replace function public.otp_discard(p_id uuid)
returns void
language sql security definer set search_path = public, pg_temp as $$
  delete from public.phone_otp_requests where id = p_id and status in ('need_link', 'sent');
$$;
revoke execute on function public.otp_discard(uuid) from public, anon, authenticated;
grant execute on function public.otp_discard(uuid) to service_role;

-- ── 4) Telegram: /start v_<токен> → чатты сұранысқа байлау ───────────────────
create or replace function public.otp_tg_bind(p_link_token text, p_chat_id bigint)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r public.phone_otp_requests;
begin
  select * into r from public.phone_otp_requests
   where link_token = p_link_token for update;
  if not found or r.status <> 'need_link' or r.expires_at <= now() then
    return jsonb_build_object('ok', false);
  end if;
  update public.phone_otp_requests set tg_chat_id = p_chat_id where id = r.id;
  return jsonb_build_object('ok', true, 'phone', r.phone);
end;
$$;
revoke execute on function public.otp_tg_bind(text, bigint) from public, anon, authenticated;
grant execute on function public.otp_tg_bind(text, bigint) to service_role;

-- Контакт келді: нөмір↔чат байланысын жаңартады және осы чаттың күтіп тұрған
-- need_link сұранысын қайтарады (кодты edge function жасап, otp_tg_set_code-пен қояды).
create or replace function public.otp_tg_contact(
  p_chat_id bigint, p_tg_user_id bigint, p_phone text
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r public.phone_otp_requests;
begin
  if p_phone is null or p_phone !~ '^\+\d{10,15}$' then
    return jsonb_build_object('ok', false, 'error', 'bad_phone');
  end if;

  -- Telegram аккаунты нөмірін ауыстырса — ескі байланыс өшеді.
  delete from public.telegram_links where tg_user_id = p_tg_user_id and phone <> p_phone;
  insert into public.telegram_links (phone, chat_id, tg_user_id)
  values (p_phone, p_chat_id, p_tg_user_id)
  on conflict (phone) do update
    set chat_id = excluded.chat_id, tg_user_id = excluded.tg_user_id, updated_at = now();

  select * into r from public.phone_otp_requests
   where tg_chat_id = p_chat_id and status = 'need_link' and expires_at > now()
   order by created_at desc limit 1
   for update;
  if not found then
    return jsonb_build_object('ok', true, 'pending', false);
  end if;
  return jsonb_build_object('ok', true, 'pending', true, 'id', r.id,
    'requested_phone', r.phone, 'matches', r.phone = p_phone);
end;
$$;
revoke execute on function public.otp_tg_contact(bigint, bigint, text) from public, anon, authenticated;
grant execute on function public.otp_tg_contact(bigint, bigint, text) to service_role;

create or replace function public.otp_tg_set_code(p_id uuid, p_code_hash text)
returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.phone_otp_requests
     set status = 'sent', code_hash = p_code_hash, attempts = 0,
         expires_at = now() + interval '5 minutes'
   where id = p_id and status = 'need_link';
  return found;
end;
$$;
revoke execute on function public.otp_tg_set_code(uuid, text) from public, anon, authenticated;
grant execute on function public.otp_tg_set_code(uuid, text) to service_role;

-- ── 5) Кодты тексеру → proof ─────────────────────────────────────────────────
create or replace function public.otp_check(p_id uuid, p_code_hash text, p_proof_hash text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r public.phone_otp_requests;
begin
  select * into r from public.phone_otp_requests where id = p_id for update;
  if not found or r.status in ('consumed', 'cancelled', 'verified') then
    return jsonb_build_object('ok', false, 'error', 'expired');
  end if;
  if r.status = 'need_link' then
    return jsonb_build_object('ok', false, 'error', 'not_sent');
  end if;
  if r.expires_at <= now() then
    return jsonb_build_object('ok', false, 'error', 'expired');
  end if;
  if r.attempts >= 5 then
    return jsonb_build_object('ok', false, 'error', 'too_many_attempts');
  end if;
  if r.code_hash is null or r.code_hash <> p_code_hash then
    update public.phone_otp_requests set attempts = attempts + 1 where id = r.id;
    if r.attempts + 1 >= 5 then
      return jsonb_build_object('ok', false, 'error', 'too_many_attempts');
    end if;
    return jsonb_build_object('ok', false, 'error', 'wrong_code', 'attempts_left', 5 - (r.attempts + 1));
  end if;

  update public.phone_otp_requests
     set status = 'verified', verified_at = now(), code_hash = null,
         proof_hash = p_proof_hash, expires_at = now() + interval '30 minutes'
   where id = r.id;
  return jsonb_build_object('ok', true, 'phone', r.phone, 'purpose', r.purpose);
end;
$$;
revoke execute on function public.otp_check(uuid, text, text) from public, anon, authenticated;
grant execute on function public.otp_check(uuid, text, text) to service_role;

-- ── 6) proof-ты қолдану (бір рет) ────────────────────────────────────────────
--  Ішкі функция: триггер мен RPC-лер және service_role шақырады.
create or replace function public.otp_consume(p_proof_hash text, p_purpose text)
returns public.phone_otp_requests
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r public.phone_otp_requests;
begin
  if p_proof_hash is null or length(p_proof_hash) <> 64 then
    return null;
  end if;
  select * into r from public.phone_otp_requests where proof_hash = p_proof_hash for update;
  if not found or r.status <> 'verified' or r.purpose <> p_purpose or r.expires_at <= now() then
    return null;
  end if;
  update public.phone_otp_requests set status = 'consumed', consumed_at = now()
   where id = r.id
   returning * into r;
  return r;
end;
$$;
revoke execute on function public.otp_consume(text, text) from public, anon, authenticated;
grant execute on function public.otp_consume(text, text) to service_role;

-- proof-ты ҚОЛДАНБАЙ тексеру (reset: алдымен аккаунт бар ма, соны білеміз).
create or replace function public.otp_peek(p_proof_hash text, p_purpose text)
returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select phone from public.phone_otp_requests
   where proof_hash = p_proof_hash and status = 'verified'
     and purpose = p_purpose and expires_at > now();
$$;
revoke execute on function public.otp_peek(text, text) from public, anon, authenticated;
grant execute on function public.otp_peek(text, text) to service_role;

-- Нөмір бос па (users/clients екеуінде де). Service_role (phone-auth) үшін.
create or replace function public.phone_registered(p_phone text)
returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.users where phone = p_phone)
      or exists (select 1 from public.clients where phone = p_phone);
$$;
revoke execute on function public.phone_registered(text) from public, anon, authenticated;
grant execute on function public.phone_registered(text) to service_role;

-- Нөмір бойынша аккаунт id (парольді қалпына келтіру үшін). Service_role ғана.
create or replace function public.account_id_for_phone(p_phone text)
returns uuid
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(
    (select id from public.users where phone = p_phone limit 1),
    (select id from public.clients where phone = p_phone limit 1));
$$;
revoke execute on function public.account_id_for_phone(text) from public, anon, authenticated;
grant execute on function public.account_id_for_phone(text) to service_role;

-- ── 7) auth.users BEFORE INSERT: дәлелсіз тіркелу мүмкін емес ────────────────
insert into public.app_settings (key, value) values ('signup_guard', 'on')
on conflict (key) do nothing;

create or replace function public.guard_verified_signup()
returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_meta   jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_proof  text := nullif(v_meta->>'otp_proof', '');
  v_phone  text := nullif(v_meta->>'phone', '');
  v_email  text := lower(coalesce(new.email, ''));
  v_digits text;
  v_req    public.phone_otp_requests;
  v_legacy text;
begin
  -- Апаттық өшіргіш (тек superadmin app_settings-ке жаза алады).
  if coalesce((select value from public.app_settings where key = 'signup_guard'), 'on') = 'off' then
    new.raw_user_meta_data := v_meta - 'otp_proof';
    return new;
  end if;

  -- (а) Жаңа ағын: phone-auth берген бір реттік proof.
  if v_proof is not null then
    v_req := public.otp_consume(encode(sha256(convert_to(v_proof, 'UTF8')), 'hex'), 'register');
    if v_req.id is null then
      raise exception 'phone_not_verified' using errcode = 'P0001';
    end if;
    if v_phone is distinct from v_req.phone then
      raise exception 'phone_mismatch' using errcode = 'P0001';
    end if;
    v_digits := substr(v_req.phone, 2);
    if v_email !~ ('^' || v_digits || '(\.[a-z0-9]{4,16})?@qoima\.app$') then
      raise exception 'email_mismatch' using errcode = 'P0001';
    end if;
    if public.phone_registered(v_req.phone) then
      raise exception 'phone_in_use' using errcode = 'P0001';
    end if;
    -- proof метадеректерде қалмайды.
    new.raw_user_meta_data := v_meta - 'otp_proof';
    return new;
  end if;

  -- (б) Ескі қосымша нұсқалары: 0013 Telegram растауы (verified жол).
  if v_phone ~ '^\+7\d{10}$' and v_email = substr(v_phone, 2) || '@qoima.app' then
    if public.phone_registered(v_phone) then
      raise exception 'phone_in_use' using errcode = 'P0001';
    end if;
    delete from public.telegram_verifications t
     where t.token = (
       select token from public.telegram_verifications
        where phone = v_phone and verified and created_at > now() - interval '3 hours'
        order by created_at desc limit 1)
    returning t.phone into v_legacy;
    if v_legacy is not null then
      return new;
    end if;
  end if;

  raise exception 'phone_not_verified' using errcode = 'P0001';
end;
$$;
revoke execute on function public.guard_verified_signup() from public, anon, authenticated;

drop trigger if exists on_auth_user_guard_verified on auth.users;
create trigger on_auth_user_guard_verified
  before insert on auth.users
  for each row execute function public.guard_verified_signup();

-- ── 8) Нөмірді ауыстыру (кіріп тұрған қолданушы, proof-пен) ──────────────────
create or replace function public.change_phone_verified(p_proof text)
returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid();
  v_req public.phone_otp_requests;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  v_req := public.otp_consume(encode(sha256(convert_to(coalesce(p_proof, ''), 'UTF8')), 'hex'), 'change_phone');
  if v_req.id is null then raise exception 'phone_not_verified'; end if;
  if v_req.requester_uid is distinct from v_uid then raise exception 'phone_not_verified'; end if;
  if exists (select 1 from public.users where phone = v_req.phone and id <> v_uid)
     or exists (select 1 from public.clients where phone = v_req.phone and id <> v_uid) then
    raise exception 'phone_in_use';
  end if;

  -- guard_phone_change осы транзакцияда ғана рұқсат береді.
  perform set_config('qoima.phone_change_ok', v_uid::text, true);
  update public.users   set phone = v_req.phone where id = v_uid;
  update public.clients set phone = v_req.phone where id = v_uid;
  perform set_config('qoima.phone_change_ok', '', true);
  return v_req.phone;
end;
$$;
revoke execute on function public.change_phone_verified(text) from public, anon;
grant execute on function public.change_phone_verified(text) to authenticated;

-- ── 9) users/clients.phone: өз нөмірін расталмай ауыстыруға болмайды ─────────
--  Бұрын кез келген қолданушы `update users set phone='<бөтен нөмір>'` деп
--  бөгде нөмірді «иеленіп», email_for_phone / парольді қалпына келтіруді
--  өзіне бұра алатын. Енді: тек change_phone_verified, superadmin, сервер
--  (auth.uid() null) немесе ескі қосымшаның Telegram растауы (legacy).
create or replace function public.guard_phone_change()
returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.phone is not distinct from old.phone then return new; end if;
  if auth.uid() is null then return new; end if;              -- service_role / cron
  if public.is_superadmin() then return new; end if;
  if old.id is distinct from auth.uid() then return new; end if; -- басқаның жолы: RLS шешеді
  if current_setting('qoima.phone_change_ok', true) = auth.uid()::text then return new; end if;
  -- Ескі қосымша: жаңа нөмір Telegram-мен соңғы 3 сағатта расталған.
  if new.phone ~ '^\+7\d{10}$' and exists (
       select 1 from public.telegram_verifications
        where phone = new.phone and verified and created_at > now() - interval '3 hours') then
    return new;
  end if;
  raise exception 'phone_change_requires_verification';
end;
$$;
revoke execute on function public.guard_phone_change() from public, anon, authenticated;

drop trigger if exists trg_guard_users_phone on public.users;
create trigger trg_guard_users_phone
  before update of phone on public.users
  for each row execute function public.guard_phone_change();

drop trigger if exists trg_guard_clients_phone on public.clients;
create trigger trg_guard_clients_phone
  before update of phone on public.clients
  for each row execute function public.guard_phone_change();

-- ── 10) Суперадмин: WhatsApp кодын қосу/өшіру (бот бұғатталса — өшіреді) ─────
insert into public.app_settings (key, value) values ('feature_otp_whatsapp', 'true')
on conflict (key) do nothing;

-- Тексеру (қолданғаннан кейін). Бұл жобада default privileges жаңа функцияға
-- anon/authenticated-ке ЖЕКЕ грант береді, сондықтан жоғарыда revoke
-- `from public, anon, authenticated` жазылған. Нәтиже БОС болуы керек:
--   select p.proname, r.rolname from pg_proc p cross join (values ('anon'),('authenticated')) r(rolname)
--    where p.pronamespace = 'public'::regnamespace
--      and p.proname in ('otp_issue','otp_discard','otp_tg_bind','otp_tg_contact','otp_tg_set_code',
--                        'otp_check','otp_consume','otp_peek','phone_registered','account_id_for_phone')
--      and has_function_privilege(r.rolname, p.oid, 'EXECUTE');
