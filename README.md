# Burger Zone

Start with one burger cart, invent signature burgers and grow into a chain across five Indian cities.

## Stage 1: skeleton and pipeline
- Godot 4.4 project in portrait (720 x 1280, expands to taller phones).
- A street burger cart seen from the cook's side: striped awning, a customer ordering at the counter, a cutting board and a two-patty grill.
- Tap the grill to add a patty, tap to flip it when the edge turns brown, tap again to serve. The burger is built on the board (bun, patty, cheese, tomato, lettuce, bun) and handed to the customer for rupees. Leave a patty too long and it burns.
- Effects: steam, smoke when a patty scorches, grease sparks, puffs on flip and a sparkle when a burger is served.
- All art is original SVG under CC0; see CREDITS.md. CI also saves screenshots of a short play-through as the `screenshots` artifact.

## Stage 2: grill and stack
- A working day of 2.5 minutes. Up to 3 customers queue at the counter, each with their own order shown as a picture of the burger, and a patience bar.
- Build each burger by hand: the board starts with a bottom bun, tap a cooked patty to add it, tap toppings on the tray (cheese, tomato, lettuce, onion, sauce, top bun), then ring the bell to serve. Tap the burger to take the last topping off, or use the bin to start over. Each order shows its name, price and patience; if a customer pays less, the game says why.
- Pay depends on matching the order and on patty doneness. Fast, correct serves earn tips; a run of perfect burgers builds a combo bonus, and anything less than perfect ends the run. VIP customers (crown) from day 2 pay double but wait less.
- Each day has a goal and 0 to 3 stars; new recipes unlock on days 2 to 5 with a "New on the menu" card. Progress (day, rupees, best stars) is saved.
- The game pauses when you leave the app or press Back. Closing it mid-day restarts that day.
- All balance numbers live in `data/` (`balance.json`, `ingredients.json`, `menu.json`). The design and APIs are in `docs/stage2_spec.md`.

## Tests
- `tests/run_tests.gd` checks the rules, `tests/play_test.gd` plays the real game with simulated taps. CI runs both.
- `tools/balance_sim.gd` plays days 1 to 10 with bots of different skill, to check balance numbers before changing them.
- Stage 2 QA findings are in `docs/qa/stage2_fixes_draft.md`.

## Build
- GitHub Actions builds a debug APK on every push to `main`. Download it from the run's **Artifacts** section (`BurgerZone-debug-apk`), unzip, and install on your phone.
