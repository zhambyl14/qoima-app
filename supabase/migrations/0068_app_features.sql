-- 0068: Функция жалаушалары (feature flags) — superadmin қосады/өшіреді.
--
-- Не үшін жеке кесте (app_settings емес): app_settings оқу саясаты
-- `to authenticated`, ал жалаушаларды ҚОНАҚ та (кірмеген клиент) оқуы керек —
-- дизайн нұсқасы мен функциялар кіру экранына дейін көрінеді.
--
-- Кілттер (клиенттегі lib/core/feature_flags.dart → AppFeature):
--   design_v2     — жаңа дизайн (false → ескі дизайнға қайту)
--   night_mode    — пайдаланушыға түнгі режимді таңдауға рұқсат
--   live_stock    — тауар карточкасында «N дана қалды» белгісі
-- Кестеде жоқ кілт клиентте әдепкі мәнін алады (жаңа функция — өшік).

create table if not exists public.app_features (
  key         text primary key check (key ~ '^[a-z0-9_]{2,40}$'),
  enabled     boolean not null default false,
  updated_at  timestamptz not null default now(),
  updated_by  uuid
);

alter table public.app_features enable row level security;

-- ӘДЕЙІ ПУБЛИКТІК ОҚУ: жалаушалар құпия емес (тек интерфейс қосқыштары),
-- ал қонақ (anon) кіру экранына дейін дизайн нұсқасын білуі керек.
drop policy if exists app_features_read on public.app_features;
create policy app_features_read on public.app_features
  for select to anon, authenticated using (true);

-- Жазу — тек superadmin.
drop policy if exists app_features_write on public.app_features;
create policy app_features_write on public.app_features
  for all to authenticated
  using (public.is_superadmin())
  with check (public.is_superadmin());

-- Кім/қашан өзгерткенін сервер өзі жазады (клиентке сенбейміз).
create or replace function public.app_features_stamp()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end;
$$;
revoke execute on function public.app_features_stamp() from public;

drop trigger if exists trg_app_features_stamp on public.app_features;
create trigger trg_app_features_stamp
  before insert or update on public.app_features
  for each row execute function public.app_features_stamp();

insert into public.app_features(key, enabled) values
  ('design_v2', true),
  ('night_mode', false),
  ('live_stock', false)
on conflict (key) do nothing;

-- Тексеру (SQL editor-да қолданған соң):
--   select key, enabled from public.app_features order by key;
--   select polname from pg_policy where polrelid = 'public.app_features'::regclass;
