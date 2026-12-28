-- عرض جميع رحلات الجهة المسجلة في شاشة منبثقة (مع إمكانية التعديل والحذف).
create or replace function public.manager_all_trips()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_res jsonb;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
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
  ) order by
    (t.trip_date >= v_today) desc,
    case when t.trip_date >= v_today then t.trip_date end asc,
    t.trip_date desc,
    t.start_time asc,
    r.name_ar asc
  ), '[]'::jsonb)
  into v_res
  from public.daily_trips t
  join public.routes r on r.id = t.route_id
  left join public.passenger_groups pg on pg.id = t.group_id
  left join public.profiles dp on dp.id = t.driver_id
  left join public.vehicles v on v.id = t.vehicle_id
  where public.is_my_entity_route(t.route_id) or public.is_my_entity_trip(t.id);

  return v_res;
end;
$function$;

revoke all on function public.manager_all_trips() from public, anon;
grant execute on function public.manager_all_trips() to authenticated;
