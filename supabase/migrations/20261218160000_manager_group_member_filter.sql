-- فلترة أعضاء المجموعات: لا يظهر في نموذج إنشاء/تعديل المجموعة إلا الطلاب أو الموظفون
-- الذين ليسوا أعضاء في أي مجموعة تابعة لجهة المدير (مع إبقاء أعضاء المجموعة الحالية عند التعديل).
-- 1) manager_trip_options(): استبعاد الاشتراكات النشطة المضافين إلى مجموعة طلاب،
--    واستبعاد الموظفين المضافين إلى مجموعة موظفين (بما في ذلك المجموعات القديمة المشتقة من
--    institution_group_id أو subscription_ids).
-- 2) manager_create_passenger_group(...): رفض اختيار أعضاء مضافين بالفعل إلى مجموعة.
-- 3) manager_update_passenger_group(...): السماح بالإبقاء على أعضاء المجموعة الحالية،
--    ورفض إضافة عضو مضاف بالفعل إلى مجموعة أخرى.

create or replace function public.manager_trip_options()
returns jsonb
language plpgsql
stable
security definer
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

  select jsonb_build_object(
    'today', v_today,
    'routes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id,
        'name', r.name_ar::text,
        'route_type', r.route_type,
        'trip_direction', r.trip_direction,
        'group_id', r.group_id,
        'group_name', coalesce(pg.group_name, ''),
        'destination', coalesce(nullif(btrim(coalesce(r.custom_dest_name, '')), ''), su.name_ar::text, ''),
        'stops_count', (select count(*) from public.route_stops rs where rs.route_id = r.id)
      ) order by r.name_ar)
      from public.routes r
      left join public.passenger_groups pg on pg.id = r.group_id
      left join public.schools_universities su on su.id = r.destination_id
      where r.is_active = true
        and public.is_my_entity_route(r.id)
    ), '[]'::jsonb),
    'drivers', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id,
        'name', coalesce(nullif(btrim(coalesce(p.full_name, '')), ''), 'سائق'),
        'phone', coalesce(p.phone_number::text, ''),
        'driver_number', coalesce(p.driver_number::text, ''),
        'scope', coalesce(p.driver_scope, '')
      ) order by p.full_name)
      from public.profiles p
      where p.account_type = 'driver'
        and p.employing_entity_id = v_entity
        and p.is_active = true
    ), '[]'::jsonb),
    'vehicles', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', v.id,
        'name', coalesce(nullif(btrim(coalesce(v.name, '')), ''), v.plate_number::text),
        'plate_number', v.plate_number::text,
        'vehicle_type', v.vehicle_type,
        'capacity', coalesce(v.capacity, 0),
        'status', v.status,
        'approval_status', v.approval_status
      ) order by coalesce(nullif(btrim(coalesce(v.name, '')), ''), v.plate_number::text))
      from public.vehicles v
      where v.employing_entity_id = v_entity
        and v.status = 'active'
        and v.approval_status not in ('suspended', 'documents_expired')
    ), '[]'::jsonb),
    'subscriptions', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id,
        'subscriber_name', coalesce(s.subscriber_name::text, ''),
        'child_name', coalesce(c.full_name::text, ''),
        'school_name', coalesce(nullif(btrim(coalesce(c.custom_school_name, '')), ''), su.name_ar::text, ''),
        'neighborhood_name', coalesce(n.name_ar::text, ''),
        'trip_type', coalesce(s.trip_type, ''),
        'pickup_lat', coalesce(s.custom_pickup_lat, c.pickup_lat::numeric, 0),
        'pickup_lng', coalesce(s.custom_pickup_lng, c.pickup_lng::numeric, 0)
      ) order by coalesce(c.full_name, s.subscriber_name))
      from public.subscriptions s
      join public.profiles p on p.id = s.user_id
      left join public.children c on c.id = s.child_id
      left join public.schools_universities su on su.id = s.school_university_id
      left join public.neighborhoods n on n.id = s.neighborhood_id
      where s.status = 'active'
        and p.employing_entity_id = v_entity
        and p.account_type in ('parent', 'institution')
        and public.is_my_entity_subscription(s.id)
        -- لا يظهر إلا الطلاب (الاشتراكات) غير المضافين إلى أي مجموعة طلاب تابعة للجهة
        and not exists (
          select 1
          from public.passenger_groups g
          where g.type = 'students'
            and s.id = any(coalesce(g.subscription_ids, '{}'::uuid[]))
            and (
              g.employing_entity_id = v_entity
              or (g.employing_entity_id is null and public.is_my_entity_group(g.id))
            )
        )
    ), '[]'::jsonb),
    'workers', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id,
        'worker_name', coalesce(w.worker_name::text, ''),
        'phone', coalesce(w.phone_number::text, ''),
        'group_name', coalesce(g.name, ''),
        'subscription_id', w.subscription_id,
        'pickup_lat', coalesce(w.pickup_lat, 0),
        'pickup_lng', coalesce(w.pickup_lng, 0)
      ) order by w.worker_name)
      from public.institution_workers w
      left join public.institution_worker_groups g on g.id = w.group_id
      where w.user_id is not null
        and public.is_my_entity_client(w.user_id)
        -- لا يظهر إلا الموظفون غير المضافين إلى أي مجموعة موظفين تابعة للجهة
        and not exists (
          select 1
          from public.passenger_groups pg
          where pg.type = 'employees'
            and (
              pg.employing_entity_id = v_entity
              or (pg.employing_entity_id is null and public.is_my_entity_group(pg.id))
            )
            and (
              w.id = any(coalesce(pg.worker_ids, '{}'::uuid[]))
              or (
                coalesce(array_length(pg.worker_ids, 1), 0) = 0
                and (
                  (pg.institution_group_id is not null and w.group_id = pg.institution_group_id)
                  or (pg.institution_group_id is null and w.subscription_id = any(coalesce(pg.subscription_ids, '{}'::uuid[])))
                )
              )
            )
        )
    ), '[]'::jsonb)
  ) into v_res;

  return v_res;
end;
$function$;

create or replace function public.manager_create_passenger_group(
  p_group_name text,
  p_group_type text,
  p_subscription_ids uuid[],
  p_worker_ids uuid[]
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_group_name text := regexp_replace(btrim(coalesce(p_group_name, '')), '\s+', ' ', 'g');
  v_type text := btrim(coalesce(p_group_type, ''));
  v_subs uuid[] := coalesce(p_subscription_ids, '{}'::uuid[]);
  v_workers uuid[] := coalesce(p_worker_ids, '{}'::uuid[]);
  v_bad integer := 0;
  v_members integer := 0;
  v_group_id uuid;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if char_length(v_group_name) < 2 or char_length(v_group_name) > 100 then
    raise exception 'اسم المجموعة يجب أن يكون بين حرفين و100 حرف';
  end if;
  if v_type not in ('students', 'employees') then
    raise exception 'نوع المجموعة غير صالح';
  end if;
  if exists (
    select 1 from public.passenger_groups pg
    where pg.employing_entity_id = v_entity
      and lower(btrim(pg.group_name)) = lower(v_group_name)
  ) then
    raise exception 'توجد مجموعة أخرى بنفس الاسم — اختر اسماً مختلفاً';
  end if;

  if v_type = 'students' then
    if coalesce(array_length(v_subs, 1), 0) = 0 then
      raise exception 'اختر مشتركاً واحداً على الأقل للمجموعة';
    end if;
    select count(*) into v_bad
    from unnest(v_subs) as sid
    left join public.subscriptions s on s.id = sid
    where s.id is null
       or s.status <> 'active'
       or not public.is_my_entity_subscription(s.id);
    if v_bad > 0 then
      raise exception 'بعض المشتركين المختارين غير تابعين لجهتك أو غير نشطين';
    end if;
    select count(*) into v_bad
    from unnest(v_subs) as x(sid)
    where exists (
      select 1
      from public.passenger_groups g
      where g.type = 'students'
        and x.sid = any(coalesce(g.subscription_ids, '{}'::uuid[]))
        and (
          g.employing_entity_id = v_entity
          or (g.employing_entity_id is null and public.is_my_entity_group(g.id))
        )
    );
    if v_bad > 0 then
      raise exception 'بعض المشتركين المختارين مضافون بالفعل إلى مجموعة — اختر مشتركين بلا مجموعة';
    end if;
    select coalesce(array_agg(distinct sid order by sid), '{}'::uuid[]) into v_subs
    from unnest(v_subs) as sid;
    select coalesce(array_length(v_subs, 1), 0) into v_members;
    v_workers := '{}'::uuid[];
  else
    if coalesce(array_length(v_workers, 1), 0) = 0 then
      raise exception 'اختر موظفاً واحداً على الأقل للمجموعة';
    end if;
    select count(*) into v_bad
    from unnest(v_workers) as wid
    left join public.institution_workers w on w.id = wid
    where w.id is null
       or w.user_id is null
       or not public.is_my_entity_client(w.user_id);
    if v_bad > 0 then
      raise exception 'بعض الموظفين المختارين غير تابعين لجهة عملك';
    end if;
    select count(*) into v_bad
    from unnest(v_workers) as x(wid)
    join public.institution_workers w on w.id = x.wid
    where exists (
      select 1
      from public.passenger_groups g
      where g.type = 'employees'
        and (
          g.employing_entity_id = v_entity
          or (g.employing_entity_id is null and public.is_my_entity_group(g.id))
        )
        and (
          w.id = any(coalesce(g.worker_ids, '{}'::uuid[]))
          or (
            coalesce(array_length(g.worker_ids, 1), 0) = 0
            and (
              (g.institution_group_id is not null and w.group_id = g.institution_group_id)
              or (g.institution_group_id is null and w.subscription_id = any(coalesce(g.subscription_ids, '{}'::uuid[])))
            )
          )
        )
    );
    if v_bad > 0 then
      raise exception 'بعض الموظفين المختارين مضافون بالفعل إلى مجموعة — اختر موظفين بلا مجموعة';
    end if;
    select coalesce(array_agg(distinct wid order by wid), '{}'::uuid[]) into v_workers
    from unnest(v_workers) as wid;
    select coalesce(array_length(v_workers, 1), 0) into v_members;
    select coalesce(
      array_agg(distinct w.subscription_id order by w.subscription_id)
        filter (where w.subscription_id is not null),
      '{}'::uuid[]
    )
      into v_subs
    from public.institution_workers w
    where w.id = any(v_workers);
  end if;

  insert into public.passenger_groups (
    group_name, type, subscription_ids, worker_ids, notes, employing_entity_id
  )
  values (
    v_group_name, v_type, v_subs, v_workers, 'أُنشئت من لوحة مدير الجهة', v_entity
  )
  returning id into v_group_id;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'group.create', 'ok', '-', '-', 'manager_create_passenger_group',
    jsonb_build_object(
      'group_id', v_group_id,
      'group_name', v_group_name,
      'group_type', v_type,
      'members', v_members,
      'entity_id', v_entity,
      'manager_id', auth.uid()
    )
  );

  return jsonb_build_object(
    'ok', true,
    'id', v_group_id,
    'group_id', v_group_id,
    'group_name', v_group_name,
    'type', v_type,
    'members_count', v_members
  );
end;
$function$;

create or replace function public.manager_update_passenger_group(
  p_group_id uuid,
  p_group_name text,
  p_subscription_ids uuid[],
  p_worker_ids uuid[]
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_group public.passenger_groups%rowtype;
  v_group_name text := regexp_replace(btrim(coalesce(p_group_name, '')), '\s+', ' ', 'g');
  v_subs uuid[] := coalesce(p_subscription_ids, '{}'::uuid[]);
  v_workers uuid[] := coalesce(p_worker_ids, '{}'::uuid[]);
  v_existing_workers uuid[] := '{}'::uuid[];
  v_bad integer := 0;
  v_members integer := 0;
  v_old_members integer := 0;
begin
  if v_entity is null then
    raise exception 'غير مصرح — الحساب ليس مدير جهة نشطة';
  end if;
  if p_group_id is null then
    raise exception 'المجموعة غير محددة';
  end if;

  select * into v_group
  from public.passenger_groups pg
  where pg.id = p_group_id
  for update;
  if not found
     or not (
       v_group.employing_entity_id = v_entity
       or (v_group.employing_entity_id is null and public.is_my_entity_group(v_group.id))
     ) then
    raise exception 'المجموعة غير موجودة أو لا تتبع جهتك';
  end if;

  if char_length(v_group_name) < 2 or char_length(v_group_name) > 100 then
    raise exception 'اسم المجموعة يجب أن يكون بين حرفين و100 حرف';
  end if;
  if exists (
    select 1 from public.passenger_groups pg
    where pg.employing_entity_id = v_entity
      and pg.id <> v_group.id
      and lower(btrim(pg.group_name)) = lower(v_group_name)
  ) then
    raise exception 'توجد مجموعة أخرى بنفس الاسم — اختر اسماً مختلفاً';
  end if;

  if v_group.type = 'students' then
    v_old_members := coalesce(array_length(v_group.subscription_ids, 1), 0);
    if coalesce(array_length(v_subs, 1), 0) = 0 then
      raise exception 'اختر مشتركاً واحداً على الأقل للمجموعة';
    end if;
    select count(*) into v_bad
    from unnest(v_subs) as x(sid)
    left join public.subscriptions s on s.id = x.sid
    where s.id is null
       or not (
         (s.status = 'active' and public.is_my_entity_subscription(s.id))
         or x.sid = any(coalesce(v_group.subscription_ids, '{}'::uuid[]))
       );
    if v_bad > 0 then
      raise exception 'بعض المشتركين المختارين غير تابعين لجهتك أو غير نشطين';
    end if;
    -- يُسمح بالإبقاء على أعضاء المجموعة الحالية، ويُرفض إضافة عضو في مجموعة أخرى
    select count(*) into v_bad
    from unnest(v_subs) as x(sid)
    where not (x.sid = any(coalesce(v_group.subscription_ids, '{}'::uuid[])))
      and exists (
        select 1
        from public.passenger_groups g
        where g.id <> v_group.id
          and g.type = 'students'
          and x.sid = any(coalesce(g.subscription_ids, '{}'::uuid[]))
          and (
            g.employing_entity_id = v_entity
            or (g.employing_entity_id is null and public.is_my_entity_group(g.id))
          )
      );
    if v_bad > 0 then
      raise exception 'بعض المشتركين المختارين مضافون بالفعل إلى مجموعة أخرى — اختر مشتركين بلا مجموعة';
    end if;
    select coalesce(array_agg(distinct sid order by sid), '{}'::uuid[]) into v_subs
    from unnest(v_subs) as sid;
    select coalesce(array_length(v_subs, 1), 0) into v_members;
    v_workers := '{}'::uuid[];
  else
    -- الأعضاء الحاليون: المخزّنون في worker_ids أو المشتقّون للمجموعات القديمة
    select coalesce(array_agg(distinct x.worker_id), '{}'::uuid[]) into v_existing_workers
    from (
      select wid as worker_id
      from unnest(coalesce(v_group.worker_ids, '{}'::uuid[])) as wid
      union
      select w2.id
      from public.institution_workers w2
      where coalesce(array_length(v_group.worker_ids, 1), 0) = 0
        and (
          (v_group.institution_group_id is not null and w2.group_id = v_group.institution_group_id)
          or (v_group.institution_group_id is null and w2.subscription_id = any(coalesce(v_group.subscription_ids, '{}'::uuid[])))
        )
    ) x;
    v_old_members := coalesce(array_length(v_existing_workers, 1), 0);
    if coalesce(array_length(v_workers, 1), 0) = 0 then
      raise exception 'اختر موظفاً واحداً على الأقل للمجموعة';
    end if;
    select count(*) into v_bad
    from unnest(v_workers) as x(wid)
    left join public.institution_workers w on w.id = x.wid
    where w.id is null
       or not (
         (w.user_id is not null and public.is_my_entity_client(w.user_id))
         or x.wid = any(v_existing_workers)
       );
    if v_bad > 0 then
      raise exception 'بعض الموظفين المختارين غير تابعين لجهة عملك';
    end if;
    -- يُسمح بالإبقاء على أعضاء المجموعة الحالية، ويُرفض إضافة موظف في مجموعة أخرى
    select count(*) into v_bad
    from unnest(v_workers) as x(wid)
    join public.institution_workers w on w.id = x.wid
    where not (x.wid = any(v_existing_workers))
      and exists (
        select 1
        from public.passenger_groups g
        where g.id <> v_group.id
          and g.type = 'employees'
          and (
            g.employing_entity_id = v_entity
            or (g.employing_entity_id is null and public.is_my_entity_group(g.id))
          )
          and (
            w.id = any(coalesce(g.worker_ids, '{}'::uuid[]))
            or (
              coalesce(array_length(g.worker_ids, 1), 0) = 0
              and (
                (g.institution_group_id is not null and w.group_id = g.institution_group_id)
                or (g.institution_group_id is null and w.subscription_id = any(coalesce(g.subscription_ids, '{}'::uuid[])))
              )
            )
          )
      );
    if v_bad > 0 then
      raise exception 'بعض الموظفين المختارين مضافون بالفعل إلى مجموعة أخرى — اختر موظفين بلا مجموعة';
    end if;
    select coalesce(array_agg(distinct wid order by wid), '{}'::uuid[]) into v_workers
    from unnest(v_workers) as wid;
    select coalesce(array_length(v_workers, 1), 0) into v_members;
    select coalesce(
      array_agg(distinct w.subscription_id order by w.subscription_id)
        filter (where w.subscription_id is not null),
      '{}'::uuid[]
    )
      into v_subs
    from public.institution_workers w
    where w.id = any(v_workers);
  end if;

  update public.passenger_groups pg
     set group_name = v_group_name,
         subscription_ids = v_subs,
         worker_ids = v_workers
   where pg.id = v_group.id;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'group.update', 'ok', '-', '-', 'manager_update_passenger_group',
    jsonb_build_object(
      'group_id', v_group.id,
      'group_type', v_group.type,
      'entity_id', v_entity,
      'manager_id', auth.uid(),
      'old', jsonb_build_object(
        'group_name', v_group.group_name,
        'members', v_old_members
      ),
      'new', jsonb_build_object(
        'group_name', v_group_name,
        'members', v_members
      )
    )
  );

  return jsonb_build_object(
    'ok', true,
    'id', v_group.id,
    'group_id', v_group.id,
    'group_name', v_group_name,
    'type', v_group.type,
    'members_count', v_members
  );
end;
$function$;

revoke all on function public.manager_trip_options() from public, anon;
revoke all on function public.manager_create_passenger_group(text, text, uuid[], uuid[]) from public, anon;
revoke all on function public.manager_update_passenger_group(uuid, text, uuid[], uuid[]) from public, anon;
grant execute on function public.manager_trip_options() to authenticated;
grant execute on function public.manager_create_passenger_group(text, text, uuid[], uuid[]) to authenticated;
grant execute on function public.manager_update_passenger_group(uuid, text, uuid[], uuid[]) to authenticated;
