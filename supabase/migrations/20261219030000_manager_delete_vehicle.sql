-- السماح لمدير الجهة بحذف حافلات جهته (حذف فقط، دون إضافة أو تعديل بياناتها).
-- يُرفض الحذف إذا كانت الحافلة مرتبطة برحلات أو مصروفات حفاظاً على السجل؛
-- وفي هذه الحالة يمكن تغيير حالتها إلى "متقاعدة".
-- الصور والمستندات والأحداث وعروض المسار تُحذف تلقائياً (ON DELETE CASCADE).

create or replace function public.manager_delete_vehicle(p_vehicle_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_vehicle record;
  v_trips integer := 0;
  v_expenses integer := 0;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_vehicle_id is null then
    raise exception 'الحافلة غير محددة';
  end if;

  select v.id, v.name, v.plate_number, v.status, v.employing_entity_id
    into v_vehicle
  from public.vehicles v
  where v.id = p_vehicle_id
  for update;
  if not found or v_vehicle.employing_entity_id is distinct from v_entity then
    raise exception 'غير مصرح — هذه الحافلة لا تتبع جهتك';
  end if;

  select count(*) into v_trips from public.daily_trips t where t.vehicle_id = p_vehicle_id;
  if v_trips > 0 then
    raise exception 'لا يمكن حذف الحافلة لارتباطها بـ % رحلة — غيّر حالتها إلى متقاعدة بدلاً من ذلك', v_trips;
  end if;

  select count(*) into v_expenses from public.bus_expenses e where e.vehicle_id = p_vehicle_id;
  if v_expenses > 0 then
    raise exception 'لا يمكن حذف الحافلة لوجود % مصروف مسجّل عليها', v_expenses;
  end if;

  delete from public.vehicles where id = p_vehicle_id;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'vehicle.delete', 'ok', '-', '-', 'manager_delete_vehicle',
    jsonb_build_object(
      'vehicle_id', p_vehicle_id,
      'name', v_vehicle.name,
      'plate_number', v_vehicle.plate_number::text,
      'entity_id', v_entity,
      'manager_id', auth.uid()
    )
  );

  return jsonb_build_object('ok', true, 'vehicle_id', p_vehicle_id);
end;
$function$;

revoke all on function public.manager_delete_vehicle(uuid) from public, anon;
grant execute on function public.manager_delete_vehicle(uuid) to authenticated;
