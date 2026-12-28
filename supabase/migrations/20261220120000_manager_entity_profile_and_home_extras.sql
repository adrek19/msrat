-- ============================================================================
-- مدير جهة العمل: تعديل بيانات الجهة الكاملة (الشعار/الختم/الضريبي/البنك)،
-- وقراءة الإشعارات لعرضها في الرئيسية، وبكت تخزين لأصول الجهة (الشعار والختم).
-- لا تمس هذه الهجرة الحقول التي يملكها المدير العام فقط: الاسم العربي
-- (name_ar)، اسم المالك، الجوال، وحالة التفعيل.
-- ============================================================================

-- ── بكت تخزين أصول الجهة (شعار/ختم) ─────────────────────────────────────────
insert into storage.buckets (id, name, public)
values ('entity-assets', 'entity-assets', false)
on conflict (id) do nothing;

drop policy if exists "entity manager manage own entity assets" on storage.objects;
create policy "entity manager manage own entity assets" on storage.objects
for all to authenticated
using (
  bucket_id = 'entity-assets'
  and (storage.foldername(name))[1] = (public.my_entity_id())::text
)
with check (
  bucket_id = 'entity-assets'
  and (storage.foldername(name))[1] = (public.my_entity_id())::text
);

drop policy if exists "admin manage entity assets" on storage.objects;
create policy "admin manage entity assets" on storage.objects
for all to authenticated
using (bucket_id = 'entity-assets' and public.is_admin())
with check (bucket_id = 'entity-assets' and public.is_admin());

-- ── قراءة إشعارات مستخدمي الجهة (للرئيسية: آخر النشاط) ─────────────────────
drop policy if exists notifications_entity_manager_read on public.notifications;
create policy notifications_entity_manager_read on public.notifications
for select to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = notifications.user_id
      and p.employing_entity_id = public.my_entity_id()
  )
);

-- ── دالة: تعديل بيانات الجهة من لوحة المدير ─────────────────────────────────
-- يحدّث فقط حقول الهوية والمستندات، ولا يلمس الاسم/المالك/الجوال/التفعيل.
create or replace function public.manager_update_entity_profile(
  p_legal_name_en text,
  p_brand_name_ar text,
  p_cr_number text,
  p_vat_number text,
  p_email text,
  p_website text,
  p_city text,
  p_address text,
  p_logo_path text,
  p_stamp_path text,
  p_signatory_name text,
  p_signatory_title text,
  p_footer_note text,
  p_bank_name text,
  p_bank_account_name text,
  p_iban text
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity_id uuid;
  v_legal_name_en text := nullif(btrim(coalesce(p_legal_name_en, '')), '');
  v_brand_name_ar text := nullif(btrim(coalesce(p_brand_name_ar, '')), '');
  v_cr_number text := nullif(btrim(coalesce(p_cr_number, '')), '');
  v_vat_number text := nullif(btrim(coalesce(p_vat_number, '')), '');
  v_email text := nullif(btrim(coalesce(p_email, '')), '');
  v_website text := nullif(btrim(coalesce(p_website, '')), '');
  v_city text := nullif(btrim(coalesce(p_city, '')), '');
  v_address text := nullif(btrim(coalesce(p_address, '')), '');
  v_logo_path text := nullif(btrim(coalesce(p_logo_path, '')), '');
  v_stamp_path text := nullif(btrim(coalesce(p_stamp_path, '')), '');
  v_signatory_name text := nullif(btrim(coalesce(p_signatory_name, '')), '');
  v_signatory_title text := nullif(btrim(coalesce(p_signatory_title, '')), '');
  v_footer_note text := nullif(btrim(coalesce(p_footer_note, '')), '');
  v_bank_name text := nullif(btrim(coalesce(p_bank_name, '')), '');
  v_bank_account_name text := nullif(btrim(coalesce(p_bank_account_name, '')), '');
  v_iban text := nullif(btrim(coalesce(p_iban, '')), '');
begin
  v_entity_id := public.my_entity_id();
  if v_entity_id is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;

  if v_legal_name_en is not null and length(v_legal_name_en) > 160 then
    raise exception 'الاسم القانوني الإنجليزي أطول من الحد المسموح';
  end if;
  if v_brand_name_ar is not null and length(v_brand_name_ar) > 80 then
    raise exception 'الاسم التجاري أطول من الحد المسموح';
  end if;
  if v_cr_number is not null and length(v_cr_number) > 30 then
    raise exception 'رقم السجل التجاري أطول من الحد المسموح';
  end if;
  if v_vat_number is not null and length(v_vat_number) > 30 then
    raise exception 'الرقم الضريبي أطول من الحد المسموح';
  end if;
  if v_email is not null and (length(v_email) > 160 or v_email !~ '^\S+@\S+\.\S+$') then
    raise exception 'صيغة البريد الإلكتروني غير صحيحة';
  end if;
  if v_website is not null and length(v_website) > 160 then
    raise exception 'الموقع الإلكتروني أطول من الحد المسموح';
  end if;
  if v_city is not null and length(v_city) > 80 then
    raise exception 'المدينة أطول من الحد المسموح';
  end if;
  if v_address is not null and length(v_address) > 240 then
    raise exception 'العنوان أطول من الحد المسموح';
  end if;
  if v_logo_path is not null and length(v_logo_path) > 300 then
    raise exception 'مسار الشعار أطول من الحد المسموح';
  end if;
  if v_stamp_path is not null and length(v_stamp_path) > 300 then
    raise exception 'مسار الختم أطول من الحد المسموح';
  end if;
  if v_signatory_name is not null and length(v_signatory_name) > 120 then
    raise exception 'اسم المفوّض بالتوقيع أطول من الحد المسموح';
  end if;
  if v_signatory_title is not null and length(v_signatory_title) > 120 then
    raise exception 'مسمّى المفوّض أطول من الحد المسموح';
  end if;
  if v_footer_note is not null and length(v_footer_note) > 160 then
    raise exception 'ملاحظة التذييل أطول من الحد المسموح';
  end if;
  if v_bank_name is not null and length(v_bank_name) > 120 then
    raise exception 'اسم البنك أطول من الحد المسموح';
  end if;
  if v_bank_account_name is not null and length(v_bank_account_name) > 120 then
    raise exception 'اسم صاحب الحساب أطول من الحد المسموح';
  end if;
  if v_iban is not null and length(v_iban) > 40 then
    raise exception 'رقم الآيبان أطول من الحد المسموح';
  end if;

  -- مسار الشعار/الختم يجب أن يكون داخل مجلد الجهة في بكت entity-assets فقط.
  if v_logo_path is not null and v_logo_path not like (v_entity_id::text || '/%') then
    raise exception 'مسار الشعار غير صالح';
  end if;
  if v_stamp_path is not null and v_stamp_path not like (v_entity_id::text || '/%') then
    raise exception 'مسار الختم غير صالح';
  end if;

  update public.employing_entities
  set
    legal_name_en = v_legal_name_en,
    brand_name_ar = v_brand_name_ar,
    cr_number = v_cr_number,
    vat_number = v_vat_number,
    email = v_email,
    website = v_website,
    city = v_city,
    address = v_address,
    logo_path = v_logo_path,
    stamp_path = v_stamp_path,
    signatory_name = v_signatory_name,
    signatory_title = v_signatory_title,
    footer_note = v_footer_note,
    bank_name = v_bank_name,
    bank_account_name = v_bank_account_name,
    iban = v_iban,
    updated_at = now()
  where id = v_entity_id;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'entity.update_profile', 'ok', '-', '-', 'manager_update_entity_profile',
    jsonb_build_object('entity_id', v_entity_id, 'manager_id', auth.uid())
  );

  return jsonb_build_object('ok', true, 'entity_id', v_entity_id);
end;
$function$;

revoke all on function public.manager_update_entity_profile(
  text, text, text, text, text, text, text, text, text, text, text, text, text, text, text, text
) from public, anon;
grant execute on function public.manager_update_entity_profile(
  text, text, text, text, text, text, text, text, text, text, text, text, text, text, text, text
) to authenticated;
