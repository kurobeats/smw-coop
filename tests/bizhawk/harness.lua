-- Shared BizHawk Lua harness for Luigi Yoshi regression tests.
-- Paths are configurable here; no old savestates are loaded (the fixture is
-- generated from clean boot in the same run).

local CFG = {
  out_dir = "C:/Users/kurob/smw-coop-test-results",
  log_name = "yoshi_test.log",
  fixture_name = "fixture_baseline.state",
  walkframes_scan_start = 0x80000,
  walkframes_scan_end = 0x8FFFF,
}

pcall(function() os.execute('mkdir "' .. CFG.out_dir .. '" 2>nul') end)
local log_path = CFG.out_dir .. "/" .. CFG.log_name
local logf = assert(io.open(log_path, "w"))

local H = {
  CFG = CFG,
  counts = { pass = 0, fail = 0, expected_fail = 0 },
  fixture_state = CFG.out_dir .. "/" .. CFG.fixture_name,
}

local function sanitize(s)
  -- Local Windows wrapper polls for DONE|ERR case-insensitively; keep logs safe.
  return (tostring(s):gsub("[eE][rR][rR]", "e_rr"))
end

function H.log(msg)
  logf:write(sanitize(msg) .. "\n")
  logf:flush()
end

function H.info(msg) H.log("INFO " .. msg) end

function H.close_log()
  logf:close()
end

function H.pass(name, detail)
  H.counts.pass = H.counts.pass + 1
  detail = detail and (" " .. detail) or ""
  H.log("PASS " .. name .. detail)
end

function H.check(name, cond, detail, expected_fail)
  detail = detail or ""
  if cond then
    if expected_fail then
      H.pass(name, "expected=true known_bug_fixed " .. detail)
    else
      H.pass(name, detail)
    end
  else
    if expected_fail then
      H.counts.expected_fail = H.counts.expected_fail + 1
      H.log("FAIL " .. name .. " expected=true " .. detail)
    else
      H.counts.fail = H.counts.fail + 1
      H.log("FAIL " .. name .. (detail ~= "" and (" " .. detail) or ""))
    end
  end
  return cond
end

function H.fail_exception(name, msg)
  H.counts.fail = H.counts.fail + 1
  H.log("FAIL " .. name .. " exception=" .. tostring(msg))
end

function H.rd(a) return memory.read_u8(a) end
function H.s8(a) return memory.read_s8(a) end
function H.wr(a, v) memory.write_u8(a, v & 0xFF) end
function H.x16(s) return H.rd(0xE4 + s) + 256 * H.rd(0x14E0 + s) end
function H.y16(s) return H.rd(0xD8 + s) + 256 * H.rd(0x14D4 + s) end

function H.set_pos(s, x, y)
  H.wr(0xE4 + s, x & 0xFF)
  H.wr(0x14E0 + s, (x >> 8) & 0xFF)
  H.wr(0xD8 + s, y & 0xFF)
  H.wr(0x14D4 + s, (y >> 8) & 0xFF)
end

function H.adv(n)
  for _ = 1, n do emu.frameadvance() end
end

function H.press(btn, n, ctrl)
  ctrl = ctrl or 1
  joypad.set({ [btn] = true }, ctrl)
  H.adv(1)
  joypad.set({}, ctrl)
  H.adv((n or 1) - 1)
end

function H.hold(buttons, n, ctrl)
  ctrl = ctrl or 1
  joypad.set(buttons, ctrl)
  H.adv(1)
  joypad.set({}, ctrl)
  H.adv((n or 1) - 1)
end

function H.release_all()
  joypad.set({}, 1)
  joypad.set({}, 2)
end

function H.find_yoshi_slot()
  memory.usememorydomain("WRAM")
  for s = 0, 11 do
    if H.rd(0x14C8 + s) == 8 and H.rd(0x9E + s) == 0x35 then return s end
  end
  return nil
end

function H.yoshi_slots_active()
  memory.usememorydomain("WRAM")
  local out = {}
  for s = 0, 11 do
    if H.rd(0x14C8 + s) == 8 and H.rd(0x9E + s) == 0x35 then out[#out + 1] = s end
  end
  return out
end

function H.wait_grounded(player, max_frames)
  for i = 1, max_frames or 60 do
    if (H.rd(0x1588 + player) & 0x04) ~= 0 then return i end
    H.adv(1)
  end
  return nil
end

function H.shot(name)
  client.screenshot(CFG.out_dir .. "/" .. name .. ".png")
  H.info("screenshot " .. name)
end

-- Vanilla Yoshi tables (SMW US; bank 1 $EDF9/$EE06/$EE13/$EE47/$EE54).
local HEAD_TILES = { 0x00,0x01,0x02,0x03,0x02,0x10,0x04,0x05,0x00,0x00,0xFF,0xFF,0x00 }
local BODY_TILES = { 0x06,0x07,0x08,0x09,0x0A,0x0B,0x06,0x0C,0x0A,0x0D,0x0E,0x0F,0x0C }
local HEAD_DISP_X = {
  0x0A,0x09,0x0A,0x06,0x0A,0x0A,0x0A,0x10,0x0A,0x0A,0x00,0x00,0x0A,
  0xF6,0xF7,0xF6,0xFA,0xF6,0xF6,0xF6,0xF0,0xF6,0xF6,0x00,0x00,0xF6,
}
local POSITION_Y = { 0x00,0x01,0x01,0x00,0x04,0x00,0x00,0x04,0x03,0x03,0x00,0x00,0x04 }
local HEAD_DISP_Y = { 0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x08,0x00,0x00,0x00,0x00,0x05 }
-- SprTilemap+$C4 (indices 0x00..0x10; Yoshi head frame 5 uses index 0x10).
local DYN_TILE_ID = {
  [0]=0x00,[1]=0x00,[2]=0x00,[3]=0x0E,[4]=0x2A,[5]=0x24,[6]=0x02,[7]=0x06,
  [8]=0x0A,[9]=0x20,[10]=0x22,[11]=0x28,[12]=0x26,[13]=0x2E,[14]=0x40,[15]=0x42,[16]=0x0C,
}

function H.head_tile(frame) return HEAD_TILES[frame + 1] end
function H.body_tile(frame) return BODY_TILES[frame + 1] end

function H.read_hex(addr, n)
  local t = {}
  for i = 0, n - 1 do t[#t + 1] = string.format("%02X", H.rd(addr + i)) end
  return table.concat(t)
end

function H.expected_dma_bytes(frame, kind)
  frame = frame & 0x0F
  local tile
  if kind == "body" then tile = BODY_TILES[frame + 1] else tile = HEAD_TILES[frame + 1] end
  if tile == 0xFF then return nil end
  local id = DYN_TILE_ID[tile]
  if id == nil then return nil end
  memory.usememorydomain("WRAM")
  local base = 0x8500 + id * 0x20
  local top = H.read_hex(base, 64)
  local bot = H.read_hex(base + 0x200, 64)
  return top, bot, id
end

function H.read_vram_head()
  memory.usememorydomain("VRAM")
  local top = H.read_hex(0xC480, 64)
  local bot = H.read_hex(0xC680, 64)
  memory.usememorydomain("WRAM")
  return { top = top, bot = bot }
end

function H.check_dma(tag, yslot, frame, opts)
  opts = opts or {}
  frame = frame & 0x0F
  memory.usememorydomain("WRAM")
  local b_top, b_bot, b_id = H.expected_dma_bytes(frame, "body")
  local h_top, h_bot, h_id = H.expected_dma_bytes(frame, "head")
  memory.usememorydomain("VRAM")
  local got_btop = H.read_hex(0xC4C0, 64)
  local got_bbot = H.read_hex(0xC6C0, 64)
  local got_htop = H.read_hex(0xC480, 64)
  local got_hbot = H.read_hex(0xC680, 64)
  memory.usememorydomain("WRAM")

  local body_ok = b_top ~= nil and got_btop == b_top and got_bbot == b_bot
  H.check(tag .. "_body", body_ok,
    string.format("frame=%02d source_id=%s", frame, tostring(b_id)))

  if h_top == nil then
    local unchanged = (got_htop == opts.prev_head_top and got_hbot == opts.prev_head_bot)
    H.check(tag .. "_head_hidden_not_uploaded", unchanged,
      string.format("frame=%02d prev_present=%s", frame,
        tostring(opts.prev_head_top ~= nil)))
  else
    local head_ok = got_htop == h_top and got_hbot == h_bot
    H.check(tag .. "_head", head_ok,
      string.format("frame=%02d source_id=%s", frame, tostring(h_id)))
  end

  if opts.not_frame_body then
    local alt_top, alt_bot = H.expected_dma_bytes(opts.not_frame_body, "body")
    local differs = alt_top ~= nil and not (got_btop == alt_top and got_bbot == alt_bot)
    H.check(tag .. "_not_other_frame", differs,
      string.format("current=%02d other=%02d", frame, opts.not_frame_body))
  end
end

function H.check_render(tag, yslot, frame, ydir)
  memory.usememorydomain("WRAM")
  frame = frame & 0x0F
  local O = H.rd(0x15EA + yslot)
  local fails = {}
  if O % 4 ~= 0 or O > 0xF8 then fails[#fails + 1] = string.format("oam_base=%02X", O) end

  local cam_x = H.rd(0x1A) + 256 * H.rd(0x1B)
  local cam_y = H.rd(0x1C) + 256 * H.rd(0x1D)
  local dx = H.x16(yslot) - cam_x
  local dy = H.y16(yslot) - cam_y
  if dx < 0 or dx > 0xFF or dy < 0 or dy > 0xFF then
    fails[#fails + 1] = string.format("offscreen dx=%d dy=%d", dx, dy)
  end
  local sx = dx & 0xFF
  local sy = dy & 0xFF
  local pos_y = (sy + POSITION_Y[frame + 1]) & 0xFF
  local body_y = (pos_y + 0x10) & 0xFF
  local body_x = sx
  local head_x = (sx + HEAD_DISP_X[frame + 1 + (ydir ~= 0 and 13 or 0)]) & 0xFF
  local head_y
  if (HEAD_TILES[frame + 1] & 0x80) ~= 0 then
    head_y = 0xF0
  else
    head_y = (pos_y + HEAD_DISP_Y[frame + 1]) & 0xFF
  end
  local attr = (H.rd(0x15F6 + yslot) | H.rd(0x64)) & 0xFF
  if ydir == 0 then attr = attr ~ 0x40 end

  local hx = H.rd(0x300 + O)
  local hy = H.rd(0x301 + O)
  local ht = H.rd(0x302 + O)
  local ha = H.rd(0x303 + O)
  local bx = H.rd(0x304 + O)
  local by = H.rd(0x305 + O)
  local bt = H.rd(0x306 + O)
  local ba = H.rd(0x307 + O)

  if hx ~= head_x or hy ~= head_y then
    fails[#fails + 1] = string.format("head_xy=%d,%d exp=%d,%d", hx, hy, head_x, head_y)
  end
  if bx ~= body_x or by ~= body_y then
    fails[#fails + 1] = string.format("body_xy=%d,%d exp=%d,%d", bx, by, body_x, body_y)
  end
  if ht ~= 0x24 or bt ~= 0x26 then
    fails[#fails + 1] = string.format("tiles=%02X,%02X exp=24,26", ht, bt)
  end
  if ha ~= attr or ba ~= attr then
    fails[#fails + 1] = string.format("attr=%02X,%02X exp=%02X", ha, ba, attr)
  end

  local slot1 = O // 4
  local slot2 = slot1 + 1
  local s1 = H.rd(0x460 + slot1) & 3
  local s2 = H.rd(0x460 + slot2) & 3
  if s1 ~= 2 or s2 ~= 2 then
    fails[#fails + 1] = string.format("0460=%d,%d exp=2,2", s1, s2)
  end
  local function hi_field(slot)
    local grp = 16 + (slot // 4)
    return (H.rd(0x400 + grp) >> (2 * (slot % 4))) & 3
  end
  local f1 = hi_field(slot1)
  local f2 = hi_field(slot2)
  if f1 ~= 2 or f2 ~= 2 then
    fails[#fails + 1] = string.format("0400_field=%d,%d exp=2,2", f1, f2)
  end

  H.check(tag, #fails == 0,
    string.format("frame=%02d ydir=%d oam=%02X head=%d,%d body=%d,%d %s",
      frame, ydir, O, hx, hy, bx, by, table.concat(fails, ";")))
end

function H.eval_oam_invariants()
  memory.usememorydomain("WRAM")
  local active = {}
  local seen_base = {}
  local fails = {}
  for s = 0, 11 do
    if H.rd(0x14C8 + s) ~= 0 then
      local base = H.rd(0x15EA + s)
      local num = H.rd(0x9E + s)
      local st = H.rd(0x14C8 + s)
      active[#active + 1] = { slot = s, num = num, status = st, base = base }
      local is_yoshi = (num == 0x35 and st == 8)
      local limit = is_yoshi and 0xF8 or 0xFC
      if base % 4 ~= 0 or base > limit then
        fails[#fails + 1] = string.format("base_bounds_slot%d_%02X", s, base)
      end
      if seen_base[base] then
        fails[#fails + 1] = string.format("base_dup_%02X_slots%d_%d", base, seen_base[base], s)
      else
        seen_base[base] = s
      end
    end
  end

  local yoshis = {}
  for _, a in ipairs(active) do
    if a.num == 0x35 and a.status == 8 then yoshis[#yoshis + 1] = a end
  end
  local seen_second = {}
  for _, y in ipairs(yoshis) do
    local second = y.base + 4
    if second % 4 ~= 0 or second > 0xFC then
      fails[#fails + 1] = string.format("second_bounds_slot%d_%02X", y.slot, second)
    end
    if seen_base[second] then
      fails[#fails + 1] = string.format("second_overlaps_base_%02X_slot%d_slot%d",
        second, y.slot, seen_base[second])
    end
    if seen_second[second] then
      fails[#fails + 1] = string.format("second_dup_%02X_slots%d_%d",
        second, seen_second[second], y.slot)
    else
      seen_second[second] = y.slot
    end
    local slot1 = y.base // 4
    local slot2 = slot1 + 1
    local v1 = H.rd(0x460 + slot1) & 3
    local v2 = H.rd(0x460 + slot2) & 3
    if (v1 & 2) ~= 2 or (v2 & 2) ~= 2 then
      fails[#fails + 1] = string.format("0460_size_slot%d=%d,%d", y.slot, v1, v2)
    end
    local function hi_field(slot)
      local grp = 16 + (slot // 4)
      return (H.rd(0x400 + grp) >> (2 * (slot % 4))) & 3
    end
    local f1 = hi_field(slot1)
    local f2 = hi_field(slot2)
    if (f1 & 2) ~= 2 or (f2 & 2) ~= 2 or (f1 & 1) ~= (v1 & 1) or (f2 & 1) ~= (v2 & 1) then
      fails[#fails + 1] = string.format("hi_bits_slot%d=0460:%d,%d/0400:%d,%d", y.slot, v1, v2, f1, f2)
    end
  end
  return fails, #active, #yoshis
end

function H.check_oam_invariants(tag)
  local fails, n_active, n_yoshis = H.eval_oam_invariants()
  H.check(tag .. "_oam_invariants", #fails == 0,
    string.format("active=%d yoshis=%d bases_unique=true second_reserved=true %s",
      n_active, n_yoshis, table.concat(fails, ";")))
end

function H.scan_oam_invariants(tag, frames)
  local first_fail = nil
  local detail = nil
  for i = 1, frames do
    emu.frameadvance()
    local fails, n_active, n_yoshis = H.eval_oam_invariants()
    if #fails > 0 and first_fail == nil then
      first_fail = i
      detail = string.format("frame=%d active=%d yoshis=%d %s",
        i, n_active, n_yoshis, table.concat(fails, ";"))
    end
  end
  H.check(tag .. "_oam_invariants_scan", first_fail == nil,
    detail or string.format("frames=%d stable", frames))
end

function H.find_walkframes_addr()
  memory.usememorydomain("CARTROM")
  local function scan(a, b)
    local hits = {}
    for p = a, b do
      if H.rd(p) == 0x02 and H.rd(p + 1) == 0x01 and H.rd(p + 2) == 0x00 and H.rd(p + 3) == 0x01 then
        hits[#hits + 1] = p
      end
    end
    return hits
  end
  local hits = scan(CFG.walkframes_scan_start, CFG.walkframes_scan_end)
  if #hits == 0 then
    hits = scan(CFG.walkframes_scan_end + 1, 0xFFFFC)
  end
  memory.usememorydomain("WRAM")
  H.info(string.format("walkframes_candidates=%d first=%s", #hits,
    #hits > 0 and string.format("%06X", hits[1]) or "none"))
  if #hits > 0 then return hits[1] end
  return nil
end

-- shortcut: walkframes table located by byte pattern and patched in emulated CARTROM
-- so YoshiDraw can be swept over frames unreachable by controls; restore after each
-- scenario. Upgrade if BizHawk exposes a mid-frame interception hook for this core.
function H.set_walk_frames(f)
  if not H.walkframes_addr then return false end
  memory.usememorydomain("CARTROM")
  for i = 0, 3 do memory.write_u8(H.walkframes_addr + i, f & 0xFF) end
  memory.usememorydomain("WRAM")
  return true
end

function H.restore_walk_frames()
  if not H.walkframes_addr then return end
  memory.usememorydomain("CARTROM")
  memory.write_u8(H.walkframes_addr + 0, 0x02)
  memory.write_u8(H.walkframes_addr + 1, 0x01)
  memory.write_u8(H.walkframes_addr + 2, 0x00)
  memory.write_u8(H.walkframes_addr + 3, 0x01)
  memory.usememorydomain("WRAM")
end

function H.boot_fresh()
  H.log("INFO boot_clean frame=" .. emu.framecount())
  emu.limitframerate(false)
  H.adv(420)
  H.press("Start", 1, 1)
  H.adv(120)
  H.press("A", 1, 1)
  H.adv(90)
  H.press("Down", 1, 1)
  H.adv(10)
  H.press("A", 1, 1)
  H.adv(400)
  for _ = 1, 200 do
    if H.rd(0x1DF5) == 0 then break end
    H.adv(4)
  end
  H.press("B", 2, 2)
  for _ = 1, 100 do
    H.adv(10)
    if H.rd(0x0100) == 0x0E then break end
  end
  H.adv(60)
  H.hold({ Right = true }, 30, 1)
  H.adv(40)
  H.press("A", 3, 1)
  H.adv(40)
  for _ = 1, 100 do
    H.adv(10)
    if H.rd(0x0100) == 0x14 then break end
  end
  H.adv(60)
  local fy = nil
  for frame = 1, 1200 do
    joypad.set({ Right = true }, 1)
    if frame % 22 < 3 then joypad.set({ Right = true, A = true }, 1) end
    emu.frameadvance()
    fy = H.find_yoshi_slot()
    if fy then
      H.info("free_yoshi_found slot=" .. fy .. " at_level_frame=" .. frame)
      break
    end
    if H.rd(0x0100) ~= 0x14 then break end
  end
  H.release_all()
  for _ = 1, 100 do
    H.adv(5)
    if H.rd(0x1426) ~= 0 then break end
  end
  for _ = 1, 10 do
    H.press("B", 2, 2)
    H.adv(15)
    if H.rd(0x1426) == 0 then break end
  end
  H.adv(30)
  H.release_all()
  return fy
end

function H.assert_baseline(tag, fy)
  memory.usememorydomain("WRAM")
  local lx = H.rd(0x0F65)
  H.check(tag .. "_mode_level", H.rd(0x0100) == 0x14, string.format("mode=%02X", H.rd(0x0100)))
  H.check(tag .. "_luigi_slot", lx == 7, "0F65=" .. lx)
  H.check(tag .. "_luigi_status", H.rd(0x14C8 + lx) == 8 and H.rd(0x9E + lx) == 0x69,
    string.format("status=%02X id=%02X", H.rd(0x14C8 + lx), H.rd(0x9E + lx)))
  H.check(tag .. "_luigi_oam_base", H.rd(0x15EA + lx) == 0x28, string.format("15EA=%02X", H.rd(0x15EA + lx)))
  H.check(tag .. "_luigi_misc_flags", H.rd(0x0DB9) == 0, string.format("0DB9=%02X", H.rd(0x0DB9)))
  H.check(tag .. "_luigi_not_riding", H.rd(0x160E + lx) == 0, "160E=" .. H.rd(0x160E + lx))
  H.check(tag .. "_yoshi_slot", fy == 8, "slot=" .. tostring(fy))
  if fy then
    H.check(tag .. "_yoshi_state",
      H.rd(0x14C8 + fy) == 8 and H.rd(0x9E + fy) == 0x35 and H.rd(0xC2 + fy) == 0,
      string.format("status=%02X id=%02X C2=%02X", H.rd(0x14C8 + fy), H.rd(0x9E + fy), H.rd(0xC2 + fy)))
    H.check(tag .. "_yoshi_loose_flag", H.rd(0x18E2) == fy + 1, "18E2=" .. H.rd(0x18E2))
  end
  H.check(tag .. "_message_closed", H.rd(0x1426) == 0,
    string.format("1426=%d 1DF5=%d", H.rd(0x1426), H.rd(0x1DF5)))
  H.check(tag .. "_player_flags", H.rd(0x0F63) == 0x0F, string.format("0F63=%02X", H.rd(0x0F63)))
  H.check_oam_invariants(tag)
end

function H.save_fixture(tag)
  local ok, res = pcall(function() return savestate.save(H.fixture_state) end)
  H.check(tag .. "_fixture_saved", ok, string.format("path=%s res=%s", H.fixture_state, tostring(res)))
end

function H.load_fixture(tag)
  memory.usememorydomain("WRAM")
  H.release_all()
  local ok = pcall(function() savestate.load(H.fixture_state) end)
  H.check(tag .. "_fixture_loaded", ok, "path=" .. H.fixture_state)
  H.adv(2)
  memory.usememorydomain("WRAM")
  local lx = H.rd(0x0F65)
  local fy = H.find_yoshi_slot()
  H.check(tag .. "_fixture_baseline",
    H.rd(0x0100) == 0x14 and lx == 7 and H.rd(0x160E + lx) == 0 and fy == 8
      and H.rd(0x14C8 + fy) == 8 and H.rd(0x9E + fy) == 0x35 and H.rd(0x18E2) == fy + 1,
    string.format("mode=%02X lx=%d 160E=%d fy=%s 18E2=%d", H.rd(0x0100), lx,
      H.rd(0x160E + lx), tostring(fy), H.rd(0x18E2)))
  return fy, lx
end

function H.mount_jump(fy, lx)
  -- Wait for Yoshi to land on his platform first: placing Luigi over a
  -- still-falling Yoshi makes him mount during settle, without any A jump.
  local yoshi_settled = false
  for _ = 1, 30 do
    emu.frameadvance()
    if (H.rd(0x1588 + fy) & 4) ~= 0 and H.rd(0x14C8 + fy) == 8
        and H.rd(0x160E + lx) == 0 then
      yoshi_settled = true
      break
    end
  end
  H.check("mount_jump_yoshi_settled", yoshi_settled,
    string.format("yoshi_1588=%02X y=%d 160E=%d", H.rd(0x1588 + fy), H.y16(fy),
      H.rd(0x160E + lx)))
  -- Stand Luigi on the same platform (Yoshi y + 16 = platform top - 16) and
  -- let him settle grounded before pressing A, so the A jump itself is tested.
  H.set_pos(lx, H.x16(fy), H.y16(fy) + 16)
  H.wr(0xAA + lx, 0)
  H.wr(0xB6 + lx, 0)
  local settled = false
  for _ = 1, 20 do
    emu.frameadvance()
    if (H.rd(0x1588 + lx) & 4) ~= 0 then settled = true; break end
  end
  H.release_all()
  H.check("mount_jump_settled_not_riding",
    settled and H.rd(0x160E + lx) == 0,
    string.format("grounded=%s 160E=%d L=%d,%d Y=%d,%d", tostring(settled),
      H.rd(0x160E + lx), H.x16(lx), H.y16(lx), H.x16(fy), H.y16(fy)))
  local mounted_at = nil
  local rose = false
  for i = 1, 60 do
    if i == 1 then joypad.set({ A = true }, 2) else joypad.set({}, 2) end
    emu.frameadvance()
    if H.s8(0xAA + lx) < 0 then rose = true end
    if H.rd(0x160E + lx) ~= 0 then mounted_at = i; break end
  end
  H.release_all()
  H.check("mount_jump_rose_before_mount", rose,
    "mounted_at=" .. tostring(mounted_at))
  return mounted_at
end

function H.mount_fall(fy, lx, opts)
  opts = opts or {}
  H.set_pos(lx, H.x16(fy), H.y16(fy) - 24)
  H.wr(0xAA + lx, 0x20)
  H.wr(0xB6 + lx, 0)
  local button = opts.button
  local mounted_at = nil
  for i = 1, opts.max_frames or 24 do
    if button then joypad.set({ [button] = true }, 2) else joypad.set({}, 2) end
    emu.frameadvance()
    if H.rd(0x160E + lx) ~= 0 then mounted_at = i; break end
  end
  H.release_all()
  return mounted_at
end

function H.clone_yoshi(src, dst, new_x, new_y)
  local bases = {
    0x9e,0xaa,0xb6,0xc2,0xd8,0xe4,0x14c8,0x14d4,0x14e0,0x14ec,0x14f8,0x1504,0x1510,
    0x151c,0x1528,0x1534,0x1540,0x154c,0x1558,0x1564,0x1570,0x157c,0x1588,0x1594,
    0x15a0,0x15ac,0x15b8,0x15c4,0x15d0,0x15dc,0x15ea,0x15f6,0x1602,0x160e,0x161a,
    0x1626,0x1632,0x163e,0x164a,0x1656,0x1662,0x166e,0x167a,0x1686,0x186c,0x187b,
    0x190e,0x190f,
  }
  for _, b in ipairs(bases) do H.wr(b + dst, H.rd(b + src)) end
  H.wr(0x9E + dst, 0x35)
  H.wr(0x14C8 + dst, 8)
  H.wr(0xC2 + dst, 0)
  H.wr(0x160E + dst, 0)
  H.wr(0x154C + dst, 0)
  H.wr(0x1540 + dst, 0)
  H.wr(0x15EA + dst, 0)
  H.wr(0xAA + dst, 0)
  H.wr(0xB6 + dst, 0)
  H.set_pos(dst, new_x, new_y or H.y16(src))
end

function H.spawn_spiny(slot, lx)
  H.wr(0x9E + slot, 0x13)
  H.wr(0x14C8 + slot, 8)
  H.wr(0xC2 + slot, 0)
  H.wr(0x154C + slot, 0)
  H.wr(0x1540 + slot, 0)
  H.wr(0x1588 + slot, 0)
  H.wr(0xAA + slot, 0)
  H.wr(0xB6 + slot, 0)
  H.wr(0x157C + slot, 0)
  H.wr(0x160E + slot, 0)
  H.set_pos(slot, H.x16(lx), H.y16(lx))
end

function H.dismount_and_watch(lx, watch_frames)
  local cleared_at = nil
  local input_remount = nil
  local seq = {
    { Down = true }, { Down = true }, { Down = true, A = true },
    { Down = true }, { Down = true },
  }
  for i, buttons in ipairs(seq) do
    joypad.set(buttons, 2)
    emu.frameadvance()
    local e = H.rd(0x160E + lx)
    if e == 0 and cleared_at == nil then
      cleared_at = i
    elseif e ~= 0 and cleared_at ~= nil then
      input_remount = i
    end
  end
  joypad.set({}, 2)
  local remount_at = input_remount
  for i = 1, watch_frames or 60 do
    emu.frameadvance()
    local e = H.rd(0x160E + lx)
    if e == 0 and cleared_at == nil then cleared_at = "release+" .. i end
    if e ~= 0 and cleared_at ~= nil and remount_at == nil then remount_at = i end
  end
  return cleared_at, remount_at
end

function H.dismount_until_clear(lx, max_frames)
  local seq = {
    { Down = true }, { Down = true }, { Down = true, A = true },
    { Down = true }, { Down = true }, { Down = true }, { Down = true },
  }
  for i = 1, max_frames or 7 do
    local buttons = seq[i] or { Down = true }
    joypad.set(buttons, 2)
    emu.frameadvance()
    if H.rd(0x160E + lx) == 0 then
      joypad.set({}, 2)
      return i
    end
  end
  joypad.set({}, 2)
  return nil
end

return H
