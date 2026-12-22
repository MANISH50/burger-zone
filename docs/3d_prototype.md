# 3D prototype

A small test of a 3D look, on the branch `claude/3d-prototype` only. It has the grill and one
burger, with no customers or money. It uses the real cooking and stacking rules.

- **Install:** the APK is a separate app, "Burger Zone 3D Test" (`com.burgerzone.proto3d`), so
  it sits next to the real game and never touches its save.
- **Models:** all shapes are built in code (`scripts/proto3d/meshes.gd`), original work, CC0.
- **Budget:** one sun with shadows, one small light without, no glow, static scenery merged.
- **Test:** `godot --headless --path . --fixed-fps 60 -s res://tests/play_proto3d.gd`

## What to check on the phone
1. The FPS number at the top: the target is 60, also with both patties steaming.
2. The look: is this the style to use for the whole game?
3. Touch: grill, trays and burger are easy to hit with one thumb.
4. Heat and battery after about five minutes.

## Before merging anything to main
Undo the branch-only changes: `run/main_scene`, the package name and app name, and the artifact
name in the workflow. If 3D is chosen, `CLAUDE.md` ("flat 2D cartoon look") changes too.
