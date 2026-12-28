-- إجراءات جماعية لمدير الجهة: تعديل أو حذف جميع الرحلات (الأيام) لمسار واحد واتجاه محدد.
-- 1) manager_bulk_update_trips: تعديل وقت الانطلاق والاتجاه والسائق والحافلة لجميع الرحلات
--    غير المبدوءة في المسار (مع بقاء تاريخ كل رحلة كما هو).
-- 2) manager_bulk_delete_trips: حذف جميع الرحلات القابلة للحذف في المسار (لم تبدأ ولم ترتبط بشكاوى).

create or replace function public.manager_bulk_update_trips(
  p_route_id uuid,
  p_from_direction text,
  p_direction text,
  p_start_time time without time zone,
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
  v_route record;
  v_driver record;
  v_vehicle record;
  v_from text := btrim(coalesce(p_from_direction, ''));
  v_direction text := btrim(coalesce(p_direction, ''));
  v_trip record;
  v_first_id uuid;
  v_ids uuid[] := '{}'::uuid[];
  v_changed_ids uuid[] := '{}'::uuid[];
  v_old_drivers uuid[] := '{}'::uuid[];
  v_skipped integer := 0;
  v_updated_count integer := 0;
  v_subs integer;
  v_max_subs integer := 0;
  v_conflict record;
  v_need_driver_check boolean := false;
  v_need_vehicle_check boolean := false;
  v_driver_changed boolean := false;
  v_old_driver uuid;
  v_driver_notified boolean := false;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_route_id is null then
    raise exception 'المسار غير محدد';
  end if;
  if v_from not in ('go', 'return') then
    raise exception 'اتجاه الرحلات غير صالح';
  end if;
  if v_direction not in ('go', 'return') then
    raise exception 'اتجاه الرحلة غير صالح';
  end if;
  if p_start_time is null then
    raise exception 'وقت الانطلاق مطلوب';
  end if;
  if p_driver_id is null then
    raise exception 'السائق مطلوب';
  end if;
  if p_vehicle_id is null then
    raise exception 'الحافلة مطلوبة';
  end if;

  select r.id, r.name_ar, r.trip_direction, r.is_active
    into v_route
  from public.routes r
  where r.id = p_route_id;
  if not found or not public.is_my_entity_route(v_route.id) then
    raise exception 'غير مصرح — هذا المسار لا يتبع جهتك';
  end if;
  if v_route.is_active is not true then
    raise exception 'المسار غير مفعّل';
  end if;
  if v_route.trip_direction <> 'both' and v_route.trip_direction <> v_direction then
    raise exception 'اتجاه الرحلة لا يتوافق مع اتجاه المسار';
  end if;

  select p.id, p.full_name, p.employing_entity_id, p.account_type, p.is_active
    into v_driver
  from public.profiles p
  where p.id = p_driver_id;
  if not found
     or v_driver.account_type <> 'driver'
     or v_driver.employing_entity_id is distinct from v_entity then
    raise exception 'السائق غير مؤهل — يجب أن يكون سائقاً تابعاً لجهتك';
  end if;

  select v.id, v.name, v.plate_number, v.capacity, v.status, v.approval_status, v.employing_entity_id
    into v_vehicle
  from public.vehicles v
  where v.id = p_vehicle_id;
  if not found or v_vehicle.employing_entity_id is distinct from v_entity then
    raise exception 'الحافلة غير مؤهلة — يجب أن تكون تابعة لجهتك';
  end if;

  for v_trip in
    select t.id, t.trip_date, t.start_time, t.trip_direction, t.driver_id, t.vehicle_id, t.status, t.started_at
    from public.daily_trips t
    where t.route_id = p_route_id
      and t.trip_direction = v_from
    order by t.trip_date, t.start_time
    for update
  loop
    if v_trip.started_at is not null or v_trip.status not in ('not_started', 'pending') then
      v_skipped := v_skipped + 1;
      continue;
    end if;

    v_ids := array_append(v_ids, v_trip.id);
    if v_first_id is null then
      v_first_id := v_trip.id;
    end if;

    if v_trip.driver_id is distinct from p_driver_id then
      v_need_driver_check := true;
    end if;
    if v_trip.vehicle_id is distinct from p_vehicle_id then
      v_need_vehicle_check := true;
    end if;

    if v_trip.start_time is distinct from p_start_time
       or v_trip.trip_direction is distinct from v_direction
       or v_trip.driver_id is distinct from p_driver_id
       or v_trip.vehicle_id is distinct from p_vehicle_id then
      v_changed_ids := array_append(v_changed_ids, v_trip.id);
      if v_trip.driver_id is not null and v_trip.driver_id is distinct from p_driver_id then
        v_driver_changed := true;
        if not (v_trip.driver_id = any(v_old_drivers)) then
          v_old_drivers := array_append(v_old_drivers, v_trip.driver_id);
        end if;
      end if;
    end if;

    select count(*) into v_subs
    from public.trip_subscribers ts
    where ts.daily_trip_id = v_trip.id;
    if v_subs > v_max_subs then
      v_max_subs := v_subs;
    end if;
  end loop;

  if coalesce(array_length(v_ids, 1), 0) = 0 then
    raise exception 'لا توجد رحلات قابلة للتعديل في هذا المسار';
  end if;

  if v_need_driver_check and v_driver.is_active is not true then
    raise exception 'السائق غير مؤهل — يجب أن يكون سائقاً نشطاً تابعاً لجهتك';
  end if;
  if v_need_vehicle_check then
    if v_vehicle.status <> 'active' then
      raise exception 'الحافلة غير نشطة حالياً';
    end if;
    if v_vehicle.approval_status in ('suspended', 'documents_expired') then
      raise exception 'الحافلة موقوفة أو مستنداتها منتهية';
    end if;
  end if;
  if v_max_subs > coalesce(v_vehicle.capacity, 0) then
    raise exception 'سعة الحافلة (%) أقل من عدد المشتركين في إحدى الرحلات (%)', v_vehicle.capacity, v_max_subs;
  end if;

  if coalesce(array_length(v_changed_ids, 1), 0) = 0 then
    return jsonb_build_object(
      'ok', true,
      'unchanged', true,
      'updated_count', 0,
      'skipped_count', v_skipped,
      'route_name', v_route.name_ar,
      'start_time', to_char(p_start_time, 'HH24:MI'),
      'trip_direction', v_direction,
      'driver_name', v_driver.full_name,
      'vehicle_name', coalesce(nullif(btrim(coalesce(v_vehicle.name, '')), ''), v_vehicle.plate_number::text)
    );
  end if;

  -- منع تكرار نفس المسار في نفس التاريخ والاتجاه الجديد لأي من الرحلات المعدّلة
  if exists (
    select 1
    from public.daily_trips t
    join public.daily_trips a on a.id = any(v_changed_ids) and a.trip_date = t.trip_date
    where t.route_id = p_route_id
      and t.trip_direction = v_direction
      and t.status <> 'cancelled'
      and not (t.id = any(v_changed_ids))
  ) then
    raise exception 'توجد رحلة مجدولة لهذا المسار في نفس الاتجاه في إحدى التواريخ المحددة';
  end if;

  -- منع تعارض السائق/الحافلة مع رحلة أخرى خلال 90 دقيقة
  select t.id, t.start_time, t.trip_date
    into v_conflict
  from public.daily_trips t
  join public.daily_trips a on a.id = any(v_changed_ids) and a.trip_date = t.trip_date
  where t.status <> 'cancelled'
    and not (t.id = any(v_changed_ids))
    and (t.driver_id = p_driver_id or t.vehicle_id = p_vehicle_id)
    and abs(extract(epoch from (t.start_time - p_start_time))) < 90 * 60
  limit 1;
  if found then
    raise exception 'السائق أو الحافلة مرتبطان برحلة أخرى قريبة من هذا الموعد يوم (%) الساعة (%)',
      to_char(v_conflict.trip_date, 'YYYY-MM-DD'), to_char(v_conflict.start_time, 'HH24:MI');
  end if;

  update public.daily_trips
     set start_time = p_start_time,
         trip_direction = v_direction,
         driver_id = p_driver_id,
         vehicle_id = p_vehicle_id
   where id = any(v_changed_ids);
  get diagnostics v_updated_count = row_count;

  if v_driver_changed then
    foreach v_old_driver in array v_old_drivers loop
      insert into public.notifications (user_id, title, body, type, data)
      values (
        v_old_driver,
        'تم إلغاء إسناد رحلات',
        'تم إلغاء إسنادك لرحلات على مسار (' || coalesce(v_route.name_ar::text, '') || ') بواسطة إدارة الجهة.',
        'trip',
        jsonb_build_object('kind', 'daily_trip', 'route_id', v_route.id, 'direction', v_from, 'action', 'unassigned_bulk')
      );
    end loop;
    insert into public.notifications (user_id, title, body, type, data)
    values (
      p_driver_id,
      'تم إسناد رحلات جديدة',
      'تم إسنادك لـ ' || v_updated_count || ' رحلة على مسار (' || coalesce(v_route.name_ar::text, '') || ') الساعة '
        || to_char(p_start_time, 'HH24:MI') || '.',
      'trip',
      jsonb_build_object('kind', 'daily_trip', 'route_id', v_route.id, 'direction', v_direction, 'action', 'assigned_bulk')
    );
  else
    insert into public.notifications (user_id, title, body, type, data)
    values (
      p_driver_id,
      'تم تعديل تفاصيل رحلات',
      'تم تعديل ' || v_updated_count || ' رحلة على مسار (' || coalesce(v_route.name_ar::text, '') || ') لتصبح الساعة '
        || to_char(p_start_time, 'HH24:MI') || '.',
      'trip',
      jsonb_build_object('kind', 'daily_trip', 'route_id', v_route.id, 'direction', v_direction, 'action', 'updated_bulk')
    );
  end if;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'trip.bulk_update', 'ok', '-', '-', 'manager_bulk_update_trips',
    jsonb_build_object(
      'route_id', v_route.id,
      'entity_id', v_entity,
      'manager_id', auth.uid(),
      'trip_ids', to_jsonb(v_changed_ids),
      'updated_count', v_updated_count,
      'skipped_count', v_skipped,
      'old_direction', v_from,
      'new', jsonb_build_object(
        'start_time', to_char(p_start_time, 'HH24:MI'),
        'trip_direction', v_direction,
        'driver_id', p_driver_id,
        'vehicle_id', p_vehicle_id
      )
    )
  );

  return jsonb_build_object(
    'ok', true,
    'unchanged', false,
    'updated_count', v_updated_count,
    'skipped_count', v_skipped,
    'route_name', v_route.name_ar,
    'start_time', to_char(p_start_time, 'HH24:MI'),
    'trip_direction', v_direction,
    'driver_name', v_driver.full_name,
    'vehicle_name', coalesce(nullif(btrim(coalesce(v_vehicle.name, '')), ''), v_vehicle.plate_number::text)
  );
exception
  when unique_violation then
    raise exception 'توجد رحلة مجدولة لهذه المجموعة في نفس التاريخ والاتجاه';
end;
$function$;

create or replace function public.manager_bulk_delete_trips(
  p_route_id uuid,
  p_direction text
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_route record;
  v_from text := btrim(coalesce(p_direction, ''));
  v_trip record;
  v_delete_ids uuid[] := '{}'::uuid[];
  v_driver_counts jsonb := '{}'::jsonb;
  v_skipped integer := 0;
  v_deleted_count integer := 0;
  v_driver_key text;
  v_driver_count integer;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_route_id is null then
    raise exception 'المسار غير محدد';
  end if;
  if v_from not in ('go', 'return') then
    raise exception 'اتجاه الرحلات غير صالح';
  end if;

  select r.id, r.name_ar
    into v_route
  from public.routes r
  where r.id = p_route_id;
  if not found or not public.is_my_entity_route(v_route.id) then
    raise exception 'غير مصرح — هذا المسار لا يتبع جهتك';
  end if;

  for v_trip in
    select t.id, t.status, t.started_at, t.driver_id,
           exists (select 1 from public.complaints c where c.daily_trip_id = t.id) as has_complaint
    from public.daily_trips t
    where t.route_id = p_route_id
      and t.trip_direction = v_from
    order by t.trip_date, t.start_time
    for update
  loop
    if v_trip.started_at is not null
       or v_trip.status not in ('not_started', 'pending', 'cancelled')
       or v_trip.has_complaint then
      v_skipped := v_skipped + 1;
      continue;
    end if;

    v_delete_ids := array_append(v_delete_ids, v_trip.id);
    if v_trip.driver_id is not null then
      v_driver_key := v_trip.driver_id::text;
      v_driver_counts := jsonb_set(
        v_driver_counts,
        array[v_driver_key],
        to_jsonb(coalesce((v_driver_counts ->> v_driver_key)::int, 0) + 1),
        true
      );
    end if;
  end loop;

  if coalesce(array_length(v_delete_ids, 1), 0) = 0 then
    if v_skipped > 0 then
      raise exception 'لا يمكن حذف الرحلات — بدأت أو مرتبطة بشكاوى';
    end if;
    raise exception 'لا توجد رحلات قابلة للحذف في هذا المسار';
  end if;

  delete from public.daily_trips where id = any(v_delete_ids);
  get diagnostics v_deleted_count = row_count;

  for v_driver_key in select jsonb_object_keys(v_driver_counts) loop
    v_driver_count := (v_driver_counts ->> v_driver_key)::int;
    insert into public.notifications (user_id, title, body, type, data)
    values (
      v_driver_key::uuid,
      'تم حذف رحلات',
      'تم حذف ' || v_driver_count || ' رحلة من رحلاتك على مسار (' || coalesce(v_route.name_ar::text, '') || ') بواسطة إدارة الجهة.',
      'trip',
      jsonb_build_object('kind', 'daily_trip', 'route_id', v_route.id, 'direction', v_from,
        'action', 'deleted_bulk', 'count', v_driver_count)
    );
  end loop;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'trip.bulk_delete', 'ok', '-', '-', 'manager_bulk_delete_trips',
    jsonb_build_object(
      'route_id', v_route.id,
      'entity_id', v_entity,
      'manager_id', auth.uid(),
      'trip_ids', to_jsonb(v_delete_ids),
      'deleted_count', v_deleted_count,
      'skipped_count', v_skipped,
      'direction', v_from
    )
  );

  return jsonb_build_object(
    'ok', true,
    'deleted_count', v_deleted_count,
    'skipped_count', v_skipped,
    'route_name', v_route.name_ar,
    'direction', v_from
  );
end;
$function$;

revoke all on function public.manager_bulk_update_trips(uuid, text, text, time without time zone, uuid, uuid) from public, anon;
revoke all on function public.manager_bulk_delete_trips(uuid, text) from public, anon;
grant execute on function public.manager_bulk_update_trips(uuid, text, text, time without time zone, uuid, uuid) to authenticated;
grant execute on function public.manager_bulk_delete_trips(uuid, text) to authenticated;
