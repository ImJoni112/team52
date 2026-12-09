alter table public.tasks add column creator_id uuid, add column commander_owned boolean not null default false;
alter table public.series add column creator_id uuid, add column commander_owned boolean not null default false;
-- Existing private rows must not be assigned a guessed owner.
do $$ begin
 if exists(select 1 from public.tasks where personal_for is not null)
 or exists(select 1 from public.series where personal_for is not null)
 then raise exception 'Existing personal tasks need explicit owner mapping'; end if;
end $$;

create function public.team52_set_task_owner() returns trigger
language plpgsql security invoker set search_path='' as $$
declare parent record; details jsonb;
begin
 if tg_op='UPDATE' then
   new.creator_id:=old.creator_id; new.commander_owned:=old.commander_owned;
   if (new.personal_for is null) <> (old.personal_for is null)
      or (new.personal_for is distinct from old.personal_for and (auth.uid() is distinct from old.creator_id or not public.is_admin())) then
      raise exception 'אין הרשאה לשנות את סוג המשימה או את השיוך'; end if;
 elsif tg_table_name='tasks' and strpos(new.id,'/')>0 then
   select creator_id,commander_owned,personal_for into strict parent from public.series where id=split_part(new.id,'/',1);
   new.creator_id:=parent.creator_id; new.commander_owned:=parent.commander_owned;
   if new.personal_for is distinct from parent.personal_for then raise exception 'שיוך המופע שונה משיוך הסדרה'; end if;
 else
   new.creator_id:=auth.uid(); new.commander_owned:=coalesce(public.is_admin(),false);
 end if;
 details:=case when tg_table_name='series' then new.data->'fields' else new.data end;
 details:=details || jsonb_build_object('creatorId',new.creator_id,'commanderOwned',new.commander_owned);
 if tg_table_name='tasks' then
   if new.personal_for is not null and new.commander_owned and new.status='ממתינה לאישור מפקד' and
      new.data->>'commanderId' is distinct from new.creator_id::text then raise exception 'אישור המשימה מיועד למפקד שיצר אותה'; end if;
   new.data:=details;
 else new.data:=jsonb_set(new.data,'{fields}',details); end if;
 return new;
end $$;
create trigger a_team52_owner before insert or update on public.tasks for each row execute function public.team52_set_task_owner();
create trigger a_team52_owner before insert or update on public.series for each row execute function public.team52_set_task_owner();
alter policy "series read" on public.series using (personal_for is null or auth.uid() in (creator_id,personal_for));
alter policy "series delete" on public.series using (public.is_admin() and (personal_for is null or auth.uid() in (creator_id,personal_for)));
alter policy "tasks read" on public.tasks using (personal_for is null or auth.uid() in (creator_id,personal_for)
 or (not commander_owned and status in ('ממתינה לאישור מפקד','בוצע') and public.is_admin() and data->>'commanderId'=auth.uid()::text));
alter policy "tasks update" on public.tasks using (personal_for is null or auth.uid() in (creator_id,personal_for)
 or (not commander_owned and status='ממתינה לאישור מפקד' and public.is_admin() and data->>'commanderId'=auth.uid()::text));
alter policy "tasks delete" on public.tasks using (public.is_admin() and (personal_for is null or auth.uid() in (creator_id,personal_for)));