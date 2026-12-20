# Burger Zone

A 2D burger cart-to-chain game for Android phones, built with Godot 4.4 and GDScript.

## Rules
- Portrait, one-thumb play, flat 2D cartoon look. Art is SVG in `art/` (original, CC0); keep game logic separate so art can change without logic changes.
- Any new art needs a licence that allows a commercial game; record it in CREDITS.md.
- Effects are CPUParticles2D built in `scripts/fx.gd` (works on the GL Compatibility renderer).
- Palette: ketchup red, mustard yellow, pickle green, teal, with chrome accents.
- Renderer is GL Compatibility so it runs on low-end phones (target 60 fps on a 3 GB RAM phone, install under 100 MB).
- Game logic that can be tested lives in plain scripts (RefCounted) and gets a headless test in `tests/run_tests.gd`.
- Balance numbers belong in data files, not code, from stage 2 onwards.
- Every roadmap stage ends with a green GitHub Actions build and a debug APK artifact.
- No ads or billing until stage 7. Test APKs stay ad-free.

## Layout
- `scenes/` scenes, `scripts/` game code, `tests/` headless tests.
- `ci/debug.keystore` is a debug-only key (password `android`) so each new test APK installs over the last. It is not a release key; the release key will live in GitHub secrets.
- `.github/workflows/android.yml` exports `BurgerZone-debug.apk` on every push to main.

## Commands
- Import: `godot --headless --path . --import`
- Tests: `godot --headless --path . -s res://tests/run_tests.gd`
- Screenshots (needs a display, xvfb in CI): `godot --path . --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 60 -s res://tests/screenshot.gd`
- Export: `godot --headless --path . --export-debug "Android" build/BurgerZone-debug.apk`
