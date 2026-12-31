-- Baseline vs Luigi-riding-Yoshi lag measurement on the patched ROM.
-- Fresh clean-boot fixture per run; no stale savestates or screenshots used.
-- Output: C:/Users/kurob/smw-coop-test-results/lag_measure.log (copy back after run).

local CFG = {
  out_dir = "C:/Users/kurob/smw-coop-test-results",
  log_name = "lag_measure.log",
  fixture_name = "lag_fixture.state",
  frames = 600,
  sample_frames = 120,
}

pcall(function() os.execute('mkdir "' .. CFG.out_dir .. '" 2>nul') end)
local log_path = CFG.out_dir .. "/" .. CFG.log_name
local logf = assert(io.open(log_path, "w"))
local fixture_path = CFG.out_dir .. "/" .. CFG.fixture_name

local function sanitize(s)
  return (tostring(s):gsub("[eE][rR][rR]", "e_rr"))
end

local function log(msg)
  logf:write(sanitize(msg) .. "\n")
  logf:flush()
end

local function info(msg) log("INFO " .. msg) end

local function rd(a) return memory.read_u8(a) end
local function s8(a) return memory.read_s8(a) end
local function wr(a, v) memory.write_u8(a, v & 0xFF) end
local function x16(s) return rd(0xE4 + s) + 256 * rd(0x14E0 + s) end
local function y16(s) return rd(0xD8 + s) + 256 * rd(0x14D4 + s) end
local function p1x() return rd(0x94) + 256 * rd(0x95) end
local function p1y() return rd(0x96) + 256 * rd(0x97) end
local function camx() return rd(0x1A) + 256 * rd(0x1B) end
local function camy() return rd(0x1C) + 256 * rd(0x1D) end

local function adv(n)
  for _ = 1, n do emu.frameadvance() end
end

local function press(btn, n, ctrl)
  ctrl = ctrl or 1
  joypad.set({ [btn] = true }, ctrl)
  adv(1)
  joypad.set({}, ctrl)
  adv((n or 1) - 1)
end

local function hold(buttons, n, ctrl)
  ctrl = ctrl or 1
  joypad.set(buttons, ctrl)
  adv(1)
  joypad.set({}, ctrl)
  adv((n or 1) - 1)
end

local function release_all()
  joypad.set({}, 1)
  joypad.set({}, 2)
end

local function find_yoshi_slot()
  memory.usememorydomain("WRAM")
  for s = 0, 11 do
    if rd(0x14C8 + s) == 8 and rd(0x9E + s) == 0x35 then return s end
  end
  return nil
end

local function active_slots()
  local t = {}
  for s = 0, 11 do
    if rd(0x14C8 + s) ~= 0 then
      t[#t + 1] = string.format("%d:%02X/%02X", s, rd(0x9E + s), rd(0x14C8 + s))
    end
  end
  return t
end

local function active_count()
  local n = 0
  for s = 0, 11 do if rd(0x14C8 + s) ~= 0 then n = n + 1 end end
  return n
end

local function boot_fresh()
  emu.limitframerate(false)
  memory.usememorydomain("WRAM")
  info("boot_clean frame=" .. emu.framecount())
  adv(420)
  press("Start", 1, 1)
  adv(120)
  press("A", 1, 1)
  adv(90)
  press("Down", 1, 1)
  adv(10)
  press("A", 1, 1)
  adv(400)
  for _ = 1, 200 do
    if rd(0x1DF5) == 0 then break end
    adv(4)
  end
  press("B", 2, 2)
  for _ = 1, 100 do
    adv(10)
    if rd(0x0100) == 0x0E then break end
  end
  adv(60)
  hold({ Right = true }, 30, 1)
  adv(40)
  press("A", 3, 1)
  adv(40)
  for _ = 1, 100 do
    adv(10)
    if rd(0x0100) == 0x14 then break end
  end
  adv(60)
  local fy = nil
  for frame = 1, 1200 do
    joypad.set({ Right = true }, 1)
    if frame % 22 < 3 then joypad.set({ Right = true, A = true }, 1) end
    emu.frameadvance()
    fy = find_yoshi_slot()
    if fy then
      info("free_yoshi_found slot=" .. fy .. " at_level_frame=" .. frame)
      break
    end
    if rd(0x0100) ~= 0x14 then break end
  end
  release_all()
  for _ = 1, 100 do
    adv(5)
    if rd(0x1426) ~= 0 then break end
  end
  for _ = 1, 10 do
    press("B", 2, 2)
    adv(15)
    if rd(0x1426) == 0 then break end
  end
  adv(30)
  release_all()
  return fy
end

local function load_fixture()
  emu.limitframerate(false)
  release_all()
  memory.usememorydomain("WRAM")
  savestate.load(fixture_path)
  adv(2)
  memory.usememorydomain("WRAM")
  return find_yoshi_slot(), rd(0x0F65)
end

local function mount_jump(fy, lx)
  wr(0xE4 + lx, x16(fy) & 0xFF)
  wr(0x14E0 + lx, (x16(fy) >> 8) & 0xFF)
  wr(0xD8 + lx, (y16(fy) + 16) & 0xFF)
  wr(0x14D4 + lx, ((y16(fy) + 16) >> 8) & 0xFF)
  wr(0xAA + lx, 0)
  wr(0xB6 + lx, 0)
  -- Placing Luigi beside Yoshi can mount him without input; wait for either
  -- mount or a grounded stance, then tap A once. P2 A now dismounts while
  -- riding, so holding it would remount/dismount.
  local mounted_at = nil
  for _ = 1, 30 do
    emu.frameadvance()
    if rd(0x160E + lx) ~= 0 then mounted_at = 0; break end
    if (rd(0x1588 + lx) & 4) ~= 0 and (rd(0x1588 + fy) & 4) ~= 0
        and rd(0x14C8 + fy) == 8 then break end
  end
  release_all()
  if not mounted_at then
    for i = 1, 30 do
      if i == 1 then joypad.set({ A = true }, 2) else joypad.set({}, 2) end
      emu.frameadvance()
      if rd(0x160E + lx) ~= 0 then mounted_at = i; break end
    end
  end
  release_all()
  return mounted_at
end

local function spawn_enemy(slot, lx)
  wr(0x9E + slot, 0x1A)
  wr(0x14C8 + slot, 8)
  wr(0xC2 + slot, 0)
  wr(0x154C + slot, 0)
  wr(0x1540 + slot, 0)
  wr(0x1588 + slot, 0)
  wr(0xAA + slot, 0)
  wr(0xB6 + slot, 0)
  wr(0x157C + slot, 0)
  wr(0x160E + slot, 0)
  local px, py = x16(lx), y16(lx)
  wr(0xE4 + slot, px & 0xFF)
  wr(0x14E0 + slot, (px >> 8) & 0xFF)
  wr(0xD8 + slot, py & 0xFF)
  wr(0x14D4 + slot, (py >> 8) & 0xFF)
end

-- Setup modes:
--   base           : fixture, free Yoshi, Luigi not riding
--   ride           : fixture, mounted and settled
--   ctrl_noyoshi   : mounted position with Yoshi hidden (same player position as ride)
--   free_yoshi     : mounted position, Yoshi unpinned/unridden (pinned in place, $160E=0)
--   busy           : base/ride plus 7-9 active Piranha Plants (id 1A) on screen
--   busy_ride      : ride plus same enemies
-- busy=9 adds a 9th enemy (slot 8, reuse hidden Yoshi slot) so hidden-Yoshi
-- control matches ride_busy11's 11 active sprites without riding.
local function setup_state(riding, busy, hide_yoshi, free_yoshi)
  -- busy is false/nil, 7 (10 active), 8 (11 active), or 9 (11 active without Yoshi)
  local fy, lx = load_fixture()
  local ok = true
  local mounted_at = nil
  local pin_yx, pin_yy = nil, nil
  if riding then
    mounted_at = mount_jump(fy, lx)
    adv(90) -- settle on ground with YoshiFollow active
    if not (rd(0x160E + lx) == fy + 1 and (rd(0x1588 + lx) & 4) ~= 0) then ok = false end
  end
  if free_yoshi then
    pin_yx, pin_yy = x16(fy), y16(fy)
    wr(0x160E + lx, 0)
    wr(0x18E2, 0)
    wr(0x14C8 + fy, 8)
    wr(0x154C + fy, 0xFF)
  end
  if hide_yoshi then
    wr(0x160E + lx, 0)
    wr(0x14C8 + fy, 0)
    wr(0x18E2, 0)
    adv(3)
  end
  local spawn_base = "none"
  local spawn_sig = "none"
  if busy then
    -- Classic upright Piranha Plants (id 1A) on screen, clear of both players:
    -- screen x 144..242, screen y 160 (ground surface is y ~176).
    -- busy=9 keeps the first 8 at the busy=8 positions and puts the 9th at
    -- screen x 144, y 128 so all 9 stay on screen and clear of both players.
    local count = busy
    local slots = count >= 9 and { 0, 1, 2, 3, 4, 5, 6, 10, 8 }
      or count >= 8 and { 0, 1, 2, 3, 4, 5, 6, 10 }
      or { 0, 1, 2, 3, 4, 5, 10 }
    local spacing = count >= 8 and 14 or 16
    local cx, cy = camx(), camy()
    spawn_base = string.format("first=%d,%d spacing=%d", cx + 144, cy + 160, spacing)
    spawn_sig = string.format("n=%d %s", count, spawn_base)
    if count == 9 then spawn_sig = spawn_sig .. string.format(" extra=%d,%d", cx + 144, cy + 128) end
    for i = 1, count do
      local sl = slots[i]
      spawn_enemy(sl, lx)
      wr(0x1570 + sl, 0)
      local sx = cx + 144 + (i - 1) * spacing
      local sy = cy + 160
      if count == 9 and i == 9 then sx = cx + 144; sy = cy + 128 end
      wr(0xE4 + sl, sx & 0xFF)
      wr(0x14E0 + sl, (sx >> 8) & 0xFF)
      wr(0xD8 + sl, sy & 0xFF)
      wr(0x14D4 + sl, (sy >> 8) & 0xFF)
      wr(0xB6 + sl, 0)
      wr(0xAA + sl, 0)
    end
    adv(10)
  end
  if free_yoshi then
    -- Keep Yoshi active at the mounted position but unridden for the whole run.
    wr(0x160E + lx, 0)
    wr(0x18E2, 0)
    wr(0x14C8 + fy, 8)
    wr(0x154C + fy, 0xFF)
    wr(0xE4 + fy, pin_yx & 0xFF)
    wr(0x14E0 + fy, (pin_yx >> 8) & 0xFF)
    wr(0xD8 + fy, pin_yy & 0xFF)
    wr(0x14D4 + fy, (pin_yy >> 8) & 0xFF)
  end
  memory.usememorydomain("WRAM")
  return {
    fy = fy, lx = lx, ok = ok, mounted_at = mounted_at,
    mode = rd(0x0100), flags = rd(0x0F63), riding = rd(0x160E + lx),
    active = active_count(), slots = table.concat(active_slots(), ","),
    lx16 = x16(lx), ly16 = y16(lx), yx16 = x16(fy), yy16 = y16(fy),
    p1x = p1x(), p1y = p1y(), camx = camx(), camy = camy(),
    spawn_base = spawn_base, spawn_sig = spawn_sig,
  }
end

local function pin_free_yoshi(st)
  wr(0x14C8 + st.fy, 8)
  wr(0x160E + st.lx, 0)
  wr(0x18E2, 0)
  wr(0x154C + st.fy, 0xFF)
  wr(0xE4 + st.fy, st.yx16 & 0xFF)
  wr(0x14E0 + st.fy, (st.yx16 >> 8) & 0xFF)
  wr(0xD8 + st.fy, st.yy16 & 0xFF)
  wr(0x14D4 + st.fy, (st.yy16 >> 8) & 0xFF)
end

local function input_for_step(mode, i)
  if mode == "idle" then return {} end
  if mode == "walk" then
    if ((i - 1) % 48) < 24 then return { Right = true } else return { Left = true } end
  end
  return {}
end

local perf = {}
local function run_tick_wall(label, riding, busy, hide_yoshi, free_yoshi, input_mode, realtime)
  local st = setup_state(riding, busy, hide_yoshi, free_yoshi)
  release_all()
  local n = CFG.frames
  local p13, p14 = rd(0x13), rd(0x14)
  local t13, t14, z13, z14 = 0, 0, 0, 0
  local jump14 = 0
  local pre_lives4, pre_lives5 = rd(0x0DB4), rd(0x0DB5)
  local prev_l4, prev_l5 = pre_lives4, pre_lives5
  local deaths, out_frames = 0, (st.mode == 0x14) and 0 or 1
  local fc0 = emu.framecount()
  if realtime then emu.limitframerate(true) else emu.limitframerate(false) end
  local wall0 = os.clock()
  local max_dt, over25 = 0, 0
  local last_wall = wall0
  for i = 1, n do
    if free_yoshi then pin_free_yoshi(st) end
    joypad.set(input_for_step(input_mode, i), 2)
    emu.frameadvance()
    local l4, l5 = rd(0x0DB4), rd(0x0DB5)
    if l4 < prev_l4 then deaths = deaths + (prev_l4 - l4) end
    if l5 < prev_l5 then deaths = deaths + (prev_l5 - l5) end
    prev_l4, prev_l5 = l4, l5
    if rd(0x0100) ~= 0x14 then out_frames = out_frames + 1 end
    local c13, c14 = rd(0x13), rd(0x14)
    if c13 == p13 then z13 = z13 + 1 else t13 = t13 + ((c13 - p13) & 0xFF) end
    if c14 == p14 then z14 = z14 + 1 else
      local d14 = (c14 - p14) & 0xFF
      t14 = t14 + d14
      if d14 ~= 1 then jump14 = jump14 + 1 end
    end
    p13, p14 = c13, c14
    if realtime then
      local now = os.clock()
      local dt = now - last_wall
      if dt > max_dt then max_dt = dt end
      if dt > 0.025 then over25 = over25 + 1 end
      last_wall = now
    end
  end
  local wall = os.clock() - wall0
  local fcd = emu.framecount() - fc0
  emu.limitframerate(false)
  release_all()
  local end_active = active_count()
  local end_mode = rd(0x0100)
  local end_flags = rd(0x0F63)
  local end_lives4, end_lives5 = rd(0x0DB4), rd(0x0DB5)
  local end_ride = rd(0x160E + st.lx)
  local end_lx, end_ly = x16(st.lx), y16(st.lx)
  local end_p1x, end_p1y = p1x(), p1y()
  local in_level = (st.mode == 0x14) and (end_mode == 0x14) and out_frames == 0
    and end_ly >= 0 and end_ly < 1000
    and end_p1y >= 0 and end_p1y < 1000
  log(string.format(
    "COND %s kind=%s input=%s frames=%d fcount_delta=%d ticks14=%d lag14=%d lag_frames=%d jump_frames14=%d ticks13=%d lag13=%d wall_s=%.4f ms_per_frame=%.4f emu_fps=%.2f max_frame_ms=%.2f frames_gt25ms=%d deaths=%d out_frames=%d pre_lives=%d,%d end_lives=%d,%d pre_active=%d end_active=%d pre_mode=%02X end_mode=%02X pre_0F63=%02X end_0F63=%02X pre_160E=%d end_160E=%d pre_L=%d,%d pre_Y=%d,%d pre_P1=%d,%d end_L=%d,%d end_P1=%d,%d in_level=%s",
    label, realtime and "realtime" or "unlimited", input_mode, n, fcd, t14, n - t14, z14, jump14, t13, n - t13,
    wall, wall * 1000 / n, n / wall, max_dt * 1000, over25, deaths, out_frames,
    pre_lives4, pre_lives5, end_lives4, end_lives5,
    st.active, end_active, st.mode, end_mode, st.flags, end_flags,
    st.riding, end_ride, st.lx16, st.ly16, st.yx16, st.yy16, st.p1x, st.p1y,
    end_lx, end_ly, end_p1x, end_p1y, tostring(in_level)))
  log(string.format("STATE %s setup_ok=%s mounted_at=%s active=%d slots=%s cam=%d,%d L=%d,%d Y=%d,%d P1=%d,%d spawn=%s flags=%02X mode=%02X",
    label, tostring(st.ok), tostring(st.mounted_at), st.active, st.slots,
    st.camx, st.camy, st.lx16, st.ly16, st.yx16, st.yy16, st.p1x, st.p1y, st.spawn_sig, st.flags, st.mode))
  if realtime then perf[label] = { lag = n - t14, ticks = t14 } end
  return st
end

local function oam_stats()
  local written, visible = 0, 0
  for i = 0, 63 do
    local y = rd(0x301 + i * 4)
    if y ~= 0xF0 then
      written = written + 1
      if y < 0xE8 then visible = visible + 1 end
    end
  end
  return written, visible
end

local function read_yoshi_vram()
  memory.usememorydomain("VRAM")
  local t = {}
  local addrs = { 0xC480, 0xC680, 0xC4C0, 0xC6C0 }
  for _, a in ipairs(addrs) do
    for i = 0, 63 do t[#t + 1] = rd(a + i) end
  end
  memory.usememorydomain("WRAM")
  return t
end

local function run_oam_dma(label, riding, busy, hide_yoshi, free_yoshi, input_mode)
  local st = setup_state(riding, busy, hide_yoshi, free_yoshi)
  release_all()
  local fy, lx = st.fy, st.lx
  local prev_oam = {}
  for i = 0, 255 do prev_oam[i] = rd(0x300 + i) end
  local prev_vram = read_yoshi_vram()
  local n = CFG.sample_frames
  local sum_written, sum_visible, sum_active = 0, 0, 0
  local max_active, max_visible = 0, 0
  local sum_oam_changed, frames_oam_changed = 0, 0
  local sum_vram_changed, frames_vram_changed = 0, 0
  -- settle one frame with input for stats continuity
  emu.limitframerate(false)
  for i = 1, n do
    if free_yoshi then pin_free_yoshi(st) end
    joypad.set(input_for_step(input_mode, i), 2)
    emu.frameadvance()
    memory.usememorydomain("WRAM")
    local active = active_count()
    local written, visible = oam_stats()
    sum_active = sum_active + active
    sum_written = sum_written + written
    sum_visible = sum_visible + visible
    if active > max_active then max_active = active end
    if visible > max_visible then max_visible = visible end
    local oam_changed = 0
    for b = 0, 255 do
      local v = rd(0x300 + b)
      if v ~= prev_oam[b] then oam_changed = oam_changed + 1; prev_oam[b] = v end
    end
    sum_oam_changed = sum_oam_changed + oam_changed
    if oam_changed > 0 then frames_oam_changed = frames_oam_changed + 1 end
    local vram = read_yoshi_vram()
    local vchg = 0
    for b = 1, #vram do
      if vram[b] ~= prev_vram[b] then vchg = vchg + 1; prev_vram[b] = vram[b] end
    end
    sum_vram_changed = sum_vram_changed + vchg
    if vchg > 0 then frames_vram_changed = frames_vram_changed + 1 end
  end
  release_all()
  memory.usememorydomain("WRAM")
  local ybase = rd(0x15EA + fy)
  local ytile1 = rd(0x302 + ybase)
  local ytile2 = rd(0x306 + ybase)
  local ydir = rd(0x157C + fy)
  local lbase = rd(0x15EA + lx)
  log(string.format(
    "OAM %s input=%s frames=%d active_avg=%.2f active_max=%d oam_written_avg=%.2f oam_visible_avg=%.2f oam_visible_max=%d oam_bytes_changed_avg=%.2f oam_frames_changed=%d vram_yoshi_bytes_changed_avg=%.2f vram_yoshi_frames_changed=%d yoshi_oam_base=%d yoshi_oam_tiles=%02X,%02X luigi_oam_base=%d end_160E=%d end_0F63=%02X end_mode=%02X",
    label, input_mode, n, sum_active / n, max_active, sum_written / n, sum_visible / n,
    max_visible, sum_oam_changed / n, frames_oam_changed, sum_vram_changed / n, frames_vram_changed,
    ybase, ytile1, ytile2, lbase, rd(0x160E + lx), rd(0x0F63), rd(0x0100)))
end

local function snap_state(fy, lx)
  local ly = rd(0x15EA + lx)
  local yb = rd(0x15EA + fy)
  return {
    x = x16(lx), y = y16(lx), vx = s8(0xB6 + lx), vy = s8(0xAA + lx),
    dir = rd(0x157C + lx),
    oam_x = rd(0x300 + ly), oam_y = rd(0x301 + ly),
    yx = x16(fy), yy = y16(fy), ydir = rd(0x157C + fy),
    yoam_x = rd(0x300 + yb), yoam_y = rd(0x301 + yb),
  }
end

local function run_latency(label, riding, test)
  local st = setup_state(riding, false, false)
  local fy, lx = st.fy, st.lx
  release_all()
  adv(30)
  if test == "left" then
    -- Step right into open air first, stop, then measure standing-start Left
    -- (the fixture start position is too close to the left-hand obstacle).
    for _ = 1, 24 do joypad.set({ Right = true }, 2); emu.frameadvance() end
    release_all()
    adv(20)
  end
  local start
  if test == "turnaround" then
    -- Build rightward speed first, then issue Left and watch both players.
    for _ = 1, 20 do joypad.set({ Right = true }, 2); emu.frameadvance() end
    release_all()
    start = snap_state(fy, lx)
    for i = 1, 20 do
      joypad.set({ Left = true }, 2)
      emu.frameadvance()
      joypad.set({}, 2)
      local s = snap_state(fy, lx)
      if not start.move_frame and s.x ~= start.x then start.move_frame = i end
      if not start.neg_frame and s.vx < 0 then start.neg_frame = i end
      if not start.dir_frame and s.dir ~= start.dir then start.dir_frame = i end
      if not start.oam_frame and s.oam_x ~= start.oam_x then start.oam_frame = i end
      if not start.ymove_frame and s.yx ~= start.yx then start.ymove_frame = i end
      if not start.ydir_frame and s.ydir ~= start.ydir then start.ydir_frame = i end
      if not start.yoam_frame and s.yoam_x ~= start.yoam_x then start.yoam_frame = i end
    end
  else
    start = snap_state(fy, lx)
    -- While riding, B jumps/flutters and A dismounts (P1 parity).
    local btn = (test == "right" and "Right") or (test == "left" and "Left")
      or ((riding and "B") or "A")
    for i = 1, 15 do
      joypad.set({ [btn] = true }, 2)
      emu.frameadvance()
      joypad.set({}, 2)
      local s = snap_state(fy, lx)
      if test == "A" then
        if not start.move_frame and s.y ~= start.y then start.move_frame = i end
        if not start.neg_frame and s.vy < 0 then start.neg_frame = i end
        if not start.oam_frame and s.oam_y ~= start.oam_y then start.oam_frame = i end
        if not start.ymove_frame and s.yy ~= start.yy then start.ymove_frame = i end
        if not start.yoam_frame and s.yoam_y ~= start.yoam_y then start.yoam_frame = i end
      else
        if not start.move_frame and s.x ~= start.x then start.move_frame = i end
        local moving = ((test == "left") and (s.vx < 0)) or ((test == "right") and (s.vx > 0))
        if not start.neg_frame and moving then start.neg_frame = i end
        if not start.dir_frame and s.dir ~= start.dir then start.dir_frame = i end
        if not start.oam_frame and s.oam_x ~= start.oam_x then start.oam_frame = i end
        if not start.ymove_frame and s.yx ~= start.yx then start.ymove_frame = i end
        if not start.ydir_frame and s.ydir ~= start.ydir then start.ydir_frame = i end
        if not start.yoam_frame and s.yoam_x ~= start.yoam_x then start.yoam_frame = i end
      end
    end
  end
  release_all()
  memory.usememorydomain("WRAM")
  local function lat(v) return v and tostring(v) or "-1" end
  log(string.format(
    "LAT %s test=%s frames_to_L_pos=%s frames_to_L_speed=%s frames_to_L_dir=%s frames_to_L_oam=%s frames_to_Y_pos=%s frames_to_Y_dir=%s frames_to_Y_oam=%s start_L=%d,%d vx=%d dir=%d start_Y=%d,%d ydir=%d end_L=%d,%d end_Y=%d,%d end_160E=%d end_0F63=%02X",
    label, test, lat(start.move_frame), lat(start.neg_frame), lat(start.dir_frame),
    lat(start.oam_frame), lat(start.ymove_frame), lat(start.ydir_frame), lat(start.yoam_frame),
    start.x, start.y, start.vx, start.dir, start.yx, start.yy, start.ydir,
    x16(lx), y16(lx), x16(fy), y16(fy), rd(0x160E + lx), rd(0x0F63)))
end

local function run_all()
  emu.limitframerate(false)
  memory.usememorydomain("WRAM")
  info(string.format("host_api os.clock=%.3f os.time=%d", os.clock(), os.time()))
  local fy = boot_fresh()
  local lx = rd(0x0F65)
  if not fy then log("ABORT no_yoshi_slot"); return end
  info(string.format("boot fy=%d lx=%d mode=%02X flags=%02X L=%d,%d Y=%d,%d P1=%d,%d cam=%d,%d",
    fy, lx, rd(0x0100), rd(0x0F63), x16(lx), y16(lx), x16(fy), y16(fy), p1x(), p1y(), camx(), camy()))
  local ok, res = pcall(function() return savestate.save(fixture_path) end)
  info(string.format("fixture_saved ok=%s path=%s res=%s", tostring(ok), fixture_path, tostring(res)))
  if not ok then log("ABORT fixture_save_failed"); return end

  -- 1) Unlimited-speed tick / host timing (fresh fixture each condition).
  -- Quiet scenes keep base/ride/ctrl_noyoshi; busy scenes compare ride vs
  -- ctrl_noyoshi at the same mounted position/camera/spawn (busy=7 -> 10
  -- active sprites, busy=8 -> 11 active sprites), repeated in alternating order.
  local quiet_conditions = {
    { "base_idle",        false, false, false, "idle" },
    { "ride_idle",        true,  false, false, "idle" },
    { "base_walk",        false, false, false, "walk" },
    { "ride_walk",        true,  false, false, "walk" },
    { "ctrl_noyoshi_walk",true,  false, true,  "walk" },
  }
  -- pair = { ride_label, ctrl_label, ride_busy, ctrl_busy, ctrl_hide, ctrl_free }
  local busy_pairs = {
    { "ride_busy10_walk", "ctrl_noyoshi_busy10_walk", 7, 7, true, false },
    { "ride_busy10_walk", "free_yoshi_busy10_walk", 7, 7, false, true },
    { "ride_busy11_walk", "ctrl_noyoshi_busy11_walk", 8, 8, true, false },
    { "ride_busy11_walk", "ctrl_noyoshi_busy11_plus_walk", 8, 9, true, false },
    { "ride_busy11_walk", "free_yoshi_busy11_walk", 8, 8, false, true },
  }
  local function busy_list(rep)
    local out = {}
    for _, p in ipairs(busy_pairs) do
      local ride = { p[1], true, p[3], false, false, "walk", p[1] }
      local ctrl = { p[2], true, p[4], p[5], p[6], "walk", p[2] }
      if rep % 2 == 1 then
        out[#out + 1] = ride; out[#out + 1] = ctrl
      else
        out[#out + 1] = ctrl; out[#out + 1] = ride
      end
    end
    return out
  end
  local function run_busy_ticks(tag, realtime)
    for rep = 1, 2 do
      local sts = {}
      for _, c in ipairs(busy_list(rep)) do
        if not sts[c[7]] then
          local label = string.format("%s_r%d_%s", tag, rep, c[1])
          sts[c[7]] = run_tick_wall(label, c[2], c[3], c[4], c[5], c[6], realtime)
        end
      end
      for _, p in ipairs(busy_pairs) do
        local a, b = sts[p[1]], sts[p[2]]
        local same = a ~= nil and b ~= nil
          and a.lx16 == b.lx16 and a.ly16 == b.ly16
          and a.p1x == b.p1x and a.p1y == b.p1y
          and a.camx == b.camx and a.camy == b.camy
          and a.spawn_base == b.spawn_base
        log(string.format("ANCHOR tag=%s rep=%d pair=%s/%s same_setup=%s ride_active=%d ctrl_active=%d ride_L=%d,%d ctrl_L=%d,%d cam=%d,%d ride_spawn=%s ctrl_spawn=%s",
          tag, rep, p[1], p[2], tostring(same),
          a and a.active or -1, b and b.active or -1,
          a and a.lx16 or -1, a and a.ly16 or -1,
          b and b.lx16 or -1, b and b.ly16 or -1,
          a and a.camx or -1, a and a.camy or -1,
          tostring(a and a.spawn_sig), tostring(b and b.spawn_sig)))
      end
    end
  end
  for _, c in ipairs(quiet_conditions) do
    run_tick_wall(c[1], c[2], c[3], c[4], false, c[5], false)
  end
  run_busy_ticks("unlim", false)
  -- 2) OAM / VRAM-DMA work indicators (unlimited).
  for _, c in ipairs(quiet_conditions) do
    run_oam_dma(c[1], c[2], c[3], c[4], false, c[5])
  end
  for rep = 1, 2 do
    for _, c in ipairs(busy_list(rep)) do
      run_oam_dma(string.format("r%d_%s", rep, c[1]), c[2], c[3], c[4], c[5], c[6])
    end
  end
  -- 3) Input-to-position / OAM latency.
  for _, label in ipairs({ "base", "ride" }) do
    local riding = (label == "ride")
    for _, test in ipairs({ "right", "left", "A", "turnaround" }) do
      run_latency(label, riding, test)
    end
  end
  -- 4) Real-time (60 fps throttle) timing on junkrat.
  for _, c in ipairs(quiet_conditions) do
    run_tick_wall(c[1], c[2], c[3], c[4], false, c[5], true)
  end
  run_busy_ticks("rt", true)
  for _, l in ipairs({ "base_idle", "ride_idle", "base_walk", "ride_walk" }) do
    local p = perf[l]
    log(string.format("%s lag_budget_quiet_%s lag=%s budget=2",
      (p and p.lag <= 2) and "PASS" or "FAIL", l, p and tostring(p.lag) or "missing"))
  end
  for rep = 1, 2 do
    local ride = perf[string.format("rt_r%d_ride_busy10_walk", rep)]
    local free = perf[string.format("rt_r%d_free_yoshi_busy10_walk", rep)]
    log(string.format("%s lag_budget_busy10_ride_r%d lag=%s budget=12",
      (ride and ride.lag <= 12) and "PASS" or "FAIL", rep, ride and tostring(ride.lag) or "missing"))
    log(string.format("%s lag_budget_busy10_ride_vs_free_r%d ride=%s free=%s diff<=12",
      (ride and free and (ride.lag - free.lag) <= 12) and "PASS" or "FAIL", rep,
      ride and tostring(ride.lag) or "missing", free and tostring(free.lag) or "missing"))
    local ride11 = perf[string.format("rt_r%d_ride_busy11_walk", rep)]
    local free11 = perf[string.format("rt_r%d_free_yoshi_busy11_walk", rep)]
    local plus11 = perf[string.format("rt_r%d_ctrl_noyoshi_busy11_plus_walk", rep)]
    local okrel = ride11 and free11 and plus11
      and math.abs(ride11.lag - free11.lag) <= 12
      and math.abs(ride11.lag - plus11.lag) <= 12
    log(string.format("%s lag_budget_busy11_scene_load_r%d ride=%s free=%s ctrl11=%s diff<=12",
      okrel and "PASS" or "FAIL", rep,
      ride11 and tostring(ride11.lag) or "missing",
      free11 and tostring(free11.lag) or "missing",
      plus11 and tostring(plus11.lag) or "missing"))
  end
end

local ok_main, msg_main = xpcall(run_all, debug.traceback)
if not ok_main then log("ABORT exception=" .. tostring(msg_main)) end
log("DONE")
logf:close()
client.exit()
