-- السماح باختيار تاريخ بداية الجدولة من أي شهر (حتى قبل اليوم):
-- - لا يُرفض p_start_date إذا كان في الماضي.
-- - بداية التفعيل الفعلية v_effective_start = greatest(p_start_date, تاريخ اليوم بتوقيت الرياض).
-- - جميع الرحلات (daily_trips) وفحص التعارض والعدّ والإشعار تُحسب من v_effective_start فقط،
--   فلا تُنشأ رحلات بتواريخ ماضية.
-- - نافذة الجدولة (90 يوماً كحد أقصى) وعدد الرحلات (60 كحد أقصى) تُحسب من بداية التفعيل الفعلية.
-- - يُحفظ التاريخ المختار (requested_start_date) والفِعلي (effective_start_date) في سجل التدقيق والرد.

create or replace function public.manager_create_trip_schedule(
  p_group_ids uuid[],
  p_route_name text,
  p_direction text,
  p_destination_name text,
  p_start_date date,
  p_end_date date,
  p_weekdays integer[],
  p_start_time time,
  p_driver_id uuid,
  p_vehicle_id uuid,
  p_ordered_subscription_ids uuid[] default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_effective_start date;
  v_route_name text := regexp_replace(btrim(coalesce(p_route_name, '')), '\s+', ' ', 'g');
  v_direction text := btrim(coalesce(p_direction, ''));
  v_dest text := nullif(regexp_replace(btrim(coalesce(p_destination_name, '')), '\s+', ' ', 'g'), '');
  v_days integer[] := coalesce(p_weekdays, '{}'::integer[]);
  v_group_ids uuid[];
  v_gid uuid;
  v_g public.passenger_groups%rowtype;
  v_group_type text;
  v_primary_group_id uuid;
  v_group_names_arr text[] := '{}'::text[];
  v_group_names text;
  v_group_route_count integer := 0;
  v_eligible_subs uuid[] := '{}'::uuid[];
  v_eligible_workers uuid[] := '{}'::uuid[];
  v_excluded_go_only integer := 0;
  v_excluded_return_only integer := 0;
  v_route_id uuid;
  v_trip_id uuid;
  v_driver record;
  v_vehicle record;
  v_members integer := 0;
  v_trip_count integer := 0;
  v_conflict_time time;
  v_d date;
  v_direction_ar text;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_group_ids is null
     or coalesce(array_length(p_group_ids, 1), 0) = 0
     or array_position(p_group_ids, null) is not null then
    raise exception 'اختر مجموعة واحدة على الأقل';
  end if;

  select array_agg(distinct x order by x)
    into v_group_ids
  from unnest(p_group_ids) as t(x);

  if coalesce(array_length(v_group_ids, 1), 0) > 20 then
    raise exception 'يمكن اختيار 20 مجموعة كحد أقصى للمسار الواحد';
  end if;

  if char_length(v_route_name) < 2 or char_length(v_route_name) > 100 then
    raise exception 'اسم المسار يجب أن يكون بين حرفين و100 حرف';
  end if;
  if v_direction not in ('go', 'return') then
    raise exception 'اتجاه الرحلة غير صالح';
  end if;
  v_direction_ar := case when v_direction = 'go' then 'الذهاب' else 'العودة' end;
  if p_start_date is null or p_end_date is null then
    raise exception 'تاريخ البداية والنهاية مطلوبان';
  end if;
  if p_end_date < p_start_date then
    raise exception 'تاريخ النهاية يجب أن يكون بعد تاريخ البداية أو مساوياً له';
  end if;
  -- بداية التفعيل الفعلية: اليوم إن كان التاريخ المختار في الماضي، وإلا التاريخ المختار نفسه.
  v_effective_start := greatest(p_start_date, v_today);
  if p_end_date < v_today then
    raise exception 'تاريخ النهاية قبل اليوم — لا توجد أيام لإنشاء رحلات';
  end if;
  if (p_end_date - v_effective_start) > 90 then
    raise exception 'مدة الجدولة القصوى 90 يوماً من بداية التفعيل الفعلية';
  end if;
  if p_start_time is null then
    raise exception 'وقت الانطلاق مطلوب';
  end if;
  if coalesce(array_length(v_days, 1), 0) = 0 then
    raise exception 'اختر يوماً واحداً على الأقل من أيام النشاط';
  end if;
  if exists (select 1 from unnest(v_days) d where d < 1 or d > 7) then
    raise exception 'أيام الأسبوع غير صالحة';
  end if;

  -- التحقق من المجموعات (الملكية، النوع الموحد، وحد الرحلتين لكل مجموعة باتجاه محدد)
  foreach v_gid in array v_group_ids loop
    select * into v_g
    from public.passenger_groups pg
    where pg.id = v_gid
    for update;
    if not found
       or not (
         v_g.employing_entity_id = v_entity
         or (v_g.employing_entity_id is null and public.is_my_entity_group(v_g.id))
       ) then
      raise exception 'إحدى المجموعات المختارة غير موجودة أو لا تتبع جهتك';
    end if;

    if v_group_type is null then
      v_group_type := v_g.type;
      v_primary_group_id := v_g.id;
    elsif v_g.type <> v_group_type then
      raise exception 'يجب أن تكون جميع المجموعات المختارة من نفس النوع (طلاب أو موظفون)';
    end if;

    v_group_names_arr := array_append(v_group_names_arr, v_g.group_name);

    if exists (
      select 1
      from public.routes r
      where (
          r.group_id = v_g.id
          or exists (
            select 1 from public.route_groups rg
            where rg.route_id = r.id and rg.group_id = v_g.id
          )
        )
        and (r.trip_direction = v_direction or r.trip_direction = 'both')
    ) then
      raise exception 'المجموعة «%» لديها بالفعل رحلة باتجاه % — يُسمح لكل مجموعة برحلتين فقط: ذهاب وعودة',
        v_g.group_name, v_direction_ar;
    end if;

    select count(distinct r.id)
      into v_group_route_count
    from public.routes r
    where r.group_id = v_g.id
       or exists (
         select 1 from public.route_groups rg
         where rg.route_id = r.id and rg.group_id = v_g.id
       );
    if v_group_route_count >= 2 then
      raise exception 'المجموعة «%» لديها رحلتان بالفعل (ذهاب وعودة) — لا يمكن إضافة رحلة أخرى', v_g.group_name;
    end if;
  end loop;

  v_group_names := array_to_string(v_group_names_arr, '، ');

  -- الأعضاء المؤهلون: «العودة» تستبعد «ذهاب فقط»، و«الذهاب» يستبعد «عودة فقط»
  if v_group_type = 'students' then
    select coalesce(array_agg(distinct s.id), '{}'::uuid[])
      into v_eligible_subs
    from public.passenger_groups pg
    join public.subscriptions s on s.id = any(pg.subscription_ids)
    where pg.id = any(v_group_ids)
      and s.status = 'active'
      and public.is_my_entity_subscription(s.id)
      and (
        case when v_direction = 'return'
          then coalesce(s.trip_type, '') <> 'go_only'
          else coalesce(s.trip_type, '') <> 'return_only'
        end
      );

    if v_direction = 'return' then
      select count(distinct s.id)
        into v_excluded_go_only
      from public.passenger_groups pg
      join public.subscriptions s on s.id = any(pg.subscription_ids)
      where pg.id = any(v_group_ids)
        and s.status = 'active'
        and public.is_my_entity_subscription(s.id)
        and s.trip_type = 'go_only';
    else
      select count(distinct s.id)
        into v_excluded_return_only
      from public.passenger_groups pg
      join public.subscriptions s on s.id = any(pg.subscription_ids)
      where pg.id = any(v_group_ids)
        and s.status = 'active'
        and public.is_my_entity_subscription(s.id)
        and s.trip_type = 'return_only';
    end if;

    v_members := coalesce(array_length(v_eligible_subs, 1), 0);
    if v_members = 0 then
      if v_direction = 'return' and v_excluded_go_only > 0 then
        raise exception 'لا يوجد طلاب مؤهلون لرحلة العودة — جميع الأعضاء النشطين باشتراك «ذهاب فقط»';
      elsif v_direction = 'go' and v_excluded_return_only > 0 then
        raise exception 'لا يوجد طلاب مؤهلون لرحلة الذهاب — جميع الأعضاء النشطين باشتراك «عودة فقط»';
      end if;
      raise exception 'لا يوجد أعضاء نشطون في المجموعات المختارة — أضف مشتركين نشطين أولاً';
    end if;

    -- ترتيب المدير اليدوي: كل معرف مُرسل يجب أن يكون طالباً مؤهلًا في المجموعات المختارة
    if p_ordered_subscription_ids is not null
       and exists (
         select 1
         from unnest(p_ordered_subscription_ids) as t(ordered_id)
         where t.ordered_id is null
            or not (t.ordered_id = any(v_eligible_subs))
       ) then
      raise exception 'ترتيب الطلاب يحتوي على طالب غير مؤهل أو غير موجود في المجموعات المختارة';
    end if;

    v_eligible_workers := '{}'::uuid[];
  else
    select coalesce(array_agg(distinct w.id), '{}'::uuid[])
      into v_eligible_workers
    from public.passenger_groups pg
    join public.institution_workers w on (
      w.id = any(pg.worker_ids)
      or (
        coalesce(array_length(pg.worker_ids, 1), 0) = 0
        and (
          (pg.institution_group_id is not null and w.group_id = pg.institution_group_id)
          or (pg.institution_group_id is null and w.subscription_id = any(pg.subscription_ids))
        )
      )
    )
    where pg.id = any(v_group_ids)
      and w.user_id is not null
      and public.is_my_entity_client(w.user_id);
    v_members := coalesce(array_length(v_eligible_workers, 1), 0);
    if v_members = 0 then
      raise exception 'لا يوجد موظفون نشطون في المجموعات المختارة — أضف موظفين نشطين أولاً';
    end if;
    v_eligible_subs := '{}'::uuid[];
  end if;

  -- التحقق من السائق
  select p.id, p.full_name, p.employing_entity_id, p.account_type, p.is_active
    into v_driver
  from public.profiles p
  where p.id = p_driver_id;
  if not found
     or v_driver.account_type <> 'driver'
     or v_driver.employing_entity_id is distinct from v_entity
     or v_driver.is_active is not true then
    raise exception 'السائق غير مؤهل — يجب أن يكون سائقاً نشطاً تابعاً لجهتك';
  end if;

  -- التحقق من الحافلة والسعة
  select v.id, v.plate_number, v.name, v.capacity, v.status, v.approval_status, v.employing_entity_id
    into v_vehicle
  from public.vehicles v
  where v.id = p_vehicle_id;
  if not found or v_vehicle.employing_entity_id is distinct from v_entity then
    raise exception 'الحافلة غير مؤهلة — يجب أن تكون تابعة لجهتك';
  end if;
  if v_vehicle.status <> 'active' then
    raise exception 'الحافلة غير نشطة حالياً';
  end if;
  if v_vehicle.approval_status in ('suspended', 'documents_expired') then
    raise exception 'الحافلة موقوفة أو مستنداتها منتهية';
  end if;
  if v_members > v_vehicle.capacity then
    raise exception 'سعة الحافلة (%) أقل من عدد أعضاء المجموعات (%)', v_vehicle.capacity, v_members;
  end if;

  -- حساب عدد الرحلات المطلوبة ضمن فترة التفعيل الفعلية (من اليوم فصاعداً)
  select count(*) into v_trip_count
  from generate_series(v_effective_start, p_end_date, interval '1 day') as g(d)
  where extract(isodow from g.d)::int = any(v_days);
  if v_trip_count = 0 then
    raise exception 'لا توجد أيام مطابقة لأيام النشاط ضمن الفترة المختارة';
  end if;
  if v_trip_count > 60 then
    raise exception 'عدد الرحلات الناتج (%) يتجاوز الحد المسموح (60) — قلّل الفترة أو أيام النشاط', v_trip_count;
  end if;

  -- التحقق من تعارض السائق/الحافلة في كل تاريخ سيُنشأ
  for v_d in
    select g.d::date
    from generate_series(v_effective_start, p_end_date, interval '1 day') as g(d)
    where extract(isodow from g.d)::int = any(v_days)
  loop
    select t.start_time into v_conflict_time
    from public.daily_trips t
    where t.trip_date = v_d
      and t.status <> 'cancelled'
      and (t.driver_id = p_driver_id or t.vehicle_id = p_vehicle_id)
      and abs(extract(epoch from (t.start_time - p_start_time))) < 90 * 60
    limit 1;
    if found then
      raise exception 'تعارض في يوم %: السائق أو الحافلة مرتبطان برحلة أخرى قريبة من الموعد (%)',
        to_char(v_d, 'YYYY-MM-DD'), to_char(v_conflict_time, 'HH24:MI');
    end if;
  end loop;

  -- إنشاء المسار وربطه بجميع المجموعات المختارة
  insert into public.routes (
    name_ar, route_type, trip_direction, is_active, group_id, custom_dest_name, employing_entity_id
  )
  values (
    v_route_name, v_group_type, v_direction, true, v_primary_group_id, v_dest, v_entity
  )
  returning id into v_route_id;

  insert into public.route_groups (route_id, group_id, employing_entity_id)
  select v_route_id, gid, v_entity
  from unnest(v_group_ids) as t(gid)
  on conflict (route_id, group_id) do nothing;

  -- إنشاء المحطات من بيانات الأعضاء المؤهلين (بدون تكرار)
  if v_group_type = 'students' then
    -- order_index حسب ترتيب المدير اليدوي (p_ordered_subscription_ids)،
    -- وأي طالب غير مذكور يُلحق في النهاية أبجدياً بالاسم.
    insert into public.route_stops (
      route_id, subscription_id, pickup_neighborhood_id, pickup_lat, pickup_lng, order_index
    )
    select
      v_route_id,
      s.id,
      coalesce(s.neighborhood_id, c.neighborhood_id),
      coalesce(s.custom_pickup_lat, c.pickup_lat::numeric),
      coalesce(s.custom_pickup_lng, c.pickup_lng::numeric),
      (row_number() over (
        order by coalesce(array_position(p_ordered_subscription_ids, s.id), 2147483647),
                 coalesce(nullif(btrim(coalesce(c.full_name, '')), ''), s.subscriber_name, ''), s.id
      ) - 1)::smallint
    from public.subscriptions s
    left join public.children c on c.id = s.child_id
    where s.id = any(v_eligible_subs);
  else
    insert into public.route_stops (
      route_id, worker_id, pickup_neighborhood_id, pickup_lat, pickup_lng, order_index
    )
    select
      v_route_id,
      w.id,
      w.neighborhood_id,
      w.pickup_lat,
      w.pickup_lng,
      (row_number() over (order by w.created_at, w.id) - 1)::smallint
    from public.institution_workers w
    where w.id = any(v_eligible_workers);
  end if;

  -- إنشاء الرحلات والمشتركين لكل تاريخ مطابق ضمن فترة التفعيل الفعلية
  for v_d in
    select g.d::date
    from generate_series(v_effective_start, p_end_date, interval '1 day') as g(d)
    where extract(isodow from g.d)::int = any(v_days)
  loop
    insert into public.daily_trips (
      route_id, driver_id, vehicle_id, trip_date, trip_direction, start_time, status, group_id
    )
    values (
      v_route_id, p_driver_id, p_vehicle_id, v_d, v_direction, p_start_time, 'not_started', v_primary_group_id
    )
    returning id into v_trip_id;

    insert into public.trip_subscribers (daily_trip_id, stop_id, subscription_id, status)
    select
      v_trip_id,
      rs.id,
      coalesce(rs.subscription_id, iw.subscription_id),
      'pending'
    from public.route_stops rs
    left join public.institution_workers iw on iw.id = rs.worker_id
    where rs.route_id = v_route_id
    on conflict (daily_trip_id, stop_id) do nothing;
  end loop;

  insert into public.notifications (user_id, title, body, type, data)
  values (
    p_driver_id,
    'تم إسناد جدول رحلات جديد',
    'تم إسنادك لرحلات (' || v_route_name || ') — ' || v_direction_ar || ' للمجموعة ('
      || coalesce(v_group_names, '') || ') من '
      || to_char(v_effective_start, 'YYYY-MM-DD') || ' إلى ' || to_char(p_end_date, 'YYYY-MM-DD')
      || ' الساعة ' || to_char(p_start_time, 'HH24:MI') || ' (' || v_trip_count || ' رحلة)',
    'trip',
    jsonb_build_object(
      'kind', 'trip_schedule',
      'route_id', v_route_id,
      'group_id', v_primary_group_id,
      'group_ids', v_group_ids,
      'direction', v_direction,
      'trip_count', v_trip_count,
      'requested_start_date', p_start_date,
      'effective_start_date', v_effective_start,
      'start_date', v_effective_start,
      'end_date', p_end_date
    )
  );

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'trip.schedule_create', 'ok', '-', '-', 'manager_create_trip_schedule',
    jsonb_build_object(
      'group_id', v_primary_group_id,
      'group_ids', v_group_ids,
      'group_names', v_group_names_arr,
      'route_id', v_route_id,
      'trip_count', v_trip_count,
      'group_name', v_group_names,
      'route_name', v_route_name,
      'group_type', v_group_type,
      'direction', v_direction,
      'requested_start_date', p_start_date,
      'effective_start_date', v_effective_start,
      'start_date', v_effective_start,
      'end_date', p_end_date,
      'weekdays', v_days,
      'start_time', p_start_time,
      'driver_id', p_driver_id,
      'vehicle_id', p_vehicle_id,
      'members', v_members,
      'excluded_go_only', v_excluded_go_only,
      'excluded_return_only', v_excluded_return_only,
      'ordered_students', case
        when v_group_type = 'students' then coalesce(array_length(p_ordered_subscription_ids, 1), 0)
        else 0
      end,
      'entity_id', v_entity,
      'manager_id', auth.uid()
    )
  );

  return jsonb_build_object(
    'ok', true,
    'group_id', v_primary_group_id,
    'group_ids', v_group_ids,
    'group_name', v_group_names,
    'group_names', v_group_names_arr,
    'route_id', v_route_id,
    'route_name', v_route_name,
    'direction', v_direction,
    'trips_created', v_trip_count,
    'requested_start_date', p_start_date,
    'effective_start_date', v_effective_start,
    'start_date', v_effective_start,
    'end_date', p_end_date,
    'start_time', to_char(p_start_time, 'HH24:MI'),
    'members', v_members,
    'excluded_go_only', v_excluded_go_only,
    'excluded_return_only', v_excluded_return_only
  );
exception
  when unique_violation then
    raise exception 'تعارض: توجد رحلة مجدولة لنفس المجموعة في أحد التواريخ المختارة أو باتجاه محجوز';
end;
$function$;

revoke all on function public.manager_create_trip_schedule(uuid[], text, text, text, date, date, integer[], time, uuid, uuid, uuid[]) from public, anon;
grant execute on function public.manager_create_trip_schedule(uuid[], text, text, text, date, date, integer[], time, uuid, uuid, uuid[]) to authenticated;
