-- Luigi Yoshi regression test. Run under BizHawk Lua with the patched ROM.
-- Paths are configurable here and in harness.lua (top of file).

local CFG = {
  harness_path = "C:/Users/kurob/bizhawk/harness.lua",
}
local H = dofile(CFG.harness_path)

local function scenario_mount_jump()
  local fy, lx = H.load_fixture("mount")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("mechanics_mount_jump", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  local ydir = H.rd(0x157C + fy)
  local ldir = H.rd(0x157C + lx)
  H.check("mechanics_mount_direction", ydir == (ldir ~ 1),
    string.format("ldir=%d ydir=%d", ldir, ydir))
  local exp_x = H.x16(lx) + (ydir == 0 and 2 or -2)
  local exp_y = H.y16(lx) - 16
  H.check("mechanics_yoshi_follow_pos", H.x16(fy) == exp_x and H.y16(fy) == exp_y,
    string.format("L=%d,%d Y=%d,%d exp=%d,%d", H.x16(lx), H.y16(lx), H.x16(fy), H.y16(fy), exp_x, exp_y))
  H.check("mechanics_yoshi_follow_speeds",
    H.rd(0xAA + fy) == 0 and H.rd(0xB6 + fy) == 0 and H.rd(0x1588 + fy) == 0,
    string.format("AA=%d B6=%d 1588=%02X", H.rd(0xAA + fy), H.rd(0xB6 + fy), H.rd(0x1588 + fy)))
  H.check_oam_invariants("mount")
  H.check_render("mount_custom_render", fy, H.rd(0x1602 + fy) & 0x0F, H.rd(0x157C + fy))
  H.shot("mount_jump")
end

local function scenario_side_touch()
  local fy, lx = H.load_fixture("side_touch")
  local lx0, ly0 = H.x16(lx), H.y16(lx)
  H.set_pos(fy, lx0 + 24, ly0 - 16)
  H.wr(0xAA + fy, 0)
  H.wr(0xB6 + fy, 0)
  H.wr(0x1588 + fy, 0)
  H.wr(0x154C + fy, 0)
  for _ = 1, 20 do emu.frameadvance() end
  H.set_pos(lx, lx0, ly0)
  H.wr(0xAA + lx, 0)
  H.wr(0xB6 + lx, 0)
  for _ = 1, 10 do
    emu.frameadvance()
    if (H.rd(0x1588 + lx) & 4) ~= 0 and (H.rd(0x1588 + fy) & 4) ~= 0 then break end
  end
  local touched = false
  local min_gap = 9999
  for _ = 1, 40 do
    joypad.set({ Right = true }, 2)
    emu.frameadvance()
    local gap = math.abs(H.x16(lx) - H.x16(fy))
    if gap < min_gap then min_gap = gap end
    if H.rd(0x160E + lx) ~= 0 then touched = true; break end
  end
  joypad.set({}, 2)
  H.check("mechanics_side_touch_rejected",
    not touched and H.rd(0x160E + lx) == 0 and H.rd(0x14C8 + fy) == 8,
    string.format("touched=%s 160E=%d min_gap=%d Lx=%d Yx=%d",
      tostring(touched), H.rd(0x160E + lx), min_gap, H.x16(lx), H.x16(fy)))
  H.check("mechanics_side_touch_made_contact", min_gap <= 24, "min_gap=" .. min_gap)
end

local function scenario_carry()
  local fy, lx = H.load_fixture("carry")
  H.wr(0x0DB9, H.rd(0x0DB9) | 0x80)
  local mounted_at = H.mount_fall(fy, lx, { max_frames = 24 })
  local flag_held = (H.rd(0x0DB9) & 0x80) ~= 0
  H.check("mechanics_carry_rejected",
    mounted_at == nil and H.rd(0x160E + lx) == 0 and H.rd(0x14C8 + fy) == 8,
    string.format("mounted_at=%s 160E=%d 0DB9=%02X", tostring(mounted_at),
      H.rd(0x160E + lx), H.rd(0x0DB9)))
  H.check("mechanics_carry_flag_held", flag_held, string.format("0DB9=%02X", H.rd(0x0DB9)))
  H.wr(0x0DB9, H.rd(0x0DB9) & 0x7F)
end

local function scenario_dismount()
  local fy, lx = H.load_fixture("dismount")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("dismount_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  local mount_y = H.y16(fy)
  local cleared_at, remount_at = H.dismount_and_watch(lx, 60)
  H.check("mechanics_dismount_clears_160E", cleared_at ~= nil,
    "cleared_at=" .. tostring(cleared_at))
  H.shot("dismount_cleared")
  H.check("mechanics_dismount_no_remount_60f", remount_at == nil,
    "remounted_at_frame=" .. tostring(remount_at))
  local cam_x = H.rd(0x1A) + 256 * H.rd(0x1B)
  local cam_y = H.rd(0x1C) + 256 * H.rd(0x1D)
  local ydx, ydy = H.x16(fy) - cam_x, H.y16(fy) - cam_y
  H.check("mechanics_dismount_yoshi_free_grounded_visible",
    H.rd(0x14C8 + fy) == 8 and H.rd(0xC2 + fy) == 0 and H.rd(0x18E2) == fy + 1
      and math.abs(H.y16(fy) - mount_y) <= 8
      and ydx >= 0 and ydx <= 0xFF and ydy >= 0 and ydy <= 0xFF,
    string.format("status=%02X C2=%02X 18E2=%d y=%d mount_y=%d screen=%d,%d",
      H.rd(0x14C8 + fy), H.rd(0xC2 + fy), H.rd(0x18E2), H.y16(fy), mount_y, ydx, ydy))
  H.shot("dismount_after_60")
end

local function scenario_remount_jump()
  local fy, lx = H.load_fixture("remount")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("remount_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  local cleared_at = H.dismount_until_clear(lx, 7)
  H.check("mechanics_remount_dismount_cleared", cleared_at ~= nil,
    "cleared_at=" .. tostring(cleared_at))
  local landed_at = nil
  for i = 1, 60 do
    if (H.rd(0x1588 + lx) & 4) ~= 0 and H.rd(0x154C + fy) == 0 then
      landed_at = i
      break
    end
    H.adv(1)
  end
  H.check("mechanics_remount_dismount_landed",
    landed_at ~= nil and H.rd(0x160E + lx) == 0,
    "landed_at=" .. tostring(landed_at))
  local remounted_at = H.mount_fall(fy, lx, { button = "A", max_frames = 24 })
  H.check("mechanics_controlled_jump_remount",
    remounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "remounted_at=" .. tostring(remounted_at))
  H.check_oam_invariants("remount")
  H.shot("remount_jump")
end

local function scenario_hurt()
  local fy, lx = H.load_fixture("hurt")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("hurt_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  H.spawn_spiny(9, lx)
  H.adv(3)
  H.check("mechanics_hurt_drops_yoshi", H.rd(0x160E + lx) == 0,
    "160E=" .. H.rd(0x160E + lx))
  H.check("mechanics_hurt_invuln", H.rd(0x1540 + lx) > 0,
    "1540=" .. H.rd(0x1540 + lx))
  H.check("mechanics_hurt_yoshi_free",
    H.rd(0x14C8 + fy) == 8 and H.rd(0xC2 + fy) == 0,
    string.format("status=%02X C2=%02X", H.rd(0x14C8 + fy), H.rd(0xC2 + fy)))
  H.check("mechanics_hurt_yoshi_launch", H.s8(0xAA + fy) < 0,
    "AA=" .. H.s8(0xAA + fy))
  H.shot("hurt_dropped")
  H.wr(0x14C8 + 9, 0)
  local landed_at = nil
  for i = 1, 180 do
    H.adv(1)
    if (H.rd(0x1588 + fy) & 4) ~= 0 then landed_at = i; break end
  end
  H.check("mechanics_hurt_yoshi_lands",
    landed_at ~= nil and H.rd(0x14C8 + fy) == 8,
    string.format("landed_at=%s status=%02X", tostring(landed_at), H.rd(0x14C8 + fy)))
  local remounted_at = H.mount_fall(fy, lx)
  H.check("mechanics_hurt_remount",
    remounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "remounted_at=" .. tostring(remounted_at))
  H.check_oam_invariants("hurt_remount")
  H.check_render("hurt_remount_render", fy, H.rd(0x1602 + fy) & 0x0F, H.rd(0x157C + fy))
  H.shot("hurt_remount")
end

local function scenario_death()
  local fy, lx = H.load_fixture("death")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("death_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  local lives_before = H.rd(0x0DB5)
  H.set_pos(lx, H.x16(lx), 0x0200)
  H.adv(3)
  local lives_after = H.rd(0x0DB5)
  H.check("mechanics_death_clears_riding", H.rd(0x160E + lx) == 0,
    "160E=" .. H.rd(0x160E + lx))
  H.check("mechanics_death_lives",
    ((lives_before - lives_after) & 0xFF) == 1,
    string.format("lives=%d->%d", lives_before, lives_after))
  H.check("mechanics_death_releases_yoshi",
    H.rd(0x14C8 + fy) == 8 and H.rd(0xC2 + fy) == 0,
    string.format("status=%02X C2=%02X", H.rd(0x14C8 + fy), H.rd(0xC2 + fy)))
  H.check("mechanics_death_player_flag", (H.rd(0x0F63) & 0x0C) == 0,
    string.format("0F63=%02X", H.rd(0x0F63)))
  H.shot("death_cleared")
end

local function scenario_two_yoshis()
  local fy, lx = H.load_fixture("two_yoshis")
  local extra = 6
  H.clone_yoshi(fy, extra, H.x16(fy) - 40, H.y16(fy))
  H.adv(20)
  local ys = H.yoshi_slots_active()
  H.check("mechanics_two_yoshis_coexist", #ys == 2,
    "count=" .. #ys .. " slots=" .. table.concat(ys, ","))
  H.check("mechanics_two_yoshis_vanilla_slot", H.rd(0x18E2) == extra + 1,
    "18E2=" .. H.rd(0x18E2))
  local vanilla_slot = H.rd(0x18E2) - 1
  local custom_slot = (vanilla_slot == extra) and fy or extra
  local custom_frame = H.rd(0x1602 + custom_slot)
  local vanilla_frame = H.rd(0x1602 + vanilla_slot)
  H.info(string.format("two_yoshis free vanilla=%d custom=%d frames_custom=%d frames_vanilla=%d",
    vanilla_slot, custom_slot, custom_frame, vanilla_frame))
  local base_custom = H.rd(0x15EA + custom_slot)
  local base_vanilla = H.rd(0x15EA + vanilla_slot)
  H.check("mechanics_two_yoshis_distinct_base",
    base_custom ~= base_vanilla,
    string.format("base_custom=%d base_vanilla=%d", base_custom, base_vanilla))
  H.check("mechanics_two_yoshis_frames_differ", custom_frame ~= vanilla_frame,
    string.format("custom=%d vanilla=%d", custom_frame, vanilla_frame))
  H.check_dma("dma_free_two_yoshis_custom", custom_slot, custom_frame,
    { not_frame_body = vanilla_frame })
  H.check_render("render_free_custom_yoshi", custom_slot, custom_frame, H.rd(0x157C + custom_slot))
  H.shot("two_yoshi_free")
  H.scan_oam_invariants("two_yoshi_free", 15)

  local mounted_at = H.mount_jump(fy, lx)
  H.check("mechanics_two_yoshis_mount_ridden",
    mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  local ys2 = H.yoshi_slots_active()
  H.check("mechanics_two_yoshis_after_mount",
    #ys2 == 2 and H.rd(0x14C8 + extra) == 8 and H.rd(0x18E2) == extra + 1,
    string.format("count=%d extra_status=%02X 18E2=%d",
      #ys2, H.rd(0x14C8 + extra), H.rd(0x18E2)))
  H.check_oam_invariants("two_yoshi_ridden")
  H.wait_grounded(lx, 60)
  H.set_walk_frames(3)
  for _ = 1, 2 do
    joypad.set({ Right = true }, 2)
    emu.frameadvance()
  end
  joypad.set({}, 2)
  local ridden_frame = H.rd(0x1602 + fy)
  local other_frame = H.rd(0x1602 + extra)
  H.check("two_yoshis_walk_frame_forced",
    ridden_frame == 3 and other_frame ~= 3,
    string.format("ridden=%d extra=%d", ridden_frame, other_frame))
  H.check_dma("dma_ridden_two_yoshis", fy, ridden_frame,
    { not_frame_body = other_frame })
  H.check_render("render_ridden_two_yoshis", fy, ridden_frame, H.rd(0x157C + fy))
  H.check_oam_invariants("two_yoshi_ridden_walk")
  H.restore_walk_frames()
  H.shot("two_yoshi_ridden")
end

local function scenario_two_yoshis_busy()
  -- Two Yoshis plus extra active sprites: pushes the OAM sprite window through
  -- every base offset (including the $B8..$CC and $F8/$FC edges) as it climbs.
  local fy, lx = H.load_fixture("two_yoshis_busy")
  local extra = 6
  H.clone_yoshi(fy, extra, H.x16(fy) - 40, H.y16(fy))
  local lx0, ly0 = H.x16(lx), H.y16(lx)
  local spawned = {}
  local offsets = { -64, -48, -32, 32, 48, 64 }
  for i, dx in ipairs(offsets) do
    local slot = i - 1
    H.spawn_spiny(slot, lx)
    H.set_pos(slot, lx0 + dx, ly0)
    spawned[#spawned + 1] = slot
  end
  H.adv(10)
  local ys = H.yoshi_slots_active()
  local n_active = 0
  for s = 0, 11 do
    if H.rd(0x14C8 + s) ~= 0 then n_active = n_active + 1 end
  end
  H.check("mechanics_busy_two_yoshis_coexist", #ys == 2,
    "yoshis=" .. #ys .. " active=" .. n_active)
  H.check("mechanics_busy_extra_sprites_alive", n_active >= 8,
    "active=" .. n_active .. " spawned=" .. #spawned)
  local max_base, max_slot = -1, -1
  for s = 0, 11 do
    if H.rd(0x14C8 + s) ~= 0 then
      local b = H.rd(0x15EA + s)
      if b > max_base then max_base, max_slot = b, s end
    end
  end
  H.info(string.format("two_yoshis_busy max_oam_base=%02X slot=%d active=%d",
    max_base, max_slot, n_active))
  H.check("mechanics_busy_oam_base_high",
    max_base >= 0xC0 and max_base <= 0xFC,
    string.format("max_base=%02X slot=%d", max_base, max_slot))
  H.check_oam_invariants("two_yoshi_busy")
  H.scan_oam_invariants("two_yoshi_busy", 40)
  H.shot("two_yoshi_busy")
end

local function oam_snapshot(addr, n)
  memory.usememorydomain("WRAM")
  local t = {}
  for i = 1, n do t[i] = H.rd(addr + i - 1) end
  return t
end

local function oam_snapshot_eq(a, b)
  for i = 1, #a do
    if a[i] ~= b[i] then return false, i - 1, a[i], b[i] end
  end
  return true
end

local function oam_pack_size4(addr)
  local s0, s1, s2, s3 = H.rd(addr), H.rd(addr + 1), H.rd(addr + 2), H.rd(addr + 3)
  return ((s3 << 6) | (s2 << 4) | (s1 << 2) | s0) & 0xFF
end

-- OAMResetRoutine is generated at boot in WRAM $7F:8000 (WRAM offset $18000):
-- LDA #$F0 / STA $0201 / STA $0205 ... / STA $03FD / RTL, clearing every OAM
-- Y byte before PickOAMSlot runs. Patching that immediate to $E8 makes the
-- whole $50-$FC sprite window read as occupied without spawning heavy filler
-- sprites. Redirecting the last STA ($03FD, base $FC) to $0201 leaves base $FC
-- free for the near-full SearchAlgorithm-candidate-$FC case.
local OAM_RESET_WRAM = 0x18000
local OAM_RESET_LAST_STA = OAM_RESET_WRAM + 384

local function oam_reset_patch(near_full)
  memory.usememorydomain("WRAM")
  local sig = H.read_hex(OAM_RESET_WRAM, 5)
  local last = H.read_hex(OAM_RESET_LAST_STA, 2)
  local ok = sig == "A9F08D0102" and last == "FD03"
  H.wr(OAM_RESET_WRAM + 1, 0xE8)
  if near_full then
    H.wr(OAM_RESET_LAST_STA, 0x01)
    H.wr(OAM_RESET_LAST_STA + 1, 0x02)
  else
    H.wr(OAM_RESET_LAST_STA, 0xFD)
    H.wr(OAM_RESET_LAST_STA + 1, 0x03)
  end
  return ok, sig .. "/" .. last
end

local function oam_reset_restore()
  memory.usememorydomain("WRAM")
  H.wr(OAM_RESET_WRAM + 1, 0xF0)
  H.wr(OAM_RESET_LAST_STA, 0xFD)
  H.wr(OAM_RESET_LAST_STA + 1, 0x03)
end

local function scenario_oam_full_case(tag, near_full)
  local fy, lx = H.load_fixture(tag)
  if fy == nil then
    H.check(tag .. "_setup_yoshi", false, "missing baseline yoshi")
    return
  end
  memory.usememorydomain("WRAM")
  local px, py = H.x16(fy), H.y16(fy)
  H.clone_yoshi(fy, 0, px, py)
  for s = 0, 11 do
    if s ~= lx and s ~= 0 then H.wr(0x14C8 + s, 0) end
  end
  local patched, sig = oam_reset_patch(near_full)
  H.check(tag .. "_oam_reset_patch", patched, "sig=" .. tostring(sig))
  if near_full then H.wr(0x03FD, 0xF0) end -- base $FC stays free
  H.wr(0x18DF, 0) -- CurrentYoshiSlot: keep slot 0 under YoshiDraw this frame
  H.wr(0x18E2, 0)
  local active_before = 0
  for s = 0, 11 do
    if H.rd(0x14C8 + s) ~= 0 then active_before = active_before + 1 end
  end
  H.check(tag .. "_setup_active", active_before == 2
      and H.rd(0x14C8 + 0) == 8 and H.rd(0x9E + 0) == 0x35,
    string.format("active=%d slot0_id=%02X slot0_status=%02X lx=%d",
      active_before, H.rd(0x9E + 0), H.rd(0x14C8 + 0), lx))
  local pre_04a0 = oam_snapshot(0x04A0, 4)
  emu.frameadvance()
  memory.usememorydomain("WRAM")
  local post_04a0 = oam_snapshot(0x04A0, 4)
  local base = H.rd(0x15EA + 0)
  local active_after = 0
  for s = 0, 11 do
    if H.rd(0x14C8 + s) ~= 0 then active_after = active_after + 1 end
  end
  local occupied = 0
  for y = 0x50, 0xFC, 4 do
    if H.rd(0x0301 + y) ~= 0xF0 then occupied = occupied + 1 end
  end
  H.check(tag .. "_yoshi_base_inbounds", base % 4 == 0 and base <= 0xF8,
    string.format("base=%02X active=%d occupied=%d/44", base, active_after, occupied))
  local hi_ok = H.rd(0x0400) == oam_pack_size4(0x0420)
    and H.rd(0x0401) == oam_pack_size4(0x0424)
    and H.rd(0x0402) == oam_pack_size4(0x0428)
    and H.rd(0x0403) == oam_pack_size4(0x042C)
  H.check(tag .. "_no_0400_oob_write", hi_ok,
    string.format("got=%02X%02X%02X%02X exp=%02X%02X%02X%02X",
      H.rd(0x0400), H.rd(0x0401), H.rd(0x0402), H.rd(0x0403),
      oam_pack_size4(0x0420), oam_pack_size4(0x0424),
      oam_pack_size4(0x0428), oam_pack_size4(0x042C)))
  local a0_ok, a0_idx, a0_pre, a0_post = oam_snapshot_eq(pre_04a0, post_04a0)
  H.check(tag .. "_no_04a0_oob_write", a0_ok,
    a0_ok and "unchanged" or string.format("addr=%04X pre=%02X post=%02X",
      0x04A0 + a0_idx, a0_pre, a0_post))
  H.check(tag .. "_oam_window_full", occupied == 44,
    "occupied=" .. occupied .. "/44 active=" .. active_after)
  -- A non-Yoshi multi-tile sprite must clamp at $F8 rather than write past $03FF.
  local ns = 1
  H.wr(0x14C8 + ns, 8)
  H.wr(0x9E + ns, 0x04)
  H.wr(0x1540 + ns, 0)
  H.wr(0x1588 + ns, 0)
  H.set_pos(ns, H.x16(fy), H.y16(fy))
  emu.frameadvance()
  memory.usememorydomain("WRAM")
  local nbase = H.rd(0x15EA + ns)
  H.check(tag .. "_non_yoshi_full_oam_base_clamped", nbase % 4 == 0 and nbase <= 0xF8,
    string.format("base=%02X", nbase))
  H.wr(0x14C8 + ns, 0)
  emu.frameadvance()
  H.check_oam_invariants(tag)
  oam_reset_restore()
end

local function scenario_oam_full()
  scenario_oam_full_case("oam_full", false)       -- $50-$FC all occupied
  scenario_oam_full_case("oam_near_full", true)   -- $50-$F8 occupied, $FC free
end

local function scenario_render_frames()
  local fy, lx = H.load_fixture("render")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("render_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  local anchor_x, anchor_y = H.x16(lx), H.y16(lx)
  H.info(string.format("render anchor L=%d,%d", anchor_x, anchor_y))
  local prev_head_top = nil
  local prev_head_bot = nil
  for f = 0, 12 do
    H.set_walk_frames(f)
    for _, dir in ipairs({ "right", "left" }) do
      H.set_pos(lx, anchor_x, anchor_y)
      H.wr(0xAA + lx, 0)
      H.wr(0xB6 + lx, 0)
      local buttons = (dir == "right") and { Right = true } or { Left = true }
      for _ = 1, 2 do
        joypad.set(buttons, 2)
        emu.frameadvance()
      end
      joypad.set({}, 2)
      local exp_ldir = (dir == "right") and 1 or 0
      local exp_ydir = exp_ldir ~ 1
      local got_frame = H.rd(0x1602 + fy)
      local got_ldir = H.rd(0x157C + lx)
      local got_ydir = H.rd(0x157C + fy)
      local grounded = (H.rd(0x1588 + lx) & 4) ~= 0
      H.check(string.format("render_setup_f%02d_%s", f, dir),
        got_frame == f and got_ldir == exp_ldir and got_ydir == exp_ydir and grounded,
        string.format("frame=%d ldir=%d ydir=%d grounded=%s",
          got_frame, got_ldir, got_ydir, tostring(grounded)))
      H.check_render(string.format("render_f%02d_%s", f, dir), fy, f, got_ydir)
      H.check_dma(string.format("dma_render_f%02d_%s", f, dir), fy, f,
        { prev_head_top = prev_head_top, prev_head_bot = prev_head_bot })
      if H.head_tile(f) ~= 0xFF then
        local hd = H.read_vram_head()
        prev_head_top = hd.top
        prev_head_bot = hd.bot
      end
      if f == 3 and dir == "right" then H.shot("render_f03_right") end
      if f == 10 and dir == "left" then H.shot("render_f10_left_hidden_head") end
    end
  end
  -- Out-of-range $1602 values ($0D/$0F) must clamp to frame 0 for render/DMA.
  for _, raw in ipairs({ 0x0D, 0x0F }) do
    H.set_walk_frames(raw)
    for _, dir in ipairs({ "right", "left" }) do
      H.set_pos(lx, anchor_x, anchor_y)
      H.wr(0xAA + lx, 0)
      H.wr(0xB6 + lx, 0)
      local buttons = (dir == "right") and { Right = true } or { Left = true }
      for _ = 1, 2 do
        joypad.set(buttons, 2)
        emu.frameadvance()
      end
      joypad.set({}, 2)
      local exp_ldir = (dir == "right") and 1 or 0
      local exp_ydir = exp_ldir ~ 1
      local got_frame = H.rd(0x1602 + fy)
      local got_ldir = H.rd(0x157C + lx)
      local got_ydir = H.rd(0x157C + fy)
      local grounded = (H.rd(0x1588 + lx) & 4) ~= 0
      H.check(string.format("render_clamp_setup_%02X_%s", raw, dir),
        got_frame == raw and got_ldir == exp_ldir and got_ydir == exp_ydir and grounded,
        string.format("raw_frame=%02X ldir=%d ydir=%d grounded=%s",
          got_frame, got_ldir, got_ydir, tostring(grounded)))
      H.check_render(string.format("render_clamp_%02X_%s", raw, dir), fy, 0, got_ydir)
      H.check_dma(string.format("dma_render_clamp_%02X_%s", raw, dir), fy, 0)
    end
  end
  H.restore_walk_frames()
  H.shot("render_end")
end


-- Airborne contact rules matching vanilla Sprite35: require clip contact,
-- airborne, non-rising Y speed, not carrying (see carry scenario), not riding.
local function scenario_air_contact()
  local fy, lx = H.load_fixture("air_contact")
  for _ = 1, 30 do
    emu.frameadvance()
    if (H.rd(0x1588 + fy) & 4) ~= 0 then break end
  end
  -- No clip contact: airborne, falling, but 64px to the side of Yoshi.
  H.set_pos(lx, H.x16(fy) + 64, H.y16(fy) + 8)
  H.wr(0x1588 + lx, 0)
  H.wr(0xAA + lx, 0x20)
  H.wr(0xB6 + lx, 0)
  H.wr(0x160E + lx, 0)
  emu.frameadvance()
  H.check("mechanics_air_contact_no_clip_rejected",
    H.rd(0x160E + lx) == 0 and H.rd(0x14C8 + fy) == 8,
    string.format("160E=%d L=%d,%d Y=%d,%d", H.rd(0x160E + lx),
      H.x16(lx), H.y16(lx), H.x16(fy), H.y16(fy)))
  -- Overlapping clip, airborne, rising Y speed: rejected.
  H.set_pos(lx, H.x16(fy), H.y16(fy) + 8)
  H.wr(0x1588 + lx, 0)
  H.wr(0xAA + lx, 0xE0) -- -32
  H.wr(0xB6 + lx, 0)
  H.wr(0x160E + lx, 0)
  emu.frameadvance()
  H.check("mechanics_air_contact_rising_rejected",
    H.rd(0x160E + lx) == 0 and H.s8(0xAA + lx) < 0,
    string.format("160E=%d AA=%d", H.rd(0x160E + lx), H.s8(0xAA + lx)))
  -- Same clip overlap, airborne, falling (non-rising): accepted.
  H.set_pos(lx, H.x16(fy), H.y16(fy) + 8)
  H.wr(0x1588 + lx, 0)
  H.wr(0xAA + lx, 0x20)
  H.wr(0xB6 + lx, 0)
  H.wr(0x160E + lx, 0)
  emu.frameadvance()
  H.check("mechanics_air_contact_falling_accepted",
    H.rd(0x160E + lx) == fy + 1,
    string.format("160E=%d AA=%d", H.rd(0x160E + lx), H.s8(0xAA + lx)))
  H.check_oam_invariants("air_contact")
end

-- Spin-jump facing override in YoshiFollow: while spinning airborne, Luigi's
-- facing follows $14 bit 2 and Yoshi mirrors it the same frame.
local function scenario_spin_facing()
  local fy, lx = H.load_fixture("spin_facing")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("spin_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  local saved14 = H.rd(0x14)
  local saved0db9 = H.rd(0x0DB9)
  local x0, y0 = H.x16(lx), H.y16(lx)
  local seen = {}
  for parity = 0, 1 do
    H.wr(0x0DB9, saved0db9 | 0x01)
    local f = (saved14 & 0xFB) | (parity * 4)
    H.wr(0x14, f)
    -- Lift Luigi 8px so the ground bit stays clear when Jumping runs (otherwise
    -- Jumping clears the spin flag before YoshiFollow sees it).
    H.set_pos(lx, x0, y0 - 8)
    H.wr(0x1588 + lx, 0)
    H.wr(0xAA + lx, 0)
    H.wr(0xB6 + lx, 0)
    H.wr(0x157C + lx, 1 - parity)
    H.wr(0x157C + fy, parity)
    emu.frameadvance()
    local ldir = H.rd(0x157C + lx)
    local ydir = H.rd(0x157C + fy)
    local exp_x = H.x16(lx) + (ydir == 0 and 2 or -2)
    seen[parity] = ldir
    H.check(string.format("mechanics_spin_facing_sync_p%d", parity),
      ldir == parity and ydir == (parity ~ 1) and H.x16(fy) == exp_x,
      string.format("frame14=%02X ldir=%d ydir=%d Y=%d expX=%d air=%02X",
        H.rd(0x14), ldir, ydir, H.x16(fy), exp_x, H.rd(0x1588 + lx)))
  end
  H.check("mechanics_spin_facing_flips_with_frame", seen[0] ~= seen[1],
    string.format("p0=%d p1=%d", seen[0], seen[1]))
  H.wr(0x14, saved14)
  H.wr(0x0DB9, saved0db9)
  H.set_pos(lx, x0, y0)
  H.wr(0xAA + lx, 0)
  H.wr(0xB6 + lx, 0)
end

-- Dismount at the floating platform's left edge (fixture platform top y=336,
  -- grounded at x=840..872): hop side over the ledge vs Yoshi nudge over it.
local function scenario_dismount_ledge_hop()
  local fy, lx = H.load_fixture("dismount_ledge_hop")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("ledge_hop_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  H.wr(0x157C + lx, 1) -- Luigi faces right -> Yoshi dir 0 -> hop left
  H.set_pos(lx, 852, 320)
  H.wr(0xAA + lx, 0)
  H.wr(0xB6 + lx, 0)
  for _ = 1, 2 do emu.frameadvance() end
  local grounded = (H.rd(0x1588 + lx) & 4) ~= 0
  H.check("ledge_hop_setup",
    grounded and H.rd(0x160E + lx) == fy + 1 and H.rd(0x157C + fy) == 0
      and H.x16(fy) == H.x16(lx) + 2,
    string.format("grounded=%s 160E=%d ydir=%d L=%d,%d Y=%d,%d", tostring(grounded),
      H.rd(0x160E + lx), H.rd(0x157C + fy), H.x16(lx), H.y16(lx), H.x16(fy), H.y16(fy)))
  local y0, lx0, ly0 = H.y16(fy), H.x16(lx), H.y16(lx)
  local cleared_at, remount_at = H.dismount_and_watch(lx, 60)
  H.check("mechanics_ledge_hop_clears", cleared_at ~= nil,
    "cleared_at=" .. tostring(cleared_at))
  H.check("mechanics_ledge_hop_no_remount_60f", remount_at == nil,
    "remounted_at=" .. tostring(remount_at))
  H.check("mechanics_ledge_hop_yoshi_free",
    H.rd(0x14C8 + fy) == 8 and H.rd(0xC2 + fy) == 0 and H.rd(0x18E2) == fy + 1
      and H.rd(0x160E + lx) == 0,
    string.format("status=%02X C2=%02X 18E2=%d 160E=%d dY=%d",
      H.rd(0x14C8 + fy), H.rd(0xC2 + fy), H.rd(0x18E2), H.rd(0x160E + lx),
      H.y16(fy) - y0))
  H.info(string.format("ledge_hop trace Y %d,%d -> %d,%d L %d,%d -> %d,%d",
    lx0, y0, H.x16(fy), H.y16(fy), lx0, ly0, H.x16(lx), H.y16(lx)))
  H.check_oam_invariants("dismount_ledge_hop")
end

local function scenario_dismount_ledge_nudge()
  local fy, lx = H.load_fixture("dismount_ledge_nudge")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("ledge_nudge_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  H.wr(0x157C + lx, 0) -- Luigi faces left -> Yoshi dir 1 -> Yoshi nudged left
  H.set_pos(lx, 852, 320)
  H.wr(0xAA + lx, 0)
  H.wr(0xB6 + lx, 0)
  for _ = 1, 2 do emu.frameadvance() end
  local grounded = (H.rd(0x1588 + lx) & 4) ~= 0
  H.check("ledge_nudge_setup",
    grounded and H.rd(0x160E + lx) == fy + 1 and H.rd(0x157C + fy) == 1
      and H.x16(fy) == H.x16(lx) - 2,
    string.format("grounded=%s 160E=%d ydir=%d L=%d,%d Y=%d,%d", tostring(grounded),
      H.rd(0x160E + lx), H.rd(0x157C + fy), H.x16(lx), H.y16(lx), H.x16(fy), H.y16(fy)))
  local y0, x0, lx0, ly0 = H.y16(fy), H.x16(fy), H.x16(lx), H.y16(lx)
  local cleared_at, remount_at = H.dismount_and_watch(lx, 60)
  H.check("mechanics_ledge_nudge_clears", cleared_at ~= nil,
    "cleared_at=" .. tostring(cleared_at))
  H.check("mechanics_ledge_nudge_no_remount_60f", remount_at == nil,
    "remounted_at=" .. tostring(remount_at))
  H.check("mechanics_ledge_nudge_yoshi_free",
    H.rd(0x14C8 + fy) == 8 and H.rd(0xC2 + fy) == 0 and H.rd(0x18E2) == fy + 1
      and H.rd(0x160E + lx) == 0,
    string.format("status=%02X C2=%02X 18E2=%d 160E=%d dX=%d dY=%d",
      H.rd(0x14C8 + fy), H.rd(0xC2 + fy), H.rd(0x18E2), H.rd(0x160E + lx),
      H.x16(fy) - x0, H.y16(fy) - y0))
  H.info(string.format("ledge_nudge trace Y %d,%d -> %d,%d L %d,%d -> %d,%d",
    x0, y0, H.x16(fy), H.y16(fy), lx0, ly0, H.x16(lx), H.y16(lx)))
  H.check_oam_invariants("dismount_ledge_nudge")
end

local function scenario_wall_blocked_a_hold()
  -- Platform x=840..872 has a solid wall just left of x=852: facing right
  -- hops left into the wall, then holding A stretches the hop past $154C.
  local fy, lx = H.load_fixture("wall_blocked_a_hold")
  local mounted_at = H.mount_jump(fy, lx)
  H.check("wall_a_pre_mounted", mounted_at ~= nil and H.rd(0x160E + lx) == fy + 1,
    "mounted_at=" .. tostring(mounted_at))
  H.adv(2)
  H.wait_grounded(lx, 60)
  H.wr(0x157C + lx, 1) -- Luigi faces right -> Yoshi dir 0 -> hop left
  H.set_pos(lx, 852, 320)
  H.wr(0xAA + lx, 0)
  H.wr(0xB6 + lx, 0)
  for _ = 1, 2 do emu.frameadvance() end
  local grounded = (H.rd(0x1588 + lx) & 4) ~= 0
  H.check("wall_a_setup",
    grounded and H.rd(0x160E + lx) == fy + 1 and H.rd(0x157C + fy) == 0
      and H.x16(fy) == H.x16(lx) + 2,
    string.format("grounded=%s 160E=%d ydir=%d L=%d,%d Y=%d,%d", tostring(grounded),
      H.rd(0x160E + lx), H.rd(0x157C + fy), H.x16(lx), H.y16(lx), H.x16(fy), H.y16(fy)))
  local cleared_at, remount_at, landed_at = nil, nil, nil
  local blocked_seen = false
  local airborne_seen = false
  local min_dy = 9999
  for i = 1, 80 do
    local buttons
    if i <= 2 then buttons = { Down = true }
    elseif i == 3 then buttons = { Down = true, A = true }
    else buttons = { A = true } end
    joypad.set(buttons, 2)
    emu.frameadvance()
    local e = H.rd(0x160E + lx)
    if e == 0 and cleared_at == nil then cleared_at = i
    elseif e ~= 0 and cleared_at ~= nil and remount_at == nil then remount_at = i end
    if (H.rd(0x1588 + lx) & 2) ~= 0 then blocked_seen = true end
    if cleared_at ~= nil and e == 0 then
      local grounded_now = (H.rd(0x1588 + lx) & 4) ~= 0
      if not grounded_now then airborne_seen = true end
      if airborne_seen then
        local dy = H.y16(lx) - H.y16(fy)
        if dy < min_dy then min_dy = dy end
        if grounded_now and landed_at == nil then landed_at = i end
      end
    end
    if landed_at ~= nil then break end
  end
  joypad.set({}, 2)
  for i = 1, 30 do
    emu.frameadvance()
    if H.rd(0x160E + lx) ~= 0 and remount_at == nil then remount_at = "after_land+" .. i end
  end
  H.check("mechanics_wall_a_hold_clears", cleared_at ~= nil, "cleared_at=" .. tostring(cleared_at))
  H.check("mechanics_wall_a_hold_blocked", blocked_seen, "blocked=" .. tostring(blocked_seen))
  H.check("mechanics_wall_a_hold_rose_above", min_dy <= -16, "min_dy=" .. min_dy)
  H.check("mechanics_wall_a_hold_landed", landed_at ~= nil, "landed_at=" .. tostring(landed_at))
  H.check("mechanics_wall_a_hold_no_remount",
    remount_at == nil and H.rd(0x160E + lx) == 0,
    "remounted_at=" .. tostring(remount_at) .. " 160E=" .. H.rd(0x160E + lx))
  H.check("mechanics_wall_a_hold_yoshi_free",
    H.rd(0x14C8 + fy) == 8 and H.rd(0xC2 + fy) == 0 and H.rd(0x18E2) == fy + 1,
    string.format("status=%02X C2=%02X 18E2=%d",
      H.rd(0x14C8 + fy), H.rd(0xC2 + fy), H.rd(0x18E2)))
  H.check_oam_invariants("wall_blocked_a_hold")
  H.shot("wall_blocked_a_hold")
end

local function run_scenario(name, fn)
  H.log("== SCENARIO " .. name)
  H.release_all()
  memory.usememorydomain("WRAM")
  local ok, msg = pcall(fn)
  if not ok then H.fail_exception(name .. "_exception", msg) end
  H.restore_walk_frames()
  memory.usememorydomain("WRAM")
  H.release_all()
end

local ok_main, msg_main = xpcall(function()
  local fy = H.boot_fresh()
  H.check("boot_found_yoshi", fy ~= nil, "slot=" .. tostring(fy))
  H.assert_baseline("baseline", fy)
  H.walkframes_addr = H.find_walkframes_addr()
  H.check("harness_walkframes_table", H.walkframes_addr ~= nil,
    "addr=" .. (H.walkframes_addr and string.format("%06X", H.walkframes_addr) or "none"))
  H.save_fixture("baseline")
  H.shot("baseline_free")

  run_scenario("mount_jump", scenario_mount_jump)
  run_scenario("side_touch", scenario_side_touch)
  run_scenario("carry", scenario_carry)
  run_scenario("dismount", scenario_dismount)
  run_scenario("dismount_ledge_hop", scenario_dismount_ledge_hop)
  run_scenario("dismount_ledge_nudge", scenario_dismount_ledge_nudge)
  run_scenario("dismount_wall_a_hold", scenario_wall_blocked_a_hold)
  run_scenario("air_contact", scenario_air_contact)
  run_scenario("spin_facing", scenario_spin_facing)
  run_scenario("remount_jump", scenario_remount_jump)
  run_scenario("hurt", scenario_hurt)
  run_scenario("death", scenario_death)
  run_scenario("two_yoshis", scenario_two_yoshis)
  run_scenario("two_yoshis_busy", scenario_two_yoshis_busy)
  run_scenario("oam_full", scenario_oam_full)
  run_scenario("render_frames", scenario_render_frames)
end, debug.traceback)
if not ok_main then H.fail_exception("main", msg_main) end
H.restore_walk_frames()
H.log(string.format("SUMMARY pass=%d fail=%d expected_fail=%d",
  H.counts.pass, H.counts.fail, H.counts.expected_fail))
H.log("DONE")
H.close_log()
client.exit()
