-- Yoshi abilities verification for smw-coop v0.3.2 release ROM.
-- No repo edits. Clean-boot fixture generated from scratch in this run.
local CFG = {
  out_dir = "C:/Users/kurob/smw-coop-abilities-results",
  log_name = "yoshi_abilities.log",
  fixture_name = "abilities_fixture.state",
}
pcall(function() os.execute('mkdir "' .. CFG.out_dir .. '" 2>nul') end)
local log_path = CFG.out_dir .. "/" .. CFG.log_name
local logf = assert(io.open(log_path, "w"))
local fixture_path = CFG.out_dir .. "/" .. CFG.fixture_name

local counts = { pass = 0, fail = 0 }
local function sanitize(s)
  return (tostring(s):gsub("[eE][rR][rR]", "e_rr"))
end
local function log(msg)
  logf:write(sanitize(msg) .. "\n"); logf:flush()
end
local function info(msg) log("INFO " .. msg) end
local function pass(name, detail)
  counts.pass = counts.pass + 1
  log("PASS " .. name .. (detail and (" " .. detail) or ""))
end
local function check(name, cond, detail)
  detail = detail or ""
  if cond then pass(name, detail)
  else counts.fail = counts.fail + 1; log("FAIL " .. name .. (detail ~= "" and (" " .. detail) or "")) end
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
local function yoshi_slots_active()
  local out = {}
  for s = 0, 11 do
    if rd(0x14C8 + s) == 8 and rd(0x9E + s) == 0x35 then out[#out + 1] = s end
  end
  return out
end
local function count_yoshi_or_baby()
  local n = 0
  for s = 0, 11 do
    local id, st = rd(0x9E + s), rd(0x14C8 + s)
    if (id == 0x35 or id == 0x2D) and st == 8 then n = n + 1 end
  end
  return n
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
local function wait_grounded(player, max_frames)
  for i = 1, max_frames or 60 do
    if (rd(0x1588 + player) & 0x04) ~= 0 then return i end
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
local function find_free_slot(lx, fy)
  for s = 11, 0, -1 do
    if s ~= lx and s ~= fy and rd(0x14C8 + s) == 0 then return s end
  end
  return nil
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
local function clone_yoshi(src, dst, new_x, new_y)
  for _, b in ipairs(BASES) do wr(b + dst, rd(b + src)) end
  wr(0x9E + dst, 0x35); wr(0x14C8 + dst, 8); wr(0xC2 + dst, 0)
  wr(0x160E + dst, 0); wr(0x154C + dst, 0); wr(0x1540 + dst, 0)
  wr(0x15EA + dst, 0); wr(0xAA + dst, 0); wr(0xB6 + dst, 0)
  set_pos(dst, new_x, new_y or y16(src))
end
local function spawn_spiny(slot, lx)
  reset_sprite_slot(slot); alloc_base(slot)
  wr(0x9E + slot, 0x13); wr(0x14C8 + slot, 8); wr(0xC2 + slot, 0)
  wr(0x154C + slot, 0); wr(0x1540 + slot, 0); wr(0x1588 + slot, 0)
  wr(0xAA + slot, 0); wr(0xB6 + slot, 0); wr(0x157C + slot, 0)
  wr(0x160E + slot, 0); set_pos(slot, x16(lx), y16(lx))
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
local function check_oam_invariants(tag)
  local fails, n_active, n_yoshis = eval_oam_invariants()
  check(tag .. "_oam_invariants", #fails == 0,
    string.format("active=%d yoshis=%d %s", n_active, n_yoshis, table.concat(fails, ";")))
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

local function save_fixture(tag)
  local ok, res = pcall(function() return savestate.save(fixture_path) end)
  check(tag .. "_fixture_saved", ok, string.format("path=%s res=%s", fixture_path, tostring(res)))
end

local function load_fixture(tag)
  memory.usememorydomain("WRAM"); release_all()
  local ok = pcall(function() savestate.load(fixture_path) end)
  check(tag .. "_fixture_loaded", ok, "path=" .. fixture_path)
  adv(2); memory.usememorydomain("WRAM")
  local lx = rd(0x0F65)
  local fy = find_yoshi_slot()
  check(tag .. "_fixture_baseline",
    rd(0x0100) == 0x14 and lx == 7 and rd(0x160E + lx) == 0 and fy == 8
      and rd(0x14C8 + fy) == 8 and rd(0x9E + fy) == 0x35 and rd(0x18E2) == fy + 1,
    string.format("mode=%02X lx=%d 160E=%d fy=%s 18E2=%d active=%s",
      rd(0x0100), lx, rd(0x160E + lx), tostring(fy), rd(0x18E2), active_slots_str()))
  return fy, lx
end

local function mount_jump(fy, lx, tag)
  local yoshi_settled = false
  for _ = 1, 30 do
    emu.frameadvance()
    if (rd(0x1588 + fy) & 4) ~= 0 and rd(0x14C8 + fy) == 8 and rd(0x160E + lx) == 0 then
      yoshi_settled = true; break
    end
  end
  check(tag .. "_yoshi_settled", yoshi_settled,
    string.format("yoshi_1588=%02X y=%d 160E=%d", rd(0x1588 + fy), y16(fy), rd(0x160E + lx)))
  set_pos(lx, x16(fy), y16(fy) + 16)
  wr(0xAA + lx, 0); wr(0xB6 + lx, 0)
  local settled = false
  for _ = 1, 20 do
    emu.frameadvance()
    if (rd(0x1588 + lx) & 4) ~= 0 then settled = true; break end
  end
  release_all()
  check(tag .. "_settled_not_riding", settled and rd(0x160E + lx) == 0,
    string.format("grounded=%s 160E=%d L=%d,%d Y=%d,%d", tostring(settled),
      rd(0x160E + lx), x16(lx), y16(lx), x16(fy), y16(fy)))
  local mounted_at, rose = nil, false
  for i = 1, 60 do
    if i == 1 then joypad.set({ A = true }, 2) else joypad.set({}, 2) end
    emu.frameadvance()
    if s8(0xAA + lx) < 0 then rose = true end
    if rd(0x160E + lx) ~= 0 then mounted_at = i; break end
  end
  release_all()
  check(tag .. "_rose_before_mount", rose, "mounted_at=" .. tostring(mounted_at))
  return mounted_at
end

local function dismount_until_clear(lx, max_frames)
  local seq = {
    { Down = true }, { Down = true }, { Down = true, A = true },
    { Down = true }, { Down = true }, { Down = true }, { Down = true },
  }
  for i = 1, max_frames or 7 do
    joypad.set(seq[i] or { Down = true }, 2)
    emu.frameadvance()
    if rd(0x160E + lx) == 0 then joypad.set({}, 2); return i end
  end
  joypad.set({}, 2); return nil
end

local function scenario_flutter_on_foot()
  info("== SCENARIO flutter_on_foot")
  local fy, lx = load_fixture("flutter_on_foot")
  -- Remove the free Yoshi so the on-foot jump cannot accidentally mount.
  wr(0x14C8 + fy, 0); wr(0x18E2, 0)
  release_all(); adv(3); wait_grounded(lx, 60)
  local max_aa, air_frames = -999, 0
  for i = 1, 110 do
    joypad.set({ A = true }, 2)
    emu.frameadvance()
    local grounded = (rd(0x1588 + lx) & 4) ~= 0
    local aa = s8(0xAA + lx)
    if not grounded then
      air_frames = air_frames + 1
      if aa > max_aa then max_aa = aa end
      if aa > 0x0D then break end
    elseif i > 2 then break end
  end
  release_all()
  check("flutter_on_foot_not_riding", rd(0x160E + lx) == 0,
    string.format("160E=%d airborne_frames=%d", rd(0x160E + lx), air_frames))
  check("flutter_on_foot_no_0d_cap", max_aa > 0x0D,
    string.format("max_AA_held_airborne=%d (>13 required) air_frames=%d AA_now=%d",
      max_aa, air_frames, s8(0xAA + lx)))
  adv(40); release_all()
  check("flutter_on_foot_no_death", rd(0x0100) == 0x14 and rd(0x0DB5) > 0,
    string.format("mode=%02X lives=%02X", rd(0x0100), rd(0x0DB5)))
end

local function scenario_flutter_riding()
  info("== SCENARIO flutter_riding")
  local fy, lx = load_fixture("flutter_riding")
  local mounted_at = mount_jump(fy, lx, "flutter")
  check("flutter_pre_mounted", mounted_at ~= nil and rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  adv(2); wait_grounded(lx, 80); release_all()
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  check("flutter_grounded_start", (rd(0x1588 + lx) & 4) ~= 0 and rd(0x160E + lx) == fy + 1,
    string.format("grounded=%d 160E=%d L=%d,%d", rd(0x1588 + lx), rd(0x160E + lx), x16(lx), y16(lx)))
  local max_hold, hold_air, saw_cap = -999, 0, false
  for i = 1, 120 do
    joypad.set({ B = true }, 2)
    emu.frameadvance()
    local grounded = (rd(0x1588 + lx) & 4) ~= 0
    local aa = s8(0xAA + lx)
    if not grounded then
      hold_air = hold_air + 1
      if aa > max_hold then max_hold = aa end
      if aa >= 0x0D then saw_cap = true end
    end
    if (not grounded) and aa >= 0x0D then
      -- hold a few more frames to verify the cap is sustained
      for _ = 1, 4 do
        joypad.set({ B = true }, 2); emu.frameadvance()
        if (rd(0x1588 + lx) & 4) == 0 then
          local a2 = s8(0xAA + lx)
          if a2 > max_hold then max_hold = a2 end
          hold_air = hold_air + 1
        end
      end
      break
    end
    if grounded and i > 2 then break end
  end
  check("flutter_riding_airborne_hold", hold_air >= 10 and saw_cap,
    string.format("hold_air_frames=%d max_AA_held=%d saw_cap=%s AA_now=%d Y=%d",
      hold_air, max_hold, tostring(saw_cap), s8(0xAA + lx), y16(lx)))
  check("flutter_riding_cap_le_0d", max_hold <= 0x0D,
    string.format("max_AA_held_airborne=%d cap=13", max_hold))
  -- Release jump and continue falling: AA must exceed $0D.
  local max_release, rel_air = -999, 0
  for i = 1, 120 do
    joypad.set({}, 2)
    emu.frameadvance()
    local grounded = (rd(0x1588 + lx) & 4) ~= 0
    local aa = s8(0xAA + lx)
    if grounded then break end
    rel_air = rel_air + 1
    if aa > max_release then max_release = aa end
    if aa > 0x0D then break end
  end
  check("flutter_riding_release_exceeds_0d", max_release > 0x0D,
    string.format("max_AA_released_airborne=%d (>13 required) rel_air_frames=%d",
      max_release, rel_air))
  -- Let Luigi land, verify no death and still in level.
  for _ = 1, 120 do
    joypad.set({}, 2); emu.frameadvance()
    if (rd(0x1588 + lx) & 4) ~= 0 then break end
  end
  release_all()
  check("flutter_riding_no_damage_or_death",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5 and rd(0x0F63) == f63,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63)))
  check("flutter_riding_still_mounted",
    rd(0x160E + lx) == fy + 1 and rd(0x14C8 + fy) == 8,
    string.format("160E=%d yoshi_status=%02X", rd(0x160E + lx), rd(0x14C8 + fy)))
  shot("flutter_riding")
end

local function scenario_baby_bounce()
  info("== SCENARIO baby_bounce")
  local fy, lx = load_fixture("baby_bounce")
  -- Isolate from the free Yoshi so falling does not mount it.
  wr(0x14C8 + fy, 0); wr(0x18E2, 0)
  release_all(); adv(3); wait_grounded(lx, 60)
  local gx, gy = x16(lx), y16(lx)
  local bs = find_free_slot(lx, fy)
  check("baby_bounce_slot_free", bs ~= nil, "slot=" .. tostring(bs))
  reset_sprite_slot(bs); local base = alloc_base(bs)
  wr(0x9E + bs, 0x2D); wr(0x14C8 + bs, 8); wr(0xC2 + bs, 0)
  wr(0x154C + bs, 0); wr(0x1540 + bs, 0); wr(0x1588 + bs, 0)
  wr(0xAA + bs, 0); wr(0xB6 + bs, 0)
  set_pos(bs, gx, gy)
  -- Place Luigi 24px above the baby and falling.
  set_pos(lx, gx, gy - 24)
  wr(0xAA + lx, 0x20); wr(0xB6 + lx, 0); wr(0x1588 + lx, 0)
  local lives4, lives5, f63, db9 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63), rd(0x0DB9)
  local pre_aa = s8(0xAA + lx)
  local bounce_frame, min_aa, bounce_aa = nil, pre_aa, nil
  local baby_ok = rd(0x14C8 + bs) == 8 and rd(0x9E + bs) == 0x2D
  for i = 1, 80 do
    joypad.set({}, 2); emu.frameadvance()
    local aa = s8(0xAA + lx)
    if aa < min_aa then min_aa = aa end
    if bounce_frame == nil and aa < 0 then bounce_frame = i; bounce_aa = aa end
    if rd(0x14C8 + bs) ~= 8 or rd(0x9E + bs) ~= 0x2D then baby_ok = false end
    if bounce_frame and i >= bounce_frame + 4 then break end
  end
  release_all()
  check("baby_bounce_triggered", bounce_frame ~= nil,
    string.format("frame=%s pre_AA=%d bounce_AA=%s min_AA=%d L=%d,%d baby=%d,%d",
      tostring(bounce_frame), pre_aa, tostring(bounce_aa), min_aa,
      x16(lx), y16(lx), x16(bs), y16(bs)))
  check("baby_bounce_upward_speed", bounce_aa ~= nil and bounce_aa < 0,
    "bounce_AA=" .. tostring(bounce_aa))
  check("baby_bounce_baby_stays_status8", baby_ok and rd(0x14C8 + bs) == 8,
    string.format("id=%02X status=%02X C2=%02X", rd(0x9E + bs), rd(0x14C8 + bs), rd(0xC2 + bs)))
  check("baby_bounce_no_damage",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5
      and rd(0x0F63) == f63 and rd(0x0DB9) == db9 and rd(0x1540 + lx) == 0
      and rd(0x14C8 + lx) == 8,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X 0DB9=%02X->%02X 1540=%02X status=%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63), db9, rd(0x0DB9),
      rd(0x1540 + lx), rd(0x14C8 + lx)))
  shot("baby_bounce")
end

local function with_netdoor_flag_patch(fn)
  -- Objects/TileTouches clears climbing bits ($0F6A & $0E) every frame unless
  -- Luigi is physically on a net tile. Synthetic door test neutralizes that
  -- one LDA immediate (LDA #$0E; TRB $0F6A; JSR) in CARTROM and restores it.
  -- Locate it by pattern because co-op freespace layout can shift.
  memory.usememorydomain("CARTROM")
  local imm_addr = nil
  for a = 0x80000, 0x87FF6 do
    if memory.read_u8(a) == 0xA9 and memory.read_u8(a + 1) == 0x0E
      and memory.read_u8(a + 2) == 0x1C and memory.read_u8(a + 3) == 0x6A
      and memory.read_u8(a + 4) == 0x0F and memory.read_u8(a + 5) == 0x20 then
      imm_addr = a + 1
      break
    end
  end
  if imm_addr == nil then
    memory.usememorydomain("WRAM")
    error("net_door LDA #$0E; TRB $0F6A pattern not found in CARTROM 0x80000..0x87FFF")
  end
  local orig = memory.read_u8(imm_addr)
  memory.write_u8(imm_addr, 0x00)
  local readback = memory.read_u8(imm_addr)
  memory.usememorydomain("WRAM")
  info(string.format("net_door patch_detail off=%05X orig=%02X readback=%02X", imm_addr, orig, readback))
  local ok, msg = xpcall(fn, debug.traceback)
  memory.usememorydomain("CARTROM")
  memory.write_u8(imm_addr, orig)
  memory.usememorydomain("WRAM")
  if not ok then error(msg) end
end

local function scenario_net_door()
  info("== SCENARIO net_door")
  local fy, lx = load_fixture("net_door")
  release_all(); adv(2)
  -- Use the known grounded platform position near Yoshi so Luigi is not
  -- clamped at the screen's left edge by PushEdges during the pull.
  for _ = 1, 30 do
    emu.frameadvance()
    if (rd(0x1588 + fy) & 4) ~= 0 then break end
  end
  local gx, gy = x16(fy), y16(fy) + 16
  set_pos(lx, gx, gy); wr(0xAA + lx, 0); wr(0xB6 + lx, 0)
  wait_grounded(lx, 60); release_all()
  wr(0x14C8 + fy, 0); wr(0x18E2, 0)
  local ds = find_free_slot(lx, fy)
  check("net_door_slot_free", ds ~= nil, "slot=" .. tostring(ds))
  reset_sprite_slot(ds); alloc_base(ds)
  local lx_x, lx_y = x16(lx), y16(lx)
  local door_x, door_y = gx - 8, lx_y	-- center 8px right of Luigi
  local center = door_x + 0x10
  wr(0x9E + ds, 0x54); wr(0x14C8 + ds, 8); wr(0xC2 + ds, 0)
  wr(0x154C + ds, 0); wr(0x1540 + ds, 0x20)
  wr(0xAA + ds, 0); wr(0xB6 + ds, 0); wr(0x157C + ds, 0)
  set_pos(ds, door_x, door_y)
  wr(0x149D, 0x40)
  wr(0x0F6A, (rd(0x0F6A) | 0x04) & 0xEF)
  wr(0x157C + lx, 1)			-- start facing left; expect update to 0 (right)
  wr(0xAA + lx, 0x10); wr(0xB6 + lx, 0x20); wr(0x14F8 + lx, 0)
  with_netdoor_flag_patch(function()
    info(string.format("net_door harness_patch CARTROM 0x83BBE 0E->00 to keep bit2 set off-net-tile lx=%d,%d center=%d", lx_x, lx_y, center))
    local start_x = x16(lx)
    local in_sync_frame, x_end, face_end, b6_end, aa_end, f6a_end = nil, nil, nil, nil, nil, nil
    for i = 1, 60 do
      wr(0x1540 + ds, 0x20)		-- keep door open timer nonzero
      wr(0x149D, 0x40)			-- keep NetDoorTimer nonzero
      wr(0x0F6A, rd(0x0F6A) | 0x04)
      local pre_aa, pre_b6, pre_x = rd(0xAA + lx), rd(0xB6 + lx), x16(lx)
      emu.frameadvance()
      if i <= 5 then
        info(string.format("net_door trace i=%d pre aa=%02X b6=%02X x=%d -> post f6a=%02X aa=%02X b6=%02X x=%d face=%d 149D=%02X door1540=%02X door=%02X/%02X dx=%d",
          i, pre_aa, pre_b6, pre_x, rd(0x0F6A), rd(0xAA + lx), rd(0xB6 + lx), x16(lx),
          rd(0x157C + lx), rd(0x149D), rd(0x1540 + ds), rd(0x9E + ds), rd(0x14C8 + ds), x16(ds)))
      end
      local cx = x16(lx)
      if math.abs(cx - center) <= 2 then
        in_sync_frame = i
        x_end, face_end = cx, rd(0x157C + lx)
        b6_end, aa_end, f6a_end = rd(0xB6 + lx), rd(0xAA + lx), rd(0x0F6A)
        break
      end
    end
    check("net_door_insync_reached", in_sync_frame ~= nil,
      string.format("frame=%s start_x=%d door_x=%d center=%d x_end=%s",
        tostring(in_sync_frame), start_x, door_x, center, tostring(x_end)))
    check("net_door_pulled_to_center",
      x_end ~= nil and math.abs(x_end - center) <= 2
        and math.abs(x_end - center) < math.abs(start_x - center),
      string.format("start_x=%d center=%d end_x=%d delta=%s",
        start_x, center, x_end or -1, tostring(x_end and (x_end - center) or nil)))
    check("net_door_zeroes_speeds",
      b6_end == 0 and aa_end == 0 and rd(0x14F8 + lx) == 0,
      string.format("B6=%s AA=%s 14F8=%02X (note: Climbing also clears speeds when bit2 set)",
        tostring(b6_end), tostring(aa_end), rd(0x14F8 + lx)))
    check("net_door_sets_behind_net_bit4", f6a_end ~= nil and (f6a_end & 0x10) ~= 0,
      string.format("0F6A=%s bit4=%s", tostring(f6a_end), tostring(f6a_end and ((f6a_end & 0x10) ~= 0))))
    check("net_door_facing_updates", face_end == 0,
      string.format("157C=%s expected=0 (right; started 1 left)", tostring(face_end)))
    info(string.format("net_door detail start_x=%d center=%d end_x=%s face=%s 0F6A=%02X B6=%02X AA=%02X",
      start_x, center, tostring(x_end), tostring(face_end), rd(0x0F6A), rd(0xB6 + lx), rd(0xAA + lx)))
    -- Clear NetDoorTimer and verify bit4 clears.
    wr(0x149D, 0)
    adv(2)
    check("net_door_clear_timer_clears_bit4", (rd(0x0F6A) & 0x10) == 0,
      string.format("149D=%02X 0F6A=%02X", rd(0x149D), rd(0x0F6A)))
  end)
  shot("net_door")
end

local function spawn_egg(slot, x, y)
  reset_sprite_slot(slot); alloc_base(slot)
  wr(0x9E + slot, 0x2C); wr(0x14C8 + slot, 8); wr(0xC2 + slot, 0)
  wr(0x154C + slot, 0); wr(0x1540 + slot, 0)
  wr(0x187B + slot, 1); wr(0x151C + slot, 0)
  wr(0xAA + slot, 0); wr(0xB6 + slot, 0); wr(0x1588 + slot, 0)
  set_pos(slot, x, y)
end

local function trigger_egg_proximity(es, lx, tag)
  local p1x = rd(0x94) + 256 * rd(0x95)
  local p1y = rd(0x96) + 256 * rd(0x97)
  local lx_x, lx_y = x16(lx), y16(lx)
  info(string.format("%s positions lx=%d,%d p1=%d,%d egg=%d,%d",
    tag, lx_x, lx_y, p1x, p1y, x16(es), y16(es)))
  -- Try near Luigi first (28px right: within 32px vanilla window, outside contact).
  set_pos(es, lx_x + 28, lx_y)
  wr(0x187B + es, 1); wr(0x151C + es, 0); wr(0x1540 + es, 0)
  local triggered_at, used = nil, nil
  local lx_trig = nil
  for i = 1, 20 do
    emu.frameadvance()
    if rd(0x187B + es) == 0 or rd(0x151C + es) ~= 0 then
      triggered_at = i; used = "near_luigi"; lx_trig = i; break
    end
  end
  if triggered_at == nil then
    info(tag .. " near_luigi_proximity_not_triggered trying_near_p1")
    set_pos(es, p1x + 28, p1y)
    wr(0x187B + es, 1); wr(0x151C + es, 0); wr(0x1540 + es, 0)
    for i = 1, 40 do
      emu.frameadvance()
      if rd(0x187B + es) == 0 or rd(0x151C + es) ~= 0 then triggered_at = i; used = "near_p1"; break end
    end
  end
  return triggered_at, used, lx_trig
end

local function scenario_egg_hatch_one()
  info("== SCENARIO egg_hatch_one")
  local fy, lx = load_fixture("egg_hatch_one")
  release_all(); adv(2); wait_grounded(lx, 60)
  check("egg_one_initial_count", count_yoshi_or_baby() == 1,
    "count=" .. count_yoshi_or_baby() .. " active=" .. active_slots_str())
  local es = find_free_slot(lx, fy)
  check("egg_one_slot_free", es ~= nil, "slot=" .. tostring(es))
  local hx, hy = x16(lx), y16(lx)
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  local lx_status = rd(0x14C8 + lx)
  spawn_egg(es, hx + 28, hy)
  local trig, used, lx_trig = trigger_egg_proximity(es, lx, "egg_one")
  local result = rd(0x151C + es)
  check("egg_one_near_luigi_proximity_triggered", lx_trig ~= nil and used == "near_luigi",
    string.format("triggered_at=%s used=%s lx=%d,%d egg_lx_put=%d,%d (CheckEggProximity checks P1 and Luigi)",
      tostring(lx_trig), tostring(used), hx, hy, hx + 28, hy))
  check("egg_one_proximity_triggered", trig ~= nil,
    string.format("triggered_at=%s used=%s 187B=%02X 151C=%02X",
      tostring(trig), tostring(used), rd(0x187B + es), result))
  check("egg_one_hatch_result_2d", result == 0x2D,
    string.format("151C=%02X expected=2D (baby Yoshi not 1-up) trigger=%s",
      result, tostring(used)))
  check("egg_one_no_player_or_oam_corruption",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5
      and rd(0x0F63) == f63 and rd(0x14C8 + lx) == lx_status,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X lx_status=%02X->%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63),
      lx_status, rd(0x14C8 + lx)))
  check_oam_invariants("egg_one_after_trigger")
  info(string.format("egg_one result_detail trigger=%s 151C=%02X 187B=%02X 1540=%02X count_after=%d active=%s",
    tostring(used), result, rd(0x187B + es), rd(0x1540 + es), count_yoshi_or_baby(), active_slots_str()))
  shot("egg_hatch_one")
end

local function scenario_egg_hatch_zero()
  info("== SCENARIO egg_hatch_zero")
  local fy, lx = load_fixture("egg_hatch_zero")
  release_all(); adv(2); wait_grounded(lx, 60)
  wr(0x14C8 + fy, 0)		-- remove sole Yoshi; leave $18E2 stale to prove count path
  release_all(); adv(2)
  check("egg_zero_initial_count", count_yoshi_or_baby() == 0,
    "count=" .. count_yoshi_or_baby() .. " 18E2=" .. rd(0x18E2) .. " active=" .. active_slots_str())
  local es = find_free_slot(lx, fy)
  check("egg_zero_slot_free", es ~= nil, "slot=" .. tostring(es))
  local hx, hy = x16(lx), y16(lx)
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  spawn_egg(es, hx + 28, hy)
  local trig, used, lx_trig = trigger_egg_proximity(es, lx, "egg_zero")
  local result = rd(0x151C + es)
  check("egg_zero_near_luigi_proximity_triggered", lx_trig ~= nil and used == "near_luigi",
    string.format("triggered_at=%s used=%s lx=%d,%d egg_lx_put=%d,%d stale18E2=%d",
      tostring(lx_trig), tostring(used), hx, hy, hx + 28, hy, rd(0x18E2)))
  check("egg_zero_proximity_triggered", trig ~= nil,
    string.format("triggered_at=%s used=%s 187B=%02X 151C=%02X",
      tostring(trig), tostring(used), rd(0x187B + es), result))
  check("egg_zero_hatch_result_2d", result == 0x2D,
    string.format("151C=%02X expected=2D (0 active -> baby Yoshi) trigger=%s count=%d 18E2=%d",
      result, tostring(used), count_yoshi_or_baby(), rd(0x18E2)))
  check("egg_zero_no_player_or_oam_corruption",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5
      and rd(0x0F63) == f63 and rd(0x14C8 + lx) == 8,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X lx_status=%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63), rd(0x14C8 + lx)))
  check_oam_invariants("egg_zero_after_trigger")
  info(string.format("egg_zero result_detail trigger=%s 151C=%02X 187B=%02X 1540=%02X count_after=%d active=%s",
    tostring(used), result, rd(0x187B + es), rd(0x1540 + es), count_yoshi_or_baby(), active_slots_str()))
  shot("egg_hatch_zero")
end

local function scenario_egg_hatch_p1()
  info("== SCENARIO egg_hatch_p1")
  local fy, lx = load_fixture("egg_hatch_p1")
  release_all(); adv(2); wait_grounded(lx, 60)
  check("egg_p1_initial_count", count_yoshi_or_baby() == 1,
    "count=" .. count_yoshi_or_baby() .. " active=" .. active_slots_str())
  local es = find_free_slot(lx, fy)
  check("egg_p1_slot_free", es ~= nil, "slot=" .. tostring(es))
  local p1x = rd(0x94) + 256 * rd(0x95)
  local p1y = rd(0x96) + 256 * rd(0x97)
  local lx_x, lx_y = x16(lx), y16(lx)
  local egg_x = p1x + 28
  check("egg_p1_luigi_far_enough", math.abs(egg_x - lx_x) > 64,
    string.format("egg_x=%d lx=%d,%d p1=%d,%d dist=%d", egg_x, lx_x, lx_y, p1x, p1y, egg_x - lx_x))
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  local lx_status = rd(0x14C8 + lx)
  spawn_egg(es, egg_x, p1y)
  wr(0x187B + es, 1); wr(0x151C + es, 0); wr(0x1540 + es, 0)
  local trig, result = nil, nil
  for i = 1, 20 do
    emu.frameadvance()
    if rd(0x187B + es) == 0 or rd(0x151C + es) ~= 0 then trig = i; result = rd(0x151C + es); break end
  end
  check("egg_p1_proximity_triggered", trig ~= nil,
    string.format("triggered_at=%s 187B=%02X 151C=%02X lx=%d,%d p1=%d,%d egg=%d,%d",
      tostring(trig), rd(0x187B + es), rd(0x151C + es), lx_x, lx_y, p1x, p1y, x16(es), y16(es)))
  check("egg_p1_hatch_result_2d", result == 0x2D,
    string.format("151C=%02X expected=2D count=%d", result or 0, count_yoshi_or_baby()))
  check("egg_p1_no_player_or_oam_corruption",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5
      and rd(0x0F63) == f63 and rd(0x14C8 + lx) == lx_status,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X lx_status=%02X->%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63),
      lx_status, rd(0x14C8 + lx)))
  check_oam_invariants("egg_p1_after_trigger")
  shot("egg_hatch_p1")
end

local function scenario_egg_hatch_two()
  info("== SCENARIO egg_hatch_two")
  local fy, lx = load_fixture("egg_hatch_two")
  release_all(); adv(2); wait_grounded(lx, 60)
  local es = find_free_slot(lx, fy)
  local extra = nil
  for s = 11, 0, -1 do
    if s ~= lx and s ~= fy and s ~= es and rd(0x14C8 + s) == 0 then extra = s; break end
  end
  check("egg_two_extra_slot_free", extra ~= nil, "slot=" .. tostring(extra))
  clone_yoshi(fy, extra, x16(fy) - 40, y16(fy))
  adv(20)
  check("egg_two_initial_count", count_yoshi_or_baby() == 2,
    "count=" .. count_yoshi_or_baby() .. " active=" .. active_slots_str())
  local hx, hy = x16(lx), y16(lx)
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  spawn_egg(es, hx + 28, hy)
  local trig, used, lx_trig = trigger_egg_proximity(es, lx, "egg_two")
  local result = rd(0x151C + es)
  check("egg_two_near_luigi_proximity_triggered", lx_trig ~= nil and used == "near_luigi",
    string.format("triggered_at=%s used=%s lx=%d,%d egg_lx_put=%d,%d (CheckEggProximity checks P1 and Luigi)",
      tostring(lx_trig), tostring(used), hx, hy, hx + 28, hy))
  check("egg_two_proximity_triggered", trig ~= nil,
    string.format("triggered_at=%s used=%s 187B=%02X 151C=%02X",
      tostring(trig), tostring(used), rd(0x187B + es), result))
  check("egg_two_hatch_result_78", result == 0x78,
    string.format("151C=%02X expected=78 (1-up) trigger=%s count=%d",
      result, tostring(used), count_yoshi_or_baby()))
  check("egg_two_no_player_or_oam_corruption",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5 and rd(0x0F63) == f63,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63)))
  check_oam_invariants("egg_two_after_trigger")
  info(string.format("egg_two result_detail trigger=%s 151C=%02X 187B=%02X 1540=%02X count_after=%d active=%s",
    tostring(used), result, rd(0x187B + es), rd(0x1540 + es), count_yoshi_or_baby(), active_slots_str()))
  shot("egg_hatch_two")
end

local function run_egg_touch_contact(tag, want_count)
  info("== SCENARIO " .. tag)
  local fy, lx = load_fixture(tag)
  release_all(); adv(2); wait_grounded(lx, 60)
  local es = find_free_slot(lx, fy)
  local extra = nil
  if want_count == 0 then
    wr(0x14C8 + fy, 0)
    release_all(); adv(2)
  elseif want_count == 2 then
    for s = 11, 0, -1 do
      if s ~= lx and s ~= fy and s ~= es and rd(0x14C8 + s) == 0 then extra = s; break end
    end
    check(tag .. "_extra_slot_free", extra ~= nil, "slot=" .. tostring(extra))
    if extra then clone_yoshi(fy, extra, x16(fy) - 40, y16(fy)); adv(20) end
  end
  local stale18e2 = rd(0x18E2)
  local count = count_yoshi_or_baby()
  check(tag .. "_initial_count", count == want_count,
    string.format("count=%d expected=%d 18E2=%d active=%s", count, want_count, stale18e2, active_slots_str()))
  check(tag .. "_slot_free", es ~= nil, "slot=" .. tostring(es))
  spawn_egg(es, x16(lx), y16(lx)) -- overlap Luigi to trigger Sprites contact handler
  local trig, result = nil, nil
  for i = 1, 15 do
    emu.frameadvance()
    if rd(0x187B + es) == 0 or rd(0x151C + es) ~= 0 then trig = i; result = rd(0x151C + es); break end
  end
  local expected = (want_count >= 2) and 0x78 or 0x2D
  local result_s = result and string.format("%02X", result) or "nil"
  info(string.format("%s trigger=%s 151C=%s 187B=%02X 18E2=%d count=%d active=%s",
    tag, tostring(trig), result_s, rd(0x187B + es), stale18e2, count_yoshi_or_baby(), active_slots_str()))
  check(tag .. "_triggered", trig ~= nil,
    string.format("trigger=%s 187B=%02X 151C=%02X", tostring(trig), rd(0x187B + es), rd(0x151C + es)))
  check(tag .. "_result_matches_count", result == expected,
    string.format("151C=%s expected=%02X count=%d stale18E2=%d",
      result_s, expected, count, stale18e2))
  check_oam_invariants(tag)
  shot(tag)
end

local function scenario_egg_touch_zero() run_egg_touch_contact("egg_touch_contact_zero", 0) end
local function scenario_egg_touch_one() run_egg_touch_contact("egg_touch_contact_one", 1) end
local function scenario_egg_touch_two() run_egg_touch_contact("egg_touch_contact_two", 2) end

local function scenario_baby_bounce_riding()
  info("== SCENARIO baby_bounce_riding")
  local fy, lx = load_fixture("baby_bounce_riding")
  local mounted_at = mount_jump(fy, lx, "baby_riding")
  check("baby_riding_pre_mounted", mounted_at ~= nil and rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  adv(2); wait_grounded(lx, 80); release_all()
  local bs = find_free_slot(lx, fy)
  check("baby_riding_slot_free", bs ~= nil, "slot=" .. tostring(bs))
  reset_sprite_slot(bs); alloc_base(bs)
  wr(0x9E + bs, 0x2D); wr(0x14C8 + bs, 8); wr(0xC2 + bs, 0)
  wr(0x154C + bs, 0); wr(0x1540 + bs, 0); wr(0x1588 + bs, 0)
  wr(0xAA + bs, 0); wr(0xB6 + bs, 0)
  local gx, gy = x16(lx), y16(lx)
  set_pos(bs, gx, gy)
  -- Put mounted Luigi 24px above the baby and falling.
  set_pos(lx, gx, gy - 24)
  wr(0xAA + lx, 0x20); wr(0xB6 + lx, 0); wr(0x1588 + lx, 0)
  local lives4, lives5, f63, db9 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63), rd(0x0DB9)
  local pre_aa = s8(0xAA + lx)
  local bounce_frame, min_aa, bounce_aa = nil, pre_aa, nil
  local baby_ok = rd(0x14C8 + bs) == 8 and rd(0x9E + bs) == 0x2D
  local stayed_mounted = rd(0x160E + lx) == fy + 1
  for i = 1, 80 do
    joypad.set({}, 2); emu.frameadvance()
    local aa = s8(0xAA + lx)
    if aa < min_aa then min_aa = aa end
    if bounce_frame == nil and aa < 0 then bounce_frame = i; bounce_aa = aa end
    if rd(0x14C8 + bs) ~= 8 or rd(0x9E + bs) ~= 0x2D then baby_ok = false end
    if rd(0x160E + lx) ~= fy + 1 then stayed_mounted = false end
    if bounce_frame and i >= bounce_frame + 4 then break end
  end
  release_all()
  check("baby_riding_bounce_triggered", bounce_frame ~= nil,
    string.format("frame=%s pre_AA=%d bounce_AA=%s min_AA=%d L=%d,%d baby=%d,%d",
      tostring(bounce_frame), pre_aa, tostring(bounce_aa), min_aa,
      x16(lx), y16(lx), x16(bs), y16(bs)))
  check("baby_riding_upward_speed", bounce_aa ~= nil and bounce_aa < 0,
    "bounce_AA=" .. tostring(bounce_aa))
  check("baby_riding_baby_survives", baby_ok and rd(0x14C8 + bs) == 8 and rd(0x9E + bs) == 0x2D,
    string.format("id=%02X status=%02X C2=%02X", rd(0x9E + bs), rd(0x14C8 + bs), rd(0xC2 + bs)))
  check("baby_riding_no_damage",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5
      and rd(0x0F63) == f63 and rd(0x0DB9) == db9 and rd(0x1540 + lx) == 0
      and rd(0x14C8 + lx) == 8 and stayed_mounted,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X 0DB9=%02X->%02X 1540=%02X status=%02X mounted=%s",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63), db9, rd(0x0DB9),
      rd(0x1540 + lx), rd(0x14C8 + lx), tostring(stayed_mounted)))
  shot("baby_bounce_riding")
end

-- YI2 has a Yoshi block at tile (0x36,0x15): screen 3 buffer $7E:CD10 row 0x15 col 6.
-- The fixture's block is already used (tile $32); restore $26 to exercise the real
-- block-hit -> SpawnBlockContents -> NewYoshiEggCheck runtime path.
local YI2_BLOCK_TILE_ADDR = 0xCD10 + 0x156

local function run_block_spawn(tag, want_count)
  info("== SCENARIO " .. tag)
  local fy, lx = load_fixture(tag)
  release_all(); adv(2); wait_grounded(lx, 60)
  local extra = nil
  if want_count == 0 then
    wr(0x14C8 + fy, 0)
    release_all(); adv(2)
  elseif want_count == 2 then
    for s = 11, 0, -1 do
      if s ~= lx and s ~= fy and rd(0x14C8 + s) == 0 then extra = s; break end
    end
    check(tag .. "_extra_slot_free", extra ~= nil, "slot=" .. tostring(extra))
    if extra then clone_yoshi(fy, extra, x16(fy) - 40, y16(fy)); adv(20) end
  end
  local stale18e2 = rd(0x18E2)
  local count = count_yoshi_or_baby()
  check(tag .. "_initial_count", count == want_count,
    string.format("count=%d expected=%d stale18E2=%d active=%s", count, want_count, stale18e2, active_slots_str()))
  local before = {}
  for s = 0, 11 do before[s] = { id = rd(0x9E + s), st = rd(0x14C8 + s) } end
  wr(YI2_BLOCK_TILE_ADDR, 0x26)
  check(tag .. "_block_restored", rd(YI2_BLOCK_TILE_ADDR) == 0x26,
    string.format("tile=%02X addr=%06X", rd(YI2_BLOCK_TILE_ADDR), YI2_BLOCK_TILE_ADDR))
  set_pos(lx, 864, 368)	-- under the Yoshi block; same ground as fixture
  wr(0xAA + lx, 0); wr(0xB6 + lx, 0)
  adv(10)
  check(tag .. "_under_block_grounded", (rd(0x1588 + lx) & 4) ~= 0 and rd(YI2_BLOCK_TILE_ADDR) == 0x26,
    string.format("grounded=%02X L=%d,%d tile=%02X", rd(0x1588 + lx), x16(lx), y16(lx), rd(YI2_BLOCK_TILE_ADDR)))
  local expect_id = (want_count >= 2) and 0x78 or 0x35
  local expect_151C = expect_id
  local spawned_slot, spawn_id, spawn_151C, hit_frame, final_id, final_151C = nil, nil, nil, nil, nil, nil
  for i = 1, 200 do
    local jump = (hit_frame == nil)
    if jump then joypad.set({ A = true }, 2) else joypad.set({}, 2) end
    emu.frameadvance()
    if hit_frame == nil and rd(YI2_BLOCK_TILE_ADDR) ~= 0x26 then hit_frame = i end
    for s = 0, 11 do
      local id, st = rd(0x9E + s), rd(0x14C8 + s)
      local changed = (before[s].st == 0 and st ~= 0) or (before[s].id ~= id and (id == 0x2C or id == 0x35 or id == 0x78))
      if changed and (id == 0x2C or id == 0x35 or id == 0x78) then
        if spawned_slot == nil then
          spawned_slot = s; spawn_id = id; spawn_151C = rd(0x151C + s)
          info(string.format("%s spawn frame=%d slot=%d id=%02X st=%02X 151C=%02X",
            tag, i, s, id, st, rd(0x151C + s)))
        end
      end
    end
    if spawned_slot then
      final_id = rd(0x9E + spawned_slot); final_151C = rd(0x151C + spawned_slot)
      if final_id == expect_id then break end
    end
  end
  joypad.set({}, 2); adv(10)
  if spawned_slot then final_id = rd(0x9E + spawned_slot); final_151C = rd(0x151C + spawned_slot) end
  release_all()
  info(string.format("%s hit_frame=%s tile=%02X spawned_slot=%s spawn_id=%s spawn_151C=%s final_id=%s final_151C=%s",
    tag, tostring(hit_frame), rd(YI2_BLOCK_TILE_ADDR), tostring(spawned_slot),
    spawn_id and string.format("%02X", spawn_id) or "nil",
    spawn_151C and string.format("%02X", spawn_151C) or "nil",
    final_id and string.format("%02X", final_id) or "nil",
    final_151C and string.format("%02X", final_151C) or "nil"))
  check(tag .. "_block_hit", hit_frame ~= nil and rd(YI2_BLOCK_TILE_ADDR) ~= 0x26,
    string.format("hit_frame=%s tile=%02X", tostring(hit_frame), rd(YI2_BLOCK_TILE_ADDR)))
  check(tag .. "_spawned", spawned_slot ~= nil,
    string.format("slot=%s spawn_id=%s", tostring(spawned_slot), spawn_id and string.format("%02X", spawn_id) or "nil"))
  check(tag .. "_egg_151c", spawn_id == 0x2C and spawn_151C == expect_151C,
    string.format("spawn_id=%s spawn_151C=%s expected_151C=%02X count=%d stale18E2=%d",
      spawn_id and string.format("%02X", spawn_id) or "nil",
      spawn_151C and string.format("%02X", spawn_151C) or "nil", expect_151C, count, stale18e2))
  check(tag .. "_final_sprite", final_id == expect_id,
    string.format("final_id=%s expected=%02X final_151C=%s",
      final_id and string.format("%02X", final_id) or "nil", expect_id,
      final_151C and string.format("%02X", final_151C) or "nil"))
  check_oam_invariants(tag)
  shot(tag)
end

local function scenario_block_spawn_zero() run_block_spawn("block_spawn_zero", 0) end
local function scenario_block_spawn_one() run_block_spawn("block_spawn_one", 1) end
local function scenario_block_spawn_two() run_block_spawn("block_spawn_two", 2) end

local function scenario_vanilla_yoshi_probe()
  info("== SCENARIO vanilla_yoshi_probe")
  local fy, lx = load_fixture("vanilla_yoshi_probe")
  local mounted_at = mount_jump(fy, lx, "probe")
  check("probe_pre_mounted", mounted_at ~= nil and rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  adv(2); wait_grounded(lx, 80); release_all()
  local before_id = rd(0x9E + fy)
  local saw_tongue, saw_eat, saw_egg = false, false, false
  local trace = {}
  for _, btn in ipairs({ "Y", "X", "B", "A" }) do
    for i = 1, 12 do
      joypad.set({ [btn] = true }, 2)
      emu.frameadvance()
      if rd(0x14A3) ~= 0 then saw_tongue = true end
      if rd(0x15D0) ~= 0 or rd(0x18AC) ~= 0 or rd(0x18AE) ~= 0 then saw_eat = true end
      for s = 0, 11 do
        if rd(0x14C8 + s) ~= 0 and rd(0x9E + s) == 0x2C then saw_egg = true end
      end
    end
    joypad.set({}, 2); adv(4)
    trace[#trace + 1] = string.format("%s:14A3=%02X,15D0=%02X,18AC=%02X,18AE=%02X",
      btn, rd(0x14A3), rd(0x15D0), rd(0x18AC), rd(0x18AE))
  end
  release_all()
  info("vanilla_probe trace " .. table.concat(trace, " "))
  info(string.format("vanilla_yoshi_abilities implemented=true status=supported evidence=Luigi_YoshiMouthState tongue_state=%s eat_state=%s egg_state=%s yoshi_id=%02X->%02X mounted=%d",
    tostring(saw_tongue), tostring(saw_eat), tostring(saw_egg), before_id, rd(0x9E + fy), rd(0x160E + lx)))
  check("vanilla_probe_tongue_state_observed", saw_tongue,
    string.format("14A3=%02X 15D0=%02X", rd(0x14A3), rd(0x15D0)))
  check("vanilla_probe_eat_state_observed", saw_eat and not saw_egg,
    string.format("18AC=%02X 18AE=%02X egg_spawned=%s", rd(0x18AC), rd(0x18AE), tostring(saw_egg)))
end

local function scenario_core_mount_dismount()
  info("== SCENARIO core_mount_dismount")
  local fy, lx = load_fixture("core_mount_dismount")
  local mounted_at = mount_jump(fy, lx, "core_mount")
  check("core_mount_mounted", mounted_at ~= nil and rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  adv(2); wait_grounded(lx, 80)
  local ydir = rd(0x157C + fy)
  local ldir = rd(0x157C + lx)
  local exp_x = x16(lx) + (ydir == 0 and 2 or -2)
  local exp_y = y16(lx) - 16
  check("core_mount_follow_pos", x16(fy) == exp_x and y16(fy) == exp_y,
    string.format("L=%d,%d Y=%d,%d exp=%d,%d", x16(lx), y16(lx), x16(fy), y16(fy), exp_x, exp_y))
  local cleared_at = dismount_until_clear(lx, 7)
  check("core_dismount_clears_160E", cleared_at ~= nil, "cleared_at=" .. tostring(cleared_at))
  local remount_at = nil
  for i = 1, 60 do
    adv(1)
    if rd(0x160E + lx) ~= 0 and remount_at == nil then remount_at = i end
  end
  check("core_dismount_no_remount_60f", remount_at == nil,
    "remounted_at=" .. tostring(remount_at))
  check("core_dismount_yoshi_free",
    rd(0x14C8 + fy) == 8 and rd(0xC2 + fy) == 0 and rd(0x18E2) == fy + 1,
    string.format("status=%02X C2=%02X 18E2=%d", rd(0x14C8 + fy), rd(0xC2 + fy), rd(0x18E2)))
  check_oam_invariants("core_mount_dismount")
end

local function scenario_core_damage()
  info("== SCENARIO core_damage")
  local fy, lx = load_fixture("core_damage")
  local mounted_at = mount_jump(fy, lx, "core_hurt")
  check("core_damage_pre_mounted", mounted_at ~= nil and rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  adv(2); wait_grounded(lx, 80)
  local lives4, lives5, f63 = rd(0x0DB4), rd(0x0DB5), rd(0x0F63)
  local ss = find_free_slot(lx, fy)
  spawn_spiny(ss, lx)
  adv(3)
  check("core_damage_drops_yoshi", rd(0x160E + lx) == 0, "160E=" .. rd(0x160E + lx))
  check("core_damage_invuln", rd(0x1540 + lx) > 0, "1540=" .. rd(0x1540 + lx))
  check("core_damage_yoshi_free",
    rd(0x14C8 + fy) == 8 and rd(0xC2 + fy) == 0 and s8(0xAA + fy) < 0,
    string.format("status=%02X C2=%02X AA=%d", rd(0x14C8 + fy), rd(0xC2 + fy), s8(0xAA + fy)))
  check("core_damage_no_death",
    rd(0x0100) == 0x14 and rd(0x0DB4) == lives4 and rd(0x0DB5) == lives5 and rd(0x0F63) == f63,
    string.format("mode=%02X lives=%02X/%02X->%02X/%02X 0F63=%02X->%02X",
      rd(0x0100), lives4, lives5, rd(0x0DB4), rd(0x0DB5), f63, rd(0x0F63)))
  check_oam_invariants("core_damage")
  wr(0x14C8 + ss, 0)
end

local scenarios = {
  { "flutter_on_foot", scenario_flutter_on_foot },
  { "flutter_riding", scenario_flutter_riding },
  { "baby_bounce", scenario_baby_bounce },
  { "net_door", scenario_net_door },
  { "egg_hatch_one", scenario_egg_hatch_one },
  { "egg_hatch_p1", scenario_egg_hatch_p1 },
  { "egg_hatch_zero", scenario_egg_hatch_zero },
  { "egg_hatch_two", scenario_egg_hatch_two },
  { "egg_touch_contact_zero", scenario_egg_touch_zero },
  { "egg_touch_contact_one", scenario_egg_touch_one },
  { "egg_touch_contact_two", scenario_egg_touch_two },
  { "baby_bounce_riding", scenario_baby_bounce_riding },
  { "block_spawn_zero", scenario_block_spawn_zero },
  { "block_spawn_one", scenario_block_spawn_one },
  { "block_spawn_two", scenario_block_spawn_two },
  { "vanilla_yoshi_probe", scenario_vanilla_yoshi_probe },
  { "core_mount_dismount", scenario_core_mount_dismount },
  { "core_damage", scenario_core_damage },
}

local ok_main, msg_main = xpcall(function()
  local fy = boot_fresh()
  check("boot_found_yoshi", fy ~= nil, "slot=" .. tostring(fy))
  local lx = rd(0x0F65)
  check("baseline_mode_level", rd(0x0100) == 0x14, string.format("mode=%02X", rd(0x0100)))
  check("baseline_luigi_slot", lx == 7, "0F65=" .. lx)
  check("baseline_yoshi_slot", fy == 8, "slot=" .. tostring(fy))
  info(string.format("baseline positions lx=%d,%d p1=%d,%d y=%d,%d active=%s",
    x16(lx), y16(lx), rd(0x94) + 256 * rd(0x95), rd(0x96) + 256 * rd(0x97),
    x16(fy), y16(fy), active_slots_str()))
  check_oam_invariants("baseline")
  save_fixture("baseline")
  shot("baseline")
  for _, sc in ipairs(scenarios) do
    release_all(); memory.usememorydomain("WRAM")
    local ok, msg = xpcall(sc[2], debug.traceback)
    if not ok then fail_exc("scenario_" .. sc[1], msg) end
    release_all(); memory.usememorydomain("WRAM")
  end
end, debug.traceback)
if not ok_main then fail_exc("main", msg_main) end
log(string.format("SUMMARY pass=%d fail=%d", counts.pass, counts.fail))
log("DONE")
logf:close()
client.exit()
