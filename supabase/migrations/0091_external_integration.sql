-- ════════════════════════════════════════════════════════════════════════════
--  0091 · Сыртқы есеп жүйесімен байланыс (1С т.б.) + тауар импорты + штрих-код
-- ────────────────────────────────────────────────────────────────────────────
--  Мақсат: дүкен иесінің бұрыннан бар базасын (1С, Excel, кез келген есеп
--  жүйесі) Qoima қоймасымен жалғау. Екі бағыт:
--
--    Сыртқы жүйе → Qoima   тауар, баға, қалдық (integration_apply_items),
--                          сол жақта жасалған сатылым/қайтару
--                          (integration_record_sales).
--    Qoima → сыртқы жүйе   Qoima-да жасалған сатылым/қайтару оқиғалары
--                          (integration_events кезегі: pull + ack).
--
--  Сәйкестік кілті: products.external_id (сыртқы жүйедегі код) және
--  product_barcodes (штрих-код, размер бойынша болуы мүмкін).
--
--  ЕҢ МАҢЫЗДЫ ЕРЕЖЕ — қалдық жарысы. Сыртқы жүйе «қалдық = N» деп абсолют мән
--  жібереді, бірақ ол Qoima-да жаңа ғана болған сатылымды әлі көрмеген болуы
--  мүмкін. Сондықтан «set» режимінде мақсатты қалдықтан сыртқы жүйе әлі
--  РАСТАМАҒАН (acked_at is null) Qoima сатылымдары шегеріледі, қайтарулар
--  қосылады. Әйтпесе сатылған тауар қоймаға «қайта оралып», екі рет сатылар еді.
--
--  Қауіпсіздік (SECURITY_AUDIT_0065 ережелері):
--   • API кілтінің өзі сақталмайды — тек sha256 хэші. Кілт бір-ақ рет көрсетіледі.
--   • integration_keys / integration_events / integration_rate — RLS қосулы,
--     саясат ЖОҚ: клиент тікелей оқи да, жаза да алмайды, тек RPC арқылы.
--   • Әр SECURITY DEFINER функцияда авторизация тексерісі бар және соңында
--     PUBLIC-тен execute алынған.
--   • Қойма өзгерісі тек серверде, жол құлпымен (for update), бір транзакцияда.
--
--  Идемпотентті: қайта жүргізуге болады.
-- ════════════════════════════════════════════════════════════════════════════

-- ── 1) Бағандар ─────────────────────────────────────────────────────────────
alter table public.products
  add column if not exists external_id        text not null default '',
  add column if not exists external_source    text not null default '',
  add column if not exists external_synced_at timestamptz;

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'products_external_id_len') then
    alter table public.products add constraint products_external_id_len
      check (char_length(external_id) <= 100 and char_length(external_source) <= 20);
  end if;
end $$;

-- Бір дүкенде бір сыртқы код — бір тауар.
create unique index if not exists products_owner_external_uidx
  on public.products(owner_uid, external_id) where external_id <> '';

alter table public.warehouses
  add column if not exists external_id text not null default '';
create unique index if not exists warehouses_owner_external_uidx
  on public.warehouses(owner_uid, external_id) where external_id <> '';

-- source: '' = Qoima-ның өзінде жасалған; '1c' т.б. = сырттан келген.
-- external_doc_id: сыртқы құжат кілті — бір құжат екі рет жазылмауы үшін.
alter table public.sales_history
  add column if not exists source          text not null default '',
  add column if not exists external_doc_id text not null default '';
create unique index if not exists sales_owner_external_doc_uidx
  on public.sales_history(owner_uid, external_doc_id) where external_doc_id <> '';

-- ── 2) Штрих-кодтар ─────────────────────────────────────────────────────────
-- size = '' → код бүкіл тауарға; әйтпесе нақты размерге (1С «характеристика»).
create table if not exists public.product_barcodes (
  owner_uid  uuid not null references auth.users(id) on delete cascade,
  barcode    text not null,
  product_id uuid not null references public.products(id) on delete cascade,
  size       text not null default '',
  created_at timestamptz not null default now(),
  primary key (owner_uid, barcode),
  constraint product_barcodes_format
    check (barcode ~ '^[0-9A-Za-z._-]{3,64}$' and char_length(size) <= 20)
);
create index if not exists product_barcodes_product_idx
  on public.product_barcodes(product_id);

alter table public.product_barcodes enable row level security;
-- Иесі мен оның сатушылары (кассада сканерлейді) — тек өз дүкенінің кодтары.
drop policy if exists product_barcodes_rw on public.product_barcodes;
create policy product_barcodes_rw on public.product_barcodes
  for all
  using (owner_uid = public.app_owner_uid())
  with check (
    owner_uid = public.app_owner_uid()
    and exists (select 1 from public.products p
                 where p.id = product_id and p.owner_uid = public.app_owner_uid())
  );
revoke all on table public.product_barcodes from anon;

-- ── 3) Интеграция кестелері ─────────────────────────────────────────────────
create table if not exists public.integration_keys (
  id           uuid primary key default gen_random_uuid(),
  owner_uid    uuid not null references auth.users(id) on delete cascade,
  name         text not null default '',
  key_prefix   text not null,
  key_hash     text not null unique,
  created_at   timestamptz not null default now(),
  last_used_at timestamptz,
  revoked_at   timestamptz
);
create index if not exists integration_keys_owner_idx
  on public.integration_keys(owner_uid) where revoked_at is null;
alter table public.integration_keys enable row level security;
revoke all on table public.integration_keys from anon, authenticated;

-- Минутына сұраныс санауышы (кілт бойынша дроссель).
create table if not exists public.integration_rate (
  key_id       uuid primary key references public.integration_keys(id) on delete cascade,
  window_start timestamptz not null default now(),
  hits         integer not null default 0
);
alter table public.integration_rate enable row level security;
revoke all on table public.integration_rate from anon, authenticated;

-- Иесінің әдепкі баптаулары: API арқылы жаңа тауар келгенде қайда, қалай жазылады.
create table if not exists public.integration_settings (
  owner_uid            uuid primary key references auth.users(id) on delete cascade,
  default_warehouse_id uuid references public.warehouses(id) on delete set null,
  default_category_key text not null default '',
  default_category     text not null default '',
  show_on_storefront   boolean not null default false,
  updated_at           timestamptz not null default now(),
  constraint integration_settings_len
    check (char_length(default_category_key) <= 30 and char_length(default_category) <= 60)
);
alter table public.integration_settings enable row level security;
-- Тек дүкен ИЕСІ (сатушы емес): жол кілті — иенің өз uid-і.
drop policy if exists integration_settings_rw on public.integration_settings;
create policy integration_settings_rw on public.integration_settings
  for all
  using (owner_uid = auth.uid())
  with check (
    owner_uid = auth.uid()
    and (default_warehouse_id is null or exists (
          select 1 from public.warehouses w
           where w.id = default_warehouse_id and w.owner_uid = auth.uid()))
  );
revoke all on table public.integration_settings from anon;

-- Qoima → сыртқы жүйе оқиғалар кезегі (outbox).
create table if not exists public.integration_events (
  seq        bigint generated always as identity primary key,
  owner_uid  uuid not null references auth.users(id) on delete cascade,
  kind       text not null check (kind in ('sale', 'return')),
  sale_id    uuid,
  payload    jsonb not null,
  created_at timestamptz not null default now(),
  acked_at   timestamptz
);
create index if not exists integration_events_owner_seq_idx
  on public.integration_events(owner_uid, seq);
create index if not exists integration_events_pending_idx
  on public.integration_events(owner_uid) where acked_at is null;
alter table public.integration_events enable row level security;
revoke all on table public.integration_events from anon, authenticated;

-- Синхрондау журналы (иесі қосымшадан көреді).
create table if not exists public.integration_log (
  id         bigint generated always as identity primary key,
  owner_uid  uuid not null references auth.users(id) on delete cascade,
  source     text not null default '',
  kind       text not null default '',      -- items | sales | ack
  total      integer not null default 0,
  created    integer not null default 0,
  updated    integer not null default 0,
  failed     integer not null default 0,
  note       text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists integration_log_owner_idx
  on public.integration_log(owner_uid, created_at desc);
alter table public.integration_log enable row level security;
drop policy if exists integration_log_read on public.integration_log;
create policy integration_log_read on public.integration_log
  for select using (owner_uid = auth.uid());
revoke all on table public.integration_log from anon;
revoke insert, update, delete on table public.integration_log from authenticated;

-- ── 4) Ішкі көмекшілер (тек definer функциялар ішінен шақырылады) ───────────

-- Шақырушы: service_role (edge функция) НЕ осы дүкеннің бұғатталмаған иесі.
create or replace function public.intg_assert_caller(p_owner uuid, p_service_only boolean)
returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if coalesce(auth.role(), '') = 'service_role' then
    return;
  end if;
  if p_service_only then
    raise exception 'not_authorized';
  end if;
  if auth.uid() is null or auth.uid() <> p_owner or not exists (
       select 1 from public.users u
        where u.id = auth.uid() and u.role = 'admin'
          and coalesce(u.blocked, false) = false) then
    raise exception 'not_authorized';
  end if;
end;
$$;
revoke execute on function public.intg_assert_caller(uuid, boolean) from public, anon, authenticated;

-- Жолдағы қойманы табады: warehouse_id → warehouse_external_id → әдепкі.
create or replace function public.intg_resolve_warehouse(
  p_owner uuid, p_item jsonb, p_default uuid)
returns uuid
language plpgsql stable set search_path = public as $$
declare v_wh uuid; v_ext text;
begin
  if coalesce(p_item ->> 'warehouse_id', '') <> '' then
    select id into v_wh from public.warehouses
     where id = (p_item ->> 'warehouse_id')::uuid and owner_uid = p_owner;
    if v_wh is null then raise exception 'warehouse_not_found'; end if;
    return v_wh;
  end if;
  v_ext := trim(coalesce(p_item ->> 'warehouse_external_id', ''));
  if v_ext <> '' then
    select id into v_wh from public.warehouses
     where owner_uid = p_owner and external_id = v_ext;
    if v_wh is null then raise exception 'warehouse_not_mapped:%', left(v_ext, 60); end if;
    return v_wh;
  end if;
  if p_default is null then raise exception 'warehouse_not_found'; end if;
  return p_default;
end;
$$;
revoke execute on function public.intg_resolve_warehouse(uuid, jsonb, uuid) from public, anon, authenticated;

-- Иенің әдепкі қоймасы: баптау → негізгі қойма → ең ескісі.
create or replace function public.intg_default_warehouse(p_owner uuid, p_hint text)
returns uuid
language plpgsql stable set search_path = public as $$
declare v_wh uuid;
begin
  if coalesce(p_hint, '') <> '' then
    select id into v_wh from public.warehouses
     where id = p_hint::uuid and owner_uid = p_owner;
    if v_wh is null then raise exception 'warehouse_not_found'; end if;
    return v_wh;
  end if;
  select w.id into v_wh
    from public.integration_settings s
    join public.warehouses w on w.id = s.default_warehouse_id and w.owner_uid = p_owner
   where s.owner_uid = p_owner;
  if v_wh is not null then return v_wh; end if;
  select id into v_wh from public.warehouses
   where owner_uid = p_owner order by is_main desc, created_at asc limit 1;
  return v_wh;
end;
$$;
revoke execute on function public.intg_default_warehouse(uuid, text) from public, anon, authenticated;

-- ── 5) API кілттері ─────────────────────────────────────────────────────────

-- Жаңа кілт. Толық мәні ТЕК осы жауапта қайтады — базада хэші ғана қалады.
create or replace function public.integration_key_create(p_name text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_key text;
  v_id  uuid;
begin
  perform public.intg_assert_caller(v_uid, false);
  if (select count(*) from public.integration_keys
       where owner_uid = v_uid and revoked_at is null) >= 5 then
    raise exception 'too_many_keys';
  end if;
  -- 244 бит кездейсоқтық (екі uuid v4), pgcrypto-ға тәуелсіз.
  v_key := 'qmk_' || replace(gen_random_uuid()::text, '-', '')
                  || replace(gen_random_uuid()::text, '-', '');
  insert into public.integration_keys(owner_uid, name, key_prefix, key_hash)
  values (v_uid, left(trim(coalesce(p_name, '')), 60), left(v_key, 12),
          encode(sha256(convert_to(v_key, 'UTF8')), 'hex'))
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'key', v_key, 'key_prefix', left(v_key, 12));
end;
$$;
revoke execute on function public.integration_key_create(text) from public, anon;
grant execute on function public.integration_key_create(text) to authenticated;

create or replace function public.integration_key_list()
returns table (id uuid, name text, key_prefix text, created_at timestamptz,
               last_used_at timestamptz, revoked_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.intg_assert_caller(auth.uid(), false);
  return query
    select k.id, k.name, k.key_prefix, k.created_at, k.last_used_at, k.revoked_at
      from public.integration_keys k
     where k.owner_uid = auth.uid()
     order by k.created_at desc;
end;
$$;
revoke execute on function public.integration_key_list() from public, anon;
grant execute on function public.integration_key_list() to authenticated;

create or replace function public.integration_key_revoke(p_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.intg_assert_caller(auth.uid(), false);
  update public.integration_keys
     set revoked_at = now()
   where id = p_id and owner_uid = auth.uid() and revoked_at is null;
end;
$$;
revoke execute on function public.integration_key_revoke(uuid) from public, anon;
grant execute on function public.integration_key_revoke(uuid) to authenticated;

-- Edge функция: кілт хэші → иесі. Жарамсыз/бұғатталған → null.
-- Минутына 120 сұраныстан асса 'rate_limited'.
create or replace function public.integration_resolve_key(p_hash text)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_key  public.integration_keys%rowtype;
  v_hits integer;
begin
  perform public.intg_assert_caller(null, true);
  select * into v_key from public.integration_keys
   where key_hash = p_hash and revoked_at is null;
  if not found then return null; end if;
  if not exists (select 1 from public.users u
                  where u.id = v_key.owner_uid and u.role = 'admin'
                    and coalesce(u.blocked, false) = false) then
    return null;
  end if;

  insert into public.integration_rate as r (key_id, window_start, hits)
  values (v_key.id, now(), 1)
  on conflict (key_id) do update
     set hits = case when r.window_start < now() - interval '1 minute'
                     then 1 else r.hits + 1 end,
         window_start = case when r.window_start < now() - interval '1 minute'
                             then now() else r.window_start end
  returning hits into v_hits;
  if v_hits > 120 then raise exception 'rate_limited'; end if;

  update public.integration_keys set last_used_at = now() where id = v_key.id;
  return v_key.owner_uid;
end;
$$;
revoke execute on function public.integration_resolve_key(text) from public, anon, authenticated;
grant execute on function public.integration_resolve_key(text) to service_role;

-- ── 6) Тауар/баға/қалдық қабылдау ───────────────────────────────────────────
-- p_items — массив (≤500). Бір жолдың түрі:
--   { "external_id": "00-000123",        сыртқы код (ұсынылады)
--     "name": "Кроссовки Nike Air",      жаңа тауарға міндетті
--     "brand": "", "type": "", "material": "", "color": "", "country": "",
--     "season": "", "description": "", "articul": "",
--     "category_key": "shoes", "category": "Мужчинам",
--     "barcode": "4601234567890",        бүкіл тауарға
--     "barcodes": {"42": "460..."},      размер бойынша
--     "price": 25000, "cost": 15000,
--     "warehouse_id": "<uuid>" | "warehouse_external_id": "000001",
--     "sizes": {"41": 2, "42": 0},       размер → саны
--     "quantity": 5 }                    размерсіз тауар («Один размер»)
--
-- p_opts:
--   create_missing (true)     табылмаған тауарды жаңадан ашу
--   update_info (true)        бар тауардың атын/брендін/түсін жаңарту
--   update_price (true)       сату бағасын жаңарту
--   update_cost (true)        өзіндік құнды жаңарту
--   update_stock (true)       қалдықты жаңарту
--   stock_mode ('set'|'add')  set — абсолют қалдық; add — кіріс (жаңа партия)
--   zero_missing_sizes (false) жолда аталмаған размерлерді нөлге түсіру
--   adjust_pending            расталмаған Qoima сатылымдарын есепке алу
--                             (әдепкі: service_role үшін true)
--   match_name (false)        кодсыз файл үшін: аты+түсі бойынша сәйкестендіру
--   default_warehouse_id, default_category_key, default_category,
--   show_on_storefront        әдепкілер (болмаса integration_settings-тен)
create or replace function public.integration_apply_items(
  p_owner  uuid,
  p_items  jsonb,
  p_source text default 'api',
  p_opts   jsonb default '{}'::jsonb)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  c_one_size constant text := 'Один размер';
  v_service  boolean := coalesce(auth.role(), '') = 'service_role';
  v_source   text := left(coalesce(nullif(trim(p_source), ''), 'api'), 20);
  v_opts     jsonb := coalesce(p_opts, '{}'::jsonb);
  o_create   boolean;
  o_info     boolean;
  o_price    boolean;
  o_cost     boolean;
  o_stock    boolean;
  o_mode     text;
  o_zero     boolean;
  o_pending  boolean;
  o_name     boolean;
  o_show     boolean;
  o_cat_key  text;
  o_cat      text;
  v_set      public.integration_settings%rowtype;
  v_def_wh   uuid;
  v_pending  jsonb := '{}'::jsonb;

  v_item     jsonb;
  v_idx      bigint;
  v_ext      text;
  v_name     text;
  v_color    text;
  v_bar      text;
  v_art      text;
  v_pid      uuid;
  v_is_new   boolean;
  v_wh       uuid;
  v_price    numeric;
  v_cost     numeric;
  v_sizes    jsonb;
  v_batch    uuid;
  v_new_b    boolean;
  v_had_b    boolean;
  v_k        text;
  v_v        text;
  v_key      text;
  v_target   integer;
  v_cur      integer;
  v_delta    integer;
  v_need     integer;
  v_take     integer;
  v_pairs    integer;
  r          record;

  v_created  integer := 0;
  v_updated  integer := 0;
  v_skipped  integer := 0;
  v_errors   jsonb := '[]'::jsonb;
  v_warn     jsonb := '[]'::jsonb;
  v_out      jsonb := '[]'::jsonb;
begin
  perform public.intg_assert_caller(p_owner, false);

  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'invalid_items';
  end if;
  if jsonb_array_length(p_items) > 500 then
    raise exception 'too_many_items';
  end if;

  -- Бір дүкеннің синхрондаулары кезекпен жүреді (жарыс болмасын).
  perform pg_advisory_xact_lock(hashtextextended('qoima_intg:' || p_owner::text, 0));

  select * into v_set from public.integration_settings where owner_uid = p_owner;

  o_create  := coalesce((v_opts ->> 'create_missing')::boolean, true);
  o_info    := coalesce((v_opts ->> 'update_info')::boolean, true);
  o_price   := coalesce((v_opts ->> 'update_price')::boolean, true);
  o_cost    := coalesce((v_opts ->> 'update_cost')::boolean, true);
  o_stock   := coalesce((v_opts ->> 'update_stock')::boolean, true);
  o_mode    := coalesce(nullif(v_opts ->> 'stock_mode', ''), 'set');
  o_zero    := coalesce((v_opts ->> 'zero_missing_sizes')::boolean, false);
  o_pending := coalesce((v_opts ->> 'adjust_pending')::boolean, v_service);
  o_name    := coalesce((v_opts ->> 'match_name')::boolean, false);
  o_show    := coalesce((v_opts ->> 'show_on_storefront')::boolean,
                        v_set.show_on_storefront, false);
  o_cat_key := coalesce(nullif(v_opts ->> 'default_category_key', ''),
                        nullif(v_set.default_category_key, ''), '');
  o_cat     := coalesce(nullif(v_opts ->> 'default_category', ''),
                        nullif(v_set.default_category, ''), '');
  if o_mode not in ('set', 'add') then
    raise exception 'invalid_stock_mode';
  end if;

  v_def_wh := public.intg_default_warehouse(p_owner, v_opts ->> 'default_warehouse_id');

  -- Сыртқы жүйе әлі растамаған Qoima оқиғалары: "тауар|қойма|размер" → сатылған
  -- саны (қайтару — теріс). Бір рет есептеледі.
  if o_pending and o_mode = 'set' then
    select coalesce(jsonb_object_agg(s.k, s.q), '{}'::jsonb) into v_pending
      from (
        select (it ->> 'product_id') || '|' || coalesce(it ->> 'warehouse_id', '')
                 || '|' || coalesce(it ->> 'size', '') as k,
               sum(case when e.kind = 'sale' then 1 else -1 end
                   * coalesce((it ->> 'quantity')::int, 0)) as q
          from public.integration_events e,
               jsonb_array_elements(e.payload -> 'items') it
         where e.owner_uid = p_owner and e.acked_at is null
         group by 1
      ) s;
  end if;

  for v_item, v_idx in
    select t.value, t.ordinality from jsonb_array_elements(p_items) with ordinality t
  loop
    begin
      v_ext   := left(trim(coalesce(v_item ->> 'external_id', '')), 100);
      v_name  := left(trim(coalesce(v_item ->> 'name', '')), 200);
      v_color := left(trim(coalesce(v_item ->> 'color', '')), 60);
      v_bar   := trim(coalesce(v_item ->> 'barcode', ''));
      v_art   := left(trim(coalesce(v_item ->> 'articul', '')), 60);
      v_price := nullif(v_item ->> 'price', '')::numeric;
      v_cost  := nullif(v_item ->> 'cost', '')::numeric;
      if v_price is not null and (v_price < 0 or v_price > 1e10) then
        raise exception 'invalid_price';
      end if;
      if v_cost is not null and (v_cost < 0 or v_cost > 1e10) then
        raise exception 'invalid_cost';
      end if;

      -- ── Тауарды табу: сыртқы код → штрих-код → артикул → (аты+түсі) ──
      v_pid := null; v_is_new := false;
      if v_ext <> '' then
        select id into v_pid from public.products
         where owner_uid = p_owner and external_id = v_ext;
      end if;
      if v_pid is null and v_bar <> '' then
        select product_id into v_pid from public.product_barcodes
         where owner_uid = p_owner and barcode = v_bar;
      end if;
      if v_pid is null and v_art <> '' then
        select id into v_pid from public.products
         where owner_uid = p_owner and articul = v_art
         order by created_at limit 1;
      end if;
      if v_pid is null and o_name and v_name <> '' then
        select id into v_pid from public.products
         where owner_uid = p_owner
           and lower(trim(name)) = lower(v_name)
           and lower(trim(coalesce(color, ''))) = lower(v_color)
         order by created_at limit 1;
      end if;

      if v_pid is null then
        if not o_create then
          v_skipped := v_skipped + 1;
          v_out := v_out || jsonb_build_object(
            'index', v_idx - 1, 'external_id', v_ext, 'status', 'not_found');
          continue;
        end if;
        if v_name = '' then raise exception 'name_required'; end if;
        insert into public.products (
          owner_uid, name, brand, type, material, category, category_key, color,
          description, country, season, articul, external_id, external_source,
          external_synced_at, storefront_hidden, status)
        values (
          p_owner, v_name,
          left(trim(coalesce(v_item ->> 'brand', '')), 80),
          left(trim(coalesce(v_item ->> 'type', '')), 80),
          left(trim(coalesce(v_item ->> 'material', '')), 80),
          left(coalesce(nullif(trim(v_item ->> 'category'), ''), o_cat), 60),
          left(coalesce(nullif(trim(v_item ->> 'category_key'), ''), o_cat_key), 30),
          v_color,
          left(coalesce(v_item ->> 'description', ''), 2000),
          left(trim(coalesce(v_item ->> 'country', '')), 60),
          left(trim(coalesce(v_item ->> 'season', '')), 60),
          v_art, v_ext, case when v_ext <> '' then v_source else '' end,
          now(), not o_show, 'Продано')
        returning id into v_pid;
        v_is_new := true;
      else
        -- Бар тауар: код байланбаған болса — байлаймыз; ақпаратты жаңартамыз.
        update public.products p set
          external_id = case when p.external_id = '' and v_ext <> '' then v_ext
                             else p.external_id end,
          external_source = case when p.external_id = '' and v_ext <> '' then v_source
                                 else p.external_source end,
          external_synced_at = now(),
          name  = case when o_info and v_name <> '' then v_name else p.name end,
          brand = case when o_info and coalesce(trim(v_item ->> 'brand'), '') <> ''
                       then left(trim(v_item ->> 'brand'), 80) else p.brand end,
          color = case when o_info and v_color <> '' then v_color else p.color end
        where p.id = v_pid;
      end if;

      -- ── Штрих-кодтар ──
      if v_bar <> '' then
        insert into public.product_barcodes(owner_uid, barcode, product_id, size)
        values (p_owner, v_bar, v_pid, '')
        on conflict (owner_uid, barcode) do update
          set product_id = excluded.product_id, size = excluded.size;
      end if;
      if jsonb_typeof(v_item -> 'barcodes') = 'object' then
        for v_k, v_v in select key, value from jsonb_each_text(v_item -> 'barcodes') loop
          if trim(coalesce(v_v, '')) <> '' then
            insert into public.product_barcodes(owner_uid, barcode, product_id, size)
            values (p_owner, trim(v_v), v_pid, left(trim(v_k), 20))
            on conflict (owner_uid, barcode) do update
              set product_id = excluded.product_id, size = excluded.size;
          end if;
        end loop;
      end if;

      -- ── Баға (тауардың барлық партиясына) ──
      if o_price and v_price is not null and v_price > 0 then
        update public.batches set selling_price = v_price
         where product_id = v_pid and owner_uid = p_owner
           and selling_price is distinct from v_price;
      end if;

      -- ── Қалдық ──
      v_sizes := case
        when jsonb_typeof(v_item -> 'sizes') = 'object' then v_item -> 'sizes'
        when coalesce(v_item ->> 'quantity', '') <> ''
          then jsonb_build_object(c_one_size, (v_item ->> 'quantity')::numeric)
        else null end;

      if o_stock and v_sizes is not null then
        v_wh := public.intg_resolve_warehouse(p_owner, v_item, v_def_wh);
        -- Осы тауардың осы қоймадағы партияларын құлыптаймыз.
        perform 1 from public.batches
          where product_id = v_pid and warehouse_id = v_wh for update;
        v_had_b := found;
        v_batch := null; v_new_b := false; v_pairs := 0;

        -- Размер кілттерін тазалап, қайталанғандарын қосамыз.
        select coalesce(jsonb_object_agg(s.k, s.q), '{}'::jsonb) into v_sizes
          from (
            select coalesce(nullif(left(trim(key), 20), ''), c_one_size) as k,
                   sum(greatest(least(round(value::numeric), 1000000), 0))::int as q
              from jsonb_each_text(v_sizes) group by 1
          ) s;

        if o_zero and o_mode = 'set' then
          -- Жолда аталмаған, бірақ қоймада бар размерлер → 0.
          for v_k in
            select distinct s.key from public.batches b, jsonb_each_text(b.sizes_quantity) s
             where b.product_id = v_pid and b.warehouse_id = v_wh
          loop
            if not (v_sizes ? v_k) then
              v_sizes := v_sizes || jsonb_build_object(v_k, 0);
            end if;
          end loop;
        end if;

        for v_k, v_target in
          select key, value::int from jsonb_each_text(v_sizes)
        loop
          if o_mode = 'add' then
            v_delta := v_target;
          else
            v_key := v_pid::text || '|' || v_wh::text || '|' || v_k;
            v_target := greatest(v_target - coalesce((v_pending ->> v_key)::int, 0), 0);
            select coalesce(sum(coalesce((sizes_quantity ->> v_k)::int, 0)), 0)::int
              into v_cur from public.batches
             where product_id = v_pid and warehouse_id = v_wh;
            v_delta := v_target - v_cur;
          end if;

          if v_delta > 0 then
            if v_batch is null then
              if o_mode = 'set' then
                select id into v_batch from public.batches
                 where product_id = v_pid and warehouse_id = v_wh
                 order by date_arrived desc, created_at desc limit 1;
              end if;
              if v_batch is null then
                -- Жаңа партия. Баға/құн берілмесе — тауардың соңғы белгілісі.
                insert into public.batches (
                  product_id, owner_uid, warehouse_id, date_arrived,
                  selling_price, sizes_quantity)
                values (
                  v_pid, p_owner, v_wh, now(),
                  coalesce(nullif(v_price, 0),
                    (select b.selling_price from public.batches b
                      where b.product_id = v_pid
                      order by b.date_arrived desc, b.created_at desc limit 1), 0),
                  '{}'::jsonb)
                returning id into v_batch;
                insert into public.batch_costs(batch_id, owner_uid, product_id, purchase_price)
                values (v_batch, p_owner, v_pid,
                  coalesce(nullif(v_cost, 0),
                    (select c.purchase_price from public.batch_costs c
                       join public.batches b on b.id = c.batch_id
                      where c.product_id = v_pid and c.batch_id <> v_batch
                      order by b.date_arrived desc, b.created_at desc limit 1), 0));
                v_new_b := true;
              end if;
            end if;
            update public.batches
               set sizes_quantity = jsonb_set(sizes_quantity, array[v_k],
                     to_jsonb(coalesce((sizes_quantity ->> v_k)::int, 0) + v_delta))
             where id = v_batch;
            v_pairs := v_pairs + v_delta;
          elsif v_delta < 0 then
            -- Ескі партиядан бастап аламыз; брондалған даналарға тимейміз.
            v_need := -v_delta;
            for r in
              select id, coalesce((sizes_quantity ->> v_k)::int, 0) as q,
                     coalesce((reserved_sizes ->> v_k)::int, 0) as rs
                from public.batches
               where product_id = v_pid and warehouse_id = v_wh
               order by date_arrived asc, created_at asc
            loop
              exit when v_need <= 0;
              v_take := least(v_need, greatest(r.q - r.rs, 0));
              if v_take > 0 then
                update public.batches
                   set sizes_quantity = jsonb_set(sizes_quantity, array[v_k],
                         to_jsonb(r.q - v_take))
                 where id = r.id;
                v_need := v_need - v_take;
                v_pairs := v_pairs - v_take;
              end if;
            end loop;
            if v_need > 0 and jsonb_array_length(v_warn) < 50 then
              v_warn := v_warn || jsonb_build_object(
                'index', v_idx - 1, 'external_id', v_ext, 'size', v_k,
                'warning', 'reserved', 'kept', v_need);
            end if;
          end if;
        end loop;

        if v_new_b then
          -- «Түскен саны» аналитикасы үшін бастапқы мөлшер.
          update public.batches set sizes_initial = sizes_quantity where id = v_batch;
        end if;
        if o_cost and v_cost is not null and v_cost > 0 and not v_new_b then
          update public.batch_costs c set purchase_price = v_cost
           where c.batch_id = (
             select b.id from public.batches b
              where b.product_id = v_pid and b.warehouse_id = v_wh
              order by b.date_arrived desc, b.created_at desc limit 1);
        end if;
        if v_pairs <> 0 or (v_new_b and not v_had_b) then
          update public.warehouses
             set total_pairs = greatest(total_pairs + v_pairs, 0),
                 total_products = total_products
                   + case when v_new_b and not v_had_b then 1 else 0 end
           where id = v_wh;
        end if;
      end if;

      perform public.recompute_product_status(v_pid);

      if v_is_new then v_created := v_created + 1; else v_updated := v_updated + 1; end if;
      v_out := v_out || jsonb_build_object(
        'index', v_idx - 1, 'external_id', v_ext, 'product_id', v_pid,
        'status', case when v_is_new then 'created' else 'updated' end);
    exception when others then
      -- Бір жолдың қатесі қалғанын тоқтатпайды (ішкі транзакция кері қайтады).
      if jsonb_array_length(v_errors) < 100 then
        v_errors := v_errors || jsonb_build_object(
          'index', v_idx - 1,
          'external_id', left(coalesce(v_item ->> 'external_id', ''), 100),
          'name', left(coalesce(v_item ->> 'name', ''), 80),
          'error', left(sqlerrm, 200));
      end if;
    end;
  end loop;

  insert into public.integration_log(owner_uid, source, kind, total, created, updated, failed)
  values (p_owner, v_source, 'items', jsonb_array_length(p_items),
          v_created, v_updated,
          jsonb_array_length(p_items) - v_created - v_updated - v_skipped);

  return jsonb_build_object(
    'ok', true,
    'total', jsonb_array_length(p_items),
    'created', v_created, 'updated', v_updated, 'skipped', v_skipped,
    'failed', jsonb_array_length(p_items) - v_created - v_updated - v_skipped,
    'errors', v_errors, 'warnings', v_warn, 'items', v_out);
end;
$$;
revoke execute on function public.integration_apply_items(uuid, jsonb, text, jsonb) from public, anon;
grant execute on function public.integration_apply_items(uuid, jsonb, text, jsonb) to authenticated, service_role;

-- ── 7) Сыртқы жүйеде жасалған сатылым/қайтару ───────────────────────────────
-- p_sales — массив (≤500). Жол:
--   { "doc_id": "ЧЕК-000123",   міндетті: сыртқы құжат нөмірі/идентификаторы
--     "line": 1,                құжаттағы жол нөмірі (әдепкі 1)
--     "type": "sale"|"return",
--     "date": "2026-11-10T12:30:00+05:00",
--     "external_id": "...", не "barcode": "...", не "product_id": "<uuid>",
--     "size": "42", "quantity": 1,
--     "total": 25000  (жолдың сомасы) не "price": 25000 (бір дана бағасы),
--     "warehouse_id" | "warehouse_external_id",
--     "payment_method": "cash", "seller_name": "Айгүл" }
-- Қайталанған (doc_id+line) жол екінші рет жазылмайды — қайта жіберу қауіпсіз.
create or replace function public.integration_record_sales(
  p_owner  uuid,
  p_sales  jsonb,
  p_source text default '1c')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  c_one_size constant text := 'Один размер';
  v_source text := left(coalesce(nullif(trim(p_source), ''), '1c'), 20);
  v_def_wh uuid;
  v_s      jsonb;
  v_idx    bigint;
  v_doc    text;
  v_key    text;
  v_type   text;
  v_pid    uuid;
  v_bsize  text;
  v_size   text;
  v_qty    integer;
  v_total  numeric;
  v_wh     uuid;
  v_batch  uuid;
  v_first  uuid;
  v_need   integer;
  v_take   integer;
  v_done   integer;
  v_name   text;
  v_date   timestamptz;
  r        record;
  v_ok     integer := 0;
  v_dup    integer := 0;
  v_errors jsonb := '[]'::jsonb;
  v_warn   jsonb := '[]'::jsonb;
begin
  perform public.intg_assert_caller(p_owner, true);
  if p_sales is null or jsonb_typeof(p_sales) <> 'array' then
    raise exception 'invalid_sales';
  end if;
  if jsonb_array_length(p_sales) > 500 then
    raise exception 'too_many_items';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('qoima_intg:' || p_owner::text, 0));
  v_def_wh := public.intg_default_warehouse(p_owner, null);

  for v_s, v_idx in
    select t.value, t.ordinality from jsonb_array_elements(p_sales) with ordinality t
  loop
    begin
      v_doc := left(trim(coalesce(v_s ->> 'doc_id', '')), 100);
      if v_doc = '' then raise exception 'doc_id_required'; end if;
      v_key := v_source || ':' || v_doc || '#' || left(coalesce(nullif(v_s ->> 'line', ''), '1'), 10);
      if exists (select 1 from public.sales_history
                  where owner_uid = p_owner and external_doc_id = v_key) then
        v_dup := v_dup + 1;
        continue;
      end if;

      v_type := coalesce(nullif(v_s ->> 'type', ''), 'sale');
      if v_type not in ('sale', 'return') then raise exception 'invalid_type'; end if;
      v_qty := round((v_s ->> 'quantity')::numeric)::int;
      if v_qty is null or v_qty <= 0 or v_qty > 100000 then
        raise exception 'invalid_quantity';
      end if;

      -- Тауар: Qoima id → сыртқы код → штрих-код (штрих-код размерді де береді).
      v_pid := null; v_bsize := '';
      if coalesce(v_s ->> 'product_id', '') <> '' then
        select id into v_pid from public.products
         where id = (v_s ->> 'product_id')::uuid and owner_uid = p_owner;
      end if;
      if v_pid is null and coalesce(trim(v_s ->> 'external_id'), '') <> '' then
        select id into v_pid from public.products
         where owner_uid = p_owner and external_id = trim(v_s ->> 'external_id');
      end if;
      if v_pid is null and coalesce(trim(v_s ->> 'barcode'), '') <> '' then
        select product_id, size into v_pid, v_bsize from public.product_barcodes
         where owner_uid = p_owner and barcode = trim(v_s ->> 'barcode');
      end if;
      if v_pid is null then raise exception 'product_not_found'; end if;

      v_size := coalesce(nullif(left(trim(v_s ->> 'size'), 20), ''),
                         nullif(v_bsize, ''), c_one_size);
      v_total := coalesce(nullif(v_s ->> 'total', '')::numeric,
                          nullif(v_s ->> 'price', '')::numeric * v_qty, 0);
      if v_total < 0 or v_total > 1e11 then raise exception 'invalid_total'; end if;
      v_date := least(coalesce(nullif(v_s ->> 'date', '')::timestamptz, now()),
                      now() + interval '1 day');
      v_wh := public.intg_resolve_warehouse(p_owner, v_s, v_def_wh);
      select name into v_name from public.products where id = v_pid;

      perform 1 from public.batches
        where product_id = v_pid and warehouse_id = v_wh for update;
      v_first := null; v_done := 0;

      if v_type = 'sale' then
        v_need := v_qty;
        for r in
          select id, coalesce((sizes_quantity ->> v_size)::int, 0) as q,
                 coalesce((reserved_sizes ->> v_size)::int, 0) as rs
            from public.batches
           where product_id = v_pid and warehouse_id = v_wh
           order by date_arrived asc, created_at asc
        loop
          exit when v_need <= 0;
          v_take := least(v_need, greatest(r.q - r.rs, 0));
          if v_take > 0 then
            update public.batches
               set sizes_quantity = jsonb_set(sizes_quantity, array[v_size],
                     to_jsonb(r.q - v_take))
             where id = r.id;
            v_need := v_need - v_take;
            v_done := v_done + v_take;
            v_first := coalesce(v_first, r.id);
          end if;
        end loop;
        -- Сыртқы жүйеде сатылым БОЛЫП ҚОЙҒАН: қалдық жетпесе де жазамыз,
        -- бірақ теріске түсірмейміз — ескерту қайтарамыз.
        if v_need > 0 and jsonb_array_length(v_warn) < 50 then
          v_warn := v_warn || jsonb_build_object(
            'index', v_idx - 1, 'doc_id', v_doc, 'warning', 'stock_short',
            'missing', v_need);
        end if;
        if v_done > 0 then
          update public.warehouses
             set total_pairs = greatest(total_pairs - v_done, 0) where id = v_wh;
        end if;
      else
        select id into v_batch from public.batches
         where product_id = v_pid and warehouse_id = v_wh
         order by date_arrived desc, created_at desc limit 1;
        if v_batch is null then
          insert into public.batches (
            product_id, owner_uid, warehouse_id, date_arrived, selling_price, sizes_quantity)
          values (v_pid, p_owner, v_wh, now(),
            coalesce((select b.selling_price from public.batches b
                       where b.product_id = v_pid
                       order by b.date_arrived desc limit 1), v_total / v_qty),
            '{}'::jsonb)
          returning id into v_batch;
          insert into public.batch_costs(batch_id, owner_uid, product_id, purchase_price)
          values (v_batch, p_owner, v_pid, 0);
          update public.warehouses
             set total_products = total_products + 1 where id = v_wh;
        end if;
        update public.batches
           set sizes_quantity = jsonb_set(sizes_quantity, array[v_size],
                 to_jsonb(coalesce((sizes_quantity ->> v_size)::int, 0) + v_qty))
         where id = v_batch;
        update public.warehouses set total_pairs = total_pairs + v_qty where id = v_wh;
        v_first := v_batch;
      end if;

      insert into public.sales_history (
        owner_uid, product_id, batch_id, product_name, sale_date, sizes_sold,
        selected_size, quantity, base_price, total_price, purchase_price,
        seller_id, seller_name, warehouse_id, is_online, payment_method,
        receipt_number, type, source, external_doc_id)
      values (
        p_owner, v_pid, v_first, coalesce(v_name, ''), v_date,
        jsonb_build_object(v_size, v_qty), v_size, v_qty,
        case when v_type = 'return' then -v_total else v_total end,
        case when v_type = 'return' then -v_total else v_total end,
        coalesce((select c.purchase_price from public.batch_costs c
                   where c.batch_id = v_first), 0),
        '', left(coalesce(nullif(trim(v_s ->> 'seller_name'), ''), upper(v_source)), 80),
        v_wh, false,
        left(coalesce(nullif(trim(v_s ->> 'payment_method'), ''), 'cash'), 20),
        left(v_doc, 40), v_type, v_source, v_key);

      perform public.recompute_product_status(v_pid);
      v_ok := v_ok + 1;
    exception when others then
      if jsonb_array_length(v_errors) < 100 then
        v_errors := v_errors || jsonb_build_object(
          'index', v_idx - 1,
          'doc_id', left(coalesce(v_s ->> 'doc_id', ''), 100),
          'error', left(sqlerrm, 200));
      end if;
    end;
  end loop;

  insert into public.integration_log(owner_uid, source, kind, total, created, updated, failed)
  values (p_owner, v_source, 'sales', jsonb_array_length(p_sales), v_ok, v_dup,
          jsonb_array_length(p_sales) - v_ok - v_dup);

  return jsonb_build_object(
    'ok', true, 'total', jsonb_array_length(p_sales),
    'recorded', v_ok, 'duplicates', v_dup,
    'failed', jsonb_array_length(p_sales) - v_ok - v_dup,
    'errors', v_errors, 'warnings', v_warn);
end;
$$;
revoke execute on function public.integration_record_sales(uuid, jsonb, text) from public, anon, authenticated;
grant execute on function public.integration_record_sales(uuid, jsonb, text) to service_role;

-- ── 8) Qoima → сыртқы жүйе: оқиғалар кезегі ─────────────────────────────────
-- sales_history-ге жол түскенде (кассадағы сатылым, онлайн тапсырыс, қайтару)
-- иесінде белсенді кілт болса — оқиға кезекке жазылады. Сырттан келген жолдар
-- (source <> '') кері жіберілмейді: әйтпесе шексіз айналым болар еді.
create or replace function public.on_sale_integration_event()
returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_items jsonb;
  v_wh    uuid;
begin
  if coalesce(new.source, '') <> '' then return new; end if;
  if new.type not in ('sale', 'return') then return new; end if;
  if not exists (select 1 from public.integration_keys k
                  where k.owner_uid = new.owner_uid and k.revoked_at is null) then
    return new;
  end if;

  -- seq реті = commit реті болуы үшін бір дүкеннің оқиғалары кезекпен жазылады
  -- (әйтпесе оқушы кіші seq-ті кеш commit болған оқиғаны өткізіп алар еді).
  perform pg_advisory_xact_lock(hashtextextended('qoima_intg_ev:' || new.owner_uid::text, 0));

  v_wh := coalesce((select b.warehouse_id from public.batches b where b.id = new.batch_id),
                   new.warehouse_id);

  if new.type = 'return' and coalesce(new.return_id, '') <> '' then
    -- Қайтарудың нақты жолдары returns.items ішінде (бірнеше тауар болуы мүмкін).
    select jsonb_agg(jsonb_build_object(
             'product_id', it ->> 'product_id',
             'external_id', coalesce(p.external_id, ''),
             'articul', coalesce(p.articul, ''),
             'name', coalesce(it ->> 'product_title', p.name, ''),
             'size', coalesce(it ->> 'size', ''),
             'quantity', coalesce((it ->> 'quantity')::int, 1),
             'price', coalesce((it ->> 'price_per_unit')::numeric, 0),
             'warehouse_id', coalesce(b.warehouse_id, v_wh)))
      into v_items
      from public.returns rt
      cross join lateral jsonb_array_elements(rt.items) it
      left join public.products p on p.id::text = it ->> 'product_id'
      left join public.batches b on b.id::text = it ->> 'batch_id'
     where rt.id = new.return_id and rt.admin_uid = new.owner_uid;
  end if;

  if v_items is null then
    select jsonb_agg(jsonb_build_object(
             'product_id', new.product_id,
             'external_id', coalesce(p.external_id, ''),
             'articul', coalesce(p.articul, ''),
             'name', coalesce(nullif(new.product_name, ''), p.name, ''),
             'size', s.key,
             'quantity', abs(s.value::int),
             'price', case when coalesce(new.quantity, 0) > 0
                           then round((abs(new.total_price) / new.quantity)::numeric, 2)
                           else 0 end,
             'warehouse_id', v_wh))
      into v_items
      from jsonb_each_text(
             case when new.sizes_sold is null or new.sizes_sold = '{}'::jsonb
                  then jsonb_build_object(coalesce(new.selected_size, ''),
                                          coalesce(new.quantity, 0))
                  else new.sizes_sold end) s
      left join public.products p on p.id = new.product_id
     where s.value::int <> 0;
  end if;

  if v_items is null then return new; end if;

  insert into public.integration_events(owner_uid, kind, sale_id, payload)
  values (new.owner_uid, new.type, new.id, jsonb_build_object(
    'sale_id', new.id,
    'type', new.type,
    'date', new.sale_date,
    'receipt_number', coalesce(new.receipt_number, ''),
    'payment_method', coalesce(new.payment_method, ''),
    'is_online', coalesce(new.is_online, false),
    'order_id', coalesce(new.order_id, ''),
    'return_id', coalesce(new.return_id, ''),
    'seller_name', coalesce(new.seller_name, ''),
    'total', abs(new.total_price),
    'warehouse_id', v_wh,
    'warehouse_external_id',
      coalesce((select w.external_id from public.warehouses w where w.id = v_wh), ''),
    'items', v_items));
  return new;
end;
$$;
revoke execute on function public.on_sale_integration_event() from public, anon, authenticated;

drop trigger if exists trg_sale_integration_event on public.sales_history;
create trigger trg_sale_integration_event
  after insert on public.sales_history
  for each row execute function public.on_sale_integration_event();

-- Оқиғаларды оқу (курсор — seq). Расталған-расталмағаны бәрі қайтады:
-- сыртқы жүйе өз курсорын өзі сақтайды.
create or replace function public.integration_pull_events(
  p_owner uuid, p_after bigint default 0, p_limit integer default 200)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_res jsonb;
begin
  perform public.intg_assert_caller(p_owner, true);
  select coalesce(jsonb_agg(x.e order by x.seq), '[]'::jsonb) into v_res
    from (
      select e.seq, e.payload || jsonb_build_object(
               'seq', e.seq, 'acked', e.acked_at is not null) as e
        from public.integration_events e
       where e.owner_uid = p_owner and e.seq > coalesce(p_after, 0)
       order by e.seq
       limit greatest(least(coalesce(p_limit, 200), 500), 1)
    ) x;
  return v_res;
end;
$$;
revoke execute on function public.integration_pull_events(uuid, bigint, integer) from public, anon, authenticated;
grant execute on function public.integration_pull_events(uuid, bigint, integer) to service_role;

-- Растау: «seq ≤ p_up_to оқиғаларын өз базама жаздым». Осыдан кейін ғана олар
-- қалдық есебінде «сыртқы жүйе біледі» деп саналады.
create or replace function public.integration_ack_events(p_owner uuid, p_up_to bigint)
returns integer
language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  perform public.intg_assert_caller(p_owner, true);
  -- apply_items-пен бір кезекте: растау мен қалдық есебі араласпасын.
  perform pg_advisory_xact_lock(hashtextextended('qoima_intg:' || p_owner::text, 0));
  update public.integration_events
     set acked_at = now()
   where owner_uid = p_owner and acked_at is null and seq <= p_up_to;
  get diagnostics v_n = row_count;
  -- Ескі расталған оқиғаларды тазалау (кезек шексіз өспесін).
  delete from public.integration_events
   where owner_uid = p_owner and acked_at < now() - interval '90 days';
  if v_n > 0 then
    insert into public.integration_log(owner_uid, source, kind, total, updated)
    values (p_owner, 'api', 'ack', v_n, v_n);
  end if;
  return v_n;
end;
$$;
revoke execute on function public.integration_ack_events(uuid, bigint) from public, anon, authenticated;
grant execute on function public.integration_ack_events(uuid, bigint) to service_role;

-- Qoima-дағы ағымдағы қалдық (салыстыру / бастапқы көшіру үшін). Keyset
-- пагинациясы: p_after — алдыңғы беттің соңғы product_id-і.
create or replace function public.integration_export_stock(
  p_owner uuid, p_after uuid default null, p_limit integer default 200,
  p_linked_only boolean default false)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_res jsonb;
begin
  perform public.intg_assert_caller(p_owner, true);
  select coalesce(jsonb_agg(jsonb_build_object(
           'product_id', p.id,
           'external_id', p.external_id,
           'articul', p.articul,
           'name', p.name,
           'brand', p.brand,
           'color', p.color,
           'category_key', p.category_key,
           'barcodes', coalesce((
             select jsonb_agg(jsonb_build_object('barcode', pb.barcode, 'size', pb.size))
               from public.product_barcodes pb where pb.product_id = p.id), '[]'::jsonb),
           'stock', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'warehouse_id', b.warehouse_id,
                      'warehouse_external_id', coalesce(w.external_id, ''),
                      'price', b.selling_price,
                      'sizes', b.sizes_quantity,
                      'reserved', b.reserved_sizes) order by b.date_arrived)
               from public.batches b
               left join public.warehouses w on w.id = b.warehouse_id
              where b.product_id = p.id), '[]'::jsonb)) order by p.id), '[]'::jsonb)
    into v_res
    from (
      select * from public.products
       where owner_uid = p_owner
         and (p_after is null or id > p_after)
         and (not coalesce(p_linked_only, false) or external_id <> '')
       order by id
       limit greatest(least(coalesce(p_limit, 200), 500), 1)
    ) p;
  return v_res;
end;
$$;
revoke execute on function public.integration_export_stock(uuid, uuid, integer, boolean) from public, anon, authenticated;
grant execute on function public.integration_export_stock(uuid, uuid, integer, boolean) to service_role;

create or replace function public.integration_list_warehouses(p_owner uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.intg_assert_caller(p_owner, true);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'warehouse_id', w.id, 'name', w.name, 'external_id', w.external_id,
             'is_main', w.is_main) order by w.is_main desc, w.created_at)
      from public.warehouses w where w.owner_uid = p_owner), '[]'::jsonb);
end;
$$;
revoke execute on function public.integration_list_warehouses(uuid) from public, anon, authenticated;
grant execute on function public.integration_list_warehouses(uuid) to service_role;

-- Қосымшадағы «Интеграция» бетінің қысқа күйі (тек иесі).
create or replace function public.integration_status()
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  perform public.intg_assert_caller(v_uid, false);
  return jsonb_build_object(
    'active_keys', (select count(*) from public.integration_keys
                     where owner_uid = v_uid and revoked_at is null),
    'last_used_at', (select max(last_used_at) from public.integration_keys
                      where owner_uid = v_uid),
    'pending_events', (select count(*) from public.integration_events
                        where owner_uid = v_uid and acked_at is null),
    'linked_products', (select count(*) from public.products
                         where owner_uid = v_uid and external_id <> ''),
    'total_products', (select count(*) from public.products where owner_uid = v_uid),
    'hidden_no_photo', (select count(*) from public.products
                         where owner_uid = v_uid and storefront_hidden
                           and cardinality(images) = 0));
end;
$$;
revoke execute on function public.integration_status() from public, anon;
grant execute on function public.integration_status() to authenticated;

-- ── 9) Сырттан келген сатылымға push жібермеу ───────────────────────────────
-- 1С күніне жүздеген чек жіберуі мүмкін — әрқайсысына «жаңа сатылым» push
-- иесін мазалайды. Qoima-ның өз сатылымдарына бұрынғыдай жіберіледі.
create or replace function public.on_sale_push()
returns trigger
language plpgsql security definer set search_path = public as $function$
declare
  v_wh    text;
  v_item  text;
begin
  if new.type <> 'sale' then return new; end if;
  if coalesce(new.source, '') <> '' then return new; end if;

  select name into v_wh from public.warehouses where id = new.warehouse_id;

  v_item := coalesce(nullif(new.product_name, ''), 'товар')
    || case when coalesce(new.quantity, 1) > 1 then ' ×' || new.quantity else '' end;

  if coalesce(new.is_online, false) then
    -- Онлайн-заказ берілді (тауарды кім берген — delivered_by_name)
    perform public.notify_push(
      array[new.owner_uid],
      '🛒 Онлайн-продажа · ' || new.total_price::int || ' ₸',
      'Выдал(а): ' || coalesce(nullif(new.delivered_by_name, ''), 'сотрудник')
        || E'\n' || v_item
        || coalesce(E'\n📍 ' || v_wh, ''),
      jsonb_build_object('type', 'sale', 'saleId', new.id, 'online', true)
    );
  else
    -- Офлайн-сатылым (кім сатты — seller_name)
    perform public.notify_push(
      array[new.owner_uid],
      '🛒 Новая продажа · ' || new.total_price::int || ' ₸',
      coalesce(nullif(new.seller_name, ''), 'Продавец') || ' продал(а):'
        || E'\n' || v_item
        || coalesce(E'\n📍 ' || v_wh, ''),
      jsonb_build_object('type', 'sale', 'saleId', new.id)
    );
  end if;
  return new;
end;
$function$;
-- create or replace PUBLIC грантын қайта тудырады — қайта аламыз.
revoke execute on function public.on_sale_push() from public, anon, authenticated;
