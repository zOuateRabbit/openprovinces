# The OpenProvinces server, as a small image: the tick, import, order,
# player and invite commands compiled to native code, with the maps. Built
# from the repo's root:
#   docker build -f server/Dockerfile -t openprovinces-server .
# Run (the database's URL in OPENPROVINCES_DATABASE_URL):
#   docker run --rm --network <supabase network> -e OPENPROVINCES_DATABASE_URL \
#     openprovinces-server                    # one tick
#   docker run --rm --network <supabase network> -e OPENPROVINCES_DATABASE_URL \
#     -v ./save.json:/match.json:ro openprovinces-server \
#     /app/bin/import /match.json --maps /app/maps
#   docker run --rm --network <supabase network> -e OPENPROVINCES_DATABASE_URL \
#     openprovinces-server /app/bin/order <match id> <player id> '<order JSON>'
#   docker run --rm -i --network <supabase network> --env-file <admin env> \
#     openprovinces-server /app/bin/player <match id> <player id> <email>
#     (the password on stdin; the env adds OPENPROVINCES_AUTH_URL and
#     OPENPROVINCES_SERVICE_ROLE_KEY)
#   docker run --rm --network <supabase network> -e OPENPROVINCES_DATABASE_URL \
#     openprovinces-server /app/bin/invite '<whom it is for>'

FROM dart:3.14.4 AS build
WORKDIR /src
# The workspace without the Flutter app: the server needs only the engine.
COPY pubspec.yaml pubspec.lock ./
RUN sed -i '/^  - app$/d' pubspec.yaml
COPY engine/ engine/
COPY server/ server/
RUN dart pub get
RUN mkdir /out \
 && dart compile exe server/bin/tick.dart -o /out/tick \
 && dart compile exe server/bin/import.dart -o /out/import \
 && dart compile exe server/bin/order.dart -o /out/order \
 && dart compile exe server/bin/player.dart -o /out/player \
 && dart compile exe server/bin/invite.dart -o /out/invite

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /out/ /app/bin/
COPY app/assets/maps/ /app/maps/
WORKDIR /app
CMD ["/app/bin/tick", "--db", "--maps", "/app/maps"]
