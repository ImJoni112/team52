-- Validate completion transitions for every client, including older installed versions.
create or replace function public.team52_completion_guard() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare
  waiting constant text := 'ממתינה לאישור מפקד';
  finished constant text := 'בוצע';
  previous text;
  actor_id uuid := auth.uid();
  actor_name text;
  commander_name text;
  review_note text;
  audit_changes jsonb := '[]'::jsonb;
  ts bigint := floor(extract(epoch from clock_timestamp()) * 1000);
begin
  if tg_op = 'UPDATE' then previous := old.status; end if;
  if previous = waiting then
    if new.status not in (waiting, finished) or actor_id is null or old.data->>'commanderId' is distinct from actor_id::text
       or not exists (select 1 from public.profiles where id=actor_id and is_admin) then
      raise exception 'רק המפקד שנבחר יכול לאשר את הביצוע';
    end if;
    if new.key is distinct from old.key or new.id is distinct from old.id
       or new.personal_for is distinct from old.personal_for or new.etag <> old.etag+1 then
      raise exception 'בקשת האישור השתנתה';
    end if;
    select display_name into strict actor_name from public.profiles where id=actor_id;
    review_note := coalesce(new.data->>'reviewNote','');
    if length(review_note)>2000 then raise exception 'הערת הבדיקה ארוכה מדי'; end if;
    if review_note <> coalesce(old.data->>'reviewNote','') then
      audit_changes := jsonb_build_array(jsonb_build_object('field','reviewNote','before',old.data->>'reviewNote','after',review_note));
    end if;
    new.data := old.data || jsonb_build_object('etag',new.etag,'status',new.status,'reviewNote',review_note);
    if new.status = waiting then
      if not coalesce((old.data->>'reviewDeferred')::boolean,false) then
        audit_changes := audit_changes || jsonb_build_array(jsonb_build_object('field','reviewDeferred','before',null,'after','אישור לאחר בדיקה'));
      end if;
      new.data := new.data || jsonb_build_object('reviewDeferred',true);
    else
      audit_changes := audit_changes || jsonb_build_array(jsonb_build_object('field','status','before',waiting,'after',finished));
      new.data := new.data || jsonb_build_object('approvedBy',actor_id,'approvedByName',actor_name,'approvedAt',ts);
    end if;
    new.data := new.data || jsonb_build_object('history',coalesce(old.data->'history','[]'::jsonb) ||
      jsonb_build_array(jsonb_build_object('actor',actor_name,'at',ts,'changes',audit_changes)));
  elsif new.status = finished and previous is distinct from finished then
    raise exception 'יש לשלוח את המשימה לאישור מפקד';
  elsif new.status = waiting then
    select display_name into commander_name from public.profiles where id::text=new.data->>'commanderId' and is_admin;
    select display_name into actor_name from public.profiles where id=actor_id;
    if commander_name is null or actor_name is null or nullif(btrim(new.data->>'doneBy'),'') is null
      or jsonb_typeof(new.data->'doneAt') is distinct from 'number' then
      raise exception 'יש לבחור מנהל פעיל ולמלא את פרטי הביצוע';
    end if;
    new.data := (new.data - 'reviewDeferred' - 'reviewNote' - 'approvedAt' - 'approvedBy' - 'approvedByName') || jsonb_build_object(
      'status',waiting,'commanderName',commander_name,'submittedBy',actor_id,'submittedByName',actor_name,'submittedAt',ts);
  end if;
  return new;
end $$;