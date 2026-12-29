-- OpenProvinces in a Supabase instance: its own schema, and the server's own
-- role, which reads and writes only this schema. See docs/DESIGN.md
-- (Architecture, Online backend).

create schema openprovinces;

-- The server: logs in with a password set when this is applied (from the
-- infra's secrets, never in git).
do $$
begin
  if not exists (select from pg_roles where rolname = 'openprovinces_server') then
    create role openprovinces_server login;
  end if;
end
$$;
grant usage on schema openprovinces to openprovinces_server;

-- A match: the engine's whole state as JSON (gameStateToJson), and copies
-- of what's needed to list and tick matches without reading it.
create table openprovinces.matches (
  id uuid primary key default gen_random_uuid(),
  map_id text not null,             -- the map's file, without ".json"
  status text not null default 'running'
    check (status in ('waiting', 'running', 'finished')),
  format_version int not null,      -- the state's saveFormatVersion
  story_time timestamptz not null,  -- the state's gameTime
  updated_at timestamptz,           -- last tick, real time; null: not yet
  state jsonb not null
);

-- Who plays where: a user (a Supabase account) plays a nation (a player
-- of the state) in a match.
create table openprovinces.match_players (
  match_id uuid not null references openprovinces.matches (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  player_id text not null,
  primary key (match_id, user_id),
  unique (match_id, player_id)
);

-- Row-level security: closed to everyone but the server for now (the app's
-- users get their own rules with the online app).
alter table openprovinces.matches enable row level security;
alter table openprovinces.match_players enable row level security;

grant select, insert, update, delete on openprovinces.matches to openprovinces_server;
grant select, insert, update, delete on openprovinces.match_players to openprovinces_server;
create policy server_all on openprovinces.matches
  for all to openprovinces_server using (true) with check (true);
create policy server_all on openprovinces.match_players
  for all to openprovinces_server using (true) with check (true);
