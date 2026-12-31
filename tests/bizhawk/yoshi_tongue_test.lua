-- Luigi Yoshi vanilla abilities: tongue, eat/swallow/spit, berry egg-lay.
local CFG = {
  out_dir = "C:/Users/kurob/smw-coop-tongue-results",
  log_name = "yoshi_tongue.log",
  fixture_name = "tongue_fixture.state",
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
local function find_free_slot(lx, fy)
  for s = 11, 0, -1 do
    if s ~= lx and s ~= fy and rd(0x14C8 + s) == 0 then return s end
  end
  return nil
end
local function clone_yoshi(src, dst, new_x, new_y)
  for _, b in ipairs(BASES) do wr(b + dst, rd(b + src)) end
  wr(0x9E + dst, 0x35); wr(0x14C8 + dst, 8); wr(0xC2 + dst, 0)
  wr(0x160E + dst, 0); wr(0x154C + dst, 0); wr(0x1540 + dst, 0)
  wr(0x15EA + dst, 0); wr(0xAA + dst, 0); wr(0xB6 + dst, 0)
  set_pos(dst, new_x, new_y or y16(src))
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

local function mount_luigi(fy, lx, tag)
  for _ = 1, 30 do
    emu.frameadvance()
    if (rd(0x1588 + fy) & 4) ~= 0 and rd(0x14C8 + fy) == 8 and rd(0x160E + lx) == 0 then break end
  end
  set_pos(lx, x16(fy), y16(fy) + 16)
  wr(0xAA + lx, 0); wr(0xB6 + lx, 0)
  for _ = 1, 20 do emu.frameadvance(); if (rd(0x1588 + lx) & 4) ~= 0 then break end end
  release_all()
  local mounted_at = nil
  for i = 1, 60 do
    if i == 1 then joypad.set({ A = true }, 2) else joypad.set({}, 2) end
    emu.frameadvance()
    if rd(0x160E + lx) ~= 0 then mounted_at = i; break end
  end
  release_all()
  check(tag .. "_mounted", mounted_at ~= nil and rd(0x160E + lx) == fy + 1,
    string.format("mounted_at=%s 160E=%d", tostring(mounted_at), rd(0x160E + lx)))
  adv(20)
  wait_grounded(lx, 60)
  release_all()
end

local function face_right()
  for _ = 1, 3 do joypad.set({ Right = true }, 2); emu.frameadvance() end
  joypad.set({}, 2); emu.frameadvance()
end

local function spawn_enemy(slot, id, attr)
  reset_sprite_slot(slot)
  alloc_base(slot)
  wr(0x9E + slot, id); wr(0x14C8 + slot, 8); wr(0xC2 + slot, 0)
  wr(0x154C + slot, 0); wr(0x1540 + slot, 0); wr(0x1588 + slot, 0)
  wr(0xAA + slot, 0); wr(0xB6 + slot, 0); wr(0x157C + slot, 0)
  wr(0x1662 + slot, 0); wr(0x167A + slot, 0); wr(0x1686 + slot, attr)
  wr(0x1632 + slot, 0); wr(0x160E + slot, 0); wr(0x15D0 + slot, 0)
end

local function place_enemy_in_tongue(es, fy)
  set_pos(es, x16(fy) + 38, y16(fy))
  wr(0xAA + es, 0); wr(0xB6 + es, 0)
end

-- Press Y once and let the tongue catch/swallow (or hold) the enemy.
local function tongue_catch(fy, lx, es, opts)
  opts = opts or {}
  local res = { saw_out = false, saw_retract = false, max_len = 0, caught = false,
    eaten = false, held = false, berry_set = 0 }
  joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 2)
  local limit = opts.max_frames or 55
  for i = 2, limit do
    local st = rd(0x1594 + fy)
    local len = rd(0x151C + fy)
    if st == 1 then res.saw_out = true end
    if st == 2 then res.saw_retract = true end
    if len > res.max_len then res.max_len = len end
    if rd(0x160E + fy) == es then res.caught = true end
    if opts.berry and rd(0x14C8 + es) ~= 0 then
      wr(0x18D6, 2); res.berry_set = res.berry_set + 1
    end
    if not res.caught then place_enemy_in_tongue(es, fy) end
    emu.frameadvance()
    local st2 = rd(0x1594 + fy)
    local len2 = rd(0x151C + fy)
    if st2 == 1 then res.saw_out = true end
    if st2 == 2 then res.saw_retract = true end
    if len2 > res.max_len then res.max_len = len2 end
    if rd(0x160E + fy) == es then res.caught = true end
    if opts.hold then
      if st2 == 0 and rd(0x160E + fy) == es and rd(0x18AC) ~= 0 then
        res.held = true; break
      end
    else
      if rd(0x14C8 + es) == 0 and res.caught then res.eaten = true; break end
    end
  end
  return res
end

local function scenario_tongue_trigger(fy, lx)
  info("== SCENARIO tongue_trigger")
  mount_luigi(fy, lx, "trigger")
  face_right()
  check("trigger_luigi_facing_right", rd(0x157C + lx) == 1 and rd(0x157C + fy) == 0,
    string.format("lx=%d y=%d", rd(0x157C + lx), rd(0x157C + fy)))
  check("trigger_c2_stays_clear", rd(0xC2 + fy) == 0 and rd(0x160E + lx) == fy + 1,
    string.format("C2=%02X 160E_l=%d", rd(0xC2 + fy), rd(0x160E + lx)))
  local base = rd(0x15EA + fy)
  check("trigger_render_head_body",
    rd(0x302 + base) == 0x24 and rd(0x306 + base) == 0x26,
    string.format("base=%02X tiles=%02X,%02X", base, rd(0x302 + base), rd(0x306 + base)))
  local trace = {}
  local saw_timer, saw_out, saw_retract, saw_hold, saw_tongue_oam, saw_clear = false, false, false, false, false, false
  local max_len, prev_len = 0, 0
  joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 2)
  for i = 2, 45 do
    emu.frameadvance()
    local t, st, len = rd(0x14A3), rd(0x1594 + fy), rd(0x151C + fy)
    if t > 0 then saw_timer = true end
    if st == 1 then saw_out = true end
    if st == 2 then saw_retract = true end
    if len > max_len then max_len = len end
    if st == 2 and rd(0x1558 + fy) > 0 then saw_hold = true end
    local oam_tile = rd(0x202 + 12)
    if st == 1 or st == 2 then
      if oam_tile == 0x76 or oam_tile == 0x66 then saw_tongue_oam = true end
    end
    if i >= 36 then
      if st == 0 and len == 0 and rd(0x201 + 12) == 0xF0 then saw_clear = true end
    end
    if i <= 12 or i == 19 or i == 26 or i == 35 or i == 40 then
      trace[#trace + 1] = string.format("%d:14A3=%02X,st=%02X,len=%02X", i, t, st, len)
    end
    prev_len = len
  end
  info("tongue_trigger trace " .. table.concat(trace, " "))
  check("trigger_14A3_timer", saw_timer, string.format("14A3_end=%02X", rd(0x14A3)))
  check("trigger_state_extend", saw_out, "saw_state1=true")
  check("trigger_length_reaches_0x21", max_len >= 0x21, "max_len=" .. string.format("%02X", max_len))
  check("trigger_hold_timer", saw_hold, "saw_SpriteTimerB_on_retract=true")
  check("trigger_state_retract", saw_retract, "saw_state2=true")
  check("trigger_tongue_oam_drawn", saw_tongue_oam,
    string.format("0200=%s", string.format("%02X%02X%02X%02X", rd(0x200), rd(0x201), rd(0x202), rd(0x203))))
  check("trigger_tongue_oam_cleared", saw_clear,
    string.format("y_at_end=%02X", rd(0x201 + 12)))
  check("trigger_back_to_idle", rd(0x1594 + fy) == 0 and rd(0x151C + fy) == 0 and rd(0x160E + fy) == 0xFF,
    string.format("1594=%02X 151C=%02X 160E_y=%02X", rd(0x1594 + fy), rd(0x151C + fy), rd(0x160E + fy)))
  check("trigger_still_riding", rd(0x160E + lx) == fy + 1 and rd(0x14C8 + lx) == 8,
    string.format("160E_l=%d l_status=%02X", rd(0x160E + lx), rd(0x14C8 + lx)))
  check_oam_invariants("trigger")
  shot("tongue_trigger")
end

local function scenario_tongue_eat(fy, lx)
  info("== SCENARIO tongue_eat")
  mount_luigi(fy, lx, "eat")
  face_right()
  local es = find_free_slot(lx, fy)
  check("eat_slot_free", es ~= nil, "slot=" .. tostring(es))
  spawn_enemy(es, 0x10, 0x00)
  local r = tongue_catch(fy, lx, es, { max_frames = 45 })
  check("eat_saw_extend", r.saw_out, "saw_out=" .. tostring(r.saw_out))
  check("eat_caught_sprite", r.caught, string.format("caught=%s 160E_y=%02X", tostring(r.caught), rd(0x160E + fy)))
  check("eat_swallowed", r.eaten and rd(0x14C8 + es) == 0,
    string.format("eaten=%s status=%02X id=%02X 1564_y=%02X", tostring(r.eaten), rd(0x14C8 + es), rd(0x9E + es), rd(0x1564 + fy)))
  check("eat_mouth_reset", rd(0x1594 + fy) == 0 and rd(0x151C + fy) == 0 and rd(0x160E + fy) == 0xFF,
    string.format("1594=%02X 151C=%02X 160E_y=%02X 1564=%02X", rd(0x1594 + fy), rd(0x151C + fy), rd(0x160E + fy), rd(0x1564 + fy)))
  check("eat_still_riding", rd(0x160E + lx) == fy + 1 and rd(0xC2 + fy) == 0,
    string.format("160E_l=%d C2=%02X", rd(0x160E + lx), rd(0xC2 + fy)))
  check_oam_invariants("eat")
  shot("tongue_eat")
end

local function scenario_tongue_spit(fy, lx)
  info("== SCENARIO tongue_spit")
  mount_luigi(fy, lx, "spit")
  face_right()
  local es = find_free_slot(lx, fy)
  check("spit_slot_free", es ~= nil, "slot=" .. tostring(es))
  spawn_enemy(es, 0x04, 0x02)
  local r = tongue_catch(fy, lx, es, { hold = true, max_frames = 55 })
  check("spit_caught_held", r.caught and r.held,
    string.format("caught=%s held=%s 160E_y=%02X 18AC=%02X st=%02X status=%02X",
      tostring(r.caught), tostring(r.held), rd(0x160E + fy), rd(0x18AC), rd(0x1594 + fy), rd(0x14C8 + es)))
  local pre_status, pre_x = rd(0x14C8 + es), x16(es)
  joypad.set({ Y = true }, 2)
  emu.frameadvance()
  joypad.set({}, 2)
  local spat = false
  local saw_state3, spat_status, spat_speed = false, nil, nil
  for i = 1, 8 do
    emu.frameadvance()
    if rd(0x1594 + fy) == 3 then saw_state3 = true end
    if rd(0x160E + fy) == 0xFF and rd(0x14C8 + es) ~= pre_status then
      spat = true; spat_status = rd(0x14C8 + es); spat_speed = s8(0xB6 + es)
    end
  end
  check("spit_released_sprite", spat,
    string.format("pre_status=%02X status=%s x=%d->%d B6=%s 1594=%02X 160E_y=%02X 18AC=%02X",
      pre_status, tostring(spat_status), pre_x, x16(es), tostring(spat_speed), rd(0x1594 + fy), rd(0x160E + fy), rd(0x18AC)))
  check("spit_status_9_or_10", spat_status == 0x09 or spat_status == 0x0A, "status=" .. tostring(spat_status))
  check("spit_state3_seen", saw_state3 or rd(0x1594 + fy) == 3, "saw_state3=" .. tostring(saw_state3))
  check("spit_still_riding", rd(0x160E + lx) == fy + 1, "160E_l=" .. rd(0x160E + lx))
  check_oam_invariants("spit")
  shot("tongue_spit")
end

local function scenario_berry_egg(fy, lx)
  info("== SCENARIO berry_egg")
  mount_luigi(fy, lx, "egg")
  face_right()
  for pass = 1, 2 do
    local es = find_free_slot(lx, fy)
    check("egg_pass" .. pass .. "_slot_free", es ~= nil, "slot=" .. tostring(es))
    if es then
      spawn_enemy(es, 0x10, 0x00)
      local before_d5 = rd(0x18D5)
      local r = tongue_catch(fy, lx, es, { berry = true, max_frames = 45 })
      check("egg_pass" .. pass .. "_swallowed", r.eaten and rd(0x14C8 + es) == 0,
        string.format("eaten=%s status=%02X 18D5=%02X->%02X 18DE=%02X",
          tostring(r.eaten), rd(0x14C8 + es), before_d5, rd(0x18D5), rd(0x18DE)))
      wr(0x14C8 + es, 0)
    end
  end
  check("egg_berry_rule_two_pink", rd(0x18DA) == 0x6A and rd(0x18DE) > 0,
    string.format("18D5=%02X 18DA=%02X 18DE=%02X 18D6=%02X", rd(0x18D5), rd(0x18DA), rd(0x18DE), rd(0x18D6)))
  local seen_de, eg_slot, egg_151c, egg_status = false, nil, nil, nil
  local min_de = 0x40
  for i = 1, 50 do
    joypad.set({}, 2)
    emu.frameadvance()
    local de = rd(0x18DE)
    if de > 0 and de < min_de then min_de = de; seen_de = true end
    for s = 0, 11 do
      if rd(0x14C8 + s) ~= 0 and rd(0x9E + s) == 0x2C and s ~= lx and s ~= fy then
        eg_slot = s; egg_151c = rd(0x151C + s); egg_status = rd(0x14C8 + s)
        break
      end
    end
    if eg_slot then
      -- Let the next frame assign the egg's OAM slot before checking invariants.
      emu.frameadvance(); emu.frameadvance()
      egg_status = rd(0x14C8 + eg_slot)
      egg_151c = rd(0x151C + eg_slot)
      break
    end
  end
  check("egg_18DE_counts_down", seen_de, string.format("18DE_end=%02X min=%02X", rd(0x18DE), min_de))
  check("egg_sprite_2C_spawned", eg_slot ~= nil,
    string.format("slot=%s status=%s 151C=%s 18DE=%02X active=%s", tostring(eg_slot),
      tostring(egg_status), tostring(egg_151c), rd(0x18DE), active_slots_str()))
  check("egg_151C_from_18DA", egg_151c == 0x6A, string.format("151C=%s 18DA=%02X", tostring(egg_151c), rd(0x18DA)))
  check("egg_18DE_latched", rd(0x18DE) <= 2,
    string.format("18DE=%02X 18DA=%02X", rd(0x18DE), rd(0x18DA)))
  check("egg_still_riding", rd(0x160E + lx) == fy + 1,
    string.format("160E_l=%d L=%d,%d Y=%d,%d", rd(0x160E + lx), x16(lx), y16(lx), x16(fy), y16(fy)))
  check_oam_invariants("egg")
  shot("berry_egg")
end

local function scenario_berry_gate(fy, lx)
  info("== SCENARIO berry_gate")
  mount_luigi(fy, lx, "gate")
  face_right()
  local function setup_gate(ac, eff)
    wr(0x18AC, ac); wr(0x14, eff)
    wr(0x18D5, 1); wr(0x18D6, 2); wr(0x18DA, 0); wr(0x18DE, 0)
    wr(0x1564 + fy, 0x1D) -- TickSpriteTimers decrements to $1C this frame
  end
  setup_gate(0x26, 0x00)
  emu.frameadvance()
  check("gate_18AC_ge26_skips_berry", rd(0x18DE) == 0 and rd(0x18D5) == 1 and rd(0x18DA) == 0,
    string.format("18AC=26 18D5=%02X 18D6=%02X 18DA=%02X 18DE=%02X 1564=%02X",
      rd(0x18D5), rd(0x18D6), rd(0x18DA), rd(0x18DE), rd(0x1564 + fy)))
  setup_gate(0x10, 0x18)
  emu.frameadvance()
  check("gate_effect_18_skips_berry", rd(0x18DE) == 0 and rd(0x18D5) == 1 and rd(0x18DA) == 0,
    string.format("18AC=10 14=%02X 18D5=%02X 18D6=%02X 18DA=%02X 18DE=%02X 1564=%02X",
      rd(0x14), rd(0x18D5), rd(0x18D6), rd(0x18DA), rd(0x18DE), rd(0x1564 + fy)))
  setup_gate(0x00, 0x00)
  emu.frameadvance()
  check("gate_control_lays_egg", rd(0x18DE) == 0x20 and rd(0x18D5) == 0 and rd(0x18DA) == 0x6A,
    string.format("18AC=00 14=%02X 18D5=%02X 18D6=%02X 18DA=%02X 18DE=%02X 1564=%02X",
      rd(0x14), rd(0x18D5), rd(0x18D6), rd(0x18DA), rd(0x18DE), rd(0x1564 + fy)))
  wr(0x18AC, 0); wr(0x18DE, 0); wr(0x18DA, 0); wr(0x18D5, 0); wr(0x18D6, 0); wr(0x1564 + fy, 0)
  check("gate_still_riding", rd(0x160E + lx) == fy + 1,
    string.format("160E_l=%d fy=%d", rd(0x160E + lx), fy))
end

local function scenario_two_yoshi_egg(fy, lx)
  info("== SCENARIO two_yoshi_egg")
  mount_luigi(fy, lx, "twoegg")
  face_right()
  local free = 6
  check("twoegg_slot6_free", rd(0x14C8 + free) == 0,
    string.format("slot6=%02X/%02X", rd(0x9E + free), rd(0x14C8 + free)))
  local function find_free_other()
    for s = 11, 0, -1 do
      if s ~= lx and s ~= fy and s ~= free and rd(0x14C8 + s) == 0 then return s end
    end
  end
  for pass = 1, 2 do
    local es = find_free_other()
    check("twoegg_pass" .. pass .. "_slot_free", es ~= nil, "slot=" .. tostring(es))
    if es then
      spawn_enemy(es, 0x10, 0x00)
      local r = tongue_catch(fy, lx, es, { berry = true, max_frames = 45 })
      check("twoegg_pass" .. pass .. "_swallowed", r.eaten and rd(0x14C8 + es) == 0,
        string.format("eaten=%s status=%02X 18D5=%02X 18DE=%02X 9D=%02X",
          tostring(r.eaten), rd(0x14C8 + es), rd(0x18D5), rd(0x18DE), rd(0x9D)))
      wr(0x14C8 + es, 0)
    end
  end
  check("twoegg_berry_rule_two_pink", rd(0x18DA) == 0x6A and rd(0x18DE) > 0,
    string.format("18D5=%02X 18DA=%02X 18DE=%02X 9D=%02X",
      rd(0x18D5), rd(0x18DA), rd(0x18DE), rd(0x9D)))
  -- Spawn the free Yoshi now so it runs vanilla SpriteMain_35 during the
  -- egg-lay countdown (free Yoshi before the tongue interferes with $18AE).
  clone_yoshi(fy, free, x16(fy) - 40, y16(fy))
  check("twoegg_free_yoshi_present",
    rd(0x14C8 + free) == 8 and rd(0x9E + free) == 0x35
      and rd(0xC2 + free) == 0 and rd(0x160E + free) == 0,
    string.format("slot6=%02X/%02X C2=%02X 160E=%02X active=%s",
      rd(0x9E + free), rd(0x14C8 + free), rd(0xC2 + free), rd(0x160E + free), active_slots_str()))
  check("twoegg_still_riding", rd(0x160E + lx) == fy + 1,
    string.format("160E_l=%d fy=%d", rd(0x160E + lx), fy))
  local start_de = rd(0x18DE)
  local egg_frames, eg_slot, egg_151c = nil, nil, nil
  local max_eggs, freeze_seen, free_seen = 0, false, false
  local function egg_count_and_slot()
    local n, slot = 0, nil
    for s = 0, 11 do
      if rd(0x14C8 + s) ~= 0 and rd(0x9E + s) == 0x2C then
        n = n + 1
        if slot == nil then slot = s end
      end
    end
    return n, slot
  end
  for i = 1, 50 do
    joypad.set({}, 2)
    emu.frameadvance()
    if rd(0x9D) ~= 0 then freeze_seen = true end
    if rd(0x14C8 + free) == 8 and rd(0x9E + free) == 0x35 then free_seen = true end
    local n, slot = egg_count_and_slot()
    if n > max_eggs then max_eggs = n end
    if eg_slot == nil and slot ~= nil then
      egg_frames = i; eg_slot = slot
    end
    if egg_frames then break end
  end
  for _ = 1, 6 do
    emu.frameadvance()
    if rd(0x9D) ~= 0 then freeze_seen = true end
    local n = egg_count_and_slot()
    if n > max_eggs then max_eggs = n end
  end
  if eg_slot then egg_151c = rd(0x151C + eg_slot) end
  info(string.format("two_yoshi_egg start_18DE=%02X frames_to_egg=%s max_eggs=%d freeze_seen=%s free_seen=%s active=%s",
    start_de, tostring(egg_frames), max_eggs, tostring(freeze_seen), tostring(free_seen), active_slots_str()))
  check("twoegg_free_ran_during_countdown", free_seen,
    string.format("free_seen=%s slot6=%02X/%02X", tostring(free_seen), rd(0x9E + free), rd(0x14C8 + free)))
  check("twoegg_frames_about_31",
    egg_frames ~= nil and egg_frames >= 24 and egg_frames <= 38,
    string.format("frames_to_egg=%s start_18DE=%02X end_18DE=%02X",
      tostring(egg_frames), start_de, rd(0x18DE)))
  check("twoegg_one_egg_spawned", max_eggs == 1,
    string.format("max_eggs=%d eg_slot=%s active=%s", max_eggs, tostring(eg_slot), active_slots_str()))
  check("twoegg_no_freeze", not freeze_seen and rd(0x9D) == 0,
    string.format("freeze_seen=%s 9D=%02X 18DE=%02X", tostring(freeze_seen), rd(0x9D), rd(0x18DE)))
  check("twoegg_151C_from_18DA", egg_151c == 0x6A,
    string.format("151C=%s 18DA=%02X", tostring(egg_151c), rd(0x18DA)))
  check("twoegg_free_yoshi_survives",
    rd(0x14C8 + free) == 8 and rd(0x9E + free) == 0x35 and rd(0x160E + lx) == fy + 1,
    string.format("slot6=%02X/%02X 160E_l=%d", rd(0x9E + free), rd(0x14C8 + free), rd(0x160E + lx)))
  check_oam_invariants("two_yoshi_egg")
  shot("two_yoshi_egg")
end

local ok_main, msg_main = xpcall(function()
  local fy = boot_fresh()
  check("boot_found_yoshi", fy ~= nil, "slot=" .. tostring(fy))
  local lx = rd(0x0F65)
  check("baseline_mode_level", rd(0x0100) == 0x14, string.format("mode=%02X", rd(0x0100)))
  check("baseline_luigi_slot", lx == 7, "0F65=" .. lx)
  check("baseline_yoshi_slot", fy == 8, "slot=" .. tostring(fy))
  local ok, res = pcall(function() return savestate.save(fixture_path) end)
  check("fixture_saved", ok, "path=" .. fixture_path)
  info(string.format("baseline lx=%d lx_pos=%d,%d y=%d,%d active=%s",
    lx, x16(lx), y16(lx), x16(fy), y16(fy), active_slots_str()))
  check_oam_invariants("baseline")
  local scenarios = {
    { "tongue_trigger", scenario_tongue_trigger },
    { "tongue_eat", scenario_tongue_eat },
    { "tongue_spit", scenario_tongue_spit },
    { "berry_egg", scenario_berry_egg },
    { "berry_gate", scenario_berry_gate },
    { "two_yoshi_egg", scenario_two_yoshi_egg },
  }
  for _, sc in ipairs(scenarios) do
    release_all(); memory.usememorydomain("WRAM")
    local ok2, msg = pcall(function() return savestate.load(fixture_path) end)
    if not ok2 then fail_exc("load_" .. sc[1], msg) end
    adv(2); memory.usememorydomain("WRAM")
    local ok3, err = xpcall(sc[2], debug.traceback, fy, lx)
    if not ok3 then fail_exc("scenario_" .. sc[1], err) end
    release_all(); memory.usememorydomain("WRAM")
  end
end, debug.traceback)
if not ok_main then fail_exc("main", msg_main) end
log(string.format("SUMMARY pass=%d fail=%d", counts.pass, counts.fail))
log("DONE")
logf:close()
client.exit()
