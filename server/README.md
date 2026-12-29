# server

The OpenProvinces server: runs the engine for online matches. See
[docs/DESIGN.md](../docs/DESIGN.md) (Architecture, Online backend).

For now, matches are JSON files in a folder. One tick advances each of
them by the real time since its last tick × its speed, the bots playing:

```
cd server
fvm dart run server:tick <matches folder> [--maps <maps folder>]
```

The maps folder defaults to `../app/assets/maps`. Run it every minute
(cron, a systemd timer...). A save from the app copied into the folder
starts advancing from its first tick.
