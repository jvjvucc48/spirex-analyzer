-- Spirex 2.0 persistence schema. Apply with Supabase CLI migrations.
create extension if not exists pgcrypto;

create table if not exists public.market_snapshots (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  symbol text not null,
  market text not null,
  timeframe text not null,
  provider text not null,
  captured_at timestamptz not null,
  payload jsonb not null,
  data_quality jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.spirex_analyses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  snapshot_id uuid references public.market_snapshots(id) on delete set null,
  symbol text not null,
  market text not null,
  timeframe text not null,
  decision text not null check (decision in ('BUY','SELL','WAIT')),
  plan jsonb not null,
  validation jsonb not null,
  ai_metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.spirex_backtest_runs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  strategy_name text not null,
  symbol text not null,
  market text not null,
  timeframe text not null,
  start_at timestamptz not null,
  end_at timestamptz not null,
  config jsonb not null,
  metrics jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check (end_at > start_at)
);

create table if not exists public.spirex_paper_trades (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  analysis_id uuid references public.spirex_analyses(id) on delete set null,
  symbol text not null,
  market text not null,
  direction text not null check (direction in ('BUY','SELL')),
  entry numeric not null check (entry > 0),
  stop_loss numeric not null check (stop_loss > 0),
  target numeric not null check (target > 0),
  status text not null default 'PENDING' check (status in ('PENDING','OPEN','CLOSED','CANCELLED')),
  result_r numeric,
  opened_at timestamptz,
  closed_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_spirex_analyses_user_created on public.spirex_analyses(user_id, created_at desc);
create index if not exists idx_spirex_snapshots_symbol_time on public.market_snapshots(symbol, captured_at desc);
create index if not exists idx_spirex_paper_user_status on public.spirex_paper_trades(user_id, status);

alter table public.market_snapshots enable row level security;
alter table public.spirex_analyses enable row level security;
alter table public.spirex_backtest_runs enable row level security;
alter table public.spirex_paper_trades enable row level security;

do $$ declare t text; begin
  foreach t in array array['market_snapshots','spirex_analyses','spirex_backtest_runs','spirex_paper_trades'] loop
    execute format('drop policy if exists %I on public.%I', t || '_owner_all', t);
    execute format('create policy %I on public.%I for all using (auth.uid() = user_id) with check (auth.uid() = user_id)', t || '_owner_all', t);
  end loop;
end $$;
