-- ════════════════════════════════════════════════════════════════════════════
--  0097 · Kaspi автотөлем — МОДЕРАТОР РҰҚСАТЫ
-- ────────────────────────────────────────────────────────────────────────────
--  Бұрын (0095): иесі SMS кодын енгізген сәтте status='active' → клиенттерге
--  «Kaspi-де төлеу» бірден ашылатын.
--  Енді:
--    • иесі SMS-пен растағанда status='review' (модератор тексеруде). Төлем
--      функциялары (kaspi_autopay_owners, kaspi_payment_begin) тек 'active'-ті
--      қабылдайды, сондықтан тексерілмеген кассир арқылы ақша қабылданбайды;
--    • superadmin (модератор) кассир нөмірін, Kaspi қайтарған ұйым атауын, кім
--      және қашан қосқанын, SMS тарихын көріп → «Рұқсат беру» (active) немесе
--      «Бас тарту» (rejected + себебі; bridge сессиясы жабылады);
--    • superadmin иесінің атынан өзі қосса — бірден active (рұқсат сол);
--    • бұрын рұқсат етілген СОЛ нөмірмен қайта кіру (сессия үзілгенде) — қайта
--      тексерусіз active; басқа нөмір — қайтадан тексеруге.
--  Барлық жазу — edge `kaspi` (service_role) арқылы; клиентте жазу құқығы жоқ.
-- ════════════════════════════════════════════════════════════════════════════

-- ── 1) Күйлер: + review, rejected ────────────────────────────────────────────
do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
     where conrelid = 'public.kaspi_merchants'::regclass and contype = 'c'
       and pg_get_constraintdef(oid) ilike '%status%'
  loop
    execute format('alter table public.kaspi_merchants drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.kaspi_merchants
  add constraint kaspi_merchants_status_check
  check (status in ('none', 'pending_sms', 'review', 'active', 'expired', 'rejected'));

-- ── 2) Модерацияға керек өрістер ─────────────────────────────────────────────
alter table public.kaspi_merchants
  add column if not exists pending_phone  text not null default '',  -- SMS сұралған нөмір (+7…)
  add column if not exists cashier_phone  text not null default '',  -- SMS-пен расталған нөмір
  add column if not exists approved_phone text not null default '',  -- модератор рұқсат еткен нөмір
  add column if not exists submitted_at   timestamptz,
  add column if not exists submitted_by   uuid,
  add column if not exists reviewed_at    timestamptz,
  add column if not exists reviewed_by    uuid,
  add column if not exists review_note    text not null default '';

-- 0095-пен иесі өзі қосқан (модератор көрмеген) қосылымдар → тексеруге.
-- Superadmin өзі қосқандары рұқсат етілген деп саналады.
update public.kaspi_merchants m
   set status = 'review', submitted_at = coalesce(m.connected_at, now()), submitted_by = m.updated_by
 where m.status = 'active'
   and not exists (select 1 from public.users u where u.id = m.updated_by and u.role = 'superadmin');

-- ── 3) Тарих: кім, қашан, қай нөмірге SMS, не болды ──────────────────────────
create table if not exists public.kaspi_merchant_events (
  id         bigserial primary key,
  owner_uid  uuid not null references auth.users(id) on delete cascade,
  at         timestamptz not null default now(),
  actor_uid  uuid,
  actor_role text not null default '',     -- owner | superadmin | system
  -- sms_requested | submitted | reconnected | approved | rejected | disconnected
  -- | blocked | unblocked | session_expired
  action     text not null,
  phone      text not null default '',
  org_name   text not null default '',
  note       text not null default ''
);
create index if not exists kaspi_merchant_events_owner_idx
  on public.kaspi_merchant_events (owner_uid, at desc);

alter table public.kaspi_merchant_events enable row level security;
drop policy if exists kaspi_merchant_events_read on public.kaspi_merchant_events;
create policy kaspi_merchant_events_read on public.kaspi_merchant_events
  for select to authenticated
  using (owner_uid = auth.uid() or public.is_superadmin());
-- Жазу саясаты ЖОҚ: тек edge `kaspi` (service_role) және kaspi_set_blocked.
revoke all on public.kaspi_merchant_events from public, anon, authenticated;
grant select on public.kaspi_merchant_events to authenticated;
grant all on public.kaspi_merchant_events to service_role;
grant usage, select on sequence public.kaspi_merchant_events_id_seq to service_role;

-- ── 4) Хабарлама (service_role: edge `kaspi`) ────────────────────────────────
--  submitted → барлық superadmin-ге; approved / rejected → дүкен иесіне.
create or replace function public.kaspi_review_notify(p_owner uuid, p_kind text, p_note text default '')
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_store  text;
  v_admins uuid[];
begin
  select coalesce(nullif(store_name, ''), 'Дүкен') into v_store
    from public.stores where admin_uid = p_owner limit 1;
  v_store := coalesce(v_store, 'Дүкен');

  if p_kind = 'submitted' then
    select coalesce(array_agg(id), '{}') into v_admins from public.users where role = 'superadmin';
    if coalesce(array_length(v_admins, 1), 0) > 0 then
      perform public.notify_push(v_admins,
        'Kaspi: заявка на проверку / тексеруге өтінім',
        v_store || ' — подключил кассира Kaspi, нужна проверка / Kaspi кассирін қосты, тексеру керек',
        jsonb_build_object('type', 'kaspi_review', 'ownerUid', p_owner));
    end if;
  elsif p_kind = 'approved' then
    perform public.notify_push(array[p_owner],
      'Kaspi автооплата включена / Kaspi автотөлем қосылды',
      'Модератор проверил кассира — клиенты могут платить через Kaspi / Модератор тексерді — клиенттер Kaspi арқылы төлей алады',
      jsonb_build_object('type', 'kaspi_approved'));
  elsif p_kind = 'rejected' then
    perform public.notify_push(array[p_owner],
      'Kaspi: заявка отклонена / өтінім қабылданбады',
      coalesce(nullif(left(p_note, 160), ''), 'Подробности в «Kaspi автооплата» / Толығы «Kaspi автотөлем» бөлімінде'),
      jsonb_build_object('type', 'kaspi_rejected'));
  end if;
end;
$$;
revoke execute on function public.kaspi_review_notify(uuid, text, text) from public, anon, authenticated;
grant execute on function public.kaspi_review_notify(uuid, text, text) to service_role;

-- ── 5) Superadmin бұғаттау — енді тарихқа да жазылады (0095-тің жаңа нұсқасы) ─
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
  insert into public.kaspi_merchant_events (owner_uid, actor_uid, actor_role, action, note)
  values (p_owner, auth.uid(), 'superadmin',
          case when coalesce(p_blocked, false) then 'blocked' else 'unblocked' end,
          left(coalesce(p_reason, ''), 300));
end;
$$;
-- `create or replace` PUBLIC грантын қайта тудырады → revoke қайта (CLAUDE.md).
revoke execute on function public.kaspi_set_blocked(uuid, boolean, text) from public, anon;
grant execute on function public.kaspi_set_blocked(uuid, boolean, text) to authenticated;

-- Тексеру (қолданғаннан кейін):
--   select conname, pg_get_constraintdef(oid) from pg_constraint
--    where conrelid = 'public.kaspi_merchants'::regclass and contype = 'c';
--   select column_name from information_schema.columns
--    where table_name = 'kaspi_merchants' and column_name in ('cashier_phone','approved_phone','review_note');
--   -- нәтиже БОС болуы керек:
--   select p.proname, r.rolname from pg_proc p cross join (values ('anon'),('authenticated')) r(rolname)
--    where p.pronamespace = 'public'::regnamespace and p.proname = 'kaspi_review_notify'
--      and has_function_privilege(r.rolname, p.oid, 'EXECUTE');
--   -- '=X/' болмауы керек:
--   select proname, proacl from pg_proc where proname in ('kaspi_set_blocked', 'kaspi_review_notify');
