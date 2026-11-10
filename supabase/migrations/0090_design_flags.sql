-- ════════════════════════════════════════════════════════════════════════
-- 0090: Дизайн жалаушалары (Qoima 2.0)
--
-- 0067b жүйесін қолданады: app_settings-те 'feature_<атау>' кілттері,
-- оқу — бар feature_flags() RPC арқылы (guest-ке де). Жаңа кесте/функция
-- ЖОҚ, тек seed — сондықтан RLS/SECURITY DEFINER өзгермейді.
--
--   classic_design — ӘДЕЙІ кері мағынада: 'false'/кілт жоқ → жаңа дизайн 2.0.
--                    Суперадмин қосса — барлық пайдаланушыға ескі дизайн
--                    қайтады (дизайн ұнамаса, бір басумен кері қайту).
--   night_mode     — пайдаланушыға профильде түнгі режимді таңдауға рұқсат.
--   live_stock     — тауар аз қалғанда карточкада «N дана қалды».
--
-- Бұл миграция қолданылмаса да клиент бұзылмайды: кілт жоқ = 'false'.
--
-- 2026-11-10: Дизайн 2.0 толық алынды. classic_design мен night_mode енді
-- кодта ЖОҚ (кілттер БД-да қалса да зиянсыз). Тек live_stock қолданылады.
-- ════════════════════════════════════════════════════════════════════════

insert into public.app_settings (key, value) values
  ('feature_classic_design', 'false'),
  ('feature_night_mode',     'false'),
  ('feature_live_stock',     'false')
on conflict (key) do nothing;

-- Тексеру (SQL editor-да қолданған соң):
--   select key, value from public.app_settings
--    where key in ('feature_classic_design','feature_night_mode','feature_live_stock');
--   select public.feature_flags();   -- ішінде classic_design/night_mode/live_stock
