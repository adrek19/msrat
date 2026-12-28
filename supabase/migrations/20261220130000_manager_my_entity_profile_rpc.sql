-- قراءة بيانات جهة المدير الحالي دون الحاجة لتمرير معرّف الجهة من الواجهة
-- (تُستخدم عند طباعة الفاتورة من صفحة لا تحمل entityId في سياقها).
create or replace function public.manager_my_entity_profile()
returns jsonb
language sql
stable
security definer
set search_path to 'public', 'pg_catalog'
as $function$
  select to_jsonb(e) - 'id'
  from public.employing_entities e
  where e.id = public.my_entity_id();
$function$;

revoke all on function public.manager_my_entity_profile() from public, anon;
grant execute on function public.manager_my_entity_profile() to authenticated;
