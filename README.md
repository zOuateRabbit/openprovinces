# OpenProvinces

A free, open-source grand strategy game in the spirit of Supremacy 1914:
conquer provinces on a world map, in slow matches that last days or weeks,
against other players online or against bots on your own computer.

> **Status: early prototype.** A local match against a bot runs on a small
> test map (Windows desktop for now). Online play doesn't exist yet. The
> rules, decided and open, are in [docs/DESIGN.md](docs/DESIGN.md).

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

- The map is a set of **provinces**, each with a **city**, linked by
  **roads**. Click or drag an army to send it to a city or to any spot on a
  road; travel takes story time.
- Cities with a **recruitment office** recruit infantry, more in your capital
  and with high **morale**. Provinces produce **money, food and materials**
  for your nation; armies eat food, and you spend the rest on **buildings**
  (fortress, barracks, farm, market).
- Take a city by entering it with no defenders left. Conquered provinces
  start with low morale and may **rebel**.
- **Battles** start when enemies meet, in a city or on a road, and losses
  come continuously. Size, morale, terrain and fortresses decide them; an
  army whose morale breaks retreats.
- **Bots** expand, defend and build, so you can play alone.
- Each match will have its own **settings**: speed, night pause, and how to
  win.

## Built with

- **Flutter**: one app for Windows, Linux, the web and Android
- **Dart** game engine shared by the app and the server, so offline and online
  play follow exactly the same rules
- **Supabase** (Postgres, accounts, live updates) for online matches

## Contributing

Ideas and feedback are welcome in the issues. The game is built step by step
from [docs/DESIGN.md](docs/DESIGN.md), so please open an issue to discuss a
change before sending code.

## License

The code is released under the
[GNU Affero General Public License v3.0](LICENSE) (AGPL-3.0): you may use,
study, change and share it, and anyone who distributes a modified version,
or runs one on a server for others, must share its source under the same
license. Art and other assets will get their own license when there are
some.
