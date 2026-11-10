-- ════════════════════════════════════════════════════════════════════════════
--  0093 · Дүкен логотипі — тек модератор растауымен
-- ────────────────────────────────────────────────────────────────────────────
--  Иесі логотипті «Данные магазина» сұранысы арқылы жібереді (changes ішінде
--  field = 'logoUrl'), модератор бекіткенде ғана stores.logo_url жаңарады.
--
--  stores_write саясаты иесіне бүкіл жолды жаңартуға рұқсат береді (RLS баған
--  деңгейінде шектемейді), сондықтан:
--   1) guard_stores_privileged_columns: superadmin емес адам logo_url-ды
--      ӨЗГЕРТЕ АЛМАЙДЫ. Қате ШЫҒАРМАЙМЫЗ — мән үнсіз ескі күйінде қалады:
--      иесінің қосымшасы дүкен жолын толық upsert жасайды
--      (firestore_service: stores.upsert(store.toMap())), ал модель ескі
--      болса, бекітілген логотипті қайтарып тастамауы және сақтау құламауы
--      керек. INSERT кезінде — бос.
--   2) guard_store_edit_privileged_fields: logoUrl мәні тек біздің Cloudinary
--      URL-і не бос жол болуы керек (бөтен сайттағы суретті жібермеу).
--
--  Екі функция да 0082 нұсқасынан алынып, тек жаңа тексерістер қосылды.
--  Триггерлер (0073) өзгермейді. Идемпотентті.
-- ════════════════════════════════════════════════════════════════════════════

create or replace function public.guard_stores_privileged_columns()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.is_superadmin() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    if coalesce(new.allow_non_returnable, false) then
      raise exception 'privileged_column_denied:allow_non_returnable';
    end if;
    -- 0093: логотип тек модератор растауымен.
    new.logo_url := '';
  else
    if new.allow_non_returnable is distinct from old.allow_non_returnable then
      raise exception 'privileged_column_denied:allow_non_returnable';
    end if;
    -- 0093: иесінің жаңартуы логотипті өзгертпейді (қатесіз, үнсіз сақталады).
    new.logo_url := old.logo_url;
  end if;
  if new.return_policy_mode = 'none' and not coalesce(new.allow_non_returnable, false) then
    raise exception 'non_returnable_not_allowed';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_stores_privileged_columns() from public, anon, authenticated;

create or replace function public.guard_store_edit_privileged_fields()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_superadmin() then
    return new;
  end if;
  if jsonb_typeof(new.changes) = 'array' and exists (
    select 1
      from jsonb_array_elements(new.changes) c
     where jsonb_typeof(c) = 'object'
       and lower(replace(coalesce(c->>'field', ''), '_', ''))
           in ('allownonreturnable', 'returnpolicymode')
  ) then
    raise exception 'privileged_column_denied:allow_non_returnable';
  end if;
  -- 0093: логотип — тек біздің Cloudinary суреті не бос (логотипті алып тастау).
  if jsonb_typeof(new.changes) = 'array' and exists (
    select 1
      from jsonb_array_elements(new.changes) c
     where jsonb_typeof(c) = 'object'
       and lower(replace(coalesce(c->>'field', ''), '_', '')) = 'logourl'
       and coalesce(c->>'newValue', '') <> ''
       and (char_length(c->>'newValue') > 500
            or (c->>'newValue') not like 'https://res.cloudinary.com/divynstru/image/upload/%')
  ) then
    raise exception 'invalid_logo_url';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_store_edit_privileged_fields() from public, anon, authenticated;

-- Тексеру (SQL editor-да қолданған соң):
--   select proname, proacl from pg_proc
--    where proname in ('guard_stores_privileged_columns', 'guard_store_edit_privileged_fields');
--   -- proacl ішінде '=X/' болмауы тиіс.
--   select prosrc like '%0093%' from pg_proc where proname = 'guard_stores_privileged_columns';
