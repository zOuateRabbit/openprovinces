# server

The OpenProvinces server: runs the engine for online matches. See
[docs/DESIGN.md](../docs/DESIGN.md) (Architecture, Online backend).

One tick advances each running match by the real time since its last
tick × its speed, the bots playing, and applies the orders given since
(`openprovinces.orders`), each at its story moment. Run it every minute
(a systemd timer).
Matches live in the database (`openprovinces.matches`, see
[supabase/migrations](../supabase/migrations)) or, for tests, as JSON
files in a folder. A save from the app starts advancing from its first
tick.

```sh
cd server
# The database's URL, e.g. postgresql://openprovinces_server:PASSWORD@db:5432/postgres?sslmode=disable
export OPENPROVINCES_DATABASE_URL=...
fvm dart run server:tick --db [--maps <maps folder>]
fvm dart run server:import <match file> [--maps <maps folder>]   # prints its id
fvm dart run server:order <match id> <player id> '{"kind": "march", "armyId": "army-1", "destination": "E"}'
# An invite code, to create an account in the app; or turn one off:
fvm dart run server:invite "<whom it is for>"                    # prints it
fvm dart run server:invite --off <code>
# An account made by hand, playing a nation; the password on stdin.
# Also needs OPENPROVINCES_AUTH_URL and OPENPROVINCES_SERVICE_ROLE_KEY.
fvm dart run server:player <match id> <player id> <email>
# Or files:
fvm dart run server:tick <matches folder> [--maps <maps folder>]
```

The maps folder defaults to `../app/assets/maps`.

On the VPS it runs as an image ([Dockerfile](Dockerfile), built from the
repo's root), on its Supabase's Docker network: Postgres isn't published.
