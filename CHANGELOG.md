# Changelog

## 1.1.0 - 2026-12-20

- New: the WEB POWERS row (`web_powers_menu.luau`). Tap D-pad down for the game's camera menu, then press circle / B to put
  the web shooters on or off. It shows WEB POWERS ON while they are on and hides while vise-skate's board is out.
- WebShooters hooks: a fourth hook (`webpowers.toggle`) for the row. Re-apply `web_swing-hooks.patch` to a stock
  `web_swing.luau`, or add step 4 from the README by hand.
- The vise.log hint for B now mentions the new way to put the web shooters on.

## 1.0.0 - 2026-12-20

First public release.

- Powers wheel: hold D-pad left, pick with either stick and release to choose. B on the keyboard cycles the powers. The pick is
  saved with `vise.storage`.
- Web Shot: knocks people down and webs them to the spot, slows cars, sticks props.
- Web Pull: reels a person, car or prop in toward you while R2 / left mouse is held.
- Grab & Throw: holds a thing in front of you along your aim and throws it where you look.
- Web Link: tethers a thing to you, then ties it to a second thing or to a surface. R1 / Q reels the links in until they
  stick together.
- Webs are drawn with WebShooters' strand models (30 pieces of the script's own). Screen lines are the fallback.
- Hooks patch for WebShooters 1.0.5 (`webshooters-hooks/web_swing-hooks.patch`).
