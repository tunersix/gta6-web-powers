# Web Powers: a power add-on pack for WebShooters (GTA 6)

**A power pack for [WebShooters](https://github.com/dreddsy/GTA-6-Webshooters) by dreddsy.** WebShooters gives you the
Spider-Man-style web swinging; Web Powers adds a powers wheel on top of it with **Web Shot**, **Web Pull**,
**Grab & Throw** and **Web Link**.

**Not standalone:** install WebShooters first (it is not included here), then add this pack. The powers only work while
the web shooters are on. Web Powers is a [VISE](https://github.com/letilav0/VISE) Luau script, plus a small hook patch for
WebShooters' `web_swing.luau` (see [WebShooters hooks](#webshooters-hooks-required)).

> **Unofficial fan mod.** Not affiliated with, endorsed by or sponsored by Marvel, Sony, Insomniac Games, Rockstar Games or
> Take-Two Interactive. "Spider-Man" is a trademark of Marvel and is used here only to describe the style of the mod. This
> repository and its release zip contain **no game files**, no Marvel art and none of WebShooters' converted sounds or models.
> The script uses the sounds, strand models and effects that your own WebShooters install provides.

<!-- Screenshot placeholder: add docs/screenshot-wheel.png (the powers wheel) and docs/screenshot-link.png (a web link), then link them here. -->
*Screenshots are still to come.*

## The powers

| Power | What it does |
|---|---|
| **WEB SHOT** | A person is knocked down and webbed to the spot for 6 s. A car is slowed hard. A prop is stuck in place. |
| **WEB PULL** | The web sticks to a person, car or prop and reels it in toward you for as long as you hold the use button. Let go and it keeps its speed. |
| **GRAB & THROW** | What you hit floats in front of you and follows your aim. Press use again to throw it where you look. |
| **WEB LINK** | The first shot tethers a thing to you with a web of up to 30 m, and it is dragged along when you move farther away than that. The second shot, at another thing or at a wall or the ground, ties the two together with slack web. Hold **R1 / Q** to reel them in. They stick together when they touch. |

People who are knocked down get their health back and stand up again afterwards. Throws and collisions can still hurt them.
Everything the script holds (webbed people, links, grabbed things, the web pieces) is released when the script is reloaded or
unloaded.

## Controls

You only get the powers while the web shooters are on, you are on foot and you are alive.

The **WEB POWERS row** (`web_powers_menu.luau`) appears above CINEMATIC while the game's camera menu is up (tap D-pad down).
It shows **WEB POWERS ON** while the web shooters are on, and is hidden while vise-skate's board is out.

| Action | Controller | Keyboard / mouse |
|---|---|---|
| Put the web shooters on / off | tap **D-pad down** (the game's camera menu), then **circle / B** on the WEB POWERS row; or WebShooters' own LB + D-pad right | F8 (WebShooters 1.0.5 default) |
| Powers wheel | hold **D-pad left** (without LB), pick with either stick, release to choose | **B** cycles through the powers |
| Aim a power | hold **L2 / LT** | hold **right mouse** |
| Use the power | **R2 / RT** while aiming | **left mouse** while aiming |
| Throw what you hold (Grab & Throw) | R2 / RT | left mouse |
| Reel the web links in | hold **R1 / RB** | hold **Q** |

What changes in the game while the web shooters are on:
- The game's own L2 lock-on and aim extras (interact lock-on, accurate aim, tag target, quick-throw aim) are turned off so that
  L2 can aim the powers.
- Cover (R1 / Q) is turned off so that R1 / Q can reel the links in.
- With the wheel open, the game runs at 0.35x speed, the world behind it is blurred and the look controls are paused.
- While you aim a power or hold something, WebShooters starts no new swing (that is what the hooks below are for).

The controller buttons go through VISE's pad input (`vise.input.pad_*`). If VISE reports no pad backend in `vise.log`, only
the keyboard and mouse controls work.

**Key clashes:** Web Powers uses B, Q and the mouse buttons on the keyboard and mouse, and D-pad left, L2, R2 and R1 on a
controller, plus circle / B while the game's camera menu is up. It does not use any F-keys, Insert, Delete, Home, End, Page Up / Page Down, the numpad or Pause, so it stays clear
of the usual keys of Kerosene, VODKA, SixM, ViceHook, Hot Reload, first-person and skate mods. If another mod or the game also
uses B or D-pad left on foot, both of them will react. The wheel leaves LB + D-pad left free for other mods, such as vise-skate.

## Requirements

- **GTA VI on PC through a runner that VISE supports.** Built and tested with [VODKA](https://github.com/skuza-oss/vodka) 0.8.1
  on game build 1.0.2.1.
- **[VISE](https://github.com/letilav0/VISE) 0.9.1** (the version in the VODKA bundle that was tested). WebShooters 1.0.5 ships
  VISE 0.5.2. The APIs used are listed in its SDK, but that version has not been tested with this mod.
- **[WebShooters](https://github.com/dreddsy/GTA-6-Webshooters) 1.0.5** by dreddsy, installed with its installer (the script, the
  `webswing` sounds and the web strand models), **plus the four hooks below**.

## Install

1. Install WebShooters and check that swinging works.
2. Open your runner's `scripts` folder. It is the one that holds `web_swing.luau`.
3. Copy in the contents of `gta6-web-powers-1.1.0.zip` so that you have:
   ```
   scripts/
     web_swing.luau          (WebShooters, with the hooks below)
     webswing/               (WebShooters' sounds)
     web_powers.luau         (this mod: the powers)
     web_powers_menu.luau    (this mod: the WEB POWERS row in the camera menu)
     web_powers/             (font, licences, this README, the hooks patch)
   ```
   A mod manager that installs zips into the `scripts` folder can take the zip as it is.
4. Add the WebShooters hooks (next section).
5. Start the game, or let VISE reload the scripts. `vise.log` should show `webpowers: ready: ...`, and about 20 s after you put
   the web shooters on, `webpowers: 30 web pieces ready`.

### WebShooters hooks (required)

Web Powers needs `web_swing.luau` to tell it when the web shooters go on or off, and to hold off swinging while a power is being
aimed, and to answer the WEB POWERS row's on / off. That takes four small additions. They are in
[`webshooters-hooks/web_swing-hooks.patch`](webshooters-hooks/web_swing-hooks.patch), made against WebShooters 1.0.5 (the patch
is also in `web_powers/` in the zip). With Git installed, run this in the `scripts` folder:

```
git apply web_powers/web_swing-hooks.patch
```

You can also add them by hand. In `web_swing.luau`:

1. Find `local function firing()`. Put these two lines **above** it:
   ```lua
   local powersAim = false -- Web Powers hook: web_powers.luau is aiming a power (or its wheel is open), so no new swing
   pcall(vise.events.on, "webpowers.aim", function(on) powersAim = on == true end)
   ```
   Then make this the first line **inside** `firing()`:
   ```lua
       if powersAim and W.mode ~= "swing" then return false end
   ```
2. Find `local function toggle()`. Put this as the last line **before** that function's final `end`:
   ```lua
       pcall(vise.events.emit, "webswing.state", W.on) -- Web Powers hook: tell web_powers.luau the web shooters are on / off
   ```
3. Put this line directly **after** that `end`:
   ```lua
   pcall(vise.events.on, "webpowers.hello", function() pcall(vise.events.emit, "webswing.state", W.on) end) -- Web Powers hook: answer on (re)load
   ```
4. Put this line directly **after** the one from step 3:
   ```lua
   pcall(vise.events.on, "webpowers.toggle", function() toggle() end) -- Web Powers hook: the D-pad down menu row's circle puts them on / off
   ```

The hooks do nothing when Web Powers is not installed. Running WebShooters' installer again replaces `web_swing.luau`, so you
then have to add the hooks again.

## Uninstall

1. Delete `web_powers.luau`, `web_powers_menu.luau` and the `web_powers` folder from `scripts`.
2. Optional: delete `scripts/.data/web_powers.json`. It only holds the power you picked last.
3. Optional: remove the hooks from `web_swing.luau`, or reinstall WebShooters. Left in place, they do nothing.

## Known limits

- The webs are drawn with WebShooters' strand models. Web Powers makes its own set of 30 pieces about 20 s after the web
  shooters are first put on. Until then, and for more than 3 webs at once, the webs are drawn as screen lines.
- The pieces wait 14 m under the player while they are not in use.
- The powers are off in vehicles, while dead and while the web shooters are off.
- The wheel slows the game to 0.35x. Cover is off while the web shooters are on.
- Single player only. Tested only with VODKA 0.8.1, VISE 0.9.1, WebShooters 1.0.5 and game build 1.0.2.1.
- No settings menu. The tuning values (range, throw speed, webbed time, link and tether lengths, wheel slow-down) are at the
  top of `web_powers.luau`.

## Credits

- **[WebShooters](https://github.com/dreddsy/GTA-6-Webshooters) by dreddsy** (GPL-3.0). Web Powers is built on it. Its helper
  code is adapted here: safe native calls, vector maths, the camera basis, the ray test, entity rotation and screen projection.
  So is its way of drawing webs from stretched strand models, two of one length, one from each end. At runtime Web Powers uses
  WebShooters' sounds, strand models and web splash effect.
- **[Kerosene](https://github.com/ACDevkit/Kerosene) by ACDevkit and the Kerosene contributors** (MIT). Knocking people down,
  pushing and grabbing them follows Kerosene's Sandbox (`src/sandbox.cpp`, `research/sandbox/NOTES.md`): `TASK_KNOCKED_OUT` with
  the health given back, and mass-scaled pushes with `APPLY_FORCE_TO_ENTITY` force type 1.
- **[VISE](https://github.com/letilav0/VISE) by letilav0** (MIT). The Luau script host and API.
- **[VODKA](https://github.com/skuza-oss/vodka) by skuza** (GPL-3.0). The runner it was built and tested on. VODKA is a fork of
  [larp](https://github.com/larpcity/larp), which builds on [VIctory](https://github.com/Marvisak/VIctory) by Marvisak and
  contributors.
- **Cabin Condensed** font by Pablo Impallari and Igino Marini (SIL Open Font License 1.1, `scripts/web_powers/OFL.txt`). Used
  for the wheel and the prompts.
- **Code written with [Claude](https://claude.ai) (Anthropic)**, together with the maintainer.
- **Maintainer:** [tunersix](https://github.com/tunersix)

Full licence texts and notices for these projects are in [NOTICE.md](NOTICE.md).

## License

Web Powers is licensed under the **GNU General Public License v3.0 only** ([LICENSE](LICENSE)). It is not MIT because it
contains code adapted from WebShooters, which is GPL-3.0. The parts that come from Kerosene (MIT) are compatible with the GPL,
and their notice is kept in [NOTICE.md](NOTICE.md). The bundled Cabin Condensed font keeps its own licence, the SIL OFL 1.1.
