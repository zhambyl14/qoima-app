-- ════════════════════════════════════════════════════════════════════════════
--  0096 · Суперадмин әрекеттерінің аудит-журналы
-- ────────────────────────────────────────────────────────────────────────────
--  Алғашқы қолданушы: edge `whatsapp-admin` (WhatsApp бот нөмірін қосымшадан
--  ауыстыру/ажырату). Жазады: кім (actor_uid), қашан, не істеді, қорытынды.
--  Жаңа нөмір МАСКАЛАНАДЫ, pairing-код ЕШҚАШАН жазылмайды.
--
--  • Жазу тек service_role (edge function) арқылы — клиентке insert/update/
--    delete саясаты да, гранты да жоқ (журналды ешкім түзете алмайды).
--  • Оқу тек superadmin (is_superadmin()).
--  • SECURITY DEFINER функция жоқ.
-- ════════════════════════════════════════════════════════════════════════════

create table if not exists public.admin_audit_log (
  id         bigint generated always as identity primary key,
  actor_uid  uuid references auth.users(id) on delete set null,
  action     text not null check (length(action) between 1 and 80),
  details    jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists admin_audit_log_created_idx on public.admin_audit_log (created_at desc);
create index if not exists admin_audit_log_action_idx on public.admin_audit_log (action, created_at desc);

alter table public.admin_audit_log enable row level security;

drop policy if exists admin_audit_log_read on public.admin_audit_log;
create policy admin_audit_log_read on public.admin_audit_log
  for select to authenticated
  using (public.is_superadmin());

-- Тірі БД-ның default privileges жаңа кестеге anon/authenticated-ке толық грант
-- береді — бәрін алып, тек керегін қайтарамыз.
revoke all on public.admin_audit_log from public, anon, authenticated;
grant select on public.admin_audit_log to authenticated;
grant select, insert on public.admin_audit_log to service_role;

-- Тексеру (қолданғаннан кейін):
--   select has_table_privilege('authenticated', 'public.admin_audit_log', 'INSERT');  -- false
--   select has_table_privilege('anon', 'public.admin_audit_log', 'SELECT');           -- false
--   select has_table_privilege('service_role', 'public.admin_audit_log', 'INSERT');   -- true
