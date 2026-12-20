-- Web Powers for GTA 6 (v1.1.0): Spider-Man-style web powers, an add-on for the WebShooters mod by dreddsy (web_swing.luau).
-- Unofficial fan mod. Not affiliated with or endorsed by Marvel, Sony, Insomniac, Rockstar Games or Take-Two Interactive.
-- SPDX-License-Identifier: GPL-3.0-only  (full text: LICENSE, or web_powers/LICENSE.txt in the release zip; notices: NOTICE.md)
-- Written with Claude (Anthropic). Maintainer: tunersix.
--
-- With the web shooters on:
--   hold D-pad left      = powers wheel (pick with either stick, let go to choose); B on the keyboard cycles them
--   hold L2 (right mouse) = aim a power; R2 (left mouse) while aiming = use it
--     WEB SHOT      people are knocked down and webbed to the spot for a few seconds; cars are slowed; props stuck
--     WEB PULL      the web sticks to a person, car or prop and reels it in for as long as R2 is held
--     GRAB & THROW  it floats in front of you and follows your aim; R2 again throws it where you look
--     WEB LINK      first shot tethers one thing to you (it is dragged along if it gets farther than the web is long); the second shot (a thing or a wall / the ground) ties them with slack web; hold R1 (Q) to reel them in, they stick when they touch; cover is off while the web shooters are on
-- Needs four small hooks in WebShooters' web_swing.luau (web_swing-hooks.patch, explained in the README).
-- Credits:
--   * WebShooters (github.com/dreddsy/GTA-6-Webshooters, GPL-3.0): the helper code (safe native calls, vector maths, camera,
--     ray test, rotation and screen projection), the idea of drawing webs with stretched strand models (two of a length, one
--     from each end) and the sounds, strand models and splash effect, which are read from the WebShooters install at runtime.
--   * Kerosene (github.com/ACDevkit/Kerosene, MIT): how people are knocked down, pushed and grabbed follows its Sandbox
--     (src/sandbox.cpp, research/sandbox/NOTES.md, tested on 1.0.2.1 under VODKA): TASK_KNOCKED_OUT, health given back,
--     mass-scaled pushes (APPLY_FORCE_TO_ENTITY type 1).
--   * VISE (github.com/letilav0/VISE, MIT): the Luau script host and API this runs on.
--   * Cabin Condensed font by Pablo Impallari and Igino Marini (SIL OFL 1.1, web_powers/OFL.txt).
-- Everything is undone when the script reloads or unloads.

local RANGE = 70        -- metres a power reaches
local HOLD_DIST = 4     -- metres in front of you a grabbed person / prop floats (vehicles: 7)
local THROW = 38        -- m/s a throw starts with (vehicles: 26)
local WEBBED_FOR = 6    -- seconds a web shot keeps someone stuck
local LINK_FOR = 15     -- seconds a web link holds once R1 has pulled it
local LINK_WAIT = 60    -- seconds a link waits (slack) for R1
local REEL = 8          -- m/s the web is reeled in while R1 is held
local TETHER = 30       -- metres: the longest a link's first web (the tether to you) can be
local TETHER_FOR = 30   -- seconds the tether holds if you never shoot the second one
local TETHER_PULL = 4   -- m/s: the most the tether drags it toward you
local WHEEL_SLOW = 0.35 -- game speed while the wheel is open (the weapon wheel slows time too)

local function log(s) vise.log("webpowers: " .. s) end
local failed = {}
local function call(name, sig, ...)
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if not r[1] then
        if not failed[name] then failed[name] = true; log(name .. " failed: " .. tostring(r[2])) end
        return nil
    end
    return table.unpack(r, 2, r.n)
end
local J = vise.joaat
local NOBODY = string.rep("\0", 16)
local function now() return vise.time.clock() end

-- ---- vectors ----
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function len(a) return math.sqrt(dot(a, a)) end
local function add(a, b, k) k = k or 1; return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k } end
local function mul(a, k) return { a[1] * k, a[2] * k, a[3] * k } end
local function unit(a, d) local l = len(a); if l < 1e-5 then return d or { 0, 0, 1 } end return mul(a, 1 / l) end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end

-- ---- entities ----
local function exists(e) return e ~= nil and e ~= NOBODY and call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true end
local function posOf(e) local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true); if x then return { x, y, z } end return nil end
local function isPed(e) return call("ENTITY::IS_ENTITY_A_PED", "h->b", e) == true end
local function isCar(e) return call("ENTITY::IS_ENTITY_A_VEHICLE", "h->b", e) == true end
local function isProp(e) return call("ENTITY::IS_ENTITY_AN_OBJECT", "h->b", e) == true end
local function velocity(e, v) call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e, v[1], v[2], v[3]) end
local function freeze(e, on) call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e, on) end
local function gravity(e, on) call("ENTITY::SET_ENTITY_HAS_GRAVITY", "h,b->", e, on) end
local function loosen(e) -- a parked car or a placed prop can move from here on
    freeze(e, false); call("ENTITY::SET_ENTITY_DYNAMIC", "h,b->", e, true); call("PHYSICS::ACTIVATE_PHYSICS", "h->", e)
end
local function push(e, v) -- Kerosene's push(): force type 1, scaled by mass, so a bike and a bus move alike
    call("ENTITY::APPLY_FORCE_TO_ENTITY", "h,i32,v3,v3,i32,b,b,b,b,b->", e, 1, v[1], v[2], v[3], 0, 0, 0, 0, false, true, true, false, true)
end

-- ---- people knocked down (TASK_KNOCKED_OUT drops health to 10: given back; CLEAR_PED_TASKS lets them stand up) ----
local downed = {} -- [ped] = { hp, getUp }
local function knock(ped, forS)
    if not exists(ped) or call("PED::IS_PED_A_PLAYER", "h->b", ped) or call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", ped, true) then return end
    local d = downed[ped]
    if d then d.getUp = math.max(d.getUp, now() + forS); return end
    local hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped) or 0
    call("PED::SET_PED_CAN_RAGDOLL", "h,b->", ped, true)
    call("TASK::TASK_KNOCKED_OUT", "h,i32,b->", ped, 0, false)
    downed[ped] = { hp = hp, getUp = now() + forS }
end
local function downedTick(t)
    for ped, d in pairs(downed) do
        local alive = exists(ped) and not call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", ped, true)
        if alive then
            local hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped) or d.hp
            if hp < d.hp and hp <= 10 then call("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", ped, d.hp, NOBODY, false, false) end
        end
        if not alive or t >= d.getUp then
            if alive then freeze(ped, false); call("TASK::CLEAR_PED_TASKS", "h,b,b->", ped, false, false) end
            downed[ped] = nil
        end
    end
end

-- ---- held velocities (a single velocity write doesn't stick on a ped or a car hit by physics: held for a moment) ----
local boosts = {}
local function boost(e, v, forS) loosen(e); velocity(e, v); boosts[#boosts + 1] = { e = e, v = v, until_t = now() + (forS or 0.3) } end
local function boostTick(t)
    for i = #boosts, 1, -1 do
        local b = boosts[i]
        if t > b.until_t or not exists(b.e) then table.remove(boosts, i) else freeze(b.e, false); velocity(b.e, b.v) end
    end
end

-- ---- sounds and the web splash (the web shooters' own files and particles) ----
local FIRE = { "Fire_01", "Fire_02", "Fire_03", "Fire_04", "Fire_05", "Fire_06" }
local HIT = { "Collision_Object_Soft_01", "Collision_Object_Soft_02", "Collision_Object_Soft_03", "Collision_Object_Soft_04" }
local CANNOT = { "CannotFire_01", "CannotFire_02" }
local function sound(files, vol)
    pcall(vise.audio.play_at, "webswing/" .. files[math.random(#files)] .. ".wav", 0, 0, 0, { volume = (vol or 1) * 0.35 * (0.85 + 0.3 * math.random()), near = 1000, far = 2000 })
end
local fxPack = false
local function splash(p, n)
    local pack = J("ent_core")
    if not fxPack then fxPack = true; call("STREAMING::REQUEST_NAMED_PTFX_ASSET", "u32->", pack) end
    n = n or { 0, 0, 1 }
    for _, name in ipairs({ "ent_dst_polystyrene", "ent_dst_drugs_cocaine" }) do
        call("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", pack)
        call("GRAPHICS::SET_PARTICLE_FX_NON_LOOPED_COLOUR", "f32,f32,f32->", 1, 1, 1)
        call("GRAPHICS::_TRIGGER_PARTICLE_FX_NON_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->i32", J(name), p[1] + n[1] * 0.05, p[2] + n[2] * 0.05, p[3] + n[3] * 0.05, 0, 0, 0, 0.6, false, false, false, true, 0)
    end
end

-- ---- camera and aim ----
local function camera()
    local ok, rx, _, rz = pcall(vise.native.call, "CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", 2)
    if not ok or type(rx) ~= "number" then return nil end
    local x, y, z = call("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3"); if not x then return nil end
    local f = { -math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx) }
    local r = { math.cos(rz), math.sin(rz), 0 }
    return { p = { x, y, z }, f = f, r = r, u = cross(r, f), fov = call("CAMERA::GET_FINAL_RENDERED_CAM_FOV", "->f32") or 50 }
end
local bHit, bPos, bNor, bEnt = buffer.create(8), buffer.create(16), buffer.create(16), buffer.create(16)
local function ray(a, b, me)
    local id = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", a[1], a[2], a[3], b[1], b[2], b[3], -1, me, 4)
    if not id then return nil end
    buffer.fill(bHit, 0, 0); buffer.fill(bEnt, 0, 0)
    call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,i32->i32", id, bHit, bPos, bNor, bEnt, 0)
    if buffer.readu8(bHit, 0) == 0 then return nil end
    return { buffer.readf32(bPos, 0), buffer.readf32(bPos, 4), buffer.readf32(bPos, 8) },
        { buffer.readf32(bNor, 0), buffer.readf32(bNor, 4), buffer.readf32(bNor, 8) }, buffer.readstring(bEnt, 0, 16)
end
local P = { ped = nil, pos = nil, car = nil }
local function usable(e) -- a person, car or prop that isn't you or yours; someone in a car brings the car
    if not exists(e) or e == P.ped or e == P.car then return nil end
    if isPed(e) then
        if call("PED::IS_PED_IN_ANY_VEHICLE", "h,i32,i32,i32->b", e, 0, 0, 0) then
            local v = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", e, false)
            if exists(v) and v ~= P.car then return v end
        end
        return e
    end
    if isCar(e) or isProp(e) then return e end
    return nil
end
local function pick(cam) -- exactly what the middle of the screen points at (no snapping to things nearby)
    local from = add(cam.p, cam.f, math.max(0.5, dot(add(P.pos, cam.p, -1), cam.f)))
    local p, n, e = ray(from, add(from, cam.f, RANGE), P.ped)
    if not p then return nil end
    return { e = usable(e), p = p, n = n }
end
-- the game's own L2 lock-on (interact with people / cars) and aim extras: off while the web shooters are on
local LOCKON = {}
for _, n in ipairs({ "INPUT_INTERACT_LOCKON", "INPUT_INTERACT_LOCKON_A", "INPUT_INTERACT_LOCKON_CONTEXT_TOGGLE", "INPUT_INTERACT_LOCKON_NEG",
    "INPUT_INTERACT_LOCKON_NEG_ALTERNATE", "INPUT_INTERACT_LOCKON_NEXT_TARGET", "INPUT_INTERACT_LOCKON_POS", "INPUT_INTERACT_LOCKON_POS_ALTERNATE",
    "INPUT_INTERACT_LOCKON_PREV_TARGET", "INPUT_INTERACT_LOCKON_ROB", "INPUT_INTERACT_LOCKON_TARGET_INFO", "INPUT_INTERACT_LOCKON_TOGGLE",
    "INPUT_INTERACT_LOCKON_VEH", "INPUT_INTERACT_LOCKON_Y", "INPUT_ACCURATE_AIM", "INPUT_AIM_IN_AIR", "INPUT_TAG_TARGET", "INPUT_QUICK_THROW_AIM" }) do
    LOCKON[#LOCKON + 1] = J(n)
end

-- ---- the webs: the web shooters' own strand pieces (same models as web_swing.luau), a set of our own ----
-- Real objects in the world, stretched pieces of 2.5 .. 40 m; two of one length, one from each end, cover any distance.
-- SLOTS webs at once; more than that (or before the pieces are ready) are drawn on the screen instead.
local LOADED = now()
local G -- the chosen power and whether the web shooters are on (filled in below)
local STRAND = {
    { len = 2.5, name = "prop_am_excon_ivory_pipe_01a" },
    { len = 5.0, name = "prop_am_ped_bracelet_mr1_001_01a" },
    { len = 10.0, name = "prop_am_collect_mask_smgrb_01a" },
    { len = 20.0, name = "prop_am_collect_mask_tactical_03a" },
    { len = 40.0, name = "prop_am_collect_mask_tactical_01a" },
}
local SLOTS = 3
local BATCH = 10 -- made at a time (VISE follows only so many new objects at once)
local DEPTH = 14 -- metres under you where they wait (web_swing's wait 9 m down: never picked up by mistake)
local pieces = { phase = "wait", t = now(), all = {}, set = {}, tries = 0 }
local function delObj(h) local b = buffer.create(16); buffer.writestring(b, 0, h, 16); call("ENTITY::DELETE_ENTITY", "buf->", b) end
local function piecesAgain(why)
    pieces.tries += 1
    for _, o in ipairs(pieces.all) do if o.h and exists(o.h) then delObj(o.h) end end
    pieces.all = {}; pieces.set = {}; pieces.t = now(); pieces.phase = pieces.tries < 4 and "wait" or "failed"
    log("web pieces: " .. why .. (pieces.phase == "wait" and ", trying again" or ", drawing the webs on the screen instead"))
end
local function piecesTick(t)
    if pieces.phase == "ready" then
        if t - (pieces.look or 0) > 2 then
            pieces.look = t
            for _, o in ipairs(pieces.all) do if not exists(o.h) then piecesAgain("gone"); break end end
        end
        return
    end
    if pieces.phase == "failed" or P.car then return end
    if pieces.phase == "wait" then
        if not G.on or t - pieces.t < 3 or t - LOADED < 20 then return end
        for i, m in ipairs(STRAND) do for k = 1, SLOTS * 2 do pieces.all[#pieces.all + 1] = { m = m, hash = vise.mm3_64(m.name), strand = i, k = k } end end
        pieces.phase = "load"; pieces.t = t
    elseif pieces.phase == "load" then
        local all = true
        for _, o in ipairs(pieces.all) do
            if not o.loaded then
                o.loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", o.hash)
                if not o.loaded then all = false; if t - (o.asked or -9) > 0.5 then o.asked = t; call("STREAMING::REQUEST_MODEL", "u64,i32->", o.hash, 0) end end
            end
        end
        if all then pieces.phase = "make" elseif t - pieces.t > 60 then piecesAgain("models did not load") end
    elseif pieces.phase == "make" then
        local n = 0
        for i, o in ipairs(pieces.all) do
            if not o.made and n < BATCH then
                n += 1; o.made = true
                o.p = { P.pos[1] + (i % 6) * 2.5 - 6, P.pos[2] + (i // 6) * 2.5 - 6, P.pos[3] - DEPTH }
                call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", o.hash, o.p[1], o.p[2], o.p[3], false)
            end
        end
        pieces.phase = "find"; pieces.t = t
    elseif pieces.phase == "find" then
        local missing, more = 0, false
        for _, o in ipairs(pieces.all) do
            if o.made and not o.h then
                local h = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,b,b,b->h", o.p[1], o.p[2], o.p[3], 1.1, o.hash, false, false, true)
                if exists(h) then
                    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true); call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, false)
                    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false); freeze(h, true); o.h = h
                else missing += 1 end
            elseif not o.made then more = true end
        end
        if missing == 0 then
            if more then pieces.phase = "make" else
                for _, o in ipairs(pieces.all) do pieces.set[o.strand] = pieces.set[o.strand] or {}; pieces.set[o.strand][o.k] = o end
                pieces.phase = "ready"; log(string.format("%d web pieces ready", #pieces.all))
            end
        elseif t - pieces.t > 6 then piecesAgain(string.format("%d not found", missing)) end
    end
end
-- rotation of a basis (right, forward, up) as the game's order 2 angles: R = Rz * Rx * Ry (web_swing's)
local function euler(r, f, u) return math.asin(math.clamp(f[3], -1, 1)), math.atan2(-r[3], u[3]), math.atan2(-f[1], f[2]) end
local function putObj(o, p, d) -- piece o starts at p and runs along d (the pieces are made along z)
    local side = unit(cross(d, math.abs(d[3]) > 0.95 and { 1, 0, 0 } or { 0, 0, 1 }))
    local x, y, z = euler(side, cross(d, side), d)
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", o.h, p[1], p[2], p[3], false, false, true, -1.0) -- 2nd flag false: true deletes cars / peds in the way
    call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", o.h, x, y, z, 2, false)
    o.used = true
    if not o.on then o.on = true; call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", o.h, true) end
end
local function strandObj(slot, a, b)
    local to = add(b, a, -1); local L = len(to); if L < 0.4 then return end
    local i = 1; for k, m in ipairs(STRAND) do if m.len <= L + 0.02 then i = k end end
    local d = mul(to, 1 / L); local set = pieces.set[i]
    putObj(set[slot * 2 + 1], a, d)
    if L > STRAND[i].len then putObj(set[slot * 2 + 2], b, mul(d, -1)) end
end
local function strands(list) -- the first SLOTS webs as pieces, the rest back for the screen
    if pieces.phase ~= "ready" then return list end
    local rest = {}
    for n, l in ipairs(list) do if n <= SLOTS then strandObj(n - 1, l[1], l[2]) else rest[#rest + 1] = l end end
    for _, o in ipairs(pieces.all) do
        if o.on and not o.used then
            o.on = false; call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", o.h, false)
            call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", o.h, P.pos[1], P.pos[2], P.pos[3] - DEPTH, false, false, true, -1.0)
        end
        o.used = false
    end
    return rest
end

-- ---- the powers ----
local POWERS = {
    { id = "shot", name = "WEB SHOT", slot = 0, hint = "WEBS THEM TO THE SPOT" },
    { id = "pull", name = "WEB PULL", slot = 2, hint = "HOLD R2 TO REEL IT IN" },
    { id = "throw", name = "GRAB & THROW", slot = 4, hint = "R2 AGAIN TO THROW" },
    { id = "link", name = "WEB LINK", slot = 6, hint = "TETHER IT, THEN TIE IT" },
}
local SLOT = {}; for i, p in ipairs(POWERS) do SLOT[p.slot] = i end
G = { power = vise.storage and vise.storage.get and tonumber(vise.storage.get("power")) or 1, on = false }
if not POWERS[G.power] then G.power = 1 end
local lines = {} -- web lines drawn this frame: { a, b, alpha }
local shots = {} -- short-lived strands from the hand: { to = entity or point, t }
local webbed = {} -- web shot people and props held in place: { e, until_t, ped, frozen }
local drags = {} -- web shot cars: { e, until_t }
local held = nil -- grabbed: { e, ped, car, kick }
local pulling = nil -- web pull while R2 is held: { e, t, ped, car, kick, from }
local tag = nil -- link's first thing: { e, t }
local links = {} -- { a, b (entity or nil), bp, t0, stuck }

local function handPos()
    local x, y, z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", P.ped, J("SKEL_R_Hand"), 0.06, 0, 0)
    if x and (x ~= 0 or y ~= 0) then return { x, y, z } end
    return add(P.pos, { 0, 0, 0.4 })
end
local function letGo()
    if held and exists(held.e) then gravity(held.e, true) end
    held = nil
end
local function unlink(l)
    if exists(l.a) then
        if l.attached then call("ENTITY::DETACH_ENTITY", "h,b,b->", l.a, true, true) end
        freeze(l.a, false); gravity(l.a, true)
    end
end

local function use(cam, hit)
    local power = POWERS[G.power].id
    if power == "throw" and held then -- throw what's held, where you look
        local e = held.e; letGo()
        if exists(e) then
            if isPed(e) then knock(e, 3) end
            boost(e, add(mul(cam.f, isCar(e) and 26 or THROW), { 0, 0, 2 }), 0.3); sound(FIRE, 0.6)
            log("threw it")
        end
        return
    end
    if not hit then sound(CANNOT, 0.8); return end
    local e, p = hit.e, hit.p
    sound(FIRE, 0.5)
    shots[#shots + 1] = { to = e or p, t = now() }
    if power == "shot" then
        splash(p, hit.n)
        if e and isPed(e) then
            knock(e, WEBBED_FOR); push(e, mul(unit(add(p, P.pos, -1)), 4))
            webbed[#webbed + 1] = { e = e, ped = true, at = now() + 0.6, until_t = now() + WEBBED_FOR }
        elseif e and isCar(e) then drags[#drags + 1] = { e = e, until_t = now() + 2.5 }
        elseif e then webbed[#webbed + 1] = { e = e, at = now(), until_t = now() + WEBBED_FOR * 2 } end
        log("web shot " .. (e and (isPed(e) and "a person" or isCar(e) and "a car" or "a prop") or "the wall"))
    elseif power == "pull" then
        if not e then sound(CANNOT, 0.8); return end
        -- the web sticks; it's reeled in for as long as R2 is held (pullTick)
        pulling = { e = e, t = now(), ped = isPed(e), car = isCar(e), kick = 0, from = len(add(P.pos, p, -1)) }
        if pulling.ped then knock(e, 3) else loosen(e) end
        log(string.format("pull: web on it at %.0f m", pulling.from))
    elseif power == "throw" then
        if not e then sound(CANNOT, 0.8); return end
        held = { e = e, ped = isPed(e), car = isCar(e), kick = 0 }
        if held.ped then knock(e, 999) end
        loosen(e); gravity(e, false)
        log("grabbed it")
    elseif power == "link" then
        if not tag then
            if not e then sound(CANNOT, 0.8); return end
            -- the first one is tethered to you: it can't get farther than the web is long (at most TETHER m)
            local d = len(add(p, P.pos, -1))
            tag = { e = e, t = now(), len = math.clamp(d, 3, TETHER), ped = isPed(e) }; splash(p, hit.n)
            if tag.ped then knock(e, 4) else loosen(e) end
            log(string.format("link: tethered at %.0f m", tag.len))
        else
            local a = tag.e; tag = nil
            if not exists(a) or e == a then return end
            local pa = posOf(a) or p
            local l = { a = a, b = e, bp = p, t0 = now(), waiting = true, len = math.max(1.6, len(add(p, pa, -1))) } -- slack until R1
            if isPed(a) then knock(a, 4) end
            if e and isPed(e) then knock(e, 4) end
            loosen(a); if e and not isProp(e) then loosen(e) end
            splash(p, hit.n)
            if #links >= 4 then unlink(table.remove(links, 1)) end
            links[#links + 1] = l
            log("link: tied " .. (e and "to another thing" or "to the wall") .. string.format(" (%.0f m of web), R1 pulls", l.len))
        end
    end
end

local function powersTick(t, dt, cam)
    downedTick(t); boostTick(t)
    for i = #webbed, 1, -1 do
        local w = webbed[i]
        if not exists(w.e) or t > w.until_t then if exists(w.e) then freeze(w.e, false) end; table.remove(webbed, i)
        elseif not w.frozen and t >= w.at then w.frozen = true; velocity(w.e, { 0, 0, 0 }); freeze(w.e, true) end
    end
    for i = #drags, 1, -1 do
        local d = drags[i]
        if not exists(d.e) or t > d.until_t then table.remove(drags, i)
        else
            local vx, vy, vz = call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", d.e, -1)
            if vx then local k = math.exp(-2.5 * dt); velocity(d.e, { vx * k, vy * k, vz }) end
        end
    end
    if held then
        if not exists(held.e) or len(add(posOf(held.e) or P.pos, P.pos, -1)) > 60 then letGo()
        else
            if held.ped and t - held.kick > 0.6 and not call("PED::IS_PED_RAGDOLL", "h->b", held.e) then held.kick = t; push(held.e, { 0, 0, 5 }) end
            local back = len(add(P.pos, cam.p, -1))
            local want = add(cam.p, cam.f, (held.car and 7 or HOLD_DIST) + back)
            local v = mul(add(want, posOf(held.e), -1), 8); local l = len(v); if l > 60 then v = mul(v, 60 / l) end
            velocity(held.e, v)
        end
    end
    if tag then -- the tether: a web that only pulls when it's taut
        local pa = exists(tag.e) and posOf(tag.e)
        if not pa or t - tag.t > TETHER_FOR or len(add(pa, P.pos, -1)) > TETHER + 40 then tag = nil
        else
            local to = add(P.pos, pa, -1); local d = len(to)
            if d > tag.len then
                local dir = mul(to, 1 / d)
                local vx, vy, vz = call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", tag.e, -1)
                local v = vx and { vx, vy, vz } or { 0, 0, 0 }
                local want = math.min(TETHER_PULL, (d - tag.len) * 1.2) -- toward you, a little faster the more it's stretched (was up to 25 m/s)
                local along = dot(v, dir)
                if along < want then v = add(v, dir, want - along) end
                freeze(tag.e, false); velocity(tag.e, v)
                if tag.ped and t - (tag.kick or 0) > 1 then tag.kick = t; knock(tag.e, 2) end
            end
        end
    end
    for i = #links, 1, -1 do
        local l = links[i]
        if not exists(l.a) or (l.b and not exists(l.b)) or t - l.t0 > (l.waiting and LINK_WAIT or LINK_FOR) then unlink(l); table.remove(links, i)
        elseif l.waiting then -- a slack web between them: it only pulls when they get farther apart than it is long
            local pa = posOf(l.a); local pb = l.b and posOf(l.b) or l.bp
            if pa and pb then
                local to = add(pb, pa, -1); local d = len(to)
                if l.len <= 1.6 and d <= 2.2 then l.waiting = false; l.t0 = t -- reeled in: stuck together next
                elseif d > l.len then
                    local dir = mul(to, 1 / d); local want = math.min(20, (d - l.len) * 6)
                    local function tug(e, sgn)
                        local vx, vy, vz = call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", e, -1)
                        local v = vx and { vx, vy, vz } or { 0, 0, 0 }; local along = dot(v, dir) * sgn
                        if along < want then freeze(e, false); velocity(e, add(v, dir, sgn * (want - along))) end
                    end
                    tug(l.a, 1)
                    if l.b and not isProp(l.b) then tug(l.b, -1) end
                end
            end
        elseif not l.stuck then
            local pa = posOf(l.a); local pb = l.b and posOf(l.b) or l.bp
            if pa and pb then
                local to = add(pb, pa, -1); local d = len(to)
                if d <= 1.6 then
                    l.stuck = true; velocity(l.a, { 0, 0, 0 })
                    if l.b then
                        local ox, oy, oz = call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", l.b, pa[1], pa[2], pa[3])
                        if ox then call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", l.a, l.b, -1, ox, oy, oz, 0, 0, 0, false, false, true, false, 2); l.attached = true end
                    else freeze(l.a, true) end
                    sound(HIT, 0.7); log("link: stuck together")
                else
                    velocity(l.a, mul(unit(to), math.min(20, d * 4)))
                    if l.b and not isProp(l.b) then velocity(l.b, mul(unit(to), -math.min(10, d * 2))) end
                end
            end
        end
    end
    if pulling then -- reeled toward you while R2 is held; let go and it keeps its speed
        local p = exists(pulling.e) and posOf(pulling.e)
        if not p or not G.fire or t - pulling.t > 8 then
            if p then log(string.format("pull: let go after %.1f s, %.0f m away", t - pulling.t, len(add(p, P.pos, -1)))) end
            pulling = nil
        else
            local to = add(add(P.pos, { 0, 0, pulling.ped and 0.3 or 0.6 }), p, -1); local d = len(to)
            local stop = pulling.car and 4.5 or 2.2 -- stops this far in front of you
            if d > stop then
                local ramp = math.min(1, 0.35 + (t - pulling.t) * 1.6) -- a tap tugs, a hold builds up to full speed
                local top = pulling.car and 16 or 18
                local v = mul(mul(to, 1 / d), math.min(top, 3 + (d - stop) * 1.5) * ramp)
                if pulling.ped then v[3] += 1.5 end -- off the ground, so it slides less
                freeze(pulling.e, false); velocity(pulling.e, v)
            else
                velocity(pulling.e, { 0, 0, 0.3 })
            end
            if pulling.ped and t - pulling.kick > 1 then pulling.kick = t; knock(pulling.e, 2) end
        end
    end
    -- the strands to draw
    local hand = handPos()
    for i = #shots, 1, -1 do
        local s = shots[i]; local k = (t - s.t) / 0.35
        local to = type(s.to) == "table" and s.to or posOf(s.to)
        if k > 1 or not to then table.remove(shots, i) else lines[#lines + 1] = { hand, add(hand, add(to, hand, -1), math.min(1, k * 4)), 1 - k * k } end
    end
    if held then local p = posOf(held.e); if p then lines[#lines + 1] = { hand, p, 0.9 } end end
    if pulling then local p = posOf(pulling.e); if p then lines[#lines + 1] = { hand, p, 0.9 } end end
    if tag then local p = posOf(tag.e); if p then lines[#lines + 1] = { hand, p, 0.6 } end end
    for _, l in ipairs(links) do
        local pa = posOf(l.a); local pb = l.b and posOf(l.b) or l.bp
        if pa and pb and not l.stuck then lines[#lines + 1] = { pa, pb, 0.9 } elseif pa and pb then lines[#lines + 1] = { pa, pb, 0.5 } end
    end
end

-- ---- the wheel ----
local BLUR = 0xF4089660 -- joaat("HUD_PauseMenu"): the look the game's own menus give the world behind them
local Wh = { open = false, downT = nil, hover = nil }
local LOOK = { J("INPUT_LOOK_LR"), J("INPUT_LOOK_UD"), J("INPUT_LOOK_LEFT_ONLY"), J("INPUT_LOOK_RIGHT_ONLY"), J("INPUT_LOOK_UP_ONLY"), J("INPUT_LOOK_DOWN_ONLY"),
    J("INPUT_FRONTEND_LEFT"), J("INPUT_SCRIPT_PAD_LEFT"), J("INPUT_GAME_MENU_LEFT"), J("INPUT_ATTACK"), J("INPUT_AIM") }
local function blur(on)
    local playing = call("GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING", "u32->b", BLUR) == true
    if playing ~= on then call(on and "GRAPHICS::_PLAY_ANIMPOSTFX_STACKHASH" or "GRAPHICS::_STOP_ANIMPOSTFX_STACKHASH", "u32->", BLUR) end
end
local toast = nil -- { text, t }
local function choose(i)
    if not POWERS[i] then return end
    if i ~= G.power then letGo(); tag = nil; pulling = nil end
    G.power = i; toast = { text = POWERS[i].name, t = now() }
    pcall(function() vise.storage.set("power", i) end)
    log("power: " .. POWERS[i].name)
end
local function wheelOpen(on)
    if on == Wh.open then return end
    Wh.open = on; blur(on); call("MISC::SET_TIME_SCALE", "f32->", on and WHEEL_SLOW or 1.0)
    if not on and Wh.hover and SLOT[Wh.hover] then choose(SLOT[Wh.hover]) end
    if on then Wh.hover = POWERS[G.power].slot end
end
local function wheelTick()
    for _, h in ipairs(LOOK) do call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, true) end
    local x, y = vise.input.pad_axis("RX"), vise.input.pad_axis("RY")
    if x * x + y * y < 0.25 then x, y = vise.input.pad_axis("LX"), vise.input.pad_axis("LY") end
    if x * x + y * y >= 0.25 then -- up and right are positive: 0 = top, clockwise
        local a = math.deg(math.atan2(x, y)) % 360
        Wh.hover = math.floor((a + 22.5) / 45) % 8
    end
end

local COVER = { J("INPUT_COVER"), J("INPUT_COVER_AIM") } -- R1 / Q: the link's pull instead of cover while the web shooters are on
-- ---- state from the web shooters ----
pcall(vise.events.on, "webswing.state", function(on) G.heard = true; G.on = on == true; if not G.on then letGo(); tag = nil; pulling = nil; wheelOpen(false) end end)
pcall(vise.events.emit, "webpowers.hello", true)
local aimWas = false
local function tellAim(on) if on ~= aimWas then aimWas = on; pcall(vise.events.emit, "webpowers.aim", on) end end

local HUD = { cam = nil, lines = {}, aim = nil, target = nil, tip = false }
local fireWas, aimN, lastHit = false, 0, nil
vise.on_tick(function()
    local t = now()
    local dt = math.clamp(t - (G.last or t), 1 / 240, 0.1); G.last = t
    if not G.heard and not G.told and t - LOADED > 30 and vise.input.just_pressed("B") then -- a one-time hint in vise.log
        G.told = true; log("B pressed, but the web shooters have not said they are on: put them on first (D-pad down, then circle, or WebShooters' own key); if they are on, add the Web Powers hooks to web_swing.luau (see the README)")
    end
    P.ped = call("PLAYER::PLAYER_PED_ID", "->h"); if not P.ped then return end
    P.pos = posOf(P.ped); if not P.pos then return end
    P.car = call("PED::IS_PED_IN_ANY_VEHICLE", "h,i32,i32,i32->b", P.ped, 0, 0, 1) and call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", P.ped, false) or nil
    local cam = camera(); if not cam then return end
    lines = {}
    local busy = next(downed) or #boosts > 0 or #webbed > 0 or #drags > 0 or held or pulling or tag or #links > 0 or #shots > 0
    if busy then powersTick(t, dt, cam) end
    piecesTick(t)
    lines = strands(lines)
    local dead = call("ENTITY::IS_ENTITY_DEAD", "h->b", P.ped) == true
    local ok = G.on and not P.car and not dead
    if ok then for _, h in ipairs(LOCKON) do call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, true) end end
    -- the wheel: D-pad left alone (L1 + left is left to other mods, e.g. vise-skate)
    local dl = ok and vise.input.pad_is_down("DPAD_LEFT") and not vise.input.pad_is_down("LB")
    if dl then Wh.downT = Wh.downT or t else Wh.downT = nil end
    wheelOpen(dl and t - Wh.downT > 0.12 or false)
    if Wh.open then wheelTick() end
    if ok and vise.input.just_pressed("B") then choose(G.power % #POWERS + 1) end
    if ok then for _, h in ipairs(COVER) do call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, true) end end
    local waiting = 0; for _, l in ipairs(links) do if l.waiting then waiting += 1 end end
    local r1 = vise.input.pad_is_down("RB") and not vise.input.pad_is_down("LB") and not vise.input.pad_is_down("DPAD_DOWN")
        and not vise.input.pad_is_down("DPAD_RIGHT") and not vise.input.pad_is_down("DPAD_UP") and not vise.input.pad_is_down("DPAD_LEFT")
    if ok and waiting > 0 and not Wh.open and (r1 or vise.input.is_down("Q")) then -- held: the webs are reeled in
        if not G.reeling then G.reeling = true; sound(FIRE, 0.4); log(string.format("link: R1 reeling in %d", waiting)) end
        for _, l in ipairs(links) do
            if l.waiting then
                l.len = math.max(1.0, l.len - REEL * dt); l.t0 = t -- a link being reeled never runs out
                if t - (l.kick or 0) > 1 then
                    l.kick = t
                    if isPed(l.a) then knock(l.a, 2) end
                    if l.b and isPed(l.b) then knock(l.b, 2) end
                end
            end
        end
    else G.reeling = false end
    HUD.tip = ok and waiting > 0 and not Wh.open
    -- aim and use
    local aim = ok and not Wh.open and (vise.input.pad_is_down("LT") or vise.input.is_key_down(0x02))
    local fire = ok and not Wh.open and (vise.input.pad_is_down("RT") or vise.input.is_key_down(0x01))
    G.fire = fire
    tellAim(Wh.open or ((aim or held ~= nil or pulling ~= nil) and ok))
    if aim then
        aimN += 1
        if aimN % 3 == 1 or (fire and not fireWas) then lastHit = pick(cam) end
    else lastHit = nil end
    if fire and not fireWas and ok and (aim or held) then use(cam, aim and lastHit or nil) end
    fireWas = fire
    HUD.cam = cam; HUD.lines = lines
    HUD.aim = aim and { p = lastHit and lastHit.p, entity = lastHit and lastHit.e ~= nil, name = POWERS[G.power].name .. (tag and POWERS[G.power].id == "link" and "  (2ND)" or "") } or nil
end)
vise.on_unload(function()
    wheelOpen(false); call("MISC::SET_TIME_SCALE", "f32->", 1.0); tellAim(false)
    letGo(); tag = nil
    for _, l in ipairs(links) do unlink(l) end
    for _, o in ipairs(pieces.all) do if o.h and exists(o.h) then delObj(o.h) end end
    for _, w in ipairs(webbed) do if exists(w.e) then freeze(w.e, false) end end
    for ped in pairs(downed) do if exists(ped) then freeze(ped, false); call("TASK::CLEAR_PED_TASKS", "h,b,b->", ped, false, false) end end
end)

-- ---- drawing (render thread: no natives) ----
local function project(cam, p, vw, vh)
    local d = add(p, cam.p, -1); local z = dot(d, cam.f); if z < 0.1 then return nil end
    local k = vh / 2 / math.tan(math.rad(cam.fov) / 2) / z
    return vw / 2 + dot(d, cam.r) * k, vh / 2 - dot(d, cam.u) * k, k
end
local function drawWeb(cam, a, b, alpha, vw, vh)
    local px, py, pk = project(cam, a, vw, vh); if not px then return end
    for i = 1, 8 do
        local x, y, k = project(cam, add(a, add(b, a, -1), i / 8), vw, vh); if not x then return end
        local w = math.clamp((pk + k) / 2 * 0.016, 1.2, 18)
        vise.ui.draw_line(px, py, x, y, 0.62, 0.68, 0.74, 0.5 * alpha, w + 1.6); vise.ui.draw_line(px, py, x, y, 0.95, 0.97, 1, 0.95 * alpha, w)
        px, py, pk = x, y, k
    end
end
local FONT = "web_powers/CabinCondensed-Bold.ttf" -- falls back to the default font if it is missing
local fonts = {}
local function font(px) px = math.floor(px + 0.5); if fonts[px] == nil then local ok, f = pcall(vise.ui.load_font, FONT, px); fonts[px] = ok and f or false end return fonts[px] or nil end
local function text(x, y, s, px, r, g, b, a, centre, outline)
    local f = font(px); local w = 0
    if centre then w = (vise.ui.measure_text(s, f)) or #s * px * 0.5; if w == 0 then w = #s * px * 0.5 end end
    local tx, ty = x - (centre and w / 2 or 0), y - px * 0.55
    if outline then local o = math.max(1, px / 16); for _, d in ipairs({ { -o, 0 }, { o, 0 }, { 0, -o }, { 0, o } }) do vise.ui.draw_text(tx + d[1], ty + d[2], s, 0.08, 0.08, 0.1, a, f) end end
    vise.ui.draw_text(tx, ty, s, r, g, b, a, f)
end
local function icon(id, cx, cy, s, a) -- simple web drawings in the tile
    local c = { 0.16, 0.16, 0.19 }
    local function ln(x1, y1, x2, y2, w) vise.ui.draw_line(cx + x1 * s, cy + y1 * s, cx + x2 * s, cy + y2 * s, c[1], c[2], c[3], a, w or math.max(1.5, s * 0.07)) end
    if id == "shot" then
        for k = 0, 5 do local q = k * math.pi / 3; ln(0, 0, math.cos(q), math.sin(q)) end
        for _, r in ipairs({ 0.45, 0.85 }) do for k = 0, 5 do local q1, q2 = k * math.pi / 3, (k + 1) * math.pi / 3; ln(math.cos(q1) * r, math.sin(q1) * r, math.cos(q2) * r, math.sin(q2) * r, math.max(1, s * 0.04)) end end
    elseif id == "pull" then
        ln(1, 0, -0.9, 0); ln(-0.9, 0, -0.45, -0.4); ln(-0.9, 0, -0.45, 0.4); vise.ui.draw_rect(cx + 0.75 * s, cy - 0.3 * s, 0.5 * s, 0.6 * s, c[1], c[2], c[3], a, 0.08 * s)
    elseif id == "throw" then
        vise.ui.draw_rect(cx - 1.0 * s, cy + 0.1 * s, 0.7 * s, 0.7 * s, c[1], c[2], c[3], a, 0.08 * s)
        ln(-0.4, 0.2, 0.9, -0.7); ln(0.9, -0.7, 0.35, -0.7); ln(0.9, -0.7, 0.8, -0.15)
    elseif id == "link" then
        vise.ui.draw_rect(cx - 1.05 * s, cy - 0.35 * s, 0.6 * s, 0.7 * s, c[1], c[2], c[3], a, 0.08 * s)
        vise.ui.draw_rect(cx + 0.45 * s, cy - 0.35 * s, 0.6 * s, 0.7 * s, c[1], c[2], c[3], a, 0.08 * s)
        for k = -1, 1 do ln(-0.45, k * 0.15, 0.45, k * 0.15 + 0.05, math.max(1, s * 0.035)) end
    end
end
local function drawWheel(vw, vh)
    local cx, cy, u = vw / 2, vh / 2, vh / 1440
    vise.ui.draw_rect(0, 0, vw, vh, 0.95, 0.92, 0.88, 0.10)
    -- header: the button, then the tab
    local kw, kh = 54 * u, 36 * u
    vise.ui.draw_rect(cx - kw / 2, cy - 624 * u, kw, kh, 0.05, 0.05, 0.06, 0.9, 6 * u)
    vise.ui.draw_rect_outline(cx - kw / 2, cy - 624 * u, kw, kh, 1, 1, 1, 0.95, 6 * u, 2.5 * u)
    vise.ui.draw_line(cx + 9 * u, cy - 616 * u, cx - 10 * u, cy - 606 * u, 1, 1, 1, 1, 3 * u); vise.ui.draw_line(cx - 10 * u, cy - 606 * u, cx + 9 * u, cy - 596 * u, 1, 1, 1, 1, 3 * u)
    local tw, th = 196 * u, 47 * u
    vise.ui.draw_rect(cx - tw / 2, cy - 574 * u, tw, th, 0.97, 0.96, 0.94, 0.97)
    text(cx, cy - 550 * u, "POWERS", 36 * u, 0.1, 0.1, 0.12, 1, true)
    -- the ring
    local R = 365 * u
    for k = 0, 71 do local a1, a2 = k * math.pi / 36, (k + 1) * math.pi / 36; vise.ui.draw_line(cx + math.sin(a1) * R * 1.06, cy - math.cos(a1) * R, cx + math.sin(a2) * R * 1.06, cy - math.cos(a2) * R, 0.9, 0.82, 0.78, 0.5, 2 * u) end
    -- the tiles
    local w, h = 252 * u, 162 * u
    for slot = 0, 7 do
        local a = slot * math.pi / 4
        local x, y = cx + math.sin(a) * 388 * u - w / 2, cy - math.cos(a) * 360 * u - h / 2
        local i = SLOT[slot]; local hov = Wh.hover == slot
        if i then
            vise.ui.draw_rect(x, y, w, h, hov and 0.93 or 0.78, hov and 0.88 or 0.69, hov and 0.82 or 0.58, hov and 0.95 or 0.78)
            if i == G.power then vise.ui.draw_rect(x + w * 0.2, y + h * 0.56, w * 0.6, h * 0.1, 0.25, 0.9, 0.85, 0.55, h * 0.05) end -- what you have now
            if hov then vise.ui.draw_rect(x + w * 0.15, y + 2 * u, w * 0.7, h * 0.08, 0.9, 0.45, 0.9, 0.55, h * 0.04) end
            icon(POWERS[i].id, x + w / 2, y + h * 0.37, 34 * u, 0.95)
            vise.ui.draw_rect(x, y + h * 0.7, w, h * 0.3, 0.29, 0.28, 0.31, 0.88)
            text(x + w / 2, y + h * 0.85, POWERS[i].name, 30 * u, 1, 1, 1, 1, true)
        else
            vise.ui.draw_rect(x, y, w, h, 1, 1, 1, hov and 0.22 or 0.10)
        end
        vise.ui.draw_rect_outline(x, y, w, h, 1, hov and 1 or 0.88, hov and 1 or 0.85, hov and 1 or 0.7, 0, hov and 3 * u or 1.5 * u)
    end
    -- the middle: what's picked
    local i = SLOT[Wh.hover or -1] or G.power
    text(cx, cy - 18 * u, POWERS[i].name, 54 * u, 1, 1, 1, 1, true, true)
    text(cx, cy + 34 * u, i == G.power and "IN HAND" or POWERS[i].hint, 34 * u, 1, 1, 1, 0.95, true, true)
end
vise.ui.on_hud(function()
    local vw, vh = vise.ui.viewport_size(); if not vw or vw <= 0 then return end
    local cam = HUD.cam
    if cam then for _, l in ipairs(HUD.lines or {}) do drawWeb(cam, l[1], l[2], l[3], vw, vh) end end
    if Wh.open then drawWheel(vw, vh); return end
    local u = vh / 1440
    if HUD.aim then
        vise.ui.draw_rect(vw / 2 - 3 * u, vh / 2 - 3 * u, 6 * u, 6 * u, 1, 1, 1, 0.95, 3 * u)
        local x, y; if HUD.aim.p and cam then x, y = project(cam, HUD.aim.p, vw, vh) end
        if x then
            local r = (HUD.aim.entity and 26 or 14) * u
            for k = 0, 23 do
                local a, b = k * math.pi / 12, (k + 1) * math.pi / 12
                if k % 6 ~= 5 then vise.ui.draw_line(x + math.cos(a) * r, y + math.sin(a) * r, x + math.cos(b) * r, y + math.sin(b) * r, 1, HUD.aim.entity and 0.35 or 1, HUD.aim.entity and 0.35 or 1, 0.95, 3 * u) end
            end
        end
        text(vw / 2, vh * 0.9, HUD.aim.name, 34 * u, 1, 1, 1, 0.95, true, true)
    end
    if HUD.tip then -- bottom right, like the game's own button prompts
        local s = 34 * u; local label = "HOLD TO PULL TOGETHER"
        local tw = (vise.ui.measure_text(label, font(s))) or 0; if tw == 0 then tw = #label * s * 0.5 end
        local bw, bh, pad = 64 * u, 40 * u, 16 * u
        local w = pad + bw + pad + tw + pad
        local x, y = vw - 60 * u - w, vh - 150 * u
        vise.ui.draw_rect(x, y, w, bh + 2 * pad * 0.6, 0.05, 0.05, 0.06, 0.55, 6 * u)
        local bx, by = x + pad, y + pad * 0.6
        vise.ui.draw_rect(bx, by, bw, bh, 0.95, 0.95, 0.95, 0.95, bh / 2)
        text(bx + bw / 2, by + bh / 2 + 1 * u, "R1", 30 * u, 0.08, 0.08, 0.1, 1, true)
        text(bx + bw + pad, by + bh / 2 + 1 * u, label, s, 1, 1, 1, 0.97, false, true)
    end
    if toast and vise.time.clock() - toast.t < 1.6 then
        local a = math.min(1, (1.6 - (vise.time.clock() - toast.t)) / 0.4)
        text(vw / 2, vh * 0.9, toast.text, 38 * u, 1, 1, 1, a, true, true)
    end
end)

log("ready: with the web shooters on, hold D-pad left = powers wheel (B cycles), hold L2 / right mouse = aim, R2 / left mouse = use (power " .. POWERS[G.power].name .. ")")


