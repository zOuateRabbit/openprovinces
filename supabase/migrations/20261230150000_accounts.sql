-- Players make their own accounts, with an invite code, and join a match
-- that has a free nation. See docs/DESIGN.md (Accounts and matches).

-- The codes given to friends; each works for any number of accounts until
-- it is turned off. Only the server sees them.
create table openprovinces.invite_codes (
  code text primary key check (code ~ '^[A-Z0-9]{4}-[A-Z0-9]{4}$'),
  note text not null default '',       -- whom it was made for
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table openprovinces.invite_codes enable row level security;
grant select, insert, update on openprovinces.invite_codes to openprovinces_server;
create policy server_all on openprovinces.invite_codes
  for all to openprovinces_server using (true) with check (true);

-- Auth asks this before it makes any account that a visitor asked for (its
-- "before user created" hook, on in the infra's settings); accounts made
-- with the admin API don't pass here. The app sends the code as the
-- account's invite_code; case, spaces and the dash don't matter.
-- 400: fail2ban counts it, so guessing gets banned.
create function openprovinces.check_invite(event jsonb) returns jsonb
language sql stable security definer set search_path = ''
as $$
  select case when exists (
    select from openprovinces.invite_codes c
    where c.active and replace(c.code, '-', '') = regexp_replace(
      upper(event -> 'user' -> 'user_metadata' ->> 'invite_code'),
      '[^A-Z0-9]', '', 'g')
  ) then '{}'::jsonb
  else jsonb_build_object('error', jsonb_build_object(
    'http_code', 400,
    'message', 'This invite code is not valid.'))
  end
$$;
revoke execute on function openprovinces.check_invite from public;
grant usage on schema openprovinces to supabase_auth_admin;
grant execute on function openprovinces.check_invite to supabase_auth_admin;

-- The running matches the signed-in player isn't in, with the nations
-- nobody plays (free): not a bot's, not eliminated. Of the state, only what
-- a match's card shows.
create function openprovinces.open_matches()
returns table (
  id uuid, map_id text, status text, story_time timestamptz,
  players jsonb, provinces jsonb, free text[]
)
language sql stable security definer set search_path = ''
as $$
  select m.id, m.map_id, m.status, m.story_time,
    m.state -> 'players', m.state -> 'provinces', nations.free
  from openprovinces.matches m
  cross join lateral (
    select array_agg(p.player ->> 'id' order by p.place) as free
    from jsonb_array_elements(m.state -> 'players')
      with ordinality as p (player, place)
    where not coalesce((p.player ->> 'isBot')::boolean, false)
      and not coalesce((p.player ->> 'eliminated')::boolean, false)
      and not exists (
        select from openprovinces.match_players taken
        where taken.match_id = m.id and taken.player_id = p.player ->> 'id'
      )
  ) nations
  where m.status = 'running'
    and nations.free is not null
    and auth.uid() is not null
    and not exists (
      select from openprovinces.match_players mine
      where mine.match_id = m.id and mine.user_id = auth.uid()
    )
  order by m.story_time
  limit 20
$$;
revoke execute on function openprovinces.open_matches from public;
grant execute on function openprovinces.open_matches to authenticated;

-- The signed-in player takes [nation] in [wanted_match], if it is one of
-- open_matches(). Two players at once: match_players' own rules let only
-- one in.
create function openprovinces.join_match(wanted_match uuid, nation text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (
    select from openprovinces.open_matches() o
    where o.id = wanted_match and nation = any (o.free)
  ) then
    raise exception 'This nation is not free any more.';
  end if;
  insert into openprovinces.match_players (match_id, user_id, player_id)
  values (wanted_match, auth.uid(), nation);
exception when unique_violation then
  raise exception 'This nation is not free any more.';
end
$$;
revoke execute on function openprovinces.join_match from public;
grant execute on function openprovinces.join_match to authenticated;
