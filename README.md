# OpenProvinces

A free, open-source grand strategy game in the spirit of Supremacy 1914:
conquer provinces on a world map, in slow matches that last days or weeks,
against other players online or against bots on your own computer.

> **Status: design phase.** Nothing to play yet. The rules being designed are
> in [docs/DESIGN.md](docs/DESIGN.md).

## Why another strategy game

- **No pay-to-win.** Every gameplay advantage is free. Money only pays for
  things like cosmetics or hosting a private or faster match, never for power.
- **It doesn't eat your nights.** A match can pause every night on a schedule
  chosen by its creator: while the clock is stopped, nobody moves and nobody
  gets attacked.
- **Play your way.** Online in a persistent world, or offline against bots,
  with the speed you want and a pause button.
- **Open source.** The code is open; anyone can read it, learn from it and
  improve the game.

## How it plays

- The map is a set of **provinces**, each with a **city**. Armies march along
  the borders between them; travel takes time, shown as "arrives in 2 h 15".
- Every province you own **produces infantry** in its city, more in your
  capital and in provinces with high **morale**.
- Take a province by entering it with no enemy army left. Newly conquered
  provinces start with low morale and may **rebel**, going back to their
  previous owner.
- **Battles** start when armies meet and are fought in rounds, one per game
  hour. Army size, morale and terrain decide the losses; an army whose morale
  breaks retreats.
- Each match has its own **settings**: speed (up to 60× online), night pause,
  and how to win (all capitals, a share of the provinces, or a time limit).

## Built with

- **Flutter**: one app for Windows, Linux, the web and Android
- **Dart** game engine shared by the app and the server, so offline and online
  play follow exactly the same rules
- **Supabase** (Postgres, accounts, live updates) for online matches

## Contributing

Not yet: the project is at the design stage. Ideas and feedback are welcome
once the repository is public.

## License

Not chosen yet.
