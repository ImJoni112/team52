-- Keep personal_for as the primary recipient for older clients.
create function public.team52_check_recipients() returns trigger
language plpgsql security invoker set search_path='' as $$
declare
  ids jsonb;
  expected jsonb;
begin
  if new.personal_for is null then return new; end if;
  ids := case when tg_table_name='series' then new.data#>'{fields,assigneeIds}' else new.data->'assigneeIds' end;
  ids := coalesce(ids,jsonb_build_array(new.personal_for));
  if jsonb_typeof(ids)<>'array' or ids->>0 is distinct from new.personal_for::text then
    raise exception 'נדרש שיוך אישי תקין';
  end if;
  if tg_table_name='tasks' and strpos(new.id,'/')>0 then
    select coalesce(data#>'{fields,assigneeIds}',jsonb_build_array(personal_for)) into strict expected
      from public.series where id=split_part(new.id,'/',1);
    if ids is distinct from expected then raise exception 'שיוך המופע שונה משיוך הסדרה'; end if;
  elsif tg_op='UPDATE' then
    expected:=case when tg_table_name='series' then old.data#>'{fields,assigneeIds}' else old.data->'assigneeIds' end;
    if ids is distinct from coalesce(expected,jsonb_build_array(old.personal_for))
       and (auth.uid() is distinct from old.creator_id or not public.is_admin()) then
      raise exception 'רק המפקד שיצר את המשימה יכול לשנות שיוך';
    end if;
  elsif not public.is_admin() and ids is distinct from jsonb_build_array(auth.uid()) then
    raise exception 'נדרשת הרשאת מנהל לשיוך';
  end if;
  if (select count(*) from public.profiles p where ids ? p.id::text) <> jsonb_array_length(ids) then
    raise exception 'אחד המשתמשים אינו זמין';
  end if;
  return new;
end $$;
create trigger z_team52_recipients before insert or update on public.tasks for each row execute function public.team52_check_recipients();
create trigger z_team52_recipients before insert or update on public.series for each row execute function public.team52_check_recipients();
create policy team52_shared_task_read on public.tasks for select to authenticated
  using (personal_for is not null and commander_owned and (data->'assigneeIds') ? auth.uid()::text);
create policy team52_shared_task_update on public.tasks for update to authenticated
  using (personal_for is not null and commander_owned and (data->'assigneeIds') ? auth.uid()::text)
  with check (personal_for is not null and commander_owned and (data->'assigneeIds') ? auth.uid()::text);
create policy team52_shared_series_read on public.series for select to authenticated
  using (personal_for is not null and commander_owned and (data#>'{fields,assigneeIds}') ? auth.uid()::text);
