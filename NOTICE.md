# Third-party notices

Web Powers (a power add-on pack for WebShooters) is licensed under GPL-3.0-only (see `LICENSE`). It contains or builds on the work below.

## WebShooters (GPL-3.0)

<https://github.com/dreddsy/GTA-6-Webshooters> by dreddsy, licensed under the GNU General Public License v3.

Adapted in `scripts/web_powers.luau`:
- the helper code: the `pcall`-wrapped native call helper (`call`), the vector helpers (`dot`, `len`, `add`, `mul`, `unit`,
  `cross`), the camera basis from `GET_FINAL_RENDERED_CAM_ROT`, the LOS shape test with result buffers, the basis-to-Euler
  conversion (`euler`, rotation order 2) and the screen projection (`project`);
- the way webs are drawn: stretched strand models of 2.5 to 40 m, two of one length placed from each end (`strandObj`), using
  the same model names that WebShooters' installer turns into web strands.

`webshooters-hooks/web_swing-hooks.patch` is a modification of WebShooters' `web_swing.luau` (version 1.0.5). It adds three
hooks, each marked "Web Powers hook", and is under the same GPL-3.0.

At runtime the script plays WebShooters' installed `webswing/*.wav` sounds and shows its strand models and splash particles.
Those files are **not** part of this repository or its release.

## Kerosene (MIT)

<https://github.com/ACDevkit/Kerosene>. Knocking people down (`TASK_KNOCKED_OUT` with the health given back) and the
mass-scaled push (`APPLY_FORCE_TO_ENTITY` force type 1) follow Kerosene's Sandbox (`src/sandbox.cpp`,
`research/sandbox/NOTES.md`).

```
MIT License

Copyright (c) 2026 ACDevkit and the Kerosene contributors (https://github.com/ACDevkit/Kerosene, https://kerosene.gg)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## VISE (MIT)

<https://github.com/letilav0/VISE>. The Luau script host this script runs on and whose API it calls. VISE is not included here.

```
MIT License

Copyright (c) 2026 letilav0

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## VODKA (GPL-3.0)

<https://github.com/skuza-oss/vodka> by skuza. The runner Web Powers was built and tested on. It is a fork of
[larp](https://github.com/larpcity/larp) and builds on [VIctory](https://github.com/Marvisak/VIctory) by Marvisak and
contributors. VODKA is not included here.

## Cabin Condensed font (SIL OFL 1.1)

`scripts/web_powers/CabinCondensed-Bold.ttf`, copyright (c) 2010, 2011 Pablo Impallari (www.impallari.com) and Igino Marini
(www.ikern.com), with Reserved Font Name "Cabin". It is included unmodified under the SIL Open Font License 1.1. The full
licence text is in `scripts/web_powers/OFL.txt`.

## Trademarks

"Spider-Man" is a trademark of Marvel. GTA, Grand Theft Auto and GTA VI are trademarks of Take-Two Interactive and Rockstar
Games. This is an unofficial fan project, not affiliated with or endorsed by any of them.
