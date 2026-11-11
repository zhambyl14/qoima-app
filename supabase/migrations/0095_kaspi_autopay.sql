-- ════════════════════════════════════════════════════════════════════════════
--  0095 · Kaspi автотөлем — ӘР ДҮКЕН ИЕСІНІҢ ӨЗ Kaspi Pay кассирі
-- ────────────────────────────────────────────────────────────────────────────
--  Схема:
--    Flutter ──(JWT)──► edge `kaspi` ──(Bearer)──► Railway `kaspi-bridge`
--                                                    (әр иеге бөлек сессия)
--    kaspi-bridge ──(HMAC SHA-256)──► edge `kaspi-webhook` ──► kaspi_apply_event
--
--  • Дүкен иесі (немесе superadmin оның атынан) кассир нөмірін енгізеді →
--    Kaspi SMS кодын сол нөмірге жібереді → код енгізілгенде сессия bridge-те
--    (шифрланып) сақталады. Ақша ТІКЕЛЕЙ иенің Kaspi-іне түседі.
--  • Клиент «Kaspi-де төлеу» басады → сома ТЕК БД-дан (deposit_amount)
--    есептеледі (kaspi_payment_begin, `for update`) → QR/сілтеме → клиент
--    Kaspi-де төлейді → bridge вебхук жібереді → kaspi_apply_event тапсырысты
--    растайды (иесінің «чекті растау» қадамы автоматты).
--  • Сома сәйкес келмесе — РАСТАЛМАЙДЫ (status='mismatch'), иесі мен
--    модераторға хабар кетеді. Қайталанған вебхук — идемпотентті.
--  • Тек payment_mode='store' режимінде (әр дүкенге бөлек төлем) және
--    feature_kaspi_autopay қосулы болса жұмыс істейді.
-- ════════════════════════════════════════════════════════════════════════════

insert into public.app_settings (key, value) values ('feature_kaspi_autopay', 'false')
on conflict (key) do nothing;

-- ── 1) Дүкен иесінің Kaspi қосылымы ──────────────────────────────────────────
create table if not exists public.kaspi_merchants (
  owner_uid      uuid primary key references auth.users(id) on delete cascade,
  -- none: қосылмаған; pending_sms: SMS код күтілуде; active: жұмыс істейді;
  -- expired: Kaspi сессиясы үзілді (қайта кіру керек)
  status         text not null default 'none'
                 check (status in ('none', 'pending_sms', 'active', 'expired')),
  phone_masked   text not null default '',
  org_name       text not null default '',
  enabled        boolean not null default true,   -- иесі уақытша тоқтата алады
  blocked        boolean not null default false,  -- superadmin бұғаттайды
  blocked_reason text not null default '',
  connected_at   timestamptz,
  last_error     text not null default '',
  updated_at     timestamptz not null default now(),
  updated_by     uuid
);
alter table public.kaspi_merchants enable row level security;

drop policy if exists kaspi_merchants_read on public.kaspi_merchants;
create policy kaspi_merchants_read on public.kaspi_merchants
  for select to authenticated
  using (owner_uid = auth.uid() or public.is_superadmin());
-- Жазу саясаты ЖОҚ: тек edge function (service_role) және төмендегі RPC-лер.
revoke all on public.kaspi_merchants from anon, authenticated;
grant select on public.kaspi_merchants to authenticated;
grant all on public.kaspi_merchants to service_role;

-- ── 2) Kaspi төлемдері ───────────────────────────────────────────────────────
create table if not exists public.kaspi_payments (
  id            uuid primary key default gen_random_uuid(),
  owner_uid     uuid not null references auth.users(id) on delete cascade,
  client_uid    uuid references auth.users(id) on delete set null,
  order_ids     uuid[] not null,
  amount        integer not null check (amount between 1 and 5000000),
  -- creating → created → paid | failed | expired | lost | mismatch | paid_late | error
  status        text not null default 'creating'
                check (status in ('creating', 'created', 'paid', 'failed', 'expired',
                                  'lost', 'mismatch', 'paid_late', 'error')),
  operation_id  text unique,
  pay_url       text not null default '',
  qr_url        text not null default '',
  expires_at    timestamptz,
  kaspi_status  text not null default '',
  paid_amount   numeric,
  paid_at       timestamptz,
  note          text not null default '',
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index if not exists kaspi_payments_client_idx on public.kaspi_payments (client_uid, created_at desc);
create index if not exists kaspi_payments_owner_idx on public.kaspi_payments (owner_uid, created_at desc);
create index if not exists kaspi_payments_orders_idx on public.kaspi_payments using gin (order_ids);

alter table public.kaspi_payments enable row level security;
drop policy if exists kaspi_payments_read on public.kaspi_payments;
create policy kaspi_payments_read on public.kaspi_payments
  for select to authenticated
  using (client_uid = auth.uid() or owner_uid = public.app_owner_uid() or public.is_superadmin());
revoke all on public.kaspi_payments from anon, authenticated;
grant select on public.kaspi_payments to authenticated;
grant all on public.kaspi_payments to service_role;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'kaspi_payments'
  ) then
    alter publication supabase_realtime add table public.kaspi_payments;
  end if;
end $$;

-- ── 3) Қай дүкендерде автотөлем бар (клиент checkout-та сұрайды) ─────────────
--  Тек true/false мағынасындағы тізім қайтады — кассир нөмірі т.б. ашылмайды.
create or replace function public.kaspi_autopay_owners(p_owner_uids uuid[])
returns uuid[]
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(array_agg(m.owner_uid), '{}'::uuid[])
    from public.kaspi_merchants m
   where m.owner_uid = any(coalesce(p_owner_uids, '{}'::uuid[]))
     and m.status = 'active' and m.enabled and not m.blocked
     and public.feature_enabled('kaspi_autopay')
     and coalesce((select value from public.app_settings where key = 'payment_mode'), 'platform') = 'store'
     and auth.uid() is not null;
$$;
revoke execute on function public.kaspi_autopay_owners(uuid[]) from public, anon;
grant execute on function public.kaspi_autopay_owners(uuid[]) to authenticated;

-- ── 4) Иесі: автотөлемді уақытша тоқтату/қосу ────────────────────────────────
create or replace function public.kaspi_set_enabled(p_enabled boolean)
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.users where id = auth.uid() and role = 'admin') then
    raise exception 'only_owner';
  end if;
  update public.kaspi_merchants
     set enabled = coalesce(p_enabled, false), updated_at = now(), updated_by = auth.uid()
   where owner_uid = auth.uid();
end;
$$;
revoke execute on function public.kaspi_set_enabled(boolean) from public, anon;
grant execute on function public.kaspi_set_enabled(boolean) to authenticated;

-- ── 5) Superadmin: дүкеннің автотөлемін бұғаттау/ашу ─────────────────────────
create or replace function public.kaspi_set_blocked(p_owner uuid, p_blocked boolean, p_reason text default '')
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_superadmin() then raise exception 'only_superadmin'; end if;
  insert into public.kaspi_merchants (owner_uid, blocked, blocked_reason, updated_at, updated_by)
  values (p_owner, coalesce(p_blocked, false), left(coalesce(p_reason, ''), 300), now(), auth.uid())
  on conflict (owner_uid) do update
    set blocked = excluded.blocked, blocked_reason = excluded.blocked_reason,
        updated_at = now(), updated_by = auth.uid();
end;
$$;
revoke execute on function public.kaspi_set_blocked(uuid, boolean, text) from public, anon;
grant execute on function public.kaspi_set_blocked(uuid, boolean, text) to authenticated;

-- ── 6) Төлемді бастау (service_role: edge `kaspi`) ───────────────────────────
--  Тапсырыстар `for update` құлпымен тексеріледі, сома ТЕК БД-дан.
create or replace function public.kaspi_payment_begin(p_client uuid, p_order_ids uuid[])
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_ids    uuid[];
  v_n      int;
  v_found  int := 0;
  v_owner  uuid;
  v_sum    double precision := 0;
  v_amount int;
  o        record;
  m        public.kaspi_merchants;
  v_prev   public.kaspi_payments;
  v_id     uuid;
begin
  if p_client is null then return jsonb_build_object('ok', false, 'error', 'not_authenticated'); end if;
  select array_agg(distinct x order by x) into v_ids from unnest(coalesce(p_order_ids, '{}'::uuid[])) x;
  v_n := coalesce(array_length(v_ids, 1), 0);
  if v_n = 0 or v_n > 20 then return jsonb_build_object('ok', false, 'error', 'bad_orders'); end if;

  if not public.feature_enabled('kaspi_autopay')
     or coalesce((select value from public.app_settings where key = 'payment_mode'), 'platform') <> 'store' then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;

  for o in
    select id, client_uid, admin_uid, status, deposit_amount, receipt_url
      from public.orders where id = any(v_ids) order by id for update
  loop
    v_found := v_found + 1;
    if o.client_uid is distinct from p_client then
      return jsonb_build_object('ok', false, 'error', 'not_your_order');
    end if;
    if v_owner is null then v_owner := o.admin_uid;
    elsif v_owner <> o.admin_uid then
      return jsonb_build_object('ok', false, 'error', 'mixed_stores');
    end if;
    if o.status not in ('pending', 'rejected') then
      return jsonb_build_object('ok', false, 'error', 'order_state_changed');
    end if;
    -- Чек тіркеліп, иесінің тексеруін күтіп тұрса — екінші рет төлетпейміз.
    if o.status = 'pending' and coalesce(o.receipt_url, '') <> '' then
      return jsonb_build_object('ok', false, 'error', 'receipt_already_submitted');
    end if;
    if coalesce(o.deposit_amount, 0) <= 0 then
      return jsonb_build_object('ok', false, 'error', 'nothing_to_pay');
    end if;
    v_sum := v_sum + o.deposit_amount;
  end loop;
  if v_found <> v_n then return jsonb_build_object('ok', false, 'error', 'bad_orders'); end if;

  select * into m from public.kaspi_merchants where owner_uid = v_owner;
  if not found or m.status <> 'active' or not m.enabled or m.blocked then
    return jsonb_build_object('ok', false, 'error', 'merchant_unavailable');
  end if;

  -- Теңгемен бүтін сан; тиын болса жоғары дөңгелектеледі (кем төлеуге жол жоқ).
  v_amount := ceil(v_sum - 0.000001)::int;
  if v_amount < 1 or v_amount > 5000000 then
    return jsonb_build_object('ok', false, 'error', 'bad_amount');
  end if;

  if exists (select 1 from public.kaspi_payments
              where order_ids && v_ids and status in ('paid', 'mismatch', 'paid_late')) then
    return jsonb_build_object('ok', false, 'error', 'already_paid');
  end if;

  -- Сол тапсырыстарға әлі жарамды QR бар болса — соны қайтарамыз (спам жоқ).
  select * into v_prev from public.kaspi_payments
   where client_uid = p_client and owner_uid = v_owner and order_ids = v_ids
     and amount = v_amount and status = 'created'
     and expires_at is not null and expires_at > now() + interval '30 seconds'
   order by created_at desc limit 1;
  if found then
    return jsonb_build_object('ok', true, 'reuse', true, 'id', v_prev.id, 'owner_uid', v_owner,
      'amount', v_prev.amount, 'pay_url', v_prev.pay_url, 'qr_url', v_prev.qr_url,
      'expires_at', v_prev.expires_at);
  end if;

  if (select count(*) from public.kaspi_payments
       where client_uid = p_client and created_at > now() - interval '1 hour') >= 15 then
    return jsonb_build_object('ok', false, 'error', 'rate_limited');
  end if;

  insert into public.kaspi_payments (owner_uid, client_uid, order_ids, amount, status)
  values (v_owner, p_client, v_ids, v_amount, 'creating')
  returning id into v_id;

  return jsonb_build_object('ok', true, 'reuse', false, 'id', v_id, 'owner_uid', v_owner, 'amount', v_amount);
end;
$$;
revoke execute on function public.kaspi_payment_begin(uuid, uuid[]) from public, anon, authenticated;
grant execute on function public.kaspi_payment_begin(uuid, uuid[]) to service_role;

-- ── 7) Kaspi вебхук оқиғасын қолдану (service_role: edge `kaspi-webhook`) ────
create or replace function public.kaspi_apply_event(
  p_operation_id text,
  p_merchant uuid,
  p_payment_id uuid,
  p_event text,
  p_status text,
  p_amount numeric
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  p        public.kaspi_payments;
  o        record;
  v_late   boolean := false;
  v_done   int := 0;
  v_nums   text := '';
  v_admins uuid[];
begin
  select * into p from public.kaspi_payments where operation_id = p_operation_id for update;
  if not found and p_payment_id is not null then
    -- Вебхук edge `kaspi` operation_id-ті жазып үлгергенге дейін келсе (өте жылдам төлем).
    select * into p from public.kaspi_payments
     where id = p_payment_id and operation_id is null for update;
    if found then
      update public.kaspi_payments set operation_id = p_operation_id where id = p.id;
      p.operation_id := p_operation_id;
    end if;
  end if;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'unknown_operation');
  end if;
  if p.owner_uid is distinct from p_merchant
     or (p_payment_id is not null and p.id <> p_payment_id) then
    return jsonb_build_object('ok', false, 'error', 'ids_mismatch');
  end if;
  -- Идемпотенттілік: соңғы күйдегі төлем қайта өңделмейді.
  if p.status not in ('creating', 'created') then
    return jsonb_build_object('ok', true, 'duplicate', true, 'status', p.status);
  end if;

  select coalesce(array_agg(id), '{}') into v_admins from public.users where role = 'superadmin';

  if p_event = 'payment.success' then
    if p_amount is null or round(p_amount) <> p.amount then
      update public.kaspi_payments
         set status = 'mismatch', kaspi_status = left(coalesce(p_status, ''), 80),
             paid_amount = p_amount, paid_at = now(), updated_at = now(),
             note = 'Kaspi сомасы сәйкес емес — тапсырыс АВТОМАТТЫ расталмады'
       where id = p.id;
      perform public.notify_push(array[p.owner_uid] || v_admins,
        'Kaspi: сумма не совпала / сома сәйкес емес',
        'Платёж ' || coalesce(p_amount::text, '?') || ' ₸ вместо ' || p.amount ||
          ' ₸ — проверьте вручную / қолмен тексеріңіз',
        jsonb_build_object('type', 'kaspi_mismatch', 'paymentId', p.id));
      return jsonb_build_object('ok', true, 'status', 'mismatch');
    end if;

    for o in
      select id, status, order_type, client_uid, admin_uid, order_number
        from public.orders where id = any(p.order_ids) order by id for update
    loop
      if o.status in ('pending', 'rejected')
         and o.client_uid is not distinct from p.client_uid
         and o.admin_uid = p.owner_uid then
        begin
          update public.orders set
            status = case when o.order_type = 'smart_reservation' then 'reserved' else 'confirmed' end,
            payment_bank = 'kaspi',
            payment_confirmed_by = 'kaspi',
            payment_confirmed_at = now(),
            rejection_reason = '',
            rejected_at = null,
            deadline_at = case when o.order_type = 'smart_reservation'
                               then now() + interval '60 minutes' else null end
          where id = o.id;
          v_done := v_done + 1;
          v_nums := v_nums || case when v_nums = '' then '' else ', ' end || '№' || o.order_number;
        exception when others then
          -- Мыс. курьер ұстап тұр — төлем бәрібір тіркеледі, иесі қолмен шешеді.
          v_late := true;
        end;
      else
        v_late := true;
      end if;
    end loop;

    update public.kaspi_payments
       set status = case when v_late then 'paid_late' else 'paid' end,
           kaspi_status = left(coalesce(p_status, ''), 80),
           paid_amount = p_amount, paid_at = now(), updated_at = now(),
           note = case when v_late
                       then 'Төлем түсті, бірақ кейбір тапсырыс бұрын жабылған — қайтару/тексеру керек'
                       else '' end
     where id = p.id;

    if p.client_uid is not null then
      perform public.notify_push(array[p.client_uid],
        'Оплата получена / Төлем қабылданды',
        'Kaspi: ' || p.amount || ' ₸ — заказ подтверждён / тапсырыс расталды',
        jsonb_build_object('type', 'kaspi_paid', 'paymentId', p.id));
    end if;
    perform public.notify_push(
      case when v_late then array[p.owner_uid] || v_admins else array[p.owner_uid] end,
      case when v_late then 'Kaspi: оплата по закрытому заказу / жабылған тапсырысқа төлем'
           else 'Kaspi: оплата получена / төлем түсті' end,
      p.amount || ' ₸' || case when v_nums <> '' then ' — ' || v_nums else '' end ||
        case when v_late then ' · проверьте и при необходимости верните / тексеріп, қажет болса қайтарыңыз' else '' end,
      jsonb_build_object('type', 'kaspi_paid_owner', 'paymentId', p.id));
    return jsonb_build_object('ok', true, 'status', case when v_late then 'paid_late' else 'paid' end,
      'confirmed', v_done);
  end if;

  -- Сәтсіз / мерзімі өтті / белгісіз
  update public.kaspi_payments
     set status = case p_event
                    when 'payment.expired' then 'expired'
                    when 'payment.lost' then 'lost'
                    else 'failed' end,
         kaspi_status = left(coalesce(p_status, ''), 80),
         updated_at = now()
   where id = p.id;

  if p_status = 'SessionExpired' then
    update public.kaspi_merchants
       set status = 'expired', last_error = 'Kaspi сессиясы үзілді', updated_at = now()
     where owner_uid = p.owner_uid and status = 'active';
    perform public.notify_push(array[p.owner_uid],
      'Kaspi отключён / Kaspi ажыратылды',
      'Войдите в Kaspi заново: Мой магазин → Kaspi автооплата / Kaspi-ге қайта кіріңіз',
      jsonb_build_object('type', 'kaspi_session_expired'));
  end if;
  if p_event = 'payment.lost' then
    perform public.notify_push(array[p.owner_uid],
      'Kaspi: статус платежа неизвестен / төлем күйі белгісіз',
      p.amount || ' ₸ — проверьте историю Kaspi Pay вручную / Kaspi Pay тарихын тексеріңіз',
      jsonb_build_object('type', 'kaspi_lost', 'paymentId', p.id));
  end if;
  return jsonb_build_object('ok', true, 'status', p_event);
end;
$$;
revoke execute on function public.kaspi_apply_event(text, uuid, uuid, text, text, numeric) from public, anon, authenticated;
grant execute on function public.kaspi_apply_event(text, uuid, uuid, text, text, numeric) to service_role;

-- ── 8) Kaspi сессиясы үзілді (edge `kaspi` QR жасай алмағанда) ───────────────
create or replace function public.kaspi_mark_expired(p_owner uuid, p_reason text)
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.kaspi_merchants
     set status = 'expired', last_error = left(coalesce(p_reason, ''), 200), updated_at = now()
   where owner_uid = p_owner and status = 'active';
  if found then
    perform public.notify_push(array[p_owner],
      'Kaspi отключён / Kaspi ажыратылды',
      'Войдите в Kaspi заново: Мой магазин → Kaspi автооплата / Kaspi-ге қайта кіріңіз',
      jsonb_build_object('type', 'kaspi_session_expired'));
  end if;
end;
$$;
revoke execute on function public.kaspi_mark_expired(uuid, text) from public, anon, authenticated;
grant execute on function public.kaspi_mark_expired(uuid, text) to service_role;

-- Тексеру (қолданғаннан кейін). Нәтиже БОС болуы керек:
--   select p.proname, r.rolname from pg_proc p cross join (values ('anon'),('authenticated')) r(rolname)
--    where p.pronamespace = 'public'::regnamespace
--      and p.proname in ('kaspi_payment_begin','kaspi_apply_event','kaspi_mark_expired')
--      and has_function_privilege(r.rolname, p.oid, 'EXECUTE');
