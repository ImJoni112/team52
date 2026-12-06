-- Apply before publishing the client. Standalone tasks have no series.
alter table public.tasks
  add column series_id text generated always as (
    case when strpos(id, '/') > 0 then split_part(id, '/', 1) end
  ) stored,
  add constraint tasks_series_fk foreign key (series_id)
    references public.series (id) on delete cascade;
