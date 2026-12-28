-- إدارة رحلات مدير الجهة: تعديل وحذف الرحلات المجدولة من لوحة التحكم.
-- 1) توسيع manager_trips_for_date لإرجاع معرّفات المسار/المجموعة/السائق/الحافلة
--    واتجاه المسار وصلاحيتي التعديل والحذف.
-- 2) manager_update_trip: تعديل تاريخ الرحلة ووقت الانطلاق والاتجاه والسائق والحافلة.
-- 3) manager_delete_trip: حذف رحلة مجدولة (لم تبدأ بعد) مع إشعار السائق وسجل التدقيق.

create or replace function public.manager_trips_for_date(p_date date)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_res jsonb;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_date is null then
    raise exception 'التاريخ مطلوب';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', t.id,
    'route_id', t.route_id,
    'route_name', coalesce(r.name_ar::text, ''),
    'route_direction', r.trip_direction,
    'group_id', t.group_id,
    'group_name', coalesce(pg.group_name, ''),
    'trip_date', t.trip_date,
    'trip_direction', t.trip_direction,
    'start_time', to_char(t.start_time, 'HH24:MI'),
    'status', t.status,
    'started_at', t.started_at,
    'started_late', t.started_late,
    'late_reason', coalesce(t.late_reason, ''),
    'driver_id', t.driver_id,
    'driver_name', coalesce(dp.full_name::text, ''),
    'driver_phone', coalesce(dp.phone_number::text, ''),
    'vehicle_id', t.vehicle_id,
    'vehicle_name', coalesce(nullif(btrim(coalesce(v.name, '')), ''), v.plate_number::text, ''),
    'plate_number', coalesce(v.plate_number::text, ''),
    'capacity', coalesce(v.capacity, 0),
    'subscribers_count', (select count(*) from public.trip_subscribers ts where ts.daily_trip_id = t.id),
    'can_edit', (t.started_at is null and t.status in ('not_started', 'pending')),
    'can_delete', (t.started_at is null and t.status in ('not_started', 'pending', 'cancelled'))
  ) order by t.start_time, r.name_ar), '[]'::jsonb)
  into v_res
  from public.daily_trips t
  join public.routes r on r.id = t.route_id
  left join public.passenger_groups pg on pg.id = t.group_id
  left join public.profiles dp on dp.id = t.driver_id
  left join public.vehicles v on v.id = t.vehicle_id
  where t.trip_date = p_date
    and (public.is_my_entity_route(t.route_id) or public.is_my_entity_trip(t.id));

  return v_res;
end;
$function$;

create or replace function public.manager_update_trip(
  p_trip_id uuid,
  p_trip_date date,
  p_start_time time without time zone,
  p_direction text,
  p_driver_id uuid,
  p_vehicle_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_trip record;
  v_route record;
  v_driver record;
  v_vehicle record;
  v_direction text := btrim(coalesce(p_direction, ''));
  v_subs integer := 0;
  v_conflict record;
  v_changed boolean := false;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_trip_id is null then
    raise exception 'الرحلة غير محددة';
  end if;

  select t.id, t.route_id, t.driver_id, t.vehicle_id, t.trip_date, t.trip_direction,
         t.start_time, t.status, t.started_at, t.group_id
    into v_trip
  from public.daily_trips t
  where t.id = p_trip_id
  for update;
  if not found then
    raise exception 'الرحلة غير موجودة';
  end if;

  select r.id, r.name_ar, r.trip_direction, r.is_active
    into v_route
  from public.routes r
  where r.id = v_trip.route_id;
  if not found or not public.is_my_entity_route(v_route.id) or not public.is_my_entity_trip(v_trip.id) then
    raise exception 'غير مصرح — هذه الرحلة لا تتبع جهتك';
  end if;

  if v_trip.started_at is not null or v_trip.status not in ('not_started', 'pending') then
    raise exception 'لا يمكن تعديل رحلة بدأت أو اكتملت أو ملغاة';
  end if;
  if v_route.is_active is not true then
    raise exception 'المسار غير مفعّل';
  end if;

  if p_trip_date is null then
    raise exception 'تاريخ الرحلة مطلوب';
  end if;
  if p_trip_date < v_today then
    raise exception 'لا يمكن نقل الرحلة إلى تاريخ سابق';
  end if;
  if p_start_time is null then
    raise exception 'وقت الانطلاق مطلوب';
  end if;
  if v_direction not in ('go', 'return') then
    raise exception 'اتجاه الرحلة غير صالح';
  end if;
  if p_driver_id is null then
    raise exception 'السائق مطلوب';
  end if;
  if p_vehicle_id is null then
    raise exception 'الحافلة مطلوبة';
  end if;
  if v_route.trip_direction <> 'both' and v_route.trip_direction <> v_direction then
    raise exception 'اتجاه الرحلة لا يتوافق مع اتجاه المسار';
  end if;

  select count(*) into v_subs
  from public.trip_subscribers ts
  where ts.daily_trip_id = v_trip.id;

  -- السائق: تابع للجهة ونشط (يُسمح بإبقاء السائق الحالي حتى لو أُوقف لاحقاً)
  select p.id, p.full_name, p.employing_entity_id, p.account_type, p.is_active
    into v_driver
  from public.profiles p
  where p.id = p_driver_id;
  if not found
     or v_driver.account_type <> 'driver'
     or v_driver.employing_entity_id is distinct from v_entity then
    raise exception 'السائق غير مؤهل — يجب أن يكون سائقاً تابعاً لجهتك';
  end if;
  if p_driver_id is distinct from v_trip.driver_id and v_driver.is_active is not true then
    raise exception 'السائق غير مؤهل — يجب أن يكون سائقاً نشطاً تابعاً لجهتك';
  end if;

  -- الحافلة: تابعة للجهة ونشطة (يُسمح بإبقاء الحافلة الحالية) مع كفاية السعة
  select v.id, v.name, v.plate_number, v.capacity, v.status, v.approval_status, v.employing_entity_id
    into v_vehicle
  from public.vehicles v
  where v.id = p_vehicle_id;
  if not found or v_vehicle.employing_entity_id is distinct from v_entity then
    raise exception 'الحافلة غير مؤهلة — يجب أن تكون تابعة لجهتك';
  end if;
  if p_vehicle_id is distinct from v_trip.vehicle_id then
    if v_vehicle.status <> 'active' then
      raise exception 'الحافلة غير نشطة حالياً';
    end if;
    if v_vehicle.approval_status in ('suspended', 'documents_expired') then
      raise exception 'الحافلة موقوفة أو مستنداتها منتهية';
    end if;
  end if;
  if v_subs > coalesce(v_vehicle.capacity, 0) then
    raise exception 'سعة الحافلة (%) أقل من عدد المشتركين في الرحلة (%)', v_vehicle.capacity, v_subs;
  end if;

  -- منع تكرار نفس المسار في نفس التاريخ والاتجاه
  if exists (
    select 1 from public.daily_trips t
    where t.route_id = v_trip.route_id
      and t.trip_date = p_trip_date
      and t.trip_direction = v_direction
      and t.status <> 'cancelled'
      and t.id <> v_trip.id
  ) then
    raise exception 'توجد رحلة مجدولة لهذا المسار في نفس التاريخ والاتجاه';
  end if;

  -- منع تعارض السائق/الحافلة مع رحلة أخرى خلال 90 دقيقة
  select t.id, t.start_time
    into v_conflict
  from public.daily_trips t
  where t.trip_date = p_trip_date
    and t.status <> 'cancelled'
    and t.id <> v_trip.id
    and (t.driver_id = p_driver_id or t.vehicle_id = p_vehicle_id)
    and abs(extract(epoch from (t.start_time - p_start_time))) < 90 * 60
  limit 1;
  if found then
    raise exception 'السائق أو الحافلة مرتبطان برحلة أخرى قريبة من هذا الموعد (%)',
      to_char(v_conflict.start_time, 'HH24:MI');
  end if;

  v_changed := (v_trip.trip_date is distinct from p_trip_date)
    or (v_trip.start_time is distinct from p_start_time)
    or (v_trip.trip_direction is distinct from v_direction)
    or (v_trip.driver_id is distinct from p_driver_id)
    or (v_trip.vehicle_id is distinct from p_vehicle_id);

  if not v_changed then
    return jsonb_build_object(
      'ok', true,
      'unchanged', true,
      'trip_id', v_trip.id,
      'route_name', v_route.name_ar,
      'trip_date', p_trip_date,
      'start_time', to_char(p_start_time, 'HH24:MI'),
      'trip_direction', v_direction,
      'driver_name', v_driver.full_name,
      'vehicle_name', coalesce(nullif(btrim(coalesce(v_vehicle.name, '')), ''), v_vehicle.plate_number::text),
      'subscribers_count', v_subs
    );
  end if;

  update public.daily_trips
     set trip_date = p_trip_date,
         start_time = p_start_time,
         trip_direction = v_direction,
         driver_id = p_driver_id,
         vehicle_id = p_vehicle_id
   where id = v_trip.id;

  -- إشعارات السائقين
  if v_trip.driver_id is distinct from p_driver_id then
    if v_trip.driver_id is not null then
      insert into public.notifications (user_id, title, body, type, data)
      values (
        v_trip.driver_id,
        'تم إلغاء إسناد رحلة',
        'تم إلغاء إسنادك لرحلة (' || coalesce(v_route.name_ar::text, '') || ') يوم '
          || to_char(v_trip.trip_date, 'YYYY-MM-DD') || ' الساعة ' || to_char(v_trip.start_time, 'HH24:MI'),
        'trip',
        jsonb_build_object('kind', 'daily_trip', 'id', v_trip.id, 'route_id', v_route.id,
          'trip_date', v_trip.trip_date, 'action', 'unassigned')
      );
    end if;
    insert into public.notifications (user_id, title, body, type, data)
    values (
      p_driver_id,
      'تم إسناد رحلة جديدة',
      'تم إسنادك لرحلة (' || coalesce(v_route.name_ar::text, '') || ') يوم '
        || to_char(p_trip_date, 'YYYY-MM-DD') || ' الساعة ' || to_char(p_start_time, 'HH24:MI'),
      'trip',
      jsonb_build_object('kind', 'daily_trip', 'id', v_trip.id, 'route_id', v_route.id,
        'trip_date', p_trip_date, 'action', 'assigned')
    );
  else
    insert into public.notifications (user_id, title, body, type, data)
    values (
      p_driver_id,
      'تم تعديل تفاصيل رحلة',
      'تم تعديل رحلة (' || coalesce(v_route.name_ar::text, '') || ') لتصبح يوم '
        || to_char(p_trip_date, 'YYYY-MM-DD') || ' الساعة ' || to_char(p_start_time, 'HH24:MI'),
      'trip',
      jsonb_build_object('kind', 'daily_trip', 'id', v_trip.id, 'route_id', v_route.id,
        'trip_date', p_trip_date, 'action', 'updated')
    );
  end if;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'trip.update', 'ok', '-', '-', 'manager_update_trip',
    jsonb_build_object(
      'trip_id', v_trip.id,
      'route_id', v_route.id,
      'entity_id', v_entity,
      'manager_id', auth.uid(),
      'old', jsonb_build_object(
        'trip_date', v_trip.trip_date,
        'start_time', to_char(v_trip.start_time, 'HH24:MI'),
        'trip_direction', v_trip.trip_direction,
        'driver_id', v_trip.driver_id,
        'vehicle_id', v_trip.vehicle_id
      ),
      'new', jsonb_build_object(
        'trip_date', p_trip_date,
        'start_time', to_char(p_start_time, 'HH24:MI'),
        'trip_direction', v_direction,
        'driver_id', p_driver_id,
        'vehicle_id', p_vehicle_id
      )
    )
  );

  return jsonb_build_object(
    'ok', true,
    'trip_id', v_trip.id,
    'route_name', v_route.name_ar,
    'trip_date', p_trip_date,
    'start_time', to_char(p_start_time, 'HH24:MI'),
    'trip_direction', v_direction,
    'driver_name', v_driver.full_name,
    'vehicle_name', coalesce(nullif(btrim(coalesce(v_vehicle.name, '')), ''), v_vehicle.plate_number::text),
    'subscribers_count', v_subs
  );
exception
  when unique_violation then
    raise exception 'توجد رحلة مجدولة لهذه المجموعة في نفس التاريخ والاتجاه';
end;
$function$;

create or replace function public.manager_delete_trip(p_trip_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_trip record;
  v_route record;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_trip_id is null then
    raise exception 'الرحلة غير محددة';
  end if;

  select t.id, t.route_id, t.driver_id, t.trip_date, t.start_time, t.trip_direction, t.status, t.started_at
    into v_trip
  from public.daily_trips t
  where t.id = p_trip_id
  for update;
  if not found then
    raise exception 'الرحلة غير موجودة';
  end if;

  select r.id, r.name_ar
    into v_route
  from public.routes r
  where r.id = v_trip.route_id;
  if not found or not public.is_my_entity_route(v_route.id) or not public.is_my_entity_trip(v_trip.id) then
    raise exception 'غير مصرح — هذه الرحلة لا تتبع جهتك';
  end if;

  if v_trip.started_at is not null or v_trip.status not in ('not_started', 'pending', 'cancelled') then
    raise exception 'لا يمكن حذف رحلة بدأت أو اكتملت';
  end if;

  if exists (select 1 from public.complaints c where c.daily_trip_id = p_trip_id) then
    raise exception 'لا يمكن حذف الرحلة لوجود شكاوى مرتبطة بها';
  end if;

  delete from public.daily_trips where id = p_trip_id;

  if v_trip.driver_id is not null then
    insert into public.notifications (user_id, title, body, type, data)
    values (
      v_trip.driver_id,
      'تم حذف رحلة',
      'تم حذف رحلة (' || coalesce(v_route.name_ar::text, '') || ') يوم '
        || to_char(v_trip.trip_date, 'YYYY-MM-DD') || ' الساعة ' || to_char(v_trip.start_time, 'HH24:MI'),
      'trip',
      jsonb_build_object('kind', 'daily_trip', 'id', v_trip.id, 'route_id', v_route.id,
        'trip_date', v_trip.trip_date, 'action', 'deleted')
    );
  end if;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'trip.delete', 'ok', '-', '-', 'manager_delete_trip',
    jsonb_build_object(
      'trip_id', v_trip.id,
      'route_id', v_route.id,
      'entity_id', v_entity,
      'manager_id', auth.uid(),
      'trip_date', v_trip.trip_date,
      'start_time', to_char(v_trip.start_time, 'HH24:MI'),
      'trip_direction', v_trip.trip_direction,
      'driver_id', v_trip.driver_id
    )
  );

  return jsonb_build_object(
    'ok', true,
    'trip_id', v_trip.id,
    'trip_date', v_trip.trip_date
  );
end;
$function$;

revoke all on function public.manager_update_trip(uuid, date, time without time zone, text, uuid, uuid) from public, anon;
revoke all on function public.manager_delete_trip(uuid) from public, anon;
grant execute on function public.manager_update_trip(uuid, date, time without time zone, text, uuid, uuid) to authenticated;
grant execute on function public.manager_delete_trip(uuid) to authenticated;
