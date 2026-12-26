# AGENTS.md

OpenProvinces: an open-source grand strategy game (Flutter client, shared Dart
engine, Supabase online). See [README.md](README.md).

- **Read [docs/DESIGN.md](docs/DESIGN.md) before working on the game.** It
  holds every design decision and the open questions.
- **Keep it current.** When a decision is made or changed, update DESIGN.md
  in the same step, and move the question out of "Open questions".
- **Don't decide for the owner.** An open question stays open until the owner
  answers it; propose options, don't pick one in code.

## How we work

The owner is a developer who wants to understand and follow everything that
is built.

- **Step by step.** Propose one small step at a time: what and why. Wait for
  the owner's OK, do that step, explain what changed, then propose the next.
- **The agent writes the code, in small pieces**, and explains each piece
  before writing it.
- **Never commit without the owner's consent.** The owner rereads before each
  commit.
- Questions to the owner go in one numbered list at the end of a message, so
  they can be answered by number.

## Status

Design done for the MVP; coding in progress. Steps:

1. ✅ Tools: Flutter and Dart through FVM
2. ✅ Repo layout: `engine/` (pure Dart package, the rules) and `app/`
   (Flutter), one pub workspace; `server/` much later
3. ✅ The data classes (`GameState`, `Army`, …), no logic yet
4. ✅ A tiny test map (5 provinces, JSON), its loader and a first unit test
5. ✅ Movement on one road, with tests (and following a multi-road path)
6. ✅ Paths (Dijkstra) and multi-province movement, with tests
7. ✅ First screen: the test map in the graph view (lettered city circles,
   roads, names), hover/tap card, zoom and pan (symbols grow by √zoom).
   Later: a "fit map" reset button; theme colours (dark mode)
8. ✅ Playing: a test game (owners, armies), the clock (speed, pause),
   selecting an army and sending it to a city (turning back on a road),
   stop, route line, side panel. Later: bottom sheet on phones, events list,
   dashed routes, clicking a road to stop at a point
9. The rest of the rules, one at a time: recruitment, capture, combat, morale,
   rebellion, then bots
