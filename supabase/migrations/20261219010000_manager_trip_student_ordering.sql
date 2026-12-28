-- ترتيب الطلاب يدوياً عند إنشاء الرحلة (خطوة «الترتيب» في معالج إضافة رحلة):
-- 1) manager_passenger_groups: إرجاع حي المنزل ورابط الموقع وإحداثياته لكل عضو.
-- 2) manager_create_trip_schedule: استقبال ترتيب الطلاب اليدوي p_ordered_subscription_ids
--    وإسناد route_stops.order_index = 0..n-1 حسب ترتيب المصفوفة (بدون الاعتماد على created_at).
--    أي طالب مؤهل غير مذكور في المصفوفة يُلحق في النهاية أبجدياً بالاسم.

-- ── 1) إعادة إنشاء دالة جدولة الرحلات مع ترتيب الطلاب اليدوي ─────────────────
-- يجب حذف الغلاف أولاً لأن الدالة الرئيسية مرتبطة به.
drop function if exists public.manager_create_trip_schedule(uuid, text, text, text, date, date, integer[], time, uuid, uuid);
drop function if exists public.manager_create_trip_schedule(uuid[], text, text, text, date, date, integer[], time, uuid, uuid);

create function public.manager_create_trip_schedule(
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
  if p_start_date < v_today then
    raise exception 'تاريخ البداية لا يمكن أن يكون في الماضي';
  end if;
  if p_end_date < p_start_date then
    raise exception 'تاريخ النهاية يجب أن يكون بعد تاريخ البداية أو مساوياً له';
  end if;
  if (p_end_date - p_start_date) > 90 then
    raise exception 'مدة الجدولة القصوى 90 يوماً';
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

  -- حساب عدد الرحلات المطلوبة ضمن الفترة
  select count(*) into v_trip_count
  from generate_series(p_start_date, p_end_date, interval '1 day') as g(d)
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
    from generate_series(p_start_date, p_end_date, interval '1 day') as g(d)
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

  -- إنشاء الرحلات والمشتركين لكل تاريخ مطابق
  for v_d in
    select g.d::date
    from generate_series(p_start_date, p_end_date, interval '1 day') as g(d)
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
      || to_char(p_start_date, 'YYYY-MM-DD') || ' إلى ' || to_char(p_end_date, 'YYYY-MM-DD')
      || ' الساعة ' || to_char(p_start_time, 'HH24:MI') || ' (' || v_trip_count || ' رحلة)',
    'trip',
    jsonb_build_object(
      'kind', 'trip_schedule',
      'route_id', v_route_id,
      'group_id', v_primary_group_id,
      'group_ids', v_group_ids,
      'direction', v_direction,
      'trip_count', v_trip_count,
      'start_date', p_start_date,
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
      'start_date', p_start_date,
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
    'start_date', p_start_date,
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

-- غلاف توافقي بالتوقيع القديم (p_group_id) يستدعي الدالة الجديدة بدون ترتيب يدوي.
create function public.manager_create_trip_schedule(
  p_group_id uuid,
  p_route_name text,
  p_direction text,
  p_destination_name text,
  p_start_date date,
  p_end_date date,
  p_weekdays integer[],
  p_start_time time,
  p_driver_id uuid,
  p_vehicle_id uuid
)
returns jsonb
language sql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
  select public.manager_create_trip_schedule(
    array[p_group_id]::uuid[],
    p_route_name,
    p_direction,
    p_destination_name,
    p_start_date,
    p_end_date,
    p_weekdays,
    p_start_time,
    p_driver_id,
    p_vehicle_id,
    null::uuid[]
  );
$function$;

revoke all on function public.manager_create_trip_schedule(uuid, text, text, text, date, date, integer[], time, uuid, uuid) from public, anon;
grant execute on function public.manager_create_trip_schedule(uuid, text, text, text, date, date, integer[], time, uuid, uuid) to authenticated;

-- ── 2) مجموعات الركاب: حي المنزل ورابط الموقع والإحداثيات لكل عضو ────────────
create or replace function public.manager_passenger_groups()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_res jsonb;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', g.id,
    'group_name', g.group_name,
    'type', g.type,
    'notes', coalesce(g.notes, ''),
    'created_at', g.created_at,
    'employing_entity_id', g.employing_entity_id,
    'subscription_ids', to_jsonb(g.subscription_ids),
    'worker_ids', to_jsonb(g.worker_ids),
    'members', g.members,
    'members_count', g.members_count,
    'total_members', g.total_members,
    'routes', g.routes,
    'has_go_route', g.has_go_route,
    'has_return_route', g.has_return_route
  ) order by g.created_at desc, g.group_name asc), '[]'::jsonb)
  into v_res
  from (
    select
      pg.id,
      pg.group_name,
      pg.type,
      pg.notes,
      pg.created_at,
      pg.employing_entity_id,
      pg.subscription_ids,
      pg.worker_ids,
      coalesce(m.members, '[]'::jsonb) as members,
      coalesce(m.members_count, 0) as members_count,
      coalesce(m.total_members, 0) as total_members,
      coalesce(r.routes, '[]'::jsonb) as routes,
      coalesce(r.has_go, false) as has_go_route,
      coalesce(r.has_return, false) as has_return_route
    from public.passenger_groups pg
    left join lateral (
      select
        jsonb_agg(jsonb_build_object(
          'id', x.member_id,
          'name', x.member_name,
          'subscriber_name', x.subscriber_name,
          'guardian_name', x.guardian_name,
          'phone', x.phone,
          'trip_type', x.trip_type,
          'status', x.status,
          'detail', x.detail,
          'is_active', x.is_active,
          'neighborhood_name', x.neighborhood_name,
          'location_link', x.location_link,
          'pickup_lat', x.pickup_lat,
          'pickup_lng', x.pickup_lng
        ) order by x.sort_name, x.member_id) as members,
        count(*) filter (where x.is_active) as members_count,
        count(*) as total_members
      from (
        -- طلاب: من subscription_ids المسجلة في المجموعة، مع اسم ولي الأمر وموقع المنزل
        select
          s.id as member_id,
          coalesce(nullif(btrim(coalesce(c.full_name, '')), ''), s.subscriber_name, '—') as member_name,
          coalesce(s.subscriber_name, '') as subscriber_name,
          coalesce(nullif(btrim(coalesce(pr.full_name::text, '')), ''), s.subscriber_name, '') as guardian_name,
          ''::text as phone,
          coalesce(s.trip_type, '') as trip_type,
          coalesce(s.status, '') as status,
          coalesce(su.name_ar::text, '') as detail,
          (s.id is not null and s.status = 'active' and public.is_my_entity_subscription(s.id)) as is_active,
          coalesce(c.full_name, s.subscriber_name, '') as sort_name,
          coalesce(n.name_ar::text, '') as neighborhood_name,
          coalesce(
            nullif(btrim(s.pickup_location_link), ''),
            nullif(btrim(c.pickup_location_link), ''),
            ''
          ) as location_link,
          coalesce(s.custom_pickup_lat, c.pickup_lat::numeric) as pickup_lat,
          coalesce(s.custom_pickup_lng, c.pickup_lng::numeric) as pickup_lng
        from unnest(pg.subscription_ids) as sid
        left join public.subscriptions s on s.id = sid
        left join public.profiles pr on pr.id = s.user_id
        left join public.children c on c.id = s.child_id
        left join public.schools_universities su on su.id = s.school_university_id
        left join public.neighborhoods n on n.id = coalesce(s.neighborhood_id, c.neighborhood_id)
        where pg.type = 'students'

        union all

        -- موظفون: من worker_ids أو من مصدر المؤسسة/الاشتراكات للمجموعات القديمة
        select
          w.id as member_id,
          coalesce(nullif(btrim(coalesce(w.worker_name, '')), ''), '—') as member_name,
          ''::text as subscriber_name,
          ''::text as guardian_name,
          coalesce(w.phone_number::text, '') as phone,
          ''::text as trip_type,
          case when w.user_id is not null and public.is_my_entity_client(w.user_id) then 'active' else 'inactive' end as status,
          ''::text as detail,
          (w.id is not null and w.user_id is not null and public.is_my_entity_client(w.user_id)) as is_active,
          coalesce(w.worker_name, '') as sort_name,
          coalesce(wn.name_ar::text, '') as neighborhood_name,
          ''::text as location_link,
          w.pickup_lat,
          w.pickup_lng
        from (
          select wid as worker_id from unnest(pg.worker_ids) as wid
          union
          select w2.id
          from public.institution_workers w2
          where pg.type = 'employees'
            and coalesce(array_length(pg.worker_ids, 1), 0) = 0
            and (
              (pg.institution_group_id is not null and w2.group_id = pg.institution_group_id)
              or (pg.institution_group_id is null and w2.subscription_id = any(pg.subscription_ids))
            )
        ) wid
        join public.institution_workers w on w.id = wid.worker_id
        left join public.neighborhoods wn on wn.id = w.neighborhood_id
        where pg.type = 'employees'
      ) x
    ) m on true
    left join lateral (
      select
        jsonb_agg(jsonb_build_object(
          'id', r.id,
          'name', r.name_ar::text,
          'direction', r.trip_direction,
          'route_type', r.route_type,
          'destination', coalesce(nullif(btrim(coalesce(r.custom_dest_name, '')), ''), su.name_ar::text, ''),
          'stops_count', (select count(*) from public.route_stops rs where rs.route_id = r.id),
          'trips_count', (select count(*) from public.daily_trips t where t.route_id = r.id),
          'is_active', r.is_active,
          'created_at', r.created_at,
          'group_ids', coalesce((
            select jsonb_agg(rg.group_id order by pg2.group_name, rg.group_id)
            from public.route_groups rg
            join public.passenger_groups pg2 on pg2.id = rg.group_id
            where rg.route_id = r.id
          ), jsonb_build_array(pg.id)),
          'group_names', coalesce((
            select jsonb_agg(pg2.group_name order by pg2.group_name, rg.group_id)
            from public.route_groups rg
            join public.passenger_groups pg2 on pg2.id = rg.group_id
            where rg.route_id = r.id
          ), jsonb_build_array(pg.group_name))
        ) order by r.created_at, r.id) as routes,
        coalesce(bool_or(r.trip_direction in ('go', 'both')), false) as has_go,
        coalesce(bool_or(r.trip_direction in ('return', 'both')), false) as has_return
      from public.routes r
      left join public.schools_universities su on su.id = r.destination_id
      where r.group_id = pg.id
         or exists (
           select 1 from public.route_groups rg
           where rg.route_id = r.id and rg.group_id = pg.id
         )
    ) r on true
    where pg.employing_entity_id = v_entity
       or (pg.employing_entity_id is null and public.is_my_entity_group(pg.id))
  ) g;

  return v_res;
end;
$function$;

revoke all on function public.manager_passenger_groups() from public, anon;
grant execute on function public.manager_passenger_groups() to authenticated;
