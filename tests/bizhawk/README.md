# BizHawk Yoshi regression harness

Minimal Lua harness for Luigi Yoshi behavior on the patched `build/patched.sfc`.
It boots the ROM clean, asserts expected baseline RAM, saves a fresh
`fixture_baseline.state` in the output directory, then reloads that fixture for
each scenario. No stale `C:/Users/kurob/*.state` or PNG files are used.

## Files

- `harness.lua` - config constants at the top, logging/assert helpers, boot
  navigation, fixture save/load, RAM helpers, OAM invariant checks, render/DMA
  checks, and scenario setup helpers.
- `yoshi_test.lua` - focused scenarios: A-jump mount (asserts `$160E==0` and
  negative Y speed before mount), side-touch reject, carrying reject,
  dismount/no-remount, platform-edge dismount (hop side and Yoshi nudge side),
  wall-blocked dismount with A held (hop left into the wall, asserts no remount
  during/after landing), airborne rising/non-rising/no-clip contact vs Sprite35
  rules, spin-jump facing sync, controlled jump remount (after dismount hop
  lands and cooldown clears), hurt/drop/land/remount, death clears riding,
  two-Yoshi coexistence/DMA selection, `two_yoshis_busy` (two Yoshis plus six
  sprites pushing OAM bases through $C0..$FC), OAM full/near-full Yoshi bounds,
  and render/DMA sweep over frames 0..12 in both directions plus forced
  `$1602=$0D/$0F` clamp-to-frame-0 render/DMA checks.
- `yoshi_abilities_test.lua` - standalone abilities/egg scenarios from a
  clean boot (own output dir `C:/Users/kurob/smw-coop-abilities-results`):
  flutter on foot/riding, on-foot and mounted baby bounce, net door, Yoshi egg
  proximity hatch near Luigi and P1-only with 0/1/2 active Yoshis, egg contact hatch with
  0/1/2 active Yoshis, YI2 Yoshi ? block spawn for 0/1/2 active Yoshis (restores
  the tile `$7E:CE66` to `$26` and jumps under it), vanilla Yoshi ability probe,
  mount/dismount and damage. Expected: `SUMMARY pass=169 fail=0`.
- `yoshi_tongue_test.lua` - Luigi Yoshi vanilla abilities from a clean boot
  (own output dir `C:/Users/kurob/smw-coop-tongue-results`): P2 Y tongue
  extend/hold/retract with `$14A3` and `$0200` tongue OAM, swallow enemy,
  catch-and-spit held enemy, two-pink-berry egg lay (`$18DE` -> sprite
  `$2C`), and the same egg lay with a second free Yoshi active (asserts the
  shared `$18DE` countdown lasts ~31 frames, one egg, no `$9D` freeze),
  plus berry-gate skip/control checks (`$18AC>=0x26`, `EffectFrame&0x18`,
  and active berry lay). Expected: `SUMMARY pass=69 fail=0`.
- `yoshi_dual_yoshi_test.lua` - two-Yoshi-on-screen suite from a clean boot
  (own output dir `C:/Users/kurob/smw-coop-dual-results`): mounts Mario and
  Luigi on separate Yoshis in P1-first/P2-first/simultaneous orders; both
  move/jump/flutter; independent dismount/remount (P1 A, P2 A parity plus
  legacy Down+A); both extend tongues, catch/eat enemies simultaneously and
  staggered, hold/spit; both eat pink berries and lay their own eggs
  sequentially/simultaneously; shell ability parity; independent hurt/death
  cleanup; baby bounce; third-free-Yoshi shared-timer/`$18DF` isolation;
  live-OAM stable-base/render/DMA scan. Expected: `SUMMARY pass=253 fail=0`.
- `yoshi_unit_test.lua` - narrow isolation checks from a clean-boot fixture
  (own output dir `C:/Users/kurob/smw-coop-unit-results`): P1 fixed OAM pair
  draw/high-table invariants, non-Yoshi slot reservation with non-drawing
  status-7 sprites, full-OAM non-Yoshi `$F8` clamp, free-Yoshi shared-state
  restore vs non-free control and `$18DF` preservation, berry-gate high-AC/
  effect-frame/control branches. Expected: `SUMMARY pass=14 fail=0`.
- `pixel_check.py` - host-side pixel oracle for fetched dual screenshots:
  verifies 256x224 size, crop SHA-256 goldens for P1/P2 Yoshi regions in
  setup/tongue/egg/shell screenshots, and semantic green/white palette pixel
  counts. Expected: `SUMMARY pass=20 fail=0` (screenshots stay ignored under
  `build/test-results/`).
- `lag_measure.lua` - frame-time/lag measurement over riding, busy
  single-Yoshi controls including count-matched busy-10 free-Yoshi control,
  hidden-Yoshi busy-11 controls, quiet and input-latency scenarios; emits
  `PASS/FAIL lag_budget_*` checks (quiet lag<=2, busy-10 ride<=12 and within
  12 of free control, busy-11 ride/free/count-matched controls within 12).
  single-Yoshi (including count-matched active-11 controls), hidden-Yoshi and
  input scenarios; reports per-condition wall time, emu FPS and frame spikes.

Edit the config constants at the top of `harness.lua` and `CFG.harness_path` in
`yoshi_test.lua` if running from a different location. The committed defaults
run on `junkrat` with `C:/Users/kurob/bizhawk` and
`C:/Users/kurob/smw-coop-test-results`.

## Run commands (from repo root)

```bash
# build current tree
ASAR=/tmp/asar-src/build/asar/bin/asar \
SQUISH=/tmp/snes-squish/target/release/main \
SMWDISX=/tmp/smwdisx-vendor ./build.sh

# upload patched ROM
scp -q -o BatchMode=yes build/patched.sfc kurob@junkrat:C:/Users/kurob/smw-coop-test.sfc

# upload harness/test and prepare output directory
scp -q -o BatchMode=yes tests/bizhawk/harness.lua tests/bizhawk/yoshi_test.lua \
  tests/bizhawk/lag_measure.lua kurob@junkrat:C:/Users/kurob/bizhawk/
ssh -o BatchMode=yes kurob@junkrat "mkdir C:\\Users\\kurob\\smw-coop-test-results 2>nul"

# run sequentially through existing local wrapper (/tmp/runbiz.sh)
/tmp/runbiz.sh tests/bizhawk/yoshi_test.lua C:/Users/kurob/smw-coop-test-results/yoshi_test.log 120

# optional abilities regression run (own output dirs)
/tmp/runbiz.sh tests/bizhawk/yoshi_abilities_test.lua C:/Users/kurob/smw-coop-abilities-results/yoshi_abilities.log 180
/tmp/runbiz.sh tests/bizhawk/yoshi_tongue_test.lua C:/Users/kurob/smw-coop-tongue-results/yoshi_tongue.log 180
/tmp/runbiz.sh tests/bizhawk/yoshi_dual_yoshi_test.lua C:/Users/kurob/smw-coop-dual-results/yoshi_dual.log 180
/tmp/runbiz.sh tests/bizhawk/yoshi_unit_test.lua C:/Users/kurob/smw-coop-unit-results/yoshi_unit_run.log 100
scp -q -o BatchMode=yes "kurob@junkrat:C:/Users/kurob/smw-coop-abilities-results/*" build/test-results/
scp -q -o BatchMode=yes "kurob@junkrat:C:/Users/kurob/smw-coop-dual-results/dual_*.png" build/test-results/
python3 tests/bizhawk/pixel_check.py build/test-results/

# optional lag measurement run
/tmp/runbiz.sh tests/bizhawk/lag_measure.lua C:/Users/kurob/smw-coop-test-results/lag_measure.log 300

# copy log + screenshots back to ignored build/test-results
mkdir -p build/test-results
scp -q -o BatchMode=yes "kurob@junkrat:C:/Users/kurob/smw-coop-test-results/*" build/test-results/
```

## Expected baseline

Current expected result: `SUMMARY pass=304 fail=0 expected_fail=0` for
`yoshi_test.lua`, `SUMMARY pass=169 fail=0` for `yoshi_abilities_test.lua`,
`SUMMARY pass=69 fail=0` for `yoshi_tongue_test.lua`,
`SUMMARY pass=253 fail=0` for `yoshi_dual_yoshi_test.lua`, and
`SUMMARY pass=14 fail=0` for `yoshi_unit_test.lua`; `pixel_check.py` expects
`SUMMARY pass=20 fail=0`; `lag_measure.lua` emits `PASS lag_budget_*` for all
10 budget checks (quiet <=2 lag; busy-10 ride <=12 and within 12 of free
control; busy-11 ride/free/count-matched controls within 12; scene-saturated
busy-11 is ~300 lag for all controls).

Narrow tests and mutation sensitivity were also checked with temporary ROM
mutants (fixed base `#$54`, removed non-Yoshi placeholder, removed free-Yoshi
save/restore, disabled berry gate): each mutant failed the targeted narrow
check (logs kept under ignored `build/test-results/issues-fix/mutation/`).

P2 dismount matches P1 (`A`); legacy `Down+A` also dismounts. Use `B` for
normal Luigi jumps/flutter tests (on-foot `A` is spin jump; while mounted `A`
dismounts like Mario). P1's ridden Yoshi uses fixed OAM base `$50/$54`, so
live-OAM visibility checks match `$15EA` with stable bases across frames; the
dual suite also keeps two kicked status-0A shells alive through the OAM
invariant and covers a third free Yoshi sharing timers/`$18DF` with both riders.
Full-OAM tests also assert a non-Yoshi multi-tile sprite clamps to `$F8`
instead of writing past `$03FF`.

`mechanics_dismount_no_remount_60f` enforces the dismount regression: `$160E`
clears and stays 0 for 60 frames with no input, and Yoshi stays status 8/free
near his mounted ground level and on screen. `dismount_wall_a_hold` covers the
wall-blocked case: facing right at x=852 hops left into the wall with A held
through the hop (rising >15px above Yoshi), then asserts the hop blocked, he
landed, and no remount happened during descent or for 30 frames after landing.

The dismount cooldown (`$154C,y`, 30f on dismount, hurt uses 8f) is cleared in
`ExtraYoshiDraw` for values >=16f once Luigi is grounded or separated (>=16px
horizontally, or >=32px below via full 16-bit `$00D8/$14D4` Y compare); shorter
hurt/re-arm timers count down naturally. While Luigi is airborne
and still next to Yoshi the cooldown is kept alive (re-armed to 2) so a long
A-held hop cannot let the timer expire and remount on descent. Controlled jump
remount still works after the dismount hop lands and the cooldown clears.

The harness also checks all OAM invariants (`$15EA` uniqueness, Yoshi second
slot reservation, bounds, `$0460`/`$0400` bits) whenever active sprites exist;
any `FAIL` line is an actual finding, not hidden.

## Notes

- `CARTROM` is patched only in emulator memory to sweep the unreachable Yoshi
  frames 0..12 (the `.walkframes` byte pattern is located dynamically and
  restored after each scenario). If BizHawk adds a usable mid-frame interception
  hook for this core, replace that shortcut with it.
- Output log and screenshots live under `build/test-results/` locally after the
  `scp` above; `build/` is gitignored.
