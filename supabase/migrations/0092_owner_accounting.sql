-- ════════════════════════════════════════════════════════════════════════════
--  0092 · Дүкен иесінің есебі: жеткізушілер, шығындар, касса ауысымы, комиссия
-- ────────────────────────────────────────────────────────────────────────────
--  1) suppliers + supplier_ops — жеткізушілер және олармен есеп айырысу
--     журналы (кіріс → қарыз өседі, төлем → азаяды). Қалдық ЕШҚАЙДА
--     сақталмайды: әрқашан журналдан есептеледі (supplier_balances көрінісі),
--     сондықтан «оқып-есептеп-жазу» жарысы жоқ.
--  2) expenses — дүкен шығындары (жалға алу, жалақы, жарнама …). Таза пайда =
--     жалпы пайда − шығындар.
--  3) cash_shifts — касса ауысымы. Күтілетін қолма-қол сома СЕРВЕРДЕ
--     есептеледі (shift_close): ашылғандағы сома + қолма-қол сатылымдар −
--     қолма-қол қайтарулар − кассадан шыққан шығындар. Сатушы өз есебін өзі
--     «түзете» алмайды.
--  4) seller_commissions — сатушының сатылымнан алатын пайызы (жалақы есебі).
--     Бөлек кесте: users жолындағы баған болса, сатушы оны өзі өзгерте алар еді
--     (RLS баған деңгейінде шектемейді).
--
--  Қауіпсіздік: барлық кестеде RLS; иесі — auth.uid() = owner_uid, сатушы —
--  тек қажетті жолдар. SECURITY DEFINER функцияларда авторизация тексерісі бар,
--  PUBLIC-тен execute алынған. Идемпотентті.
-- ════════════════════════════════════════════════════════════════════════════

-- ── 1) Жеткізушілер ─────────────────────────────────────────────────────────
create table if not exists public.suppliers (
  id         uuid primary key default gen_random_uuid(),
  owner_uid  uuid not null references auth.users(id) on delete cascade,
  name       text not null,
  phone      text not null default '',
  note       text not null default '',
  archived   boolean not null default false,
  created_at timestamptz not null default now(),
  constraint suppliers_len check (
    char_length(name) between 1 and 80
    and char_length(phone) <= 30 and char_length(note) <= 300)
);
create index if not exists suppliers_owner_idx on public.suppliers(owner_uid);

alter table public.suppliers enable row level security;
drop policy if exists suppliers_owner on public.suppliers;
create policy suppliers_owner on public.suppliers
  for all using (owner_uid = auth.uid()) with check (owner_uid = auth.uid());
revoke all on table public.suppliers from anon;

-- kind: purchase — тауар алынды (қарыз +), payment — төленді (қарыз −).
create table if not exists public.supplier_ops (
  id          uuid primary key default gen_random_uuid(),
  owner_uid   uuid not null references auth.users(id) on delete cascade,
  supplier_id uuid not null references public.suppliers(id) on delete cascade,
  kind        text not null check (kind in ('purchase', 'payment')),
  amount      numeric(14, 2) not null check (amount > 0 and amount <= 1e11),
  note        text not null default '' check (char_length(note) <= 300),
  op_date     date not null default current_date,
  created_at  timestamptz not null default now()
);
create index if not exists supplier_ops_supplier_idx
  on public.supplier_ops(supplier_id, op_date desc);

alter table public.supplier_ops enable row level security;
drop policy if exists supplier_ops_owner on public.supplier_ops;
create policy supplier_ops_owner on public.supplier_ops
  for all
  using (owner_uid = auth.uid())
  with check (
    owner_uid = auth.uid()
    and exists (select 1 from public.suppliers s
                 where s.id = supplier_id and s.owner_uid = auth.uid())
  );
revoke all on table public.supplier_ops from anon;

-- Жеткізуші бойынша жиынтық. security_invoker: көрініс шақырушының RLS-імен
-- оқылады (әйтпесе көрініс иесінің құқығымен бәрін көрсетер еді).
create or replace view public.supplier_balances
with (security_invoker = true) as
  select s.id as supplier_id,
         s.owner_uid,
         coalesce(sum(o.amount) filter (where o.kind = 'purchase'), 0) as purchased,
         coalesce(sum(o.amount) filter (where o.kind = 'payment'), 0)  as paid,
         coalesce(sum(case when o.kind = 'purchase' then o.amount else -o.amount end), 0)
           as debt,
         max(o.op_date) as last_op_date
    from public.suppliers s
    left join public.supplier_ops o on o.supplier_id = s.id
   group by s.id, s.owner_uid;
revoke all on public.supplier_balances from anon;
grant select on public.supplier_balances to authenticated;

-- ── 2) Шығындар ─────────────────────────────────────────────────────────────
create table if not exists public.expenses (
  id             uuid primary key default gen_random_uuid(),
  owner_uid      uuid not null references auth.users(id) on delete cascade,
  warehouse_id   uuid references public.warehouses(id) on delete set null,
  category       text not null default 'other'
    check (category in ('rent', 'salary', 'utilities', 'ads', 'delivery',
                        'tax', 'supplies', 'other')),
  amount         numeric(14, 2) not null check (amount > 0 and amount <= 1e11),
  note           text not null default '' check (char_length(note) <= 300),
  expense_date   date not null default current_date,
  -- cash — кассадан шықты (ауысым есебіне кіреді); other — басқа жолмен.
  payment_method text not null default 'other' check (payment_method in ('cash', 'other')),
  created_by     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at     timestamptz not null default now()
);
create index if not exists expenses_owner_date_idx
  on public.expenses(owner_uid, expense_date desc);

alter table public.expenses enable row level security;
-- Иесі — бәрін; сатушы — тек өзі жазған жолдарды көреді (жалға алу мен
-- жалақыны көрмейді).
drop policy if exists expenses_select on public.expenses;
create policy expenses_select on public.expenses
  for select using (owner_uid = auth.uid() or created_by = auth.uid());
-- Сатушы тек кассадан шыққан ұсақ шығынды, тек өз атынан жаза алады.
drop policy if exists expenses_insert on public.expenses;
create policy expenses_insert on public.expenses
  for insert with check (
    created_by = auth.uid()
    and owner_uid = public.app_owner_uid()
    and (owner_uid = auth.uid()
         or (payment_method = 'cash' and category in ('supplies', 'delivery', 'other')))
    and (warehouse_id is null or exists (
          select 1 from public.warehouses w
           where w.id = warehouse_id and w.owner_uid = public.app_owner_uid()))
  );
drop policy if exists expenses_update on public.expenses;
create policy expenses_update on public.expenses
  for update using (owner_uid = auth.uid()) with check (owner_uid = auth.uid());
drop policy if exists expenses_delete on public.expenses;
create policy expenses_delete on public.expenses
  for delete using (owner_uid = auth.uid());
revoke all on table public.expenses from anon;

-- ── 3) Сатушы комиссиясы ────────────────────────────────────────────────────
create table if not exists public.seller_commissions (
  owner_uid  uuid not null references auth.users(id) on delete cascade,
  seller_id  uuid not null references auth.users(id) on delete cascade,
  percent    numeric(5, 2) not null default 0 check (percent >= 0 and percent <= 50),
  updated_at timestamptz not null default now(),
  primary key (owner_uid, seller_id)
);
alter table public.seller_commissions enable row level security;
-- Иесі қояды; сатушы тек өз пайызын көреді.
drop policy if exists seller_commissions_select on public.seller_commissions;
create policy seller_commissions_select on public.seller_commissions
  for select using (owner_uid = auth.uid() or seller_id = auth.uid());
drop policy if exists seller_commissions_write on public.seller_commissions;
create policy seller_commissions_write on public.seller_commissions
  for all
  using (owner_uid = auth.uid())
  with check (
    owner_uid = auth.uid()
    and exists (select 1 from public.users u
                 where u.id = seller_id
                   and coalesce(u.owner_id, u.id) = auth.uid())
  );
revoke all on table public.seller_commissions from anon;

-- ── 4) Касса ауысымы ────────────────────────────────────────────────────────
create table if not exists public.cash_shifts (
  id            uuid primary key default gen_random_uuid(),
  owner_uid     uuid not null references auth.users(id) on delete cascade,
  warehouse_id  uuid references public.warehouses(id) on delete set null,
  seller_id     uuid not null references auth.users(id) on delete cascade,
  seller_name   text not null default '',
  opened_at     timestamptz not null default now(),
  opening_cash  numeric(14, 2) not null default 0 check (opening_cash >= 0),
  closed_at     timestamptz,
  -- Жабылғанда сервер толтырады:
  cash_sales    numeric(14, 2),    -- қолма-қол сатылым − қолма-қол қайтару
  other_sales   numeric(14, 2),    -- карта/Kaspi/… сатылымы (ақпарат үшін)
  cash_expenses numeric(14, 2),    -- кассадан шыққан шығын
  expected_cash numeric(14, 2),    -- opening + cash_sales − cash_expenses
  counted_cash  numeric(14, 2),    -- сатушы санаған сома
  note          text not null default '' check (char_length(note) <= 300)
);
create index if not exists cash_shifts_owner_idx
  on public.cash_shifts(owner_uid, opened_at desc);
-- Бір адамда бір уақытта бір-ақ ашық ауысым.
create unique index if not exists cash_shifts_one_open_uidx
  on public.cash_shifts(seller_id) where closed_at is null;

alter table public.cash_shifts enable row level security;
-- Тек оқу: иесі — бәрін, сатушы — өзінікін. Жазу тек RPC арқылы (сомаларды
-- клиент өзгерте алмауы үшін).
drop policy if exists cash_shifts_select on public.cash_shifts;
create policy cash_shifts_select on public.cash_shifts
  for select using (owner_uid = auth.uid() or seller_id = auth.uid());
revoke all on table public.cash_shifts from anon;
revoke insert, update, delete on table public.cash_shifts from authenticated;

-- Ауысым аралығындағы сомалар (ашық ауысым үшін «қазіргі күйі», жабуда —
-- түпкілікті). Тек definer функциялар ішінен шақырылады.
create or replace function public.shift_totals(
  p_owner uuid, p_seller uuid, p_from timestamptz, p_to timestamptz,
  out cash_sales numeric, out other_sales numeric, out cash_expenses numeric)
language sql stable set search_path = public as $$
  select
    coalesce((select sum(h.total_price) from public.sales_history h
               where h.owner_uid = p_owner and h.seller_id = p_seller::text
                 and h.sale_date >= p_from and h.sale_date < p_to
                 and h.type in ('sale', 'return', 'service')
                 and coalesce(h.source, '') = ''
                 and lower(coalesce(h.payment_method, '')) = 'cash'), 0)::numeric,
    coalesce((select sum(h.total_price) from public.sales_history h
               where h.owner_uid = p_owner and h.seller_id = p_seller::text
                 and h.sale_date >= p_from and h.sale_date < p_to
                 and h.type in ('sale', 'return', 'service')
                 and coalesce(h.source, '') = ''
                 and lower(coalesce(h.payment_method, '')) <> 'cash'), 0)::numeric,
    coalesce((select sum(e.amount) from public.expenses e
               where e.owner_uid = p_owner and e.created_by = p_seller
                 and e.payment_method = 'cash'
                 and e.created_at >= p_from and e.created_at < p_to), 0)::numeric;
$$;
revoke execute on function public.shift_totals(uuid, uuid, timestamptz, timestamptz)
  from public, anon, authenticated;

-- Ауысым ашу. Шақырушы — дүкен иесі не оның белсенді сатушысы.
create or replace function public.shift_open(p_warehouse uuid, p_opening_cash numeric)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_uid   uuid := auth.uid();
  v_user  public.users%rowtype;
  v_owner uuid;
  v_id    uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  select * into v_user from public.users where id = v_uid;
  if not found or coalesce(v_user.blocked, false)
     or v_user.role not in ('admin', 'seller')
     or (v_user.role = 'seller'
         and (v_user.owner_id is null or v_user.join_status <> 'active')) then
    raise exception 'not_authorized';
  end if;
  v_owner := coalesce(v_user.owner_id, v_user.id);

  if p_opening_cash is null or p_opening_cash < 0 or p_opening_cash > 1e11 then
    raise exception 'invalid_amount';
  end if;
  if p_warehouse is not null and not exists (
       select 1 from public.warehouses w
        where w.id = p_warehouse and w.owner_uid = v_owner) then
    raise exception 'warehouse_not_found';
  end if;
  if exists (select 1 from public.cash_shifts
              where seller_id = v_uid and closed_at is null) then
    raise exception 'shift_already_open';
  end if;

  insert into public.cash_shifts(owner_uid, warehouse_id, seller_id, seller_name, opening_cash)
  values (v_owner, p_warehouse, v_uid, coalesce(v_user.name, ''), round(p_opening_cash, 2))
  returning id into v_id;
  return v_id;
end;
$$;
revoke execute on function public.shift_open(uuid, numeric) from public, anon;
grant execute on function public.shift_open(uuid, numeric) to authenticated;

-- Ашық ауысымның ағымдағы есебі (жаппай тұрып қарау).
create or replace function public.shift_preview(p_shift uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_s public.cash_shifts%rowtype;
  v_t record;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  select * into v_s from public.cash_shifts where id = p_shift;
  if not found or (v_s.seller_id <> auth.uid() and v_s.owner_uid <> auth.uid()) then
    raise exception 'shift_not_found';
  end if;
  select * into v_t from public.shift_totals(
    v_s.owner_uid, v_s.seller_id, v_s.opened_at, coalesce(v_s.closed_at, now()));
  return jsonb_build_object(
    'cash_sales', v_t.cash_sales,
    'other_sales', v_t.other_sales,
    'cash_expenses', v_t.cash_expenses,
    'expected_cash', v_s.opening_cash + v_t.cash_sales - v_t.cash_expenses);
end;
$$;
revoke execute on function public.shift_preview(uuid) from public, anon;
grant execute on function public.shift_preview(uuid) to authenticated;

-- Ауысымды жабу: күтілетін соманы сервер есептейді, санағанын сатушы береді.
-- Өз ауысымын сатушы жабады; иесі кез келген ауысымын жаба алады.
create or replace function public.shift_close(
  p_shift uuid, p_counted_cash numeric, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_s public.cash_shifts%rowtype;
  v_t record;
  v_expected numeric;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_counted_cash is null or p_counted_cash < 0 or p_counted_cash > 1e11 then
    raise exception 'invalid_amount';
  end if;
  select * into v_s from public.cash_shifts where id = p_shift for update;
  if not found or (v_s.seller_id <> auth.uid() and v_s.owner_uid <> auth.uid()) then
    raise exception 'shift_not_found';
  end if;
  if v_s.closed_at is not null then raise exception 'shift_already_closed'; end if;

  select * into v_t from public.shift_totals(
    v_s.owner_uid, v_s.seller_id, v_s.opened_at, now());
  v_expected := v_s.opening_cash + v_t.cash_sales - v_t.cash_expenses;

  update public.cash_shifts set
    closed_at = now(),
    cash_sales = v_t.cash_sales,
    other_sales = v_t.other_sales,
    cash_expenses = v_t.cash_expenses,
    expected_cash = v_expected,
    counted_cash = round(p_counted_cash, 2),
    note = left(coalesce(p_note, ''), 300)
  where id = p_shift;

  return jsonb_build_object(
    'expected_cash', v_expected,
    'counted_cash', round(p_counted_cash, 2),
    'diff', round(p_counted_cash, 2) - v_expected);
end;
$$;
revoke execute on function public.shift_close(uuid, numeric, text) from public, anon;
grant execute on function public.shift_close(uuid, numeric, text) to authenticated;
