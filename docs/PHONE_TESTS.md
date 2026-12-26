## Godot 4.8 probes P10–P12 — owner phone result (2026-12-26)
- Owner tested all three builds on Huawei ALI-NX1 / Adreno 710: P10, P11, and P12 all closed during the initial loading phase.
- P10 disabled both SubViewport paths; P11 disabled only the minimap cache; P12 disabled only map-tile baking. None reached the menu.
- Together with P6–P9, the two additional probe rounds did not isolate the cause. The SubViewport hypothesis is weakened; no root cause is confirmed.
- Per the project instruction to stop after two inconclusive new probe rounds, no further 4.8 probe APKs or code changes will be started. Godot 4.8 remains blocked on this device. Recommended path: keep main on Godot 4.3 and perform Stage H there, unless the owner later explicitly authorizes a different investigation.
- The P10–P12 CI run (365) was green, but CI success does not imply phone compatibility. Main was not changed or merged.

# Phone tests (owner, Huawei with Adreno)

What the owner saw when testing each build on his phone. Only the owner tests on the phone; nothing
here was tested by anyone else. Newest first.

## Godot 4.8 probes P10–P12 (CI rebuild with full scrollable log, 2026-12-26)
- Run 365, commit `3340afc`: all three matrix jobs completed successfully; Import, SMOKE (the workflow's `SMOKE OK` assertion), and Android export passed.
- APK sizes: P10 83,328,951 bytes; P11 83,306,446 bytes; P12 83,341,526 bytes (all below 100 MB decimal).
- The APKs include the scrollable small-font driver report and save the complete captured CopyShaderGLES3 error block to `user://copy_shader_report.txt`. The standard engine log still cannot supply variant/defines without an engine instrumentation patch.
- Owner phone test: pending. Use [GitHub Actions run 365](https://github.com/MohammadMahdiDev/sayeh-tehran-android/actions/runs/51982778343); report whether each P10/P11/P12 reached the menu or closed, last visible line, and a screenshot.

## Godot 4.8 probes P6–P9 (owner screenshots, 2026-12-26)
- Device: Huawei ALI-NX1, Adreno 710, OpenGL ES 3.2 V@0615.98, Android 15, arm64.
- P6 (main-thread model/texture loading), P7 (no MultiMesh/particles), P8 (streamer geometry only), and P9 (no 3D geometry) all closed on the phone.
- P9 trace: 0 ms probe P9 (59 MB, GPU 31 MB); 1 ms renderer gl_compatibility; 4148 ms `tex mehrabad_glass_base.png` (111 MB, GPU 283 MB); 4302 ms first 3D frame drawn (112 MB, GPU 292 MB); 4960–4963 ms motorbike body/front-wheel/rear-wheel/handlebar textures (114 MB, GPU 315 MB); then `CopyShaderGLES3: Program linking failed`.
- The error is not proven to be caused by a particular asset or material: P5 tested the game's materials individually and reached ALL OK. P6–P9 also rule out loader threading, MultiMesh/particles, and visible 3D geometry as the sole trigger.
- The common game-only feature not exercised by P1/P5 is the pair of SubViewports: the transparent, 2D minimap cache and the orthographic map-tile bake/readback.
- Next isolation builds already exist: P10 disables both SubViewport paths, P11 disables only minimap cache, P12 disables only tile bake. See [run 363](https://github.com/MohammadMahdiDev/sayeh-tehran-android/actions/runs/51979651677). **Awaiting owner phone results; not tested by CI on a phone.**

## Phone info, 2026-12-24
- Owner's phone: Android 15, arm64.

## Build 291? (commit 263c7e0, park and neighbourhood pack), 2026-12-24 (owner screenshots, build number not stated)
- Eram Park (by the lake, Ferris wheel): FPS 30 (low quality cap 30), 33.3 ms, draw 170 (3D+shadow 77, HUD 22), tris 83k, res 0.60; cpu worst frame 21.0 ms, physics 5.6, render 4.2.
- Ekbatan (playground between towers): FPS 30, draw 204 (3D+shadow 119, HUD 21), tris 172k, res 0.60; cpu worst 19.1 ms, physics 7.8, render 4.6.
- FPS sits on the 30 cap, so it hides headroom; HUD 21-22 draws is over the 20 rule. Before-numbers (283) not yet given.

## Build 278 (commit a931efc, Godot 4.3 GL, render test r6), 2026-12-24
- Opens on ALI-NX1 / Adreno 710. Owner: a little lag, but OK.

## Build 277 (commit d600a1c, Godot 4.8 GL, render test r5), 2026-12-24
- Did not open on ALI-NX1 / Adreno 710 in any of 3 starts, even with every render key off (adjust, sky, fog, tex, msaa, skybg, scale, shadow).
- Trace: renderer gl_compatibility, copy shader link error before boot: no; last step "ui and player" at 4148 ms (100 MB, gpu 291 MB), before "first 3D frame drawn".
- Owner: back to Godot 4.3 -> 10ca (build 278).

## Build 274 (commit 8803117, Godot 4.8), 2026-12-24
- Phone ALI-NX1, Adreno 710, OpenGL ES 3.2 V@0615.98, Android 15. The game did not open.
- Previous run's trace: "copy shader link error before boot: yes" (engine's CopyShaderGLES3 at renderer start);
  last step 4575 ms "tex mehrabad_glass_base.png" (108 MB, gpu 299 MB), then nothing: died while putting
  the Mehrabad terminal's glass material on, not out of memory.
- Log: CylinderShape3D radius/height and SphereShape3D radius negative (twice each).
- Second run started in safe mode (models off, render r4 off: adjust,sky,fog,tex,msaa); loading at ~40% in the photo.

## Builds 271 and 272, 2026-12-24
- Build 271 (6c92725, Godot 4.8): the app closed right at launch. -> 272 went back to 4.3; 10bw returns to
  4.8 with an earlier boot trace (shown on the next start's loading screen), safer sky-reflection and
  specular settings, and the render safe-mode test restarted (r4, now also MSAA). Cause not confirmed.
- Build 272 (6123914, 4.3) HUD: FPS 51, script 17.9 ms (listed parts ~3.5), worst frame 5.0 ms in cars,
  walkers 1.2, draw 197, tris 313k. -> 10bw: the "script" figure is Godot's process time, which also holds
  the draw submission; the HUD now shows game vs engine+draw. Lag fixes in 10bw.

## Build 205 (commit 1b8b901), 2026-12-23
- Graphics levels now make a difference. At Azadi Square, standing still: low ~30 FPS (its cap), medium
  ~30, high ~25. Driving fast: high up to ~47, low stays ~30 (cap).
- HUD on high at the square: FPS 24-26, 38.5-41.7 ms; cpu script ~17 ms, physics 6.0-7.3 ms, render
  4.2-7.8 ms; draw 181-198 (HUD 15-18), ~800k tris, res 0.60. Script time is the biggest cost. Open
  (stage 2-3).
- Some street cars drive on the left (English lanes). -> 10z: right-hand lanes on divided avenues.
- The cpu line shows the script figure in Persian digits mixed with Latin ones. Open (small).

## Build 192 (commit 37a68d3), 2026-12-22
- Lag: not much, but could be smoother. Open (performance).
- Graphics level (automatic / low / medium / high): no visible difference between the levels. Open: the
  levels only change sun shadows and MSAA; they need a stronger, visible spread.
- City looks more natural, but far too few people and cars in it. Open (density).

## Build 188 (commit 6b54495), 2026-12-22
- Muse building models (Phase 10l): buildings look better (two screenshots: apartments, supermarket, Ekbatan-style tower).
- Trees in the middle of Enghelab Square are gone (as wanted).
- Overall the game is better. Lag not reported.

## Build 179 (commit 37c3403), 2026-12-22
- Day/night speed: owner chose one game hour = 2 real minutes. -> 10h: DAY_S 2880 (48 min day).
- Cars parked along the streets cannot be got into. -> 10h: the one by the player is swapped for a real Car.
- Between Azadi and Enghelab squares the middle of the street is full of trees. -> 10h: no street furniture
  or parked car on another road's asphalt (dual carriageways).
- Enghelab Square does not exist at all. -> 10h: rebuilt at the real junction (Enghelab/Azadi x Kargar).

## Build 178 (commit 1fb0971), 2026-12-22
- Car lamps: look OK now (on the body).
- Parked cars have their lamps on at night; they should be off. Open.
- Day/night cycle is much too fast. Open.
- Wants the time of day shown at the side of the screen (open-world style clock). Open.
- The game lags a little more than before (five new cars). Open (performance).
- Icon buttons in place; settings is still a wide pill at the bottom centre. Minimap is round. Open (task 4, part 2).
- Alborz mountains are cut in half: on the right of the horizon a flat cream wall shows instead of the mountains. Open.

## Build 170 (commit b7c095a), 2026-12-22
- Bicycle: the kickstand stays down while riding. -> 10e: the stand is split off the frame mesh at load
  (bicycle and motorbike 125) and shown only while parked.
- Car lamps: still apart from the body and separate from it; when the car rocks left and right the lamps
  stay fixed on the screen. Worst current problem. -> 10d: lamps are children of the body node (or the
  bike's Lean pivot), placed on the model's own lamp surfaces; the model's headlamp glass glows at night.
- None of the new cars (Logan, Xantia, Zamyad, 206, 206 sedan) are in the game. -> 10f: all five imported
  (assets/cars_v2), in traffic, the parked rows and rideable.
- Buttons are still not in an open-world (GTA-like) style. Open (task 4).

## Build 169 (commit ae30ec4), 2026-12-22
- Benz 190 body: fixed (was only wheels).
- Head/tail lamps still stand slightly off the body. -> 10c: lamp face at the most recessed point.
- Arash on the slope round the square (Azadi plaza): stands and runs hunched forward, knees bent.
  -> 10c: grounded pose on the podium, floor snap on slopes.
- Brake lamps should get brighter when braking, day and night; brakes should be stronger overall.
  -> 10c: brake lamps, BRAKE 16 -> 22.
- University of Tehran gate: only a few columns, no real gate. Open (needs a proper gate model).
- Laleh Park trees: green "balloons" not attached to the ground. -> 10c: chenar trees with trunks.
- New cars (Logan, Xantia, Zamyad, 206, 206 sedan): not in the game yet (not imported). Open.
- Street names do not match the real streets and the city is much smaller than real (map is 1:5). Open.
- Some lag; wants it as smooth as Mamouli Davandeh. Open (checklist: performance).

## Build 168 (commit 74f456c), 2026-12-22
- Porsche 930: great.
- Benz 190: body not shown, only wheels. -> fixed in 169.
- No white reversing lamps when reversing. -> added in 169.
- Bicycles cannot be ridden. -> rideable in 169.
- Lamps stand off the body; game lags a little. -> 169 / open.

## Build 167 (commit 4c0e414), 2026-12-22
- The road round Azadi Square was two-way; it is one-way. -> 168: route graph one-way.
