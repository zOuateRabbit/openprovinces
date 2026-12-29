-- Orders given in a match, waiting for the tick: it applies each one at its
-- story moment (when it arrived, turned into story time), then marks it.
-- See docs/DESIGN.md (Online backend, Orders).

create table openprovinces.orders (
  id bigint generated always as identity primary key,
  match_id uuid not null references openprovinces.matches (id) on delete cascade,
  player_id text not null,           -- who gives it: a player of the state
  body jsonb not null,               -- the order: Order.toJson ("order" is an SQL word)
  received_at timestamptz not null default now(),  -- real time
  status text not null default 'pending'
    check (status in ('pending', 'applied', 'rejected')),
  story_time timestamptz,            -- when it was applied, story time
  reason text,                       -- why it was rejected
  check ((status = 'rejected') = (reason is not null))
);

-- The tick reads each match's pending orders, oldest first.
create index orders_pending on openprovinces.orders (match_id, received_at)
  where status = 'pending';

-- Closed to everyone but the server for now, like the other tables.
alter table openprovinces.orders enable row level security;

grant select, insert, update, delete on openprovinces.orders to openprovinces_server;
create policy server_all on openprovinces.orders
  for all to openprovinces_server using (true) with check (true);
