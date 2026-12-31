Current fork: automated releases and Luigi parity
=================================================

This repository ([kurobeats/smw-coop]) continues the original 2-player
co-op patch by rhelmot. The goal of this fork is to make it easy to play
the current code and to bring Luigi up to parity with Mario.

**Downloadable build:** every tag produces an IPS patch on the Releases page.
Apply `smw-coop.ips` to a *headerless* vanilla Super Mario World (US) ROM
(512 KB, `.sfc`). No ROM is distributed here. The patch is built from
[SMWDisX] source plus this repo's graphics and palette, so it applies cleanly
to a standard ROM and expands it to 1 MB for the new code.

What this build adds compared to the original repo
--------------------------------------------------

- **Tagged CI releases** producing `smw-coop.ips` (the old project only had
  manual Lunar Magic + asar build instructions).
- **Luigi has Mario's abilities and interactions:**
  - Cape flight (takeoff, pumping, flight stages, flutter) and cape spin.
  - Key and keyhole secret-exit sequence.
  - P-balloon, message box, goal sphere, bubble, star invincibility.
  - Enemy interactions: stomping, spin-jumping, hurting, star kills,
    Dry Bones/Bony Beetle collapse, Koopa Kid, exploding blocks.
  - Blocks/solid sprites and platforms: growing pipes, switch palace switch,
    Bowser statue, Boo Block, creating/eating block, moving ledges, scale and
    checkerboard platforms, Hammer Bro flying platform, coin-game cloud,
    light switch, springboards.
  - Carry/kick for shells, throw blocks, Yoshi eggs; Yoshi riding with
    mounting, flutter jump, dismount, damage protection, Yoshi graphics,
    P2 tongue/eating/swallowing/spitting and berry-rule egg laying, plus baby
    Yoshi bounce and net-door punching/passage. Two players can ride separate
    Yoshis at once with independent tongue/eating/egg/shell-ability state;
    Luigi's dismount key matches Mario (`A`), with `Down+A` kept as a legacy
    shortcut. P1's ridden Yoshi uses a fixed OAM pair and sprite OAM bases are
    reserved/stable across frames; free Yoshis cannot disturb rider timers;
    P2 idle mouth work is skipped except a cached front-block berry probe,
    reducing busy-10 riding lag from 77 to 11 frames per 600 at 60 Hz.
- **Existing behaviour kept:** simultaneous 2-player co-op, separate P1/P2
  graphics (`!SEPERATEGFX`), item box drop, custom status bar/OW handling,
  and the 3-player/small-player build flags.

Automated BizHawk regression coverage lives in `tests/bizhawk/` (Luigi Yoshi
rendering/OAM/VRAM, mount/dismount, hurt/death, flutter, baby bounce, net
door, egg hatch/block spawn, tongue/eat/spit/egg laying, two-Yoshi and lag
scenarios, plus the dual-Yoshi-on-screen suite covering both players' mount,
dismount, movement, flutter, tongues/eating/spitting, berries/eggs, shell
abilities, damage/death, baby bounce, and OAM/render checks).

Known limitations: scripted BizHawk tests + pixel/screenshot checks, with
real SNES/OBS hardware verification pending (being tested separately); dense
scenes with 11 active sprites still saturate the scene (~300 lag frames/600)
in both riding and count-matched controls; at full sprite OAM the last
non-Yoshi multi-tile sprite is clamped to `$F8` and may overlap the last slot
instead of overflowing.
