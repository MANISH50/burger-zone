# Stage 2 QA: findings and draft fixes

**Status: batches A, B, C, D and E are done.** Differences from the draft: undo takes
toppings off but never a patty (a stray tap must not throw away cooked food), and impatience
is shown with marks around the head because the faces are fixed drawings. The Back button and
speed still need a check on a real phone.

12 independent Opus testers, each in an isolated git worktree with its own save folder,
tested commit `4d43ce8`. They reported only; no game code was changed. Findings below are
merged (several were found by 2-4 testers) and the top ones were re-checked by hand.

Legend: **[n]** = how many testers found it. Severity: B blocker, M major, m minor, p polish.

## What already works (no action)
- Full day played start to finish with real taps only: 17 served, summary, next day, save
  survives two relaunches. 8 simulated days of random-tap fuzzing: no script errors.
- APK (53 MB) really contains `data/*.json` and all art; the exported pack runs standalone.
- No memory or node leaks over 12,000 busy frames. Likely 60 fps on the CPU side.
- All recipes are buildable; prices never negative; scoring is monotonic for toppings.

## Batch A: bugs that hurt players or lose progress (fix first)
| # | Sev | Finding | Draft fix | Files |
|---|---|---|---|---|
| A1 | B | Full storage: save writes an empty temp file, renames it over the good save, returns true. Progress gone. | Check `FileAccess.get_open_error()`/`get_error()`, verify temp length > 0 before rename; keep `save.bak.json` of the last good save and load it if the main one is unreadable. | save.gd |
| A2 | M | Wrong types in save.json (`day: null`, `rupees: {}`) crash every frame, forever. | Sanitise every field with type checks; clamp `day >= 1`, `rupees` 0..1e12; bad file renamed to `save.bad.json`. | save.gd |
| A3 | M [3] | No pause: switching apps or pulling the shade keeps the day running; a resume spike can burn patties and lose customers. Back button quits at once. | Pause state on `NOTIFICATION_APPLICATION_PAUSED` / focus out / back button, with a "Tap to resume" card; cap game delta at 0.1 s; `quit_on_go_back = false`. | main.gd, project.godot |
| A4 | M [3] | Tapping the front customer or their order bubble serves the burger, even half-built. Players tap bubbles to read orders. Also serves a customer still walking in. | Serve only with the bell, and only once the front customer has reached the counter. | main.gd |
| A5 | M [3] | Flip at any time: early flip shows READY! but serves raw; a double-tap flips a raw patty; raw patty looks grilled on the board. | `ready_to_serve` needs both sides cooked; let a patty flip again (toggle); tapping a not-ready flipped patty says "Still raw!" instead of lifting it; raw patty drawn clearly pink. | patty.gd, main.gd |
| A6 | M | A tap on the grill when the day ends lands on "Next day" and skips the summary and the next intro. | Ignore input for 0.6 s after any state change; button anchored inside the card, at least 110 px tall. | main.gd |
| A7 | M [3] | A burnt or raw burger with the right toppings counts as success: tip paid, combo kept, "Tasty, thanks!". | Any RAW/BURNT patty = bad serve: no tip, combo breaks, own lines ("Kaccha hai!", "Jal gaya!"). | customer_queue.gd, day.gd, main.gd |
| A8 | m | Rupee badge shows today's earnings twice on the summary. | Draw `save_data.rupees` only after the day is saved. | main.gd |
| A9 | m | Half-built burger and grill patties vanish at day end, not counted as waste. | Count them as waste and clear the board in `_end_day`. | main.gd |

## Batch B: balance (data plus two small rules)
The testers disagree on difficulty, and both are right. Fast bots find day 1 far too easy
(4.7x the goal, 3 stars by mid-day), while simulated average players get 0 stars from day 4
and beginners never win day 1. The cause is a huge skill gap: combo bonus is 39% of an
expert's income and ~0 for others, and the goal rises 60/day while customers are capped at
~17/day. Draft (from the balance simulator, average of 40 seeds per bot):

| Key | Now | Draft |
|---|---|---|
| day.goal_base / goal_per_day | 250 / 60 | 150 / 25 |
| day.star_fractions | 1.0, 1.4, 1.8 | 1.0, 2.0, 3.5 |
| queue.patience_min / max / per_layer | 24 / 32 / 2 | 34 / 44 / 3 |
| new: queue.waiting_drain | (1.0) | 0.4 (customers behind the front lose patience at 40%) |
| combo.bonus_per_step / max_bonus | 5 / 40 | 2 / 16 |
| scoring.penalty_per_mistake | 0.25 | 0.4, with two swapped toppings counting as 1 mistake |
| patty.burnt | 2.0 | 2.5 (6 s window between cooked and burnt) |
| queue.vip_patience_multiplier | 0.7 | 0.85 |

Simulated result: day 1 gives expert 3 stars, average 1-2, beginner 1 about half the time;
day 10 is still a stretch for experts. Missing patties count as 0 doneness (so leaving out a
bad patty no longer pays more). I re-run the simulator after the change before merging.

## Batch C: readability and feel
| # | Sev | Finding | Draft fix |
|---|---|---|---|
| C1 | M [3] | Big burgers spill out of order bubbles; name sits on the top bun; bubbles hide under the awning on wide screens. | Scale each burger to fit the bubble under a name strip; bubble top follows awning height. |
| C2 | M [4] | Speech lines overlap each other and cover the next order; text clipped ("asked fo"); floaters linger over orders. | Lines sized to text, placed beside the head, never over a bubble; floaters rise from the board. |
| C3 | M | Front VIP's crown hidden behind the bubble. | Draw a crown badge on the bubble. |
| C4 | M | Pay is a mystery: no price shown, no reason for a cut. | Price on each bubble; after serving a short reason floater ("Wrong topping -40%", "Raw patty"). |
| C5 | M | Faces always smile, even at 1 s of patience. | Impatience marks drawn over the head (sweat drop at 50%, angry puff + shake at 25%). |
| C6 | m | No undo for a wrong topping; serve hint shows for a burger with no patty. | Tap the board to take off the top layer; hints follow the real state. |
| C7 | m | No warning before burning. | Red zone on the doneness bar and a "Hurry!" pulse past perfect. |
| C8 | m | Floating heads (gap at the neck), sauce barely visible in bubbles, Classic vs Cheese Burst look alike, badges overflow at 6+ digits, 18 px text too small on small phones. | Layout fixes; minimum font 22 px; badges sized to text. |
| C9 | m | Bell with no customer and "Locked"/"Binned" give weak or no feedback. | Outlined text and short notes. |

## Batch D: performance (small, safe)
- Cache StyleBoxFlat panels (11 new objects per frame, about a third of draw time).
- Halve steam/smoke particle count and size growth (fill-rate risk on budget GPUs).
- Pulse text with a transform scale, not a new font size each frame.

## Batch E: tests and CI
- Runner: a module that crashes or lacks `run()` counts as FAIL instead of passing or hanging;
  CI test step wrapped in `timeout` and also fails on `ERROR:` lines.
- Screenshot step fails on SCRIPT ERROR; `screenshot.gd` uses its own save path (it currently
  overwrites the real `user://save.json`).
- Tests for the 14 surviving mutants (GOOD result, burnt top side, VIP patience, combo rule,
  save int conversion, every unlocked recipe can appear) and for every new fix above.
- Move serve and end-of-day rules out of main.gd into a testable `shop.gd` so they get tests.
- data test: recipe length within `max_layers`, unique ids, every key the code reads exists.
- Move `GRILL_SLOTS`, serve/drop timings into data; delete the unused `payout()` shim.
- versionCode from the CI run number; CREDITS.md lists every art file by name.

## Later (not now)
Texture atlas and static backdrop nodes (stage 4 art pass), min/target SDK (stage 7),
multi-touch, a guided first order for new players (suggested for stage 4 with sound).

## Decisions needed
1. Quitting mid-day restarts that day with no penalty. Keep (casual) or save mid-day?
2. Currency sign: keep "Rs" or switch to "₹" (needs a font check)?
3. Guided first-order tutorial now, or with stage 4?
