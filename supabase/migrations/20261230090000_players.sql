-- The app's signed-in players (Supabase's `authenticated` role, through the
-- REST API): each reads the matches they play in, whole (the MVP shows
-- everything; a per-player view comes with fog of war), and gives orders as
-- their own nation only. See docs/DESIGN.md (Online backend, the app
-- online).

grant usage on schema openprovinces to authenticated;
grant select on openprovinces.matches to authenticated;
grant select on openprovinces.match_players to authenticated;
grant select on openprovinces.orders to authenticated;
-- Only these columns: the status, outcome and arrival time are the
-- server's (received_at's default is the database's clock).
grant insert (match_id, player_id, body) on openprovinces.orders to authenticated;

-- Who plays where: one's own rows only.
create policy own_rows on openprovinces.match_players
  for select to authenticated
  using (user_id = auth.uid());

-- The matches one plays in (read through the policy above).
create policy players_read on openprovinces.matches
  for select to authenticated
  using (exists (
    select from openprovinces.match_players p
    where p.match_id = matches.id and p.user_id = auth.uid()
  ));

-- One's own nation's orders: to see what became of them.
create policy own_orders on openprovinces.orders
  for select to authenticated
  using (exists (
    select from openprovinces.match_players p
    where p.match_id = orders.match_id and p.user_id = auth.uid()
      and p.player_id = orders.player_id
  ));

-- Orders as one's own nation, in a running match.
create policy give_orders on openprovinces.orders
  for insert to authenticated
  with check (
    exists (
      select from openprovinces.match_players p
      where p.match_id = orders.match_id and p.user_id = auth.uid()
        and p.player_id = orders.player_id
    )
    and exists (
      select from openprovinces.matches m
      where m.id = orders.match_id and m.status = 'running'
    )
  );
