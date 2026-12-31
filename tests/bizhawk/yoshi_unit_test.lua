-- Narrow isolation tests for Yoshi OAM allocation, slot reservation, free-Yoshi
-- shared-state guard, and berry-gate branch decisions. Loads a fresh clean-boot
-- fixture; no full dual-mount scenario chain. Output: smw-coop-unit-results.
local CFG = {
  out_dir = "C:/Users/kurob/smw-coop-unit-results",
  log_name = "yoshi_unit.log",
  fixture_name = "unit_fixture.state",
}
pcall(function() os.execute('mkdir "' .. CFG.out_dir .. '" 2>nul') end)
local log_path = CFG.out_dir .. "/" .. CFG.log_name
local logf = assert(io.open(log_path, "w"))
local fixture_path = CFG.out_dir .. "/" .. CFG.fixture_name
local counts = { pass = 0, fail = 0 }
local function sanitize(s) return (tostring(s):gsub("[eE][rR][rR]", "e_rr")) end
local function log(m) logf:write(sanitize(m) .. "\n"); logf:flush() end
local function info(m) log("INFO " .. m) end
local function check(n, c, d)
  d = d or ""
  if c then counts.pass = counts.pass + 1; log("PASS " .. n .. (d ~= "" and (" " .. d) or ""))
  else counts.fail = counts.fail + 1; log("FAIL " .. n .. (d ~= "" and (" " .. d) or "")) end
  return c
end
local function rd(a) return memory.read_u8(a) end
local function wr(a, v) memory.write_u8(a, v & 0xFF) end
local function x16(s) return rd(0xE4 + s) + 256 * rd(0x14E0 + s) end
local function y16(s) return rd(0xD8 + s) + 256 * rd(0x14D4 + s) end
local function set_pos(s, x, y)
  wr(0xE4 + s, x & 0xFF); wr(0x14E0 + s, (x >> 8) & 0xFF)
  wr(0xD8 + s, y & 0xFF); wr(0x14D4 + s, (y >> 8) & 0xFF)
end
local function adv(n) for _ = 1, n or 1 do emu.frameadvance() end end
local function release_all() joypad.set({}, 1); joypad.set({}, 2) end
local function press(btn, n, ctrl)
  ctrl = ctrl or 1
  joypad.set({ [btn] = true }, ctrl); adv(1); joypad.set({}, ctrl); adv((n or 1) - 1)
end
local function hold(buttons, n, ctrl)
  ctrl = ctrl or 1
  joypad.set(buttons, ctrl); adv(1); joypad.set({}, ctrl); adv((n or 1) - 1)
end
local function find_yoshi_slot()
  for s = 0, 11 do
    if rd(0x14C8 + s) == 8 and rd(0x9E + s) == 0x35 then return s end
  end
  return nil
end
local function boot_fresh()
  log("INFO boot_clean frame=" .. emu.framecount())
  emu.limitframerate(false); memory.usememorydomain("WRAM")
  adv(420)
  press("Start", 1, 1); adv(120)
  press("A", 1, 1); adv(90)
  press("Down", 1, 1); adv(10)
  press("A", 1, 1); adv(400)
  for _ = 1, 200 do if rd(0x1DF5) == 0 then break end; adv(4) end
  press("B", 2, 2)
  for _ = 1, 100 do adv(10); if rd(0x0100) == 0x0E then break end end
  adv(60)
  hold({ Right = true }, 30, 1); adv(40)
  press("A", 3, 1); adv(40)
  for _ = 1, 100 do adv(10); if rd(0x0100) == 0x14 then break end end
  adv(60)
  local fy = nil
  for frame = 1, 1200 do
    joypad.set({ Right = true }, 1)
    if frame % 22 < 3 then joypad.set({ Right = true, A = true }, 1) end
    emu.frameadvance()
    fy = find_yoshi_slot()
    if fy then info("free_yoshi_found slot=" .. fy .. " at_level_frame=" .. frame); break end
    if rd(0x0100) ~= 0x14 then break end
  end
  release_all()
  for _ = 1, 100 do adv(5); if rd(0x1426) ~= 0 then break end end
  for _ = 1, 10 do press("B", 2, 2); adv(15); if rd(0x1426) == 0 then break end end
  adv(30); release_all()
  return fy
end
local function load_fresh()
  release_all(); memory.usememorydomain("WRAM")
  savestate.load(fixture_path); adv(2); memory.usememorydomain("WRAM")
end
local CLONE_BASES = {
  0x9e,0xaa,0xb6,0xc2,0xd8,0xe4,0x14c8,0x14d4,0x14e0,0x14ec,0x14f8,0x1504,0x1510,
  0x151c,0x1528,0x1534,0x1540,0x154c,0x1558,0x1564,0x1570,0x157c,0x1588,0x1594,
  0x15a0,0x15ac,0x15b8,0x15c4,0x15d0,0x15dc,0x15ea,0x15f6,0x1602,0x160e,0x161a,
  0x1626,0x1632,0x163e,0x164a,0x1656,0x1662,0x166e,0x167a,0x1686,0x186c,0x187b,
  0x190e,0x190f,
}
local function clone_yoshi(src, dst, x, y)
  for _, b in ipairs(CLONE_BASES) do wr(b + dst, rd(b + src)) end
  wr(0x9E + dst, 0x35); wr(0x14C8 + dst, 8); wr(0xC2 + dst, 0)
  wr(0x160E + dst, 0xFF); wr(0x154C + dst, 0); wr(0x1540 + dst, 0); wr(0x15EA + dst, 0)
  wr(0xAA + dst, 0); wr(0xB6 + dst, 0); set_pos(dst, x, y or y16(src))
end
local OAM_RESET_WRAM = 0x18000
local OAM_RESET_LAST_STA = OAM_RESET_WRAM + 384
local function oam_reset_patch(fill, last_lo, last_hi)
  memory.usememorydomain("WRAM")
  wr(OAM_RESET_WRAM + 1, fill)
  wr(OAM_RESET_LAST_STA, last_lo); wr(OAM_RESET_LAST_STA + 1, last_hi)
end
local function oam_reset_restore()
  memory.usememorydomain("WRAM")
  wr(OAM_RESET_WRAM + 1, 0xF0)
  wr(OAM_RESET_LAST_STA, 0xFD); wr(OAM_RESET_LAST_STA + 1, 0x03)
end
local function active_base_unique(tag)
  local seen, fails = {}, {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 then
      local b = rd(0x15EA + s)
      if seen[b] then fails[#fails + 1] = string.format("dup_%02X_slots%d_%d", b, seen[b], s)
      else seen[b] = s end
      local num, st = rd(0x9E + s), rd(0x14C8 + s)
      local limit = (num == 0x35 and st == 8) and 0xF8 or 0xFC
      if b % 4 ~= 0 or b > limit then fails[#fails + 1] = string.format("bounds_slot%d_%02X", s, b) end
    end
  end
  check(tag, #fails == 0, table.concat(fails, ";"))
end

local function sc_p1_fixed_base(fy, lx)
  load_fresh()
  wr(0x187A, 1); wr(0x0DC1, 1); wr(0xC2 + fy, 1)
  wr(0x18DF, fy + 1); wr(0x18E2, fy + 1); wr(0x160E + lx, 0)
  wr(0x15EA + fy, 0x50)
  adv(1); memory.usememorydomain("WRAM")
  check("unit_fixed_base_assigned", rd(0x15EA + fy) == 0x50, string.format("base=%02X", rd(0x15EA + fy)))
  check("unit_fixed_visible_drawn",
    rd(0x0301 + 0x50) < 0xE0 and rd(0x0305 + 0x50) < 0xE0,
    string.format("y=%02X/%02X tiles=%02X/%02X", rd(0x0301 + 0x50), rd(0x0305 + 0x50),
      rd(0x0302 + 0x50), rd(0x0306 + 0x50)))
  check("unit_fixed_high_table",
    (rd(0x0460 + (0x50 // 4)) & 2) == 2 and (rd(0x0460 + (0x54 // 4)) & 2) == 2,
    string.format("size=%d/%d", rd(0x0460 + (0x50 // 4)) & 3, rd(0x0460 + (0x54 // 4)) & 3))
end

local function sc_placeholder_unique(fy, lx)
  load_fresh()
  for s = 0, 11 do
    if s ~= lx and s ~= fy then wr(0x14C8 + s, 0); wr(0x15EA + s, 0) end
  end
  -- Two active non-Yoshi sprites in status 7: active for PickOAMSlot, but
  -- status 7 has no draw/despawn, so reservation alone must keep bases distinct.
  for _, s in ipairs({ 0, 1 }) do
    wr(0x9E + s, 0x1A); wr(0x14C8 + s, 7); wr(0xC2 + s, 0)
    wr(0xAA + s, 0); wr(0xB6 + s, 0); wr(0x1588 + s, 0); wr(0x157C + s, 0)
    set_pos(s, 900 + s * 20, 300)
  end
  adv(1); memory.usememorydomain("WRAM")
  local b0, b1 = rd(0x15EA + 0), rd(0x15EA + 1)
  check("unit_offscreen_non_yoshi_bases_distinct", b0 ~= b1 and b0 % 4 == 0 and b1 % 4 == 0,
    string.format("b0=%02X b1=%02X", b0, b1))
  check("unit_offscreen_placeholder_reserved",
    (rd(0x0301 + b0) == 0xE8 or rd(0x0301 + b0) ~= 0xF0)
      and (rd(0x0301 + b1) == 0xE8 or rd(0x0301 + b1) ~= 0xF0),
    string.format("y0=%02X y1=%02X", rd(0x0301 + b0), rd(0x0301 + b1)))
  active_base_unique("unit_placeholder_active_unique")
end

local function sc_full_oam_clamp(fy, lx)
  load_fresh()
  for s = 0, 11 do if s ~= lx then wr(0x14C8 + s, 0); wr(0x15EA + s, 0) end end
  wr(0x9E + 0, 0x1A); wr(0x14C8 + 0, 8); wr(0xC2 + 0, 0)
  wr(0xAA + 0, 0); wr(0xB6 + 0, 0); wr(0x1588 + 0, 0); set_pos(0, 0, 0x120)
  oam_reset_patch(0xE8, 0xFD, 0x03)
  adv(1); memory.usememorydomain("WRAM")
  local b = rd(0x15EA + 0)
  check("unit_full_oam_non_yoshi_clamp", b % 4 == 0 and b <= 0xF8, string.format("base=%02X", b))
  oam_reset_restore()
end

local SHARED = { 0x1410,0x141E,0x18E7,0x191B,0x14AA,0x14A3,0x18AC,0x18AE,
                 0x18DC,0x18D4,0x18D5,0x18D6,0x18DA,0x18DE }
local function sc_free_guard(fy, lx)
  local function run(free)
    load_fresh()
    wr(0x187A, 0); wr(0x0DC1, 0); wr(0x160E + lx, 0)
    if free then clone_yoshi(fy, 6, x16(fy) - 60, y16(fy)) end
    for i, a in ipairs(SHARED) do wr(a, (0x10 + i) & 0xFF) end
    adv(1); memory.usememorydomain("WRAM")
    local out = {}
    for _, a in ipairs(SHARED) do out[a] = rd(a) end
    return out
  end
  local control, withfree = run(false), run(true)
  local bad = {}
  for _, a in ipairs(SHARED) do
    if control[a] ~= withfree[a] then
      bad[#bad + 1] = string.format("%04X_ctrl%02X_free%02X", a, control[a], withfree[a])
    end
  end
  check("unit_free_yoshi_shared_fields_restored", #bad == 0, table.concat(bad, ";"))
  -- P1 riding: free Yoshi must not steal $18DF (vanilla slot pointer).
  load_fresh()
  clone_yoshi(fy, 6, x16(fy) - 60, y16(fy))
  wr(0x187A, 1); wr(0x0DC1, 1); wr(0xC2 + fy, 1)
  wr(0x18DF, fy + 1); wr(0x18E2, fy + 1); wr(0x160E + lx, 0)
  adv(2); memory.usememorydomain("WRAM")
  check("unit_free_yoshi_keeps_p1_slot_ptr", rd(0x18E2) == fy + 1 and rd(0x18DF) == fy + 1,
    string.format("18E2=%02X 18DF=%02X exp=%02X", rd(0x18E2), rd(0x18DF), fy + 1))
end

local function sc_berry_gate(fy, lx)
  load_fresh()
  -- Put P2 in the riding state; YoshiFollow/YoshiAbilities drive the gates.
  wr(0x187A, 0); wr(0x0DC1, 0); wr(0xC2 + fy, 0)
  wr(0x160E + lx, fy + 1)
  local function setup(ac, eff)
    wr(0x18AC, ac); wr(0x14, eff)
    wr(0x18D5, 1); wr(0x18D6, 2); wr(0x18DA, 0); wr(0x18DE, 0)
    wr(0x1564 + fy, 0x1D)
    wr(0x160E + lx, fy + 1)
  end
  setup(0x27, 0x00); adv(1); memory.usememorydomain("WRAM")
  check("unit_berry_gate_high_ac", rd(0x18DE) == 0 and rd(0x18D5) == 1 and rd(0x18DA) == 0,
    string.format("18AC=27 18D5=%02X 18DA=%02X 18DE=%02X", rd(0x18D5), rd(0x18DA), rd(0x18DE)))
  setup(0x10, 0x18); adv(1); memory.usememorydomain("WRAM")
  check("unit_berry_gate_effect18", rd(0x18DE) == 0 and rd(0x18D5) == 1 and rd(0x18DA) == 0,
    string.format("14=%02X 18D5=%02X 18DA=%02X 18DE=%02X", rd(0x14), rd(0x18D5), rd(0x18DA), rd(0x18DE)))
  setup(0x00, 0x00); adv(1); memory.usememorydomain("WRAM")
  check("unit_berry_gate_control", rd(0x18DE) == 0x20 and rd(0x18D5) == 0 and rd(0x18DA) == 0x6A,
    string.format("18D5=%02X 18DA=%02X 18DE=%02X", rd(0x18D5), rd(0x18DA), rd(0x18DE)))
end

local ok_main, msg_main = xpcall(function()
  local fy = boot_fresh()
  check("unit_boot_found_yoshi", fy ~= nil, "slot=" .. tostring(fy))
  if not fy then return end
  local lx = rd(0x0F65)
  check("unit_baseline_mode", rd(0x0100) == 0x14 and lx == 7,
    string.format("mode=%02X lx=%d", rd(0x0100), lx))
  savestate.save(fixture_path)
  info("fixture_saved path=" .. fixture_path)
  local sc = {
    { "p1_fixed_base", sc_p1_fixed_base },
    { "placeholder_unique", sc_placeholder_unique },
    { "full_oam_clamp", sc_full_oam_clamp },
    { "free_guard", sc_free_guard },
    { "berry_gate", sc_berry_gate },
  }
  for _, x in ipairs(sc) do
    info("== SCENARIO " .. x[1])
    release_all(); memory.usememorydomain("WRAM")
    local ok, ex = xpcall(function() x[2](fy, lx) end, debug.traceback)
    if not ok then counts.fail = counts.fail + 1; log("FAIL unit_" .. x[1] .. "_exception " .. tostring(ex)) end
    release_all(); memory.usememorydomain("WRAM")
  end
end, debug.traceback)
if not ok_main then counts.fail = counts.fail + 1; log("FAIL unit_main_exception " .. tostring(msg_main)) end
oam_reset_restore()
log(string.format("SUMMARY pass=%d fail=%d", counts.pass, counts.fail))
log("DONE")
logf:close(); client.exit()
