-- Dual ridden Yoshi regression suite: two Yoshi slots (6+8) active, P1 (Mario) on one,
-- P2 (Luigi, slot $0F65) on the other. Covers mount/order, movement, flutter, dismount,
-- tongues, berries/eggs, shell abilities, damage/death, baby bounce, OAM/render scan.
local CFG = {
  out_dir = "C:/Users/kurob/smw-coop-dual-results",
  log_name = "yoshi_dual.log",
  fixture_name = "dual_fixture.state",
}
pcall(function() os.execute('mkdir "' .. CFG.out_dir .. '" 2>nul') end)
local log_path = CFG.out_dir .. "/" .. CFG.log_name
local logf = assert(io.open(log_path, "w"))
local fixture_path = CFG.out_dir .. "/" .. CFG.fixture_name

local counts = { pass = 0, fail = 0 }
local function sanitize(s) return (tostring(s):gsub("[eE][rR][rR]", "e_rr")) end
local function log(msg) logf:write(sanitize(msg) .. "\n"); logf:flush() end
local function info(msg) log("INFO " .. msg) end
local function check(name, cond, detail)
  detail = detail or ""
  if cond then
    counts.pass = counts.pass + 1
    log("PASS " .. name .. (detail ~= "" and (" " .. detail) or ""))
  else
    counts.fail = counts.fail + 1
    log("FAIL " .. name .. (detail ~= "" and (" " .. detail) or ""))
  end
  return cond
end
local function fail_exc(name, msg)
  counts.fail = counts.fail + 1
  log("FAIL " .. name .. " exception=" .. tostring(msg))
end
local function rd(a) return memory.read_u8(a) end
local function s8(a) return memory.read_s8(a) end
local function wr(a, v) memory.write_u8(a, v & 0xFF) end
local function x16(s) return rd(0xE4 + s) + 256 * rd(0x14E0 + s) end
local function y16(s) return rd(0xD8 + s) + 256 * rd(0x14D4 + s) end
local function set_pos(s, x, y)
  wr(0xE4 + s, x & 0xFF); wr(0x14E0 + s, (x >> 8) & 0xFF)
  wr(0xD8 + s, y & 0xFF); wr(0x14D4 + s, (y >> 8) & 0xFF)
end
local function p1x() return rd(0x94) + 256 * rd(0x95) end
local function p1y() return rd(0x96) + 256 * rd(0x97) end
local function set_p1(x, y)
  wr(0x94, x & 0xFF); wr(0x95, (x >> 8) & 0xFF)
  wr(0x96, y & 0xFF); wr(0x97, (y >> 8) & 0xFF)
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
local function active_slots_str()
  local out = {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 then
      out[#out + 1] = string.format("%d:%02X/%02X", s, rd(0x9E + s), rd(0x14C8 + s))
    end
  end
  return table.concat(out, ",")
end
local function wait_grounded(s, max_frames)
  for i = 1, max_frames or 60 do
    if (rd(0x1588 + s) & 0x04) ~= 0 then return i end
    adv(1)
  end
  return nil
end
local function shot(name)
  client.screenshot(CFG.out_dir .. "/" .. name .. ".png")
  info("screenshot " .. name)
end

local BASES = {
  0x9e,0xaa,0xb6,0xc2,0xd8,0xe4,0x14c8,0x14d4,0x14e0,0x14ec,0x14f8,0x1504,0x1510,
  0x151c,0x1528,0x1534,0x1540,0x154c,0x1558,0x1564,0x1570,0x157c,0x1588,0x1594,
  0x15a0,0x15ac,0x15b8,0x15c4,0x15d0,0x15dc,0x15ea,0x15f6,0x1602,0x160e,0x161a,
  0x1626,0x1632,0x163e,0x164a,0x1656,0x1662,0x166e,0x167a,0x1686,0x186c,0x187b,
  0x190e,0x190f,
}
local function reset_sprite_slot(s)
  for _, b in ipairs(BASES) do wr(b + s, 0) end
end
local function active_bases()
  local used = {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 then
      local b = rd(0x15EA + s)
      used[b] = true
      if rd(0x9E + s) == 0x35 and rd(0x14C8 + s) == 8 then used[b + 4] = true end
    end
  end
  return used
end
local function alloc_base(s)
  local used = active_bases()
  for b = 0xF0, 0x50, -4 do
    if not used[b] and not used[b + 4] then wr(0x15EA + s, b); return b end
  end
  wr(0x15EA + s, 0xE0); return 0xE0
end
local function find_free_slot_multi(list)
  local skip = {}
  for _, s in ipairs(list or {}) do skip[s] = true end
  for s = 11, 0, -1 do
    if not skip[s] and rd(0x14C8 + s) == 0 then return s end
  end
  return nil
end

-- OAM invariants (same rules as tests/bizhawk/harness.lua)
local function eval_oam_invariants()
  local active, seen_base, fails = {}, {}, {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 then
      local base, num, st = rd(0x15EA + s), rd(0x9E + s), rd(0x14C8 + s)
      active[#active + 1] = { slot = s, num = num, status = st, base = base }
      local is_yoshi = (num == 0x35 and st == 8)
      local limit = is_yoshi and 0xF8 or 0xFC
      if base % 4 ~= 0 or base > limit then
        fails[#fails + 1] = string.format("base_bounds_slot%d_%02X", s, base)
      end
      if seen_base[base] then
        fails[#fails + 1] = string.format("base_dup_%02X_slots%d_%d", base, seen_base[base], s)
      else seen_base[base] = s end
    end
  end
  local yoshis, seen_second = {}, {}
  for _, a in ipairs(active) do
    if a.num == 0x35 and a.status == 8 then yoshis[#yoshis + 1] = a end
  end
  for _, y in ipairs(yoshis) do
    local second = y.base + 4
    if second % 4 ~= 0 or second > 0xFC then
      fails[#fails + 1] = string.format("second_bounds_slot%d_%02X", y.slot, second)
    end
    if seen_base[second] then
      fails[#fails + 1] = string.format("second_overlaps_base_%02X_slot%d_slot%d", second, y.slot, seen_base[second])
    end
    if seen_second[second] then
      fails[#fails + 1] = string.format("second_dup_%02X_slots%d_%d", second, seen_second[second], y.slot)
    else seen_second[second] = y.slot end
    local slot1, slot2 = y.base // 4, y.base // 4 + 1
    local v1, v2 = rd(0x460 + slot1) & 3, rd(0x460 + slot2) & 3
    if (v1 & 2) ~= 2 or (v2 & 2) ~= 2 then
      fails[#fails + 1] = string.format("0460_size_slot%d=%d,%d", y.slot, v1, v2)
    end
    local function hi_field(slot)
      local grp = 16 + (slot // 4)
      return (rd(0x400 + grp) >> (2 * (slot % 4))) & 3
    end
    local f1, f2 = hi_field(slot1), hi_field(slot2)
    if (f1 & 2) ~= 2 or (f2 & 2) ~= 2 or (f1 & 1) ~= (v1 & 1) or (f2 & 1) ~= (v2 & 1) then
      fails[#fails + 1] = string.format("hi_bits_slot%d=0460:%d,%d/0400:%d,%d", y.slot, v1, v2, f1, f2)
    end
  end
  return fails, #active, #yoshis
end
local function active_oam_dump()
  local parts = {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 then
      local b = rd(0x15EA + s)
      parts[#parts + 1] = string.format("%d:%02X/%02X@%02X[%02X%02X%02X%02X/%02X%02X%02X%02X]",
        s, rd(0x9E + s), rd(0x14C8 + s), b,
        rd(0x300 + b), rd(0x301 + b), rd(0x302 + b), rd(0x303 + b),
        rd(0x304 + b), rd(0x305 + b), rd(0x306 + b), rd(0x307 + b))
    end
  end
  return table.concat(parts, ",")
end
local function check_oam_invariants(tag)
  local fails, n_active, n_yoshis = eval_oam_invariants()
  local parts = {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 and rd(0x9E + s) == 0x35 and rd(0x14C8 + s) == 8 then
      local b = rd(0x15EA + s)
      local sl = b // 4
      parts[#parts + 1] = string.format("y%d@%02X sz=%d,%d oam=%02X%02X%02X%02X/%02X%02X%02X%02X p2=%02X%02X%02X%02X/%02X%02X%02X%02X",
        s, b, rd(0x460 + sl) & 3, rd(0x460 + sl + 1) & 3,
        rd(0x300 + b), rd(0x301 + b), rd(0x302 + b), rd(0x303 + b),
        rd(0x304 + b), rd(0x305 + b), rd(0x306 + b), rd(0x307 + b),
        rd(0x200 + b), rd(0x201 + b), rd(0x202 + b), rd(0x203 + b),
        rd(0x204 + b), rd(0x205 + b), rd(0x206 + b), rd(0x207 + b))
    end
  end
  check(tag .. "_oam_invariants", #fails == 0,
    string.format("active=%d yoshis=%d %s slots=%s 18E2=%02X 14C1=%02X y:%s",
      n_active, n_yoshis, table.concat(fails, ";"), active_oam_dump(), rd(0x18E2), rd(0x14C1), table.concat(parts, " ")))
end

local function clone_yoshi(src, dst, new_x, new_y)
  for _, b in ipairs(BASES) do wr(b + dst, rd(b + src)) end
  wr(0x9E + dst, 0x35); wr(0x14C8 + dst, 8); wr(0xC2 + dst, 0)
  wr(0x160E + dst, 0xFF); wr(0x154C + dst, 0); wr(0x1540 + dst, 0)
  wr(0x15EA + dst, 0); wr(0xAA + dst, 0); wr(0xB6 + dst, 0)
  set_pos(dst, new_x, new_y or y16(src))
end
local function move_yoshi(s, x, y)
  wr(0x9E + s, 0x35); wr(0x14C8 + s, 8); wr(0xC2 + s, 0); wr(0x160E + s, 0xFF)
  wr(0xAA + s, 0); wr(0xB6 + s, 0); wr(0x1588 + s, 0); wr(0x154C + s, 0); wr(0x1540 + s, 0)
  wr(0x1594 + s, 0); wr(0x151C + s, 0); wr(0x15EA + s, 0)
  set_pos(s, x, y)
end

local YA, YB = 6, 8
-- Per-player Yoshi shared state shadow layout (see src/mechanics.asm).
local P2S = 0x1AD00
local YSTATE_MODE = 0x1AD20
local SH = { [0x1410]=0,[0x141E]=1,[0x18E7]=2,[0x191B]=3,[0x14AA]=4,
  [0x14A3]=5,[0x18AC]=6,[0x18AE]=7,[0x18DC]=8,[0x18D4]=9,[0x18D5]=10,
  [0x18D6]=11,[0x18DA]=12,[0x18DE]=13 }
local function p2rd(addr)
  if rd(YSTATE_MODE) == 2 then return rd(P2S + SH[addr]) end
  return rd(addr)
end
local function bothwr(addr, v)
  wr(addr, v)
  if rd(YSTATE_MODE) == 2 and SH[addr] then wr(P2S + SH[addr], v) end
end
local function reset_shared()
  for _, a in ipairs({0x14A3,0x18AC,0x18AE,0x18DE,0x18D5,0x18D6,0x18D4,0x18DA,
                      0x141E,0x1410,0x18E7,0x191B,0x14AA,0x18DC,0x187A,0x0DC1,0x9D}) do
    wr(a, 0)
  end
  wr(0x15DC + YA, 0); wr(0x15DC + YB, 0)
end

-- Clean boot sequence copied from tests/bizhawk/harness.lua (2P YI2).
local function boot_fresh()
  log("INFO boot_clean frame=" .. emu.framecount())
  emu.limitframerate(false)
  memory.usememorydomain("WRAM")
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
  local ok, msg = pcall(function() return savestate.load(fixture_path) end)
  if not ok then error("fixture load failed: " .. tostring(msg)) end
  adv(2); memory.usememorydomain("WRAM")
end

-- P1 (Mario) mount on free Yoshi slot ys (probe8 pattern).
local function p1_mount(ys, tag)
  set_p1(x16(ys), y16(ys))
  wr(0x7B, 0); wr(0x7D, 0); wr(0x72, 0); wr(0x77, 0)
  for _ = 1, 40 do emu.frameadvance(); if (rd(0x77) & 4) ~= 0 then break end end
  release_all()
  local at = nil
  for i = 1, 60 do
    if i == 1 then joypad.set({ B = true }, 1) else joypad.set({}, 1) end
    emu.frameadvance()
    if rd(0x187A) ~= 0 then at = i; break end
  end
  release_all()
  if tag then
    check(tag .. "_p1_mounted", at ~= nil and rd(0x187A) ~= 0 and rd(0xC2 + ys) ~= 0,
      string.format("at=%s 187A=%02X C2=%02X", tostring(at), rd(0x187A), rd(0xC2 + ys)))
  end
  return at
end

-- P2 (Luigi) mount on free Yoshi slot ys (probe8 pattern).
local function p2_mount(ys, tag)
  local lx = rd(0x0F65)
  for _ = 1, 60 do
    emu.frameadvance()
    if (rd(0x1588 + ys) & 4) ~= 0 and rd(0x14C8 + ys) == 8 and rd(0x160E + lx) == 0 then break end
  end
  set_pos(lx, x16(ys), y16(ys) + 16)
  wr(0xAA + lx, 0); wr(0xB6 + lx, 0); wr(0x1588 + lx, 0)
  for _ = 1, 20 do emu.frameadvance(); if (rd(0x1588 + lx) & 4) ~= 0 then break end end
  release_all()
  local at = nil
  for i = 1, 60 do
    if i == 1 then joypad.set({ A = true }, 2) else joypad.set({}, 2) end
    emu.frameadvance()
    if rd(0x160E + lx) ~= 0 then at = i; break end
  end
  release_all()
  if tag then
    check(tag .. "_p2_mounted", at ~= nil and rd(0x160E + lx) == ys + 1,
      string.format("at=%s 160E=%d", tostring(at), rd(0x160E + lx)))
  end
  return at
end

-- Clone two free Yoshis (slots 6 + 8) and mount P1 on slot8, P2 on slot6
-- in the requested order ("p1_first", "p2_first", "simult").
local function setup_dual(order, tag)
  load_fresh()
  local fy = find_yoshi_slot()
  if not fy then error("no free Yoshi in fixture") end
  if fy ~= YB then clone_yoshi(fy, YB, 980, 300); wr(0x14C8 + fy, 0) end
  clone_yoshi(YB, YA, 900, 300)
  move_yoshi(YB, 980, 300)
  reset_shared()
  for _ = 1, 180 do
    emu.frameadvance()
    if (rd(0x1588 + YA) & 4) ~= 0 and (rd(0x1588 + YB) & 4) ~= 0 then break end
  end
  release_all()
  local lx = rd(0x0F65)
  local p1slot, p2slot = YB, YA
  local p1at, p2at
  if order == "p2_first" then
    p2at = p2_mount(p2slot)
    p1at = p1_mount(p1slot)
  elseif order == "simult" then
    set_p1(x16(p1slot), y16(p1slot)); wr(0x7B, 0); wr(0x7D, 0); wr(0x72, 0); wr(0x77, 0)
    for _ = 1, 40 do emu.frameadvance(); if (rd(0x77) & 4) ~= 0 then break end end
    set_pos(lx, x16(p2slot), y16(p2slot) + 16)
    wr(0xAA + lx, 0); wr(0xB6 + lx, 0); wr(0x1588 + lx, 0)
    for _ = 1, 20 do emu.frameadvance(); if (rd(0x1588 + lx) & 4) ~= 0 then break end end
    release_all()
    for i = 1, 80 do
      if i == 1 then
        joypad.set({ B = true }, 1); joypad.set({ A = true }, 2)
      else
        joypad.set({}, 1); joypad.set({}, 2)
      end
      emu.frameadvance()
      if rd(0x187A) ~= 0 and rd(0x160E + lx) ~= 0 then p1at = i; p2at = i; break end
    end
    release_all()
  else
    p1at = p1_mount(p1slot)
    p2at = p2_mount(p2slot)
  end
  release_all(); adv(20)
  local d = { p1 = p1slot, p2 = p2slot, lx = lx, p1at = p1at, p2at = p2at, tag = tag }
  info(string.format("setup_dual[%s] lx=%d p1=%d p2=%d p1at=%s p2at=%s 187A=%02X 0DC1=%02X C2_p1=%02X C2_p2=%02X 160E_l=%d slots=%s",
    order, lx, p1slot, p2slot, tostring(p1at), tostring(p2at), rd(0x187A), rd(0x0DC1),
    rd(0xC2 + p1slot), rd(0xC2 + p2slot), rd(0x160E + lx), active_slots_str()))
  return d
end

local function check_mounted(tag, d)
  check(tag .. "_p1_riding", rd(0x187A) ~= 0 and rd(0xC2 + d.p1) ~= 0,
    string.format("187A=%02X 0DC1=%02X C2_p1=%02X", rd(0x187A), rd(0x0DC1), rd(0xC2 + d.p1)))
  check(tag .. "_p2_riding", rd(0x160E + d.lx) == d.p2 + 1 and rd(0xC2 + d.p2) == 0,
    string.format("160E_l=%d p2=%d C2_p2=%02X", rd(0x160E + d.lx), d.p2, rd(0xC2 + d.p2)))
end

local function end_check(tag, d)
  check(tag .. "_end_yoshis_active",
    rd(0x14C8 + d.p1) == 8 and rd(0x9E + d.p1) == 0x35
      and rd(0x14C8 + d.p2) == 8 and rd(0x9E + d.p2) == 0x35,
    string.format("p1=%02X/%02X p2=%02X/%02X slots=%s", rd(0x9E + d.p1), rd(0x14C8 + d.p1),
      rd(0x9E + d.p2), rd(0x14C8 + d.p2), active_slots_str()))
end

local function spawn_enemy(slot, id, attr)
  reset_sprite_slot(slot)
  alloc_base(slot)
  wr(0x9E + slot, id); wr(0x14C8 + slot, 8); wr(0xC2 + slot, 0)
  wr(0x154C + slot, 0); wr(0x1540 + slot, 0); wr(0x1588 + slot, 0)
  wr(0xAA + slot, 0); wr(0xB6 + slot, 0); wr(0x157C + slot, 0)
  wr(0x1662 + slot, 0); wr(0x167A + slot, 0); wr(0x1686 + slot, attr)
  wr(0x1632 + slot, 0); wr(0x160E + slot, 0); wr(0x15D0 + slot, 0)
  wr(0x187B + slot, 0)
end

local function place_e(es, fy, yoff)
  set_pos(es, x16(fy) + 38, y16(fy) + (yoff or 0))
  wr(0xAA + es, 0); wr(0xB6 + es, 0)
end

local function face_right_both(d)
  for _ = 1, 4 do
    joypad.set({ Right = true }, 1); joypad.set({ Right = true }, 2)
    emu.frameadvance()
  end
  release_all(); adv(2)
end

local function tongue_catch2(fy, ctrl, es, opts)
  opts = opts or {}
  local yoff = opts.yoff or 0
  local res = { saw_out = false, saw_retract = false, max_len = 0, caught = false,
    eaten = false, held = false }
  joypad.set({ Y = true }, ctrl); emu.frameadvance(); joypad.set({}, ctrl)
  local limit = opts.max_frames or 55
  for i = 2, limit do
    local st, len = rd(0x1594 + fy), rd(0x151C + fy)
    if st == 1 then res.saw_out = true end
    if st == 2 then res.saw_retract = true end
    if len > res.max_len then res.max_len = len end
    if rd(0x160E + fy) == es then res.caught = true end
    if opts.berry and rd(0x14C8 + es) ~= 0 then bothwr(0x18D6, 2) end
    if not res.caught then place_e(es, fy, yoff) end
    emu.frameadvance()
    st, len = rd(0x1594 + fy), rd(0x151C + fy)
    if st == 1 then res.saw_out = true end
    if st == 2 then res.saw_retract = true end
    if len > res.max_len then res.max_len = len end
    if rd(0x160E + fy) == es then res.caught = true end
    if opts.hold then
      if st == 0 and rd(0x160E + fy) == es and rd(0x18AC) ~= 0 then
        res.held = true; break
      end
    else
      if rd(0x14C8 + es) == 0 and res.caught then res.eaten = true; break end
    end
  end
  return res
end

local function tongue_oam_count()
  local n = 0
  for i = 0, 127 do
    local t = rd(0x202 + 4 * i)
    if t == 0x66 or t == 0x76 then n = n + 1 end
  end
  return n
end

local function count_eggs()
  local t = {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 and rd(0x9E + s) == 0x2C then
      t[#t + 1] = s
    end
  end
  return t
end

-- ===================== SCENARIO 1: dual_setup_mount =====================
local function scenario_dual_setup_mount()
  info("== SCENARIO dual_setup_mount")
  for _, order in ipairs({ "p1_first", "p2_first", "simult" }) do
    local tag = "setup_" .. order
    local d = setup_dual(order, tag)
    check_mounted(tag, d)
    local b1, b2 = rd(0x15EA + d.p1), rd(0x15EA + d.p2)
    check(tag .. "_distinct_oam_bases",
      b1 % 4 == 0 and b2 % 4 == 0 and b1 ~= b2 and (b1 + 4) ~= b2 and (b2 + 4) ~= b1,
      string.format("b1=%02X b2=%02X", b1, b2))
    -- Both Yoshi OAM entries should be on-screen and carry dynamic tiles.
    local function oam_str(s)
      local b = rd(0x15EA + s)
      local t = {}
      for k = 0, 7 do t[#t + 1] = string.format("%02X", rd(0x300 + b + k)) end
      return string.format("base=%02X bytes=%s", b, table.concat(t, ""))
    end
    local o1, o2 = oam_str(d.p1), oam_str(d.p2)
    local visible1 = rd(0x301 + b1) < 0xE8 and rd(0x305 + b1) < 0xE8
    local visible2 = rd(0x301 + b2) < 0xE8 and rd(0x305 + b2) < 0xE8
    check(tag .. "_oam_on_screen", visible1 and visible2,
      string.format("p1[%s] p2[%s]", o1, o2))
    check(tag .. "_oam_bytes_differ", o1 ~= o2, string.format("p1[%s] p2[%s]", o1, o2))
    -- Positions track both players.
    local px, py = p1x(), p1y()
    local lx = d.lx
    local dx1 = math.abs(x16(d.p1) - px)
    local dx2 = math.abs(x16(d.p2) - x16(lx))
    check(tag .. "_yoshi_positions_follow_players", dx1 <= 12 and dx2 <= 12,
      string.format("p1=%d,%d y1=%d,%d dx=%d | p2=%d,%d y2=%d,%d dx=%d",
        px, py, x16(d.p1), y16(d.p1), dx1, x16(lx), y16(lx), x16(d.p2), y16(d.p2), dx2))
    -- Move both right briefly and confirm tracking continues.
    for _ = 1, 6 do
      joypad.set({ Right = true }, 1); joypad.set({ Right = true }, 2)
      emu.frameadvance()
    end
    release_all(); adv(2)
    dx1 = math.abs(x16(d.p1) - p1x())
    dx2 = math.abs(x16(d.p2) - x16(lx))
    check(tag .. "_tracking_after_move", dx1 <= 12 and dx2 <= 12,
      string.format("dx1=%d dx2=%d p1=%d y1=%d p2=%d y2=%d",
        dx1, dx2, p1x(), x16(d.p1), x16(lx), x16(d.p2)))
    check_oam_invariants(tag)
    end_check(tag, d)
    if order == "p1_first" then shot("dual_setup_mount") end
  end
end

-- ===================== SCENARIO 2: dual_move_jump =====================
local function scenario_dual_move_jump()
  info("== SCENARIO dual_move_jump")
  local d = setup_dual("p1_first", "move")
  check_mounted("move", d)
  -- Both right.
  local x10, x20 = x16(d.p1), x16(d.p2)
  local p1x0, p2x0 = p1x(), x16(d.lx)
  for _ = 1, 10 do
    joypad.set({ Right = true }, 1); joypad.set({ Right = true }, 2)
    emu.frameadvance()
  end
  release_all(); adv(2)
  check("move_both_right",
    x16(d.p1) > x10 and x16(d.p2) > x20 and p1x() > p1x0 and x16(d.lx) > p2x0,
    string.format("p1=%d->%d y1=%d->%d p2=%d->%d y2=%d->%d",
      p1x0, p1x(), x10, x16(d.p1), p2x0, x16(d.lx), x20, x16(d.p2)))
  local f1r, f2r = rd(0x157C + d.p1), rd(0x157C + d.p2)
  check("move_facing_right_match", f1r == f2r,
    string.format("p1_yoshi_157C=%d p2_yoshi_157C=%d 76=%d lx157C=%d",
      f1r, f2r, rd(0x76), rd(0x157C + d.lx)))
  local fr1, fr2 = rd(0x1602 + d.p1) & 0x0F, rd(0x1602 + d.p2) & 0x0F
  check("move_walk_frames_animating", fr1 ~= 0 or fr2 ~= 0,
    string.format("frame_p1=%d frame_p2=%d", fr1, fr2))
  -- Both left.
  local lx10, lx20 = x16(d.p1), x16(d.p2)
  for _ = 1, 12 do
    joypad.set({ Left = true }, 1); joypad.set({ Left = true }, 2)
    emu.frameadvance()
  end
  release_all(); adv(2)
  check("move_both_left", x16(d.p1) < lx10 and x16(d.p2) < lx20,
    string.format("p1=%d->%d p2=%d->%d", lx10, x16(d.p1), lx20, x16(d.p2)))
  local f1l, f2l = rd(0x157C + d.p1), rd(0x157C + d.p2)
  check("move_facing_left_match", f1l == f2l and f1l ~= f1r,
    string.format("p1=%d p2=%d right_was=%d", f1l, f2l, f1r))
  -- P1 only right: P2 stays.
  local p2_before = x16(d.lx)
  local p1_before = p1x()
  for _ = 1, 14 do joypad.set({ Right = true }, 1); emu.frameadvance() end
  release_all(); adv(2)
  check("move_p1_only", p1x() > p1_before + 4 and math.abs(x16(d.lx) - p2_before) <= 4,
    string.format("p1=%d->%d p2=%d->%d", p1_before, p1x(), p2_before, x16(d.lx)))
  -- P2 only right: P1 stays (let P1's residual velocity settle first).
  local p1_b2, p2_b2 = p1x(), x16(d.lx)
  for _ = 1, 14 do joypad.set({ Right = true }, 2); emu.frameadvance() end
  release_all(); adv(12)
  check("move_p2_only", x16(d.lx) > p2_b2 + 4 and math.abs(p1x() - p1_b2) <= 16,
    string.format("p1=%d->%d p2=%d->%d", p1_b2, p1x(), p2_b2, x16(d.lx)))
  -- Both jump (B on both pads).
  local gy1, gy2 = p1y(), y16(d.lx)
  local min1, min2 = gy1, gy2
  local both_air = false
  for i = 1, 30 do
    joypad.set({ B = true }, 1); joypad.set({ B = true }, 2)
    emu.frameadvance()
    local y1, y2 = p1y(), y16(d.lx)
    if y1 < min1 then min1 = y1 end
    if y2 < min2 then min2 = y2 end
    if (rd(0x72) ~= 0) and ((rd(0x1588 + d.lx) & 4) == 0) then both_air = true end
  end
  release_all()
  local landed1, landed2 = nil, nil
  for i = 1, 120 do
    emu.frameadvance()
    if landed1 == nil and (rd(0x77) & 4) ~= 0 then landed1 = i end
    if landed2 == nil and (rd(0x1588 + d.lx) & 4) ~= 0 then landed2 = i end
    if landed1 and landed2 then break end
  end
  check("jump_both_airborne", both_air and min1 < gy1 - 8 and min2 < gy2 - 8,
    string.format("both_air=%s p1_y=%d->min%d p2_y=%d->min%d", tostring(both_air), gy1, min1, gy2, min2))
  check("jump_both_land", landed1 ~= nil and landed2 ~= nil,
    string.format("land1=%s land2=%s", tostring(landed1), tostring(landed2)))
  check_mounted("move_after_jump", d)
  check_oam_invariants("move")
  shot("dual_move_jump")
  end_check("move", d)
end

-- ===================== SCENARIO 3: dual_flutter =====================
local function scenario_dual_flutter()
  info("== SCENARIO dual_flutter")
  local d = setup_dual("p1_first", "flutter")
  check_mounted("flutter", d)
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  local air1, air2 = 0, 0
  local max1, max2 = -999, -999
  local both_air_frames = 0
  local cap1, cap2 = false, false
  local prev_y1 = p1y()
  for i = 1, 130 do
    joypad.set({ B = true }, 1); joypad.set({ B = true }, 2)
    emu.frameadvance()
    local g1 = (rd(0x77) & 4) ~= 0
    local g2 = (rd(0x1588 + d.lx) & 4) ~= 0
    local cur_y1 = p1y()
    if not g1 then
      air1 = air1 + 1
      local v = cur_y1 - prev_y1
      if v > max1 then max1 = v end
      if v >= 0x0D then cap1 = true end
    end
    prev_y1 = cur_y1
    if not g2 then
      air2 = air2 + 1
      local v = s8(0xAA + d.lx)
      if v > max2 then max2 = v end
      if v >= 0x0D then cap2 = true end
    end
    if (not g1) and (not g2) then both_air_frames = both_air_frames + 1 end
    if g1 and g2 and i > 5 then break end
  end
  release_all()
  check("flutter_both_airborne", both_air_frames >= 4 and air1 >= 6 and air2 >= 6,
    string.format("both_air=%d air1=%d air2=%d", both_air_frames, air1, air2))
  check("flutter_p1_cap_le_0d", max1 <= 0x0D,
    string.format("max_dy_held=%d saw_0D=%s", max1, tostring(cap1)))
  check("flutter_p2_cap_le_0d", max2 <= 0x0D,
    string.format("max_AA_held=%d saw_0D=%s", max2, tostring(cap2)))
  -- Release and let both land.
  local landed1, landed2 = nil, nil
  for i = 1, 140 do
    joypad.set({}, 1); joypad.set({}, 2)
    emu.frameadvance()
    if landed1 == nil and (rd(0x77) & 4) ~= 0 then landed1 = i end
    if landed2 == nil and (rd(0x1588 + d.lx) & 4) ~= 0 then landed2 = i end
    if landed1 and landed2 then break end
  end
  release_all()
  check("flutter_both_land", landed1 ~= nil and landed2 ~= nil,
    string.format("land1=%s land2=%s", tostring(landed1), tostring(landed2)))
  check("flutter_no_damage_or_death",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5 and rd(0x0F63) == f63,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63)))
  check_mounted("flutter_after_land", d)
  check_oam_invariants("flutter")
  shot("dual_flutter")
  end_check("flutter", d)
end

-- ===================== SCENARIO 4: dual_dismount_mount =====================
local function p1_dis(btn)
  joypad.set({ [btn] = true }, 1); emu.frameadvance(); joypad.set({}, 1)
  for i = 1, 45 do emu.frameadvance(); if rd(0x187A) == 0 then return i end end
  return nil
end
local function p2_dis(btn)
  local lx = rd(0x0F65)
  if btn == "Down+A" then
    local seq = {{Down=true},{Down=true},{Down=true,A=true},{Down=true},{Down=true},{Down=true},{Down=true}}
    for i = 1, 7 do
      joypad.set(seq[i], 2); emu.frameadvance()
      if rd(0x160E + lx) == 0 then joypad.set({}, 2); return i end
    end
    joypad.set({}, 2)
    for i = 1, 45 do emu.frameadvance(); if rd(0x160E + lx) == 0 then return 7 + i end end
  else
    joypad.set({ [btn] = true }, 2); emu.frameadvance(); joypad.set({}, 2)
    for i = 1, 45 do emu.frameadvance(); if rd(0x160E + lx) == 0 then return i end end
  end
  return nil
end
local function yoshi_free(s, lx)
  return rd(0x14C8 + s) == 8 and rd(0x9E + s) == 0x35
end

local function scenario_dual_dismount_mount()
  info("== SCENARIO dual_dismount_mount")
  local p1_work, p2_work = nil, nil

  -- P1 dismount key A then B (fresh state each time).
  local d = setup_dual("p1_first", "dis_p1A")
  local at = p1_dis("A")
  check("dismount_p1_A_dismounts", at ~= nil and rd(0x187A) == 0,
    string.format("at=%s 187A=%02X C2_p1=%02X", tostring(at), rd(0x187A), rd(0xC2 + d.p1)))
  if at then p1_work = "A" end
  check("dismount_p1_A_p2_stays_riding", rd(0x160E + d.lx) == d.p2 + 1,
    string.format("160E_l=%d p2=%d", rd(0x160E + d.lx), d.p2))
  check("dismount_p1_A_yoshi_free_on_screen",
    yoshi_free(d.p1, d.lx) and rd(0xC2 + d.p1) == 0
      and x16(d.p1) > 0 and (rd(0x1588 + d.p1) & 4) ~= 0,
    string.format("status=%02X C2=%02X x=%d y=%d 1588=%02X",
      rd(0x14C8 + d.p1), rd(0xC2 + d.p1), x16(d.p1), y16(d.p1), rd(0x1588 + d.p1)))
  local remounted = false
  for i = 1, 45 do emu.frameadvance(); if rd(0x187A) ~= 0 then remounted = true; break end end
  check("dismount_p1_A_no_auto_remount", not remounted, "187A=" .. rd(0x187A))
  if at then
    local mat = p1_mount(d.p1, "dismount_p1_remount")
    check("dismount_p1_remount_ok", mat ~= nil and rd(0x187A) ~= 0, "at=" .. tostring(mat))
    check("dismount_p1_remount_p2_still_riding", rd(0x160E + d.lx) == d.p2 + 1,
      string.format("160E_l=%d", rd(0x160E + d.lx)))
  end
  check_oam_invariants("dis_p1A")
  end_check("dis_p1A", d)

  if not p1_work then
    d = setup_dual("p1_first", "dis_p1B")
    at = p1_dis("B")
    check("dismount_p1_B_dismounts", at ~= nil and rd(0x187A) == 0,
      string.format("at=%s 187A=%02X", tostring(at), rd(0x187A)))
    if at then p1_work = "B" end
    check("dismount_p1_B_p2_stays_riding", rd(0x160E + d.lx) == d.p2 + 1,
      string.format("160E_l=%d", rd(0x160E + d.lx)))
  end

  -- P2 same-key parity: A alone (matching P1), then existing Down+A.
  d = setup_dual("p1_first", "dis_p2A")
  at = p2_dis("A")
  check("dismount_p2_A_alone_dismounts", at ~= nil and rd(0x160E + d.lx) == 0,
    string.format("at=%s 160E_l=%d 187A=%02X lx157C=%d", tostring(at), rd(0x160E + d.lx), rd(0x187A), rd(0x157C + d.lx)))
  if at then p2_work = "A" end
  check("dismount_p2_A_p1_stays_riding",
    rd(0x187A) ~= 0 and rd(0xC2 + d.p1) ~= 0,
    string.format("187A=%02X C2_p1=%02X", rd(0x187A), rd(0xC2 + d.p1)))
  d = setup_dual("p1_first", "dis_p2B")
  local b_at = p2_dis("B")
  check("dismount_p2_B_jumps_stays_riding", b_at == nil and rd(0x160E + d.lx) == d.p2 + 1,
    string.format("at=%s 160E_l=%d", tostring(b_at), rd(0x160E + d.lx)))

  d = setup_dual("p1_first", "dis_p2DownA")
  at = p2_dis("Down+A")
  check("dismount_p2_DownA_dismounts", at ~= nil and rd(0x160E + d.lx) == 0,
    string.format("at=%s 160E_l=%d", tostring(at), rd(0x160E + d.lx)))
  if at then p2_work = "Down+A" end
  check("dismount_p2_DownA_p1_stays_riding", rd(0x187A) ~= 0 and rd(0xC2 + d.p1) ~= 0,
    string.format("187A=%02X C2_p1=%02X", rd(0x187A), rd(0xC2 + d.p1)))
  check("dismount_p2_DownA_yoshi_free_on_screen",
    yoshi_free(d.p2, d.lx) and rd(0xC2 + d.p2) == 0 and x16(d.p2) > 0,
    string.format("status=%02X C2=%02X x=%d y=%d 1588=%02X",
      rd(0x14C8 + d.p2), rd(0xC2 + d.p2), x16(d.p2), y16(d.p2), rd(0x1588 + d.p2)))
  local remounted2 = false
  for i = 1, 45 do emu.frameadvance(); if rd(0x160E + d.lx) ~= 0 then remounted2 = true; break end end
  check("dismount_p2_DownA_no_auto_remount", not remounted2, "160E_l=" .. rd(0x160E + d.lx))
  local mat2 = p2_mount(d.p2, "dismount_p2_remount")
  check("dismount_p2_remount_ok", mat2 ~= nil and rd(0x160E + d.lx) == d.p2 + 1, "at=" .. tostring(mat2))
  check("dismount_p2_remount_p1_still_riding", rd(0x187A) ~= 0, "187A=" .. rd(0x187A))
  check_oam_invariants("dis_p2DownA")
  end_check("dis_p2DownA", d)
  shot("dual_dismount_p2_remount")

  -- Both dismount simultaneously.
  d = setup_dual("p1_first", "dis_both")
  local p1key = p1_work or "A"
  local p2key = p2_work or "Down+A"
  if p2key ~= "Down+A" then p2key = "Down+A" end
  for i = 1, 7 do
    local b1 = {}
    b1[p1key] = true
    joypad.set(b1, 1)
    if p2key == "Down+A" then
      local seq = {{Down=true},{Down=true},{Down=true,A=true},{Down=true},{Down=true},{Down=true},{Down=true}}
      joypad.set(seq[i] or { Down = true }, 2)
    else
      local b2 = {}
      if i == 1 then b2[p2key] = true end
      joypad.set(b2, 2)
    end
    emu.frameadvance()
  end
  release_all(); adv(30)
  check("dismount_both_p1_free", rd(0x187A) == 0 and yoshi_free(d.p1, d.lx) and rd(0xC2 + d.p1) == 0,
    string.format("187A=%02X status=%02X C2=%02X 160E_l=%d", rd(0x187A), rd(0x14C8 + d.p1), rd(0xC2 + d.p1), rd(0x160E + d.lx)))
  check("dismount_both_p2_free", rd(0x160E + d.lx) == 0 and yoshi_free(d.p2, d.lx) and rd(0xC2 + d.p2) == 0,
    string.format("160E_l=%d status=%02X C2=%02X", rd(0x160E + d.lx), rd(0x14C8 + d.p2), rd(0xC2 + d.p2)))
  local auto = false
  for i = 1, 40 do
    emu.frameadvance()
    if rd(0x187A) ~= 0 or rd(0x160E + d.lx) ~= 0 then auto = true; break end
  end
  check("dismount_both_no_auto_remount", not auto,
    string.format("187A=%02X 160E_l=%d", rd(0x187A), rd(0x160E + d.lx)))
  local ma1 = p1_mount(d.p1, "dismount_both_remount_p1")
  local ma2 = p2_mount(d.p2, "dismount_both_remount_p2")
  check_mounted("dismount_both_remounted", d)
  check("dismount_p1_working_key", p1_work ~= nil, "key=" .. tostring(p1_work))
  check("dismount_p2_working_key", p2_work ~= nil, "key=" .. tostring(p2_work))
  check_oam_invariants("dis_both")
  shot("dual_dismount_both_remount")
  end_check("dis_both", d)
end

-- ===================== SCENARIO 5: dual_tongue_both =====================
local function scenario_dual_tongue_both()
  info("== SCENARIO dual_tongue_both")
  local d = setup_dual("p1_first", "tongue")
  check_mounted("tongue", d)
  face_right_both(d)
  local skip = { d.lx, d.p1, d.p2 }
  local e1 = find_free_slot_multi(skip)
  local e2 = find_free_slot_multi({ d.lx, d.p1, d.p2, e1 })
  check("tongue_enemy_slots_free", e1 ~= nil and e2 ~= nil, string.format("e1=%s e2=%s", tostring(e1), tostring(e2)))
  spawn_enemy(e1, 0x10, 0x00)
  spawn_enemy(e2, 0x10, 0x00)
  place_e(e1, d.p1, 8); place_e(e2, d.p2, 0)
  local r1 = { saw_out = false, max_len = 0, caught = false, eaten = false, cross = false }
  local r2 = { saw_out = false, max_len = 0, caught = false, eaten = false, cross = false }
  local oam_max = 0
  joypad.set({ Y = true }, 1); joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 1); joypad.set({}, 2)
  for i = 2, 60 do
    if not r1.caught then place_e(e1, d.p1, 8) end
    if not r2.caught then place_e(e2, d.p2, 0) end
    emu.frameadvance()
    local st1, len1 = rd(0x1594 + d.p1), rd(0x151C + d.p1)
    local st2, len2 = rd(0x1594 + d.p2), rd(0x151C + d.p2)
    if st1 == 1 then r1.saw_out = true end
    if st2 == 1 then r2.saw_out = true end
    if len1 > r1.max_len then r1.max_len = len1 end
    if len2 > r2.max_len then r2.max_len = len2 end
    if rd(0x160E + d.p1) == e1 then r1.caught = true end
    if rd(0x160E + d.p2) == e2 then r2.caught = true end
    if rd(0x160E + d.p1) == e2 then r1.cross = true end
    if rd(0x160E + d.p2) == e1 then r2.cross = true end
    if r1.caught and rd(0x14C8 + e1) == 0 then r1.eaten = true end
    if r2.caught and rd(0x14C8 + e2) == 0 then r2.eaten = true end
    local n = tongue_oam_count()
    if n > oam_max then oam_max = n end
    if r1.eaten and r2.eaten then break end
  end
  check("tongue_both_extend", r1.saw_out and r2.saw_out and r1.max_len > 0 and r2.max_len > 0,
    string.format("p1_out=%s len=%02X p2_out=%s len=%02X", tostring(r1.saw_out), r1.max_len,
      tostring(r2.saw_out), r2.max_len))
  check("tongue_both_catch_own_enemy", r1.caught and r2.caught and not r1.cross and not r2.cross,
    string.format("p1_caught=%s(p1 160E=%02X e1=%d) p2_caught=%s(p2 160E=%02X e2=%d) cross1=%s cross2=%s",
      tostring(r1.caught), rd(0x160E + d.p1), e1, tostring(r2.caught), rd(0x160E + d.p2), e2,
      tostring(r1.cross), tostring(r2.cross)))
  check("tongue_both_swallow_own_enemy", r1.eaten and r2.eaten and rd(0x14C8 + e1) == 0 and rd(0x14C8 + e2) == 0,
    string.format("p1_eaten=%s st=%02X p2_eaten=%s st=%02X 1564_p1=%02X 1564_p2=%02X",
      tostring(r1.eaten), rd(0x14C8 + e1), tostring(r2.eaten), rd(0x14C8 + e2),
      rd(0x1564 + d.p1), rd(0x1564 + d.p2)))
  check("tongue_both_oam_visible", oam_max >= 2, "max_tongue_oam_tiles=" .. oam_max)
  check_mounted("tongue_after_eat", d)
  check_oam_invariants("tongue_both")
  shot("dual_tongue_both")

  -- Staggered: P1-only then P2-only.
  d = setup_dual("p1_first", "tongue_stag")
  face_right_both(d)
  local e3 = find_free_slot_multi(skip)
  spawn_enemy(e3, 0x10, 0x00); place_e(e3, d.p1, 8)
  local rr1 = tongue_catch2(d.p1, 1, e3, { max_frames = 50, yoff = 8 })
  check("tongue_p1_only_catches", rr1.caught and rr1.eaten,
    string.format("caught=%s eaten=%s", tostring(rr1.caught), tostring(rr1.eaten)))
  check("tongue_p1_only_p2_idle",
    rd(0x1594 + d.p2) == 0 and rd(0x151C + d.p2) == 0 and rd(0x160E + d.p2) ~= e3,
    string.format("p2_st=%02X len=%02X 160E_p2=%02X", rd(0x1594 + d.p2), rd(0x151C + d.p2), rd(0x160E + d.p2)))
  local e4 = find_free_slot_multi({ d.lx, d.p1, d.p2 })
  spawn_enemy(e4, 0x10, 0x00); place_e(e4, d.p2, 0)
  local rr2 = tongue_catch2(d.p2, 2, e4, { max_frames = 50, yoff = 0 })
  check("tongue_p2_only_catches", rr2.caught and rr2.eaten,
    string.format("caught=%s eaten=%s", tostring(rr2.caught), tostring(rr2.eaten)))
  check("tongue_p2_only_p1_idle",
    rd(0x1594 + d.p1) == 0 and rd(0x151C + d.p1) == 0 and rd(0x160E + d.p1) ~= e4,
    string.format("p1_st=%02X len=%02X 160E_p1=%02X", rd(0x1594 + d.p1), rd(0x151C + d.p1), rd(0x160E + d.p1)))
  check_mounted("tongue_stag_riding", d)
  check_oam_invariants("tongue_stag")
  shot("dual_tongue_staggered")

  -- Both hold shells and spit simultaneously.
  d = setup_dual("p1_first", "tongue_spit")
  face_right_both(d)
  local s1 = find_free_slot_multi(skip)
  local s2 = find_free_slot_multi({ d.lx, d.p1, d.p2, s1 })
  spawn_enemy(s1, 0x04, 0x02); place_e(s1, d.p1, 8)
  spawn_enemy(s2, 0x04, 0x02); place_e(s2, d.p2, 0)
  joypad.set({ Y = true }, 1); joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 1); joypad.set({}, 2)
  local c1, c2, h1, h2 = false, false, false, false
  for i = 2, 55 do
    if not c1 then place_e(s1, d.p1, 8) end
    if not c2 then place_e(s2, d.p2, 0) end
    emu.frameadvance()
    if rd(0x160E + d.p1) == s1 then c1 = true end
    if rd(0x160E + d.p2) == s2 then c2 = true end
    if rd(0x1594 + d.p1) == 0 and rd(0x160E + d.p1) == s1 and rd(0x18AC) ~= 0 then h1 = true end
    if rd(0x1594 + d.p2) == 0 and rd(0x160E + d.p2) == s2 and p2rd(0x18AC) ~= 0 then h2 = true end
    if h1 and h2 then break end
    if i > 30 and (h1 or h2) then break end
  end
  check("spit_both_caught", c1 and c2,
    string.format("c1=%s 160E_p1=%02X s1=%d c2=%s 160E_p2=%02X s2=%d 18AC=%02X",
      tostring(c1), rd(0x160E + d.p1), s1, tostring(c2), rd(0x160E + d.p2), s2, rd(0x18AC)))
  check("spit_both_held", h1 and h2,
    string.format("h1=%s h2=%s 18AC=%02X 18AC_p2=%02X 1594_p1=%02X 1594_p2=%02X",
      tostring(h1), tostring(h2), rd(0x18AC), p2rd(0x18AC), rd(0x1594 + d.p1), rd(0x1594 + d.p2)))
  -- Press Y both to spit.
  joypad.set({ Y = true }, 1); joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 1); joypad.set({}, 2)
  local st1, st2, sp1, sp2, state3_1, state3_2 = nil, nil, nil, nil, false, false
  for i = 1, 12 do
    emu.frameadvance()
    if rd(0x1594 + d.p1) == 3 then state3_1 = true end
    if rd(0x1594 + d.p2) == 3 then state3_2 = true end
    if rd(0x160E + d.p1) ~= s1 and st1 == nil then st1 = rd(0x14C8 + s1); sp1 = s8(0xB6 + s1) end
    if rd(0x160E + d.p2) ~= s2 and st2 == nil then st2 = rd(0x14C8 + s2); sp2 = s8(0xB6 + s2) end
  end
  check("spit_p1_released", st1 == 0x09 or st1 == 0x0A,
    string.format("status=%s speed=%s 1594=%02X 160E_p1=%02X 18AC=%02X",
      tostring(st1), tostring(sp1), rd(0x1594 + d.p1), rd(0x160E + d.p1), rd(0x18AC)))
  check("spit_p2_released", st2 == 0x09 or st2 == 0x0A,
    string.format("status=%s speed=%s 1594=%02X 160E_p2=%02X 18AC=%02X",
      tostring(st2), tostring(sp2), rd(0x1594 + d.p2), rd(0x160E + d.p2), rd(0x18AC)))
  check("spit_both_state3_or_released", state3_1 or st1 ~= nil, "p1_state3=" .. tostring(state3_1))
  check("spit_both_state3_p2", state3_2 or st2 ~= nil, "p2_state3=" .. tostring(state3_2))
  check_mounted("tongue_spit_riding", d)
  check_oam_invariants("tongue_spit")
  shot("dual_tongue_spit")
  end_check("tongue", d)
end

-- ===================== SCENARIO 5b: dual_free_yoshi_shared =====================
local function scenario_dual_free_yoshi_shared()
  info("== SCENARIO dual_free_yoshi_shared")
  local d = setup_dual("p1_first", "free_shared")
  check_mounted("free_shared", d)
  local fs = find_free_slot_multi({ d.lx, d.p1, d.p2 })
  check("free_shared_slot_free", fs ~= nil, "slot=" .. tostring(fs))
  if not fs then return end
  clone_yoshi(d.p1, fs, x16(d.p1) + 70, y16(d.p1))
  wr(0x14C8 + fs, 8); wr(0x9E + fs, 0x35); wr(0xC2 + fs, 0); wr(0x160E + fs, 0xFF)
  wr(0x154C + fs, 0); wr(0x1540 + fs, 0); wr(0x1594 + fs, 0); wr(0x151C + fs, 0)
  adv(8)
  check("free_shared_present",
    rd(0x14C8 + fs) == 8 and rd(0x9E + fs) == 0x35 and rd(0xC2 + fs) == 0,
    string.format("slot%d=%02X/%02X C2=%02X 18E2=%02X 18DF=%02X", fs,
      rd(0x9E + fs), rd(0x14C8 + fs), rd(0xC2 + fs), rd(0x18E2), rd(0x18DF)))
  check("free_shared_p1_vanilla_slot_kept", rd(0x18E2) == d.p1 + 1,
    string.format("18E2=%02X p1+1=%02X 18DF=%02X", rd(0x18E2), d.p1 + 1, rd(0x18DF)))
  face_right_both(d)
  -- P2 tongue while P1 and a third free Yoshi are active.
  local e1 = find_free_slot_multi({ d.lx, d.p1, d.p2, fs })
  check("free_shared_p2_enemy_slot", e1 ~= nil, "slot=" .. tostring(e1))
  if e1 then
    spawn_enemy(e1, 0x10, 0x00); place_e(e1, d.p2, 0)
    local r = tongue_catch2(d.p2, 2, e1, { max_frames = 55, yoff = 0 })
    check("free_shared_p2_tongue", r.caught and r.eaten,
      string.format("caught=%s eaten=%s 18AE=%02X 18AC=%02X 14A3=%02X 9D=%02X",
        tostring(r.caught), tostring(r.eaten), rd(0x18AE), rd(0x18AC), rd(0x14A3), rd(0x9D)))
    wr(0x14C8 + e1, 0)
  end
  check("free_shared_still_ok_after_p2",
    rd(0x18E2) == d.p1 + 1 and rd(0x14C8 + fs) == 8 and rd(0xC2 + fs) == 0,
    string.format("18E2=%02X free=%02X/%02X C2=%02X", rd(0x18E2), rd(0x9E + fs), rd(0x14C8 + fs), rd(0xC2 + fs)))
  -- P1 tongue while P2 and the free Yoshi are active.
  local e2 = find_free_slot_multi({ d.lx, d.p1, d.p2, fs })
  check("free_shared_p1_enemy_slot", e2 ~= nil, "slot=" .. tostring(e2))
  if e2 then
    spawn_enemy(e2, 0x10, 0x00); place_e(e2, d.p1, 8)
    local r = tongue_catch2(d.p1, 1, e2, { max_frames = 55, yoff = 8 })
    check("free_shared_p1_tongue", r.caught and r.eaten,
      string.format("caught=%s eaten=%s 18AE=%02X 18AC=%02X 14A3=%02X 9D=%02X",
        tostring(r.caught), tostring(r.eaten), rd(0x18AE), rd(0x18AC), rd(0x14A3), rd(0x9D)))
    wr(0x14C8 + e2, 0)
  end
  check("free_shared_still_ok_after_p1",
    rd(0x18E2) == d.p1 + 1 and rd(0x14C8 + fs) == 8 and rd(0xC2 + fs) == 0,
    string.format("18E2=%02X free=%02X/%02X C2=%02X", rd(0x18E2), rd(0x9E + fs), rd(0x14C8 + fs), rd(0xC2 + fs)))
  check_mounted("free_shared_end", d)
  wr(0x14C8 + fs, 0)
  adv(2)
  check_oam_invariants("free_shared")
  shot("dual_free_yoshi_shared")
  end_check("free_shared", d)
end

-- ===================== SCENARIO 6: dual_berries_egg =====================
local function feed_berries(fy, ctrl, exclude, tag)
  for pass = 1, 2 do
    local es = find_free_slot_multi(exclude)
    if es then
      spawn_enemy(es, 0x10, 0x00)
      local r = tongue_catch2(fy, ctrl, es, { berry = true, max_frames = 45, yoff = (ctrl == 1) and 8 or 0 })
      local rd5 = (ctrl == 2) and p2rd(0x18D5) or rd(0x18D5)
      local rd6 = (ctrl == 2) and p2rd(0x18D6) or rd(0x18D6)
      local rda = (ctrl == 2) and p2rd(0x18DA) or rd(0x18DA)
      local rde = (ctrl == 2) and p2rd(0x18DE) or rd(0x18DE)
      check(tag .. "_berry" .. pass .. "_eaten", r.eaten and rd(0x14C8 + es) == 0,
        string.format("eaten=%s status=%02X 18D5=%02X 18D6=%02X 18DA=%02X 18DE=%02X 9D=%02X",
          tostring(r.eaten), rd(0x14C8 + es), rd5, rd6, rda, rde, rd(0x9D)))
      wr(0x14C8 + es, 0)
    else
      check(tag .. "_berry" .. pass .. "_slot_free", false, "no free slot")
    end
  end
end
local function wait_egg_near(tag, ys, max_frames)
  local egg = nil
  local freeze = false
  for i = 1, max_frames or 60 do
    emu.frameadvance()
    if rd(0x9D) ~= 0 then freeze = true end
    local eggs = count_eggs()
    for _, s in ipairs(eggs) do
      if math.abs(x16(s) - x16(ys)) <= 32 then egg = s; break end
    end
    if egg then break end
  end
  return egg, freeze
end

local function scenario_dual_berries_egg()
  info("== SCENARIO dual_berries_egg")
  local d = setup_dual("p1_first", "berry")
  check_mounted("berry", d)
  face_right_both(d)
  local skip = { d.lx, d.p1, d.p2 }
  -- Sequential: P1 eats two pink berries -> own egg near P1 Yoshi.
  feed_berries(d.p1, 1, skip, "brry_seq_p1")
  check("brry_seq_p1_rule", rd(0x18DA) == 0x6A and rd(0x18DE) > 0 and rd(0x18D5) == 0,
    string.format("18D5=%02X 18D6=%02X 18D4=%02X 18DA=%02X 18DE=%02X 9D=%02X",
      rd(0x18D5), rd(0x18D6), rd(0x18D4), rd(0x18DA), rd(0x18DE), rd(0x9D)))
  local egg1, fr1 = wait_egg_near("brry_seq_p1", d.p1, 60)
  check("brry_seq_p1_egg_near_p1", egg1 ~= nil,
    string.format("egg=%s p1_x=%d egg_x=%s 18DE=%02X 9D=%02X",
      tostring(egg1), x16(d.p1), egg1 and tostring(x16(egg1)) or "nil", rd(0x18DE), rd(0x9D)))
  if egg1 then
    check("brry_seq_p1_egg_151C", rd(0x151C + egg1) == 0x6A, string.format("151C=%02X", rd(0x151C + egg1)))
  end
  for _ = 1, 40 do emu.frameadvance(); if rd(0x18DE) == 0 then break end end
  -- P2 eats two pink berries -> own egg near P2 Yoshi.
  feed_berries(d.p2, 2, skip, "brry_seq_p2")
  check("brry_seq_p2_rule", p2rd(0x18DA) == 0x6A and p2rd(0x18DE) > 0 and p2rd(0x18D5) == 0,
    string.format("18D5=%02X 18D6=%02X 18D4=%02X 18DA=%02X 18DE=%02X 9D=%02X",
      p2rd(0x18D5), p2rd(0x18D6), p2rd(0x18D4), p2rd(0x18DA), p2rd(0x18DE), rd(0x9D)))
  local egg2 = nil
  for i = 1, 60 do
    emu.frameadvance()
    for _, s in ipairs(count_eggs()) do
      if s ~= egg1 and math.abs(x16(s) - x16(d.p2)) <= 32 then egg2 = s; break end
    end
    if egg2 then break end
  end
  check("brry_seq_p2_egg_near_p2", egg2 ~= nil,
    string.format("egg2=%s p2_x=%d egg1=%s 18DE=%02X 9D=%02X eggs=%s",
      tostring(egg2), x16(d.p2), tostring(egg1), rd(0x18DE), rd(0x9D),
      table.concat(count_eggs(), ",")))
  check("brry_seq_no_freeze", rd(0x9D) == 0, "9D=" .. rd(0x9D))
  check_mounted("brry_seq_riding", d)
  -- Let freshly spawned egg sprites get their first allocator base.
  adv(2)
  check_oam_invariants("brry_seq")
  shot("dual_berry_egg_sequential")

  -- Near-simultaneous: both eat a berry on the same frames.
  d = setup_dual("p1_first", "brry_sim")
  face_right_both(d)
  local e1 = find_free_slot_multi(skip)
  local e2 = find_free_slot_multi({ d.lx, d.p1, d.p2, e1 })
  bothwr(0x18D5, 1) -- one prior pink berry each; this bite completes both counts
  spawn_enemy(e1, 0x10, 0x00); spawn_enemy(e2, 0x10, 0x00)
  place_e(e1, d.p1, 8); place_e(e2, d.p2, 0)
  local c1, c2, eat1, eat2 = false, false, false, false
  joypad.set({ Y = true }, 1); joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 1); joypad.set({}, 2)
  for i = 2, 55 do
    if not c1 then place_e(e1, d.p1, 8) end
    if not c2 then place_e(e2, d.p2, 0) end
    if rd(0x14C8 + e1) ~= 0 or rd(0x14C8 + e2) ~= 0 then bothwr(0x18D6, 2) end
    emu.frameadvance()
    if rd(0x160E + d.p1) == e1 then c1 = true end
    if rd(0x160E + d.p2) == e2 then c2 = true end
    if c1 and rd(0x14C8 + e1) == 0 then eat1 = true end
    if c2 and rd(0x14C8 + e2) == 0 then eat2 = true end
    if eat1 and eat2 then break end
  end
  info(string.format("brry_sim eaten1=%s eaten2=%s 18D5=%02X 18D6=%02X 18DA=%02X 18DE=%02X 9D=%02X",
    tostring(eat1), tostring(eat2), rd(0x18D5), rd(0x18D6), rd(0x18DA), rd(0x18DE), rd(0x9D)))
  check("brry_sim_both_eaten", eat1 and eat2, string.format("eat1=%s eat2=%s", tostring(eat1), tostring(eat2)))
  local eggs, freeze = {}, false
  for i = 1, 70 do
    emu.frameadvance()
    if rd(0x9D) ~= 0 then freeze = true end
    eggs = count_eggs()
    if #eggs >= 1 and i > 35 then break end
  end
  local near1, near2 = false, false
  for _, s in ipairs(eggs) do
    if math.abs(x16(s) - x16(d.p1)) <= 32 then near1 = true end
    if math.abs(x16(s) - x16(d.p2)) <= 32 then near2 = true end
  end
  check("brry_sim_eggs_spawned", #eggs >= 1, string.format("eggs=%d slots=%s 18DA=%02X 18DE=%02X",
    #eggs, table.concat(eggs, ","), rd(0x18DA), rd(0x18DE)))
  check("brry_sim_each_own_egg", #eggs >= 2 and near1 and near2,
    string.format("eggs=%d near_p1=%s near_p2=%s p1_x=%d p2_x=%d 18DA=%02X 18DE=%02X",
      #eggs, tostring(near1), tostring(near2), x16(d.p1), x16(d.p2), rd(0x18DA), rd(0x18DE)))
  check("brry_sim_no_freeze", not freeze and rd(0x9D) == 0,
    string.format("freeze=%s 9D=%02X", tostring(freeze), rd(0x9D)))
  check_mounted("brry_sim_riding", d)
  adv(2)
  check_oam_invariants("brry_sim")
  shot("dual_berry_egg_simultaneous")
  end_check("berry", d)
end

-- ===================== SCENARIO 7: dual_shell_abilities =====================
local function shell_feed(fy, ctrl, attr, do_spit)
  for _ = 1, 4 do joypad.set({ Right = true }, 1); joypad.set({ Right = true }, 2); emu.frameadvance() end
  release_all(); adv(2)
  local lx = rd(0x0F65)
  local es = find_free_slot_multi({ lx, YA, YB })
  if not es then return nil end
  spawn_enemy(es, 0x04, attr)
  wr(0x1686 + es, attr | 0x02)
  wr(0x15F6 + es, attr)
  local o = { held = false, eaten = false, caught = false, st3 = false,
    m141E = 0, m1410 = 0, m18E7 = 0, m15DC = 0, m14AA = 0, fire = 0 }
  local function sread(addr)
    if ctrl == 2 then return p2rd(addr) end
    return rd(addr)
  end
  local function sample()
    local a = sread(0x141E); if a > o.m141E then o.m141E = a end
    a = sread(0x1410); if a > o.m1410 then o.m1410 = a end
    a = sread(0x18E7); if a > o.m18E7 then o.m18E7 = a end
    a = rd(0x15DC + fy); if a > o.m15DC then o.m15DC = a end
    a = sread(0x14AA); if a > o.m14AA then o.m14AA = a end
    if rd(0x1594 + fy) == 3 then o.st3 = true end
    local f = 0
    for i = 0, 11 do if rd(0x170B + i) == 0x11 then f = f + 1 end end
    if f > o.fire then o.fire = f end
  end
  joypad.set({ Y = true }, ctrl); emu.frameadvance(); joypad.set({}, ctrl)
  for i = 2, 55 do
    if rd(0x160E + fy) == es then o.caught = true end
    if not o.caught then place_e(es, fy, (ctrl == 1) and 8 or 0) end
    emu.frameadvance(); sample()
    if rd(0x160E + fy) == es then o.caught = true end
    if rd(0x1594 + fy) == 0 and rd(0x160E + fy) == es and sread(0x18AC) ~= 0 then o.held = true; break end
    if rd(0x14C8 + es) == 0 then o.eaten = true; break end
  end
  if o.held and do_spit then
    joypad.set({ Y = true }, ctrl); emu.frameadvance(); joypad.set({}, ctrl)
    for i = 1, 16 do emu.frameadvance(); sample() end
  elseif o.eaten then
    for i = 1, 10 do emu.frameadvance(); sample() end
  end
  wr(0x14C8 + es, 0)
  o.es = es
  return o
end
local function obs_str(o)
  return string.format("caught=%s held=%s eaten=%s 141E=%02X 1410=%02X 18E7=%02X 15DC=%02X 14AA=%02X fire=%d st3=%s",
    tostring(o.caught), tostring(o.held), tostring(o.eaten), o.m141E, o.m1410, o.m18E7,
    o.m15DC, o.m14AA, o.fire, tostring(o.st3))
end

local function scenario_dual_shell_abilities()
  info("== SCENARIO dual_shell_abilities")
  local attrs = { 0x02, 0x04, 0x06, 0x08 }
  local first_p1 = nil
  for _, attr in ipairs(attrs) do
    local tag = string.format("shell_attr%02X", attr)
    local d1 = setup_dual("p1_first", tag .. "_p1")
    local o1 = shell_feed(d1.p1, 1, attr, true)
    check(tag .. "_p1_fired", o1 ~= nil and o1.caught and (o1.held or o1.eaten),
      o1 and obs_str(o1) or "nil")
    check(tag .. "_p1_leaves_p2_riding", rd(0x160E + d1.lx) == d1.p2 + 1,
      string.format("160E_l=%d", rd(0x160E + d1.lx)))
    check_oam_invariants(tag .. "_p1")
    local d2 = setup_dual("p1_first", tag .. "_p2")
    local o2 = shell_feed(d2.p2, 2, attr, true)
    check(tag .. "_p2_fired", o2 ~= nil and o2.caught and (o2.held or o2.eaten),
      o2 and obs_str(o2) or "nil")
    check(tag .. "_p2_leaves_p1_riding", rd(0x187A) ~= 0,
      string.format("187A=%02X", rd(0x187A)))
    check_oam_invariants(tag .. "_p2")
    if o1 and o2 then
      local s1 = string.format("%02X/%02X/%02X/%02X/%02X/%d/%s", o1.m141E, o1.m1410, o1.m18E7,
        o1.m15DC, o1.m14AA, o1.fire, tostring(o1.st3))
      local s2 = string.format("%02X/%02X/%02X/%02X/%02X/%d/%s", o2.m141E, o2.m1410, o2.m18E7,
        o2.m15DC, o2.m14AA, o2.fire, tostring(o2.st3))
      check(tag .. "_p1_p2_parity", s1 == s2, string.format("p1=%s p2=%s", s1, s2))
      info(string.format("%s p1[%s] p2[%s]", tag, obs_str(o1), obs_str(o2)))
      if o1.fire > 0 or o1.m141E ~= 0 or o1.m14AA ~= 0 then
        if first_p1 == nil then first_p1 = attr end
      end
    end
    end_check(tag, d1)
    end_check(tag .. "_p2", d2)
  end
  info("shell first_p1_effect_attr=" .. tostring(first_p1))

  -- Simultaneous shell feed (same attr 0x08) to check cross-overwrite.
  local d = setup_dual("p1_first", "shell_sim")
  face_right_both(d)
  local e1 = find_free_slot_multi({ d.lx, d.p1, d.p2 })
  local e2 = find_free_slot_multi({ d.lx, d.p1, d.p2, e1 })
  spawn_enemy(e1, 0x04, 0x08); spawn_enemy(e2, 0x04, 0x08)
  wr(0x1686 + e1, 0x0A); wr(0x1686 + e2, 0x0A)
  wr(0x15F6 + e1, 0x08); wr(0x15F6 + e2, 0x08)
  place_e(e1, d.p1, 8); place_e(e2, d.p2, 0)
  local c1, c2, h1, h2 = false, false, false, false
  joypad.set({ Y = true }, 1); joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 1); joypad.set({}, 2)
  local sim_141E, sim_fire = 0, 0
  for i = 2, 55 do
    if not c1 then place_e(e1, d.p1, 8) end
    if not c2 then place_e(e2, d.p2, 0) end
    emu.frameadvance()
    if rd(0x141E) > sim_141E then sim_141E = rd(0x141E) end
    if p2rd(0x141E) > sim_141E then sim_141E = p2rd(0x141E) end
    local f = 0
    for k = 0, 11 do if rd(0x170B + k) == 0x11 then f = f + 1 end end
    if f > sim_fire then sim_fire = f end
    if rd(0x160E + d.p1) == e1 then c1 = true end
    if rd(0x160E + d.p2) == e2 then c2 = true end
    if rd(0x1594 + d.p1) == 0 and rd(0x160E + d.p1) == e1 and rd(0x18AC) ~= 0 then h1 = true end
    if rd(0x1594 + d.p2) == 0 and rd(0x160E + d.p2) == e2 and p2rd(0x18AC) ~= 0 then h2 = true end
    if h1 and h2 then break end
    if i > 30 and (h1 or h2) then break end
  end
  check("shell_sim_both_caught", c1 and c2,
    string.format("c1=%s c2=%s h1=%s h2=%s 18AC=%02X", tostring(c1), tostring(c2), tostring(h1), tostring(h2), rd(0x18AC)))
  check("shell_sim_both_held", h1 and h2,
    string.format("h1=%s h2=%s 18AC=%02X 18AC_p2=%02X 1594_p1=%02X 1594_p2=%02X",
      tostring(h1), tostring(h2), rd(0x18AC), p2rd(0x18AC), rd(0x1594 + d.p1), rd(0x1594 + d.p2)))
  if c1 or c2 then
    joypad.set({ Y = true }, 1); joypad.set({ Y = true }, 2)
    emu.frameadvance()
    joypad.set({}, 1); joypad.set({}, 2)
    for i = 1, 16 do
      emu.frameadvance()
      if rd(0x141E) > sim_141E then sim_141E = rd(0x141E) end
      if p2rd(0x141E) > sim_141E then sim_141E = p2rd(0x141E) end
      local f = 0
      for k = 0, 11 do if rd(0x170B + k) == 0x11 then f = f + 1 end end
      if f > sim_fire then sim_fire = f end
    end
  end
  info(string.format("shell_sim max141E=%02X maxfire=%d 1410=%02X 18E7=%02X 15DC_p1=%02X 15DC_p2=%02X 14AA=%02X",
    sim_141E, sim_fire, rd(0x1410), rd(0x18E7), rd(0x15DC + d.p1), rd(0x15DC + d.p2), rd(0x14AA)))
  check("shell_sim_fire_some", sim_fire > 0 or sim_141E ~= 0,
    string.format("maxfire=%d max141E=%02X", sim_fire, sim_141E))
  check_mounted("shell_sim_riding", d)
  check_oam_invariants("shell_sim")
  shot("dual_shell_simultaneous")
  wr(0x14C8 + e1, 0); wr(0x14C8 + e2, 0)
  end_check("shell_sim", d)
end

-- ===================== SCENARIO 8: dual_damage_death =====================
local function spawn_spiny_at(slot, x, y)
  spawn_enemy(slot, 0x13, 0x00)
  set_pos(slot, x, y)
end

local function scenario_dual_damage_death()
  info("== SCENARIO dual_damage_death")
  local skip = { rd(0x0F65), YA, YB }
  -- Hurt P1 only.
  local d = setup_dual("p1_first", "hurt_p1")
  face_right_both(d)
  local sp = find_free_slot_multi(skip)
  spawn_spiny_at(sp, p1x(), p1y() + 16)
  adv(6)
  wr(0x14C8 + sp, 0)
  check("hurt_p1_mario_drops", rd(0x187A) == 0 and rd(0xC2 + d.p1) == 0,
    string.format("187A=%02X C2_p1=%02X AA_p1y=%d 1540_p1=%02X", rd(0x187A), rd(0xC2 + d.p1),
      s8(0xAA + d.p1), rd(0x1540 + d.p1)))
  check("hurt_p1_p2_stays_riding", rd(0x160E + d.lx) == d.p2 + 1 and rd(0xC2 + d.p2) == 0,
    string.format("160E_l=%d p2=%d", rd(0x160E + d.lx), d.p2))
  local launch1 = s8(0xAA + d.p1) < 0
  local land1 = nil
  for i = 1, 180 do
    emu.frameadvance()
    if (rd(0x1588 + d.p1) & 4) ~= 0 then land1 = i; break end
  end
  check("hurt_p1_yoshi_free_lands", land1 ~= nil and yoshi_free(d.p1, d.lx),
    string.format("launch=%s land=%s status=%02X C2=%02X x=%d y=%d",
      tostring(launch1), tostring(land1), rd(0x14C8 + d.p1), rd(0xC2 + d.p1), x16(d.p1), y16(d.p1)))
  local m1 = p1_mount(d.p1, "hurt_p1_remount")
  check("hurt_p1_remount", m1 ~= nil and rd(0x187A) ~= 0, "at=" .. tostring(m1))
  check("hurt_p1_p2_still_riding_after_remount", rd(0x160E + d.lx) == d.p2 + 1,
    string.format("160E_l=%d", rd(0x160E + d.lx)))
  check_oam_invariants("hurt_p1")
  end_check("hurt_p1", d)
  shot("dual_hurt_p1")

  -- Hurt P2 only.
  d = setup_dual("p1_first", "hurt_p2")
  face_right_both(d)
  sp = find_free_slot_multi(skip)
  spawn_spiny_at(sp, x16(d.lx), y16(d.lx))
  adv(6)
  wr(0x14C8 + sp, 0)
  check("hurt_p2_luigi_drops", rd(0x160E + d.lx) == 0,
    string.format("160E_l=%d AA_l=%d 1540_l=%02X", rd(0x160E + d.lx), s8(0xAA + d.lx), rd(0x1540 + d.lx)))
  check("hurt_p2_p1_stays_riding", rd(0x187A) ~= 0 and rd(0xC2 + d.p1) ~= 0,
    string.format("187A=%02X C2_p1=%02X", rd(0x187A), rd(0xC2 + d.p1)))
  local launch2 = s8(0xAA + d.p2) < 0
  local land2 = nil
  for i = 1, 180 do
    emu.frameadvance()
    if (rd(0x1588 + d.p2) & 4) ~= 0 then land2 = i; break end
  end
  check("hurt_p2_yoshi_free_lands", land2 ~= nil and yoshi_free(d.p2, d.lx),
    string.format("launch=%s land=%s status=%02X C2=%02X x=%d y=%d",
      tostring(launch2), tostring(land2), rd(0x14C8 + d.p2), rd(0xC2 + d.p2), x16(d.p2), y16(d.p2)))
  local m2 = p2_mount(d.p2, "hurt_p2_remount")
  check("hurt_p2_remount", m2 ~= nil and rd(0x160E + d.lx) == d.p2 + 1, "at=" .. tostring(m2))
  check("hurt_p2_p1_still_riding_after_remount", rd(0x187A) ~= 0, "187A=" .. rd(0x187A))
  check_oam_invariants("hurt_p2")
  end_check("hurt_p2", d)
  shot("dual_hurt_p2")

  -- Kill P1 only (fall off bottom).
  d = setup_dual("p1_first", "kill_p1")
  local lives4, lives5 = rd(0x0DB4), rd(0x0DB5)
  set_p1(p1x(), 0x0200)
  adv(40)
  check("kill_p1_p2_stays_riding", rd(0x160E + d.lx) == d.p2 + 1 and rd(0xC2 + d.p2) == 0,
    string.format("160E_l=%d mode=%02X", rd(0x160E + d.lx), rd(0x0100)))
  check("kill_p1_yoshi_released", yoshi_free(d.p1, d.lx) and rd(0xC2 + d.p1) == 0,
    string.format("status=%02X C2=%02X 187A=%02X", rd(0x14C8 + d.p1), rd(0xC2 + d.p1), rd(0x187A)))
  check("kill_p1_lives", ((lives5 - rd(0x0DB5)) & 0xFF) == 1 or ((lives4 - rd(0x0DB4)) & 0xFF) == 1,
    string.format("lives=%02X/%02X->%02X/%02X", lives4, lives5, rd(0x0DB4), rd(0x0DB5)))
  check_oam_invariants("kill_p1")
  end_check("kill_p1", d)
  shot("dual_kill_p1")

  -- Kill P2 only.
  d = setup_dual("p1_first", "kill_p2")
  lives4, lives5 = rd(0x0DB4), rd(0x0DB5)
  set_pos(d.lx, x16(d.lx), 0x0200)
  adv(40)
  check("kill_p2_p1_stays_riding", rd(0x187A) ~= 0 and rd(0xC2 + d.p1) ~= 0,
    string.format("187A=%02X C2_p1=%02X mode=%02X", rd(0x187A), rd(0xC2 + d.p1), rd(0x0100)))
  check("kill_p2_yoshi_released", yoshi_free(d.p2, d.lx) and rd(0xC2 + d.p2) == 0 and rd(0x160E + d.lx) == 0,
    string.format("status=%02X C2=%02X 160E_l=%d", rd(0x14C8 + d.p2), rd(0xC2 + d.p2), rd(0x160E + d.lx)))
  check("kill_p2_lives", ((lives5 - rd(0x0DB5)) & 0xFF) == 1 or ((lives4 - rd(0x0DB4)) & 0xFF) == 1,
    string.format("lives=%02X/%02X->%02X/%02X", lives4, lives5, rd(0x0DB4), rd(0x0DB5)))
  check_oam_invariants("kill_p2")
  end_check("kill_p2", d)
  shot("dual_kill_p2")
end

-- ===================== SCENARIO 9: dual_baby_bounce =====================
local function scenario_dual_baby_bounce()
  info("== SCENARIO dual_baby_bounce")
  local d = setup_dual("p1_first", "bounce")
  check_mounted("bounce", d)
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  -- DisMount P2 (Down+A) so Luigi is on foot, P1 stays riding.
  local p2at = p2_dis("Down+A")
  check("bounce_p2_dismount", p2at ~= nil and rd(0x160E + d.lx) == 0, "at=" .. tostring(p2at))
  adv(30); release_all()
  if (rd(0x1588 + d.lx) & 4) == 0 then wait_grounded(d.lx, 120) end
  local bs = find_free_slot_multi({ d.lx, d.p1, d.p2 })
  check("bounce_baby_slot_free", bs ~= nil, "slot=" .. tostring(bs))
  if bs then
    spawn_enemy(bs, 0x2D, 0x00)
    local gx, gy = x16(d.lx), y16(d.lx)
    set_pos(bs, gx, gy)
    set_pos(d.lx, gx, gy - 24)
    wr(0xAA + d.lx, 0x20); wr(0xB6 + d.lx, 0); wr(0x1588 + d.lx, 0)
    local pre_aa = s8(0xAA + d.lx)
    local bounce_frame, bounce_aa, min_aa = nil, nil, pre_aa
    local baby_ok = true
    for i = 1, 80 do
      emu.frameadvance()
      local aa = s8(0xAA + d.lx)
      if aa < min_aa then min_aa = aa end
      if bounce_frame == nil and aa < 0 then bounce_frame = i; bounce_aa = aa end
      if rd(0x14C8 + bs) ~= 8 or rd(0x9E + bs) ~= 0x2D then baby_ok = false end
      if bounce_frame and i >= bounce_frame + 4 then break end
    end
    check("bounce_on_foot_p2_triggered", bounce_frame ~= nil and bounce_aa < 0,
      string.format("frame=%s pre_AA=%d bounce_AA=%s min_AA=%d", tostring(bounce_frame), pre_aa,
        tostring(bounce_aa), min_aa))
    check("bounce_on_foot_p2_baby_survives", baby_ok and rd(0x14C8 + bs) == 8,
      string.format("id=%02X status=%02X", rd(0x9E + bs), rd(0x14C8 + bs)))
    check("bounce_p1_still_riding", rd(0x187A) ~= 0 and rd(0xC2 + d.p1) ~= 0,
      string.format("187A=%02X", rd(0x187A)))
    check("bounce_no_damage",
      rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5 and rd(0x0F63) == f63
        and rd(0x1540 + d.lx) == 0 and rd(0x14C8 + d.lx) == 8,
      string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X 1540_l=%02X",
        rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63), rd(0x1540 + d.lx)))
    -- Riding bounce: drop P2 (now remounted) onto the baby if practical.
    local mat = p2_mount(d.p2, "bounce_remount_p2")
    check("bounce_p2_remount", mat ~= nil and rd(0x160E + d.lx) == d.p2 + 1, "at=" .. tostring(mat))
    adv(10)
    wr(0x14C8 + bs, 0)
  end
  check_oam_invariants("bounce")
  check_mounted("bounce_end_riding", d)
  shot("dual_baby_bounce")
  end_check("bounce", d)
end

-- ===================== SCENARIO 10: dual_oam_render_scan =====================
local function scenario_dual_oam_render_scan()
  info("== SCENARIO dual_oam_render_scan")
  local d = setup_dual("p1_first", "oam")
  check_mounted("oam", d)
  -- Busy sprites/enemies around both Yoshis.
  local used = { d.lx, d.p1, d.p2 }
  local busy = {}
  for k = 1, 4 do
    local s = find_free_slot_multi(used)
    if s then
      used[#used + 1] = s
      busy[#busy + 1] = s
      spawn_enemy(s, (k % 2 == 0) and 0x04 or 0x10, 0x00)
      set_pos(s, 860 + 40 * k, 300)
    end
  end
  local scan_fail, first_detail, n_yoshis_seen = 0, nil, 0
  local base_changes = 0
  local first_b1, first_b2 = nil, nil
  for i = 1, 20 do
    if i % 5 == 1 then
      joypad.set({ Right = true }, 1); joypad.set({ Right = true }, 2)
    else
      joypad.set({}, 1); joypad.set({}, 2)
    end
    emu.frameadvance()
    local fails, n_active, n_yoshis = eval_oam_invariants()
    if n_yoshis >= 2 then n_yoshis_seen = n_yoshis_seen + 1 end
    local cb1, cb2 = rd(0x15EA + d.p1), rd(0x15EA + d.p2)
    if first_b1 == nil then first_b1, first_b2 = cb1, cb2
    elseif cb1 ~= first_b1 or cb2 ~= first_b2 then base_changes = base_changes + 1 end
    if #fails > 0 then
      scan_fail = scan_fail + 1
      if not first_detail then
        first_detail = string.format("frame=%d active=%d yoshis=%d %s", i, n_active, n_yoshis, table.concat(fails, ";"))
      end
    end
  end
  release_all()
  check("oam_scan_no_invariant_fails", scan_fail == 0,
    first_detail or string.format("frames=20 yoshis_seen_frames=%d", n_yoshis_seen))
  local b1, b2 = rd(0x15EA + d.p1), rd(0x15EA + d.p2)
  check("oam_scan_both_yoshis_counted", n_yoshis_seen >= 15, "frames_with_2_yoshis=" .. n_yoshis_seen)
  check("oam_scan_bases_distinct_pairs",
    b1 ~= b2 and (b1 + 4) ~= b2 and (b2 + 4) ~= b1 and b1 % 4 == 0 and b2 % 4 == 0,
    string.format("p1_base=%02X p2_base=%02X pairs=%02X+4,%02X+4", b1, b2, b1, b2))
  check("oam_scan_bases_stable", base_changes == 0,
    string.format("base_changes=%d first=%02X/%02X", base_changes, first_b1 or 0, first_b2 or 0))
  -- P1 Yoshi is drawn by vanilla player code with dynamic tiles at fixed base
  -- $50/$54; P2 Yoshi is drawn by YoshiDraw as fixed tiles 0x24/0x26. Scan the
  -- live sprite OAM buffer for visible pairs and verify they match $15EA.
  local function scan_visible_pair(t1, t2)
    for b = 0, 0xFC, 4 do
      local x0, y0, a0 = rd(0x300 + b), rd(0x301 + b), rd(0x303 + b)
      local x1, y1, a1 = rd(0x304 + b), rd(0x305 + b), rd(0x307 + b)
      if y0 < 0xE0 and y1 < 0xE0 and rd(0x302 + b) == t1 and rd(0x306 + b) == t2 then
        return b, x0, y0, a0, x1, y1, a1
      end
    end
  end
  local p2base, p2x0, p2y0, p2a0, p2x1, p2y1, p2a1 = scan_visible_pair(0x24, 0x26)
  local p1base, p1x0, p1y0, p1a0, p1x1, p1y1, p1a1 = nil, nil, nil, nil, nil, nil, nil
  for _, pair in ipairs({ {0x06,0x08}, {0x00,0x02}, {0x0A,0x0C}, {0x0C,0x0E},
                          {0xA0,0xC6}, {0xA2,0xC8}, {0x20,0x22}, {0x40,0x42} }) do
    local b, x0, y0, a0, x1, y1, a1 = scan_visible_pair(pair[1], pair[2])
    if b then p1base, p1x0, p1y0, p1a0, p1x1, p1y1, p1a1 = b, x0, y0, a0, x1, y1, a1; break end
  end
  check("oam_scan_p1_tiles_dynamic", p1base ~= nil,
    string.format("base=%s x=%s/%s y=%s/%s attr=%s/%s", tostring(p1base), tostring(p1x0), tostring(p1x1),
      tostring(p1y0), tostring(p1y1), tostring(p1a0), tostring(p1a1)))
  check("oam_scan_p2_tiles_dynamic", p2base ~= nil,
    string.format("base=%s x=%s/%s y=%s/%s attr=%s/%s", tostring(p2base), tostring(p2x0), tostring(p2x1),
      tostring(p2y0), tostring(p2y1), tostring(p2a0), tostring(p2a1)))
  check("oam_scan_p1_p2_screen_x_distinct", p1base ~= nil and p2base ~= nil and p1base ~= p2base
    and (p1x0 ~= p2x0 or p1x1 ~= p2x1 or p1y0 ~= p2y0 or p1y1 ~= p2y1),
    string.format("p1@%s x=%s/%s p2@%s x=%s/%s", tostring(p1base), tostring(p1x0), tostring(p1x1),
      tostring(p2base), tostring(p2x0), tostring(p2x1)))
  check("oam_scan_visible_matches_15EA", p1base == b1 and p2base == b2,
    string.format("p1 draw=%s reg=%02X p2 draw=%s reg=%02X", tostring(p1base), b1, tostring(p2base), b2))
  info(string.format("oam_render p1[base=%s x=%s/%s y=%s/%s] p2[base=%s x=%s/%s y=%s/%s]",
    tostring(p1base), tostring(p1x0), tostring(p1x1), tostring(p1y0), tostring(p1y1),
    tostring(p2base), tostring(p2x0), tostring(p2x1), tostring(p2y0), tostring(p2y1)))
  for _, s in ipairs(busy) do wr(0x14C8 + s, 0) end
  check_mounted("oam_end_riding", d)
  check_oam_invariants("oam_end")
  shot("dual_oam_render_scan")
  end_check("oam", d)
end

local ok_main, msg_main = xpcall(function()
  local fy = boot_fresh()
  check("boot_found_yoshi", fy ~= nil, "slot=" .. tostring(fy))
  local lx = rd(0x0F65)
  check("baseline_mode_level", rd(0x0100) == 0x14, string.format("mode=%02X", rd(0x0100)))
  check("baseline_luigi_slot", lx == 7, "0F65=" .. lx)
  check("baseline_yoshi_slot", fy == 8, "slot=" .. tostring(fy))
  local ok = pcall(function() return savestate.save(fixture_path) end)
  check("fixture_saved", ok, "path=" .. fixture_path)
  info(string.format("baseline lx=%d lx_pos=%d,%d y=%d,%d active=%s",
    lx, p1x(), p1y(), x16(fy), y16(fy), active_slots_str()))
  check_oam_invariants("baseline")
  local scenarios = {
    { "dual_setup_mount", scenario_dual_setup_mount },
    { "dual_move_jump", scenario_dual_move_jump },
    { "dual_flutter", scenario_dual_flutter },
    { "dual_dismount_mount", scenario_dual_dismount_mount },
    { "dual_tongue_both", scenario_dual_tongue_both },
    { "dual_free_yoshi_shared", scenario_dual_free_yoshi_shared },
    { "dual_berries_egg", scenario_dual_berries_egg },
    { "dual_shell_abilities", scenario_dual_shell_abilities },
    { "dual_damage_death", scenario_dual_damage_death },
    { "dual_baby_bounce", scenario_dual_baby_bounce },
    { "dual_oam_render_scan", scenario_dual_oam_render_scan },
  }
  for _, sc in ipairs(scenarios) do
    info("== BEGIN " .. sc[1])
    release_all(); memory.usememorydomain("WRAM")
    local ok3, ex = xpcall(sc[2], debug.traceback)
    if not ok3 then fail_exc("scenario_" .. sc[1], ex) end
    release_all(); memory.usememorydomain("WRAM")
  end
end, debug.traceback)
if not ok_main then fail_exc("main", msg_main) end
log(string.format("SUMMARY pass=%d fail=%d", counts.pass, counts.fail))
log("DONE")
logf:close()
client.exit()
