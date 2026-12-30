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
- `lag_measure.lua` - frame-time/lag measurement over riding, busy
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

# optional lag measurement run
/tmp/runbiz.sh tests/bizhawk/lag_measure.lua C:/Users/kurob/smw-coop-test-results/lag_measure.log 300

# copy log + screenshots back to ignored build/test-results
mkdir -p build/test-results
scp -q -o BatchMode=yes "kurob@junkrat:C:/Users/kurob/smw-coop-test-results/*" build/test-results/
```

## Expected baseline

Current expected result: `SUMMARY pass=302 fail=0 expected_fail=0`.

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
