-- When a widget last loaded its data. refresh-sources skips sources not read
-- for 14 days, so removed widgets stop causing requests to other sites.
alter table public.widget_sources
  add column if not exists read_at timestamptz not null default now();
