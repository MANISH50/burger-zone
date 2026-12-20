# Burger Zone

Start with one burger cart, invent signature burgers and grow into a chain across five Indian cities.

## Stage 1: skeleton and pipeline
- Godot 4.4 project in portrait (720 x 1280, expands to taller phones).
- A street burger cart seen from the cook's side: striped awning, a customer ordering at the counter, a cutting board and a two-patty grill.
- Tap the grill to add a patty, tap to flip it when the edge turns brown, tap again to serve. The burger is built on the board (bun, patty, cheese, tomato, lettuce, bun) and handed to the customer for rupees. Leave a patty too long and it burns.
- Effects: steam, smoke when a patty scorches, grease sparks, puffs on flip and a sparkle when a burger is served.
- All art is original SVG under CC0; see CREDITS.md. CI also saves screenshots of a short play-through as the `screenshots` artifact.
- GitHub Actions builds a debug APK on every push to `main`. Download it from the run's **Artifacts** section (`BurgerZone-debug-apk`), unzip, and install on your phone.
