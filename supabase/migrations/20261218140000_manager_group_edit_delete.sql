-- إدارة المجموعات المحفوظة لمدير الجهة: تعديل الاسم/الأعضاء وحذف المجموعة.
-- 1) manager_update_passenger_group(p_group_id, p_group_name, p_subscription_ids, p_worker_ids):
--    تعديل اسم المجموعة وأعضائها مع الحفاظ على نوعها ومساراتها ورحلاتها.
--    يمكن الإبقاء على الأعضاء الحاليين حتى لو أصبح اشتراكهم/حسابهم غير نشط،
--    بينما يجب أن تكون الأعضاء المضافة حديثاً نشطة وتابعة لجهة المدير.
-- 2) manager_delete_passenger_group(p_group_id):
--    حذف مجموعة محفوظة مع مساراتها ورحلاتها غير المبدوءة وإشعار السائقين،
--    مع منع الحذف إذا وُجدت رحلات بدأت/اكتملت أو شكاوى أو طلبات عرض مسار مرتبطة.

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
    from unnest(v_subs) as sid
    left join public.subscriptions s on s.id = sid
    where s.id is null
       or not (
         (s.status = 'active' and public.is_my_entity_subscription(s.id))
         or sid = any(coalesce(v_group.subscription_ids, '{}'::uuid[]))
       );
    if v_bad > 0 then
      raise exception 'بعض المشتركين المختارين غير تابعين لجهتك أو غير نشطين';
    end if;
    select coalesce(array_agg(distinct sid order by sid), '{}'::uuid[]) into v_subs
    from unnest(v_subs) as sid;
    select coalesce(array_length(v_subs, 1), 0) into v_members;
    v_workers := '{}'::uuid[];
  else
    v_old_members := coalesce(array_length(v_group.worker_ids, 1), 0);
    if coalesce(array_length(v_workers, 1), 0) = 0 then
      raise exception 'اختر موظفاً واحداً على الأقل للمجموعة';
    end if;
    select count(*) into v_bad
    from unnest(v_workers) as wid
    left join public.institution_workers w on w.id = wid
    where w.id is null
       or not (
         (w.user_id is not null and public.is_my_entity_client(w.user_id))
         or wid = any(coalesce(v_group.worker_ids, '{}'::uuid[]))
       );
    if v_bad > 0 then
      raise exception 'بعض الموظفين المختارين غير تابعين لجهة عملك';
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

create or replace function public.manager_delete_passenger_group(p_group_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_catalog'
as $function$
declare
  v_entity uuid := public.my_entity_id();
  v_group public.passenger_groups%rowtype;
  v_route_ids uuid[] := '{}'::uuid[];
  v_route_count integer := 0;
  v_trip_count integer := 0;
  v_trip record;
  v_driver_counts jsonb := '{}'::jsonb;
  v_driver_key text;
  v_driver_count integer;
  v_blocked integer := 0;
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

  select count(*) into v_blocked
  from public.route_offer_requests ror
  where ror.group_id = v_group.id;
  if v_blocked > 0 then
    raise exception 'لا يمكن حذف المجموعة لوجود طلبات عرض مسار مرتبطة بها';
  end if;

  select coalesce(array_agg(r.id), '{}'::uuid[]) into v_route_ids
  from public.routes r
  where r.group_id = v_group.id;
  v_route_count := coalesce(array_length(v_route_ids, 1), 0);

  -- لا يُسمح بحذف مجموعة لها رحلات بدأت أو اكتملت (حفاظاً على السجل).
  select count(*) into v_blocked
  from public.daily_trips t
  where (t.group_id = v_group.id or t.route_id = any(v_route_ids))
    and (t.started_at is not null or t.status not in ('not_started', 'pending', 'cancelled'));
  if v_blocked > 0 then
    raise exception 'لا يمكن حذف المجموعة لوجود رحلات بدأت أو اكتملت';
  end if;

  -- لا يُسمح بحذف رحلات مرتبطة بشكاوى.
  select count(*) into v_blocked
  from public.complaints c
  join public.daily_trips t on t.id = c.daily_trip_id
  where t.group_id = v_group.id or t.route_id = any(v_route_ids);
  if v_blocked > 0 then
    raise exception 'لا يمكن حذف المجموعة لارتباط إحدى رحلاتها بشكوى';
  end if;

  for v_trip in
    select t.id, t.driver_id
    from public.daily_trips t
    where t.group_id = v_group.id or t.route_id = any(v_route_ids)
    for update
  loop
    v_trip_count := v_trip_count + 1;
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

  delete from public.daily_trips t
  where t.group_id = v_group.id or t.route_id = any(v_route_ids);

  delete from public.routes r where r.group_id = v_group.id;

  delete from public.passenger_groups pg where pg.id = v_group.id;

  for v_driver_key in select jsonb_object_keys(v_driver_counts) loop
    v_driver_count := (v_driver_counts ->> v_driver_key)::int;
    insert into public.notifications (user_id, title, body, type, data)
    values (
      v_driver_key::uuid,
      'تم حذف رحلات',
      'تم حذف ' || v_driver_count || ' رحلة للمجموعة (' || coalesce(v_group.group_name, '') || ') بواسطة إدارة الجهة.',
      'trip',
      jsonb_build_object('kind', 'group', 'group_id', v_group.id, 'action', 'group_deleted', 'count', v_driver_count)
    );
  end loop;

  insert into public.admin_audit_log (action, result, phone, ip, source, metadata)
  values (
    'group.delete', 'ok', '-', '-', 'manager_delete_passenger_group',
    jsonb_build_object(
      'group_id', v_group.id,
      'group_name', v_group.group_name,
      'group_type', v_group.type,
      'deleted_routes', v_route_count,
      'deleted_trips', v_trip_count,
      'entity_id', v_entity,
      'manager_id', auth.uid()
    )
  );

  return jsonb_build_object(
    'ok', true,
    'group_id', v_group.id,
    'group_name', v_group.group_name,
    'deleted_routes', v_route_count,
    'deleted_trips', v_trip_count
  );
end;
$function$;

revoke all on function public.manager_update_passenger_group(uuid, text, uuid[], uuid[]) from public, anon;
revoke all on function public.manager_delete_passenger_group(uuid) from public, anon;
grant execute on function public.manager_update_passenger_group(uuid, text, uuid[], uuid[]) to authenticated;
grant execute on function public.manager_delete_passenger_group(uuid) to authenticated;
