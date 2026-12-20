-- Web Powers menu row (part of Web Powers for GTA 6, v1.1.0): a power add-on pack for the WebShooters mod by dreddsy.
-- Tap D-pad down for the game's camera menu (Cinematic / First Person / Markers / Camera); while it is up this draws
-- WEB POWERS with a circle button (B on Xbox pads) next to it, and circle puts the web shooters on or off.
-- Buttons are read through the game's own controls, so any pad the game reads works.
-- Needs the "webpowers.toggle" hook in WebShooters' web_swing.luau (web_swing-hooks.patch, explained in the README).
-- Unofficial fan mod. Not affiliated with or endorsed by Marvel, Sony, Insomniac, Rockstar Games or Take-Two Interactive.
-- SPDX-License-Identifier: GPL-3.0-only  (full text: LICENSE, or web_powers/LICENSE.txt in the release zip; notices: NOTICE.md)
-- Written with Claude (Anthropic). Maintainer: tunersix.
-- Move or resize the row with the values below; VISE reloads the script when this file is saved.
local RIGHT = 41      -- gap from the screen's right edge to the circle icon's right edge (pixels at 1080p)
local BOTTOM = 248    -- height of the row's middle above the screen's bottom (pixels at 1080p): one row over CINEMATIC
local SIZE = 29       -- font size (pixels at 1080p); the window's height scales all three
local OPEN_DELAY = 0.42 -- seconds after D-pad down before the row comes up (the game's camera menu takes about this long)
local LINGER = 0.2      -- seconds the row stays after D-pad down is let go (about 5 frames at this frame rate)
local BOARD = vise.mm3_64("mint_skateboards_dsp_01a") -- vise-skate's board (if installed): the row hides while it is out

local J = vise.joaat
local function hashes(names) local t = {} for i, n in ipairs(names) do t[i] = J(n) end return t end
local DOWN = hashes({ "INPUT_FRONTEND_DOWN", "INPUT_INTERACT_OPTION2" })
local SHOULDERS = hashes({ "INPUT_FRONTEND_LB", "INPUT_SCRIPT_LB", "INPUT_GAME_MENU_TAB_LEFT", "INPUT_FRONTEND_RB", "INPUT_SCRIPT_RB", "INPUT_GAME_MENU_TAB_RIGHT" })
local MENU_KEYS = hashes({ "INPUT_FRONTEND_Y", "INPUT_FRONTEND_X", "INPUT_NEXT_CAMERA", "INPUT_FRONTEND_LB", "INPUT_FRONTEND_RB" })
-- circle as VISE's UI kit reads "back" (holding D-pad down is the game's radar mode: that one must not count)
local CIRCLE = { 0x308588E6, 0x22A3B800, 0x156F7119 }

local function down(h)
    local ok, r = pcall(vise.native.call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h)
    return ok and r == true
end
local function any(list) for _, h in ipairs(list) do if down(h) then return true end end return false end
-- a press the game saw since the last tick (a quick tap at a low frame rate can fall between two ticks)
local function tapped(list)
    for _, h in ipairs(list) do
        local ok, r = pcall(vise.native.call, "PAD::IS_CONTROL_JUST_PRESSED", "i32,u32->b", 0, h)
        if ok and r then return true end
    end
    return vise.input.pad_just_pressed ~= nil and vise.input.pad_just_pressed("B") == true -- VISE's own pad reader (SDL)
end
local function now() return vise.time.clock() end

local R = { logged = false, shown = false, until_t = 0, opened = 0, web = false, wasDown = false, wasCircle = false, wasMenu = false, font = nil,
            skate = false, skateT = 0 }
local function skating(t)
    if t - R.skateT < 0.5 then return R.skate end
    R.skateT = t
    local okp, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not okp or not ped then R.skate = false; return false end
    local okc, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not okc or not x then R.skate = false; return false end
    local oko, o = pcall(vise.native.call, "OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,b,b,b->h", x, y, z, 1.6, BOARD, false, false, false)
    local was = R.skate
    R.skate = oko and o ~= nil and o ~= 0
    if R.skate then -- on stop the skate mod hides the board and keeps it by him for the next start: a hidden board isn't skating
        local okv, vis = pcall(vise.native.call, "ENTITY::IS_ENTITY_VISIBLE", "h->b", o)
        R.skate = okv and vis == true
    end
    if R.skate ~= was then vise.log(R.skate and "webpowers menu: skateboard out: row hidden" or "webpowers menu: no skateboard: row back") end
    return R.skate
end
pcall(vise.events.on, "webswing.state", function(on) R.web = on == true end)

vise.on_tick(function()
    local t = now()
    local d, sh, c, m = any(DOWN), any(SHOULDERS), any(CIRCLE), any(MENU_KEYS)
    if skating(t) then R.shown = false; R.wasDown, R.wasCircle, R.wasMenu = d, c, m; return end
    if d and not R.wasDown and not sh then -- D-pad down alone (L1 / R1 + down are Kerosene's)
        R.shown = true; R.opened = t + OPEN_DELAY; R.closeAt = nil
    end
    -- gone the moment D-pad down is let go: read from the pad itself (the game stops reporting it once its menu is up)
    local held = d
    if vise.input.pad_connected ~= nil and vise.input.pad_connected() then
        local okh, h = pcall(vise.input.pad_is_down, "DPAD_DOWN"); if okh then held = h == true or d end
    end
    if R.shown and held then R.closeAt = nil
    elseif R.shown and not held then
        if t < R.opened then R.shown = false -- let go before it came up
        elseif not R.closeAt then R.closeAt = t + LINGER
        elseif t >= R.closeAt then R.shown = false; R.closeAt = nil end
    end
    if R.shown and t >= R.opened then
        if ((c and not R.wasCircle) or tapped(CIRCLE)) then
            vise.events.emit("webpowers.toggle"); vise.log("webpowers menu: circle -> web shooters " .. (R.web and "off" or "on"))
        end
    end
    R.wasDown, R.wasCircle, R.wasMenu = d, c, m
end)

local function disc(x, y, d, r, g, b, a) vise.ui.draw_rect(x - d / 2, y - d / 2, d, d, r, g, b, a, d / 2) end

pcall(vise.ui.on_hud, function()
    if not R.shown or now() < R.opened then return end
    local w, h = vise.ui.viewport_size()
    if not w or w <= 0 then return end
    local s = h / 1080
    local px = math.floor(SIZE * s + 0.5)
    if R.font == nil then local okf, f = pcall(vise.ui.load_font, "web_powers/CabinCondensed-Bold.ttf", px); R.font = okf and f or false end
    if not R.logged then R.logged = true; vise.log(string.format("webpowers menu: screen %dx%d, font %s", w, h, tostring(R.font))) end
    local fade = math.min(1, (now() - R.opened) / 0.15)
    local d = px * 0.96
    local cx, cy = w - RIGHT * s - d / 2, h - BOTTOM * s
    local label = R.web and "WEB POWERS  ON" or "WEB POWERS"
    local tw = #label * px * 0.50
    local tx, ty = cx - d / 2 - px * 0.36 - tw, cy - px * 0.55
    local font = R.font or nil
    vise.ui.draw_text(tx + 2 * s, ty + 2 * s, label, 0, 0, 0, 0.55 * fade, font)
    vise.ui.draw_text(tx, ty, label, 1, 1, 1, fade, font)
    disc(cx + 1.5 * s, cy + 1.5 * s, d, 0, 0, 0, 0.45 * fade)
    disc(cx, cy, d, 1, 1, 1, fade)
    disc(cx, cy, d * 0.62, 0.05, 0.05, 0.05, fade)
    disc(cx, cy, d * 0.40, 1, 1, 1, fade)
end)

pcall(function() vise.log("webpowers menu: pad " .. tostring(vise.input.pad_connected()) .. " via " .. tostring(vise.input.pad_backend()) .. " (" .. tostring(vise.input.pad_name()) .. ")") end)
vise.log("webpowers menu: ready: D-pad down (camera menu, row after " .. OPEN_DELAY .. " s), then circle = web shooters on / off; hidden while skating")
