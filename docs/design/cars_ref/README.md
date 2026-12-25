# Iranian car models — task for an AI modeler (ChatGPT / Claude)

راهنمای فارسی کوتاه در پایین هست.

This folder holds reference photos for six Iranian cars that the game "Sayeh" (Godot 4.3, Android) still needs.
A first attempt (generic boxy cars from one template) was rejected by the owner. **Build each car accurately so it is recognisable at a glance and cannot be confused with its siblings.** Work on one car at a time.

| Folder | Car | Body | Real L × W × H (m) | Wheelbase | Photos |
|---|---|---|---|---|---|
| `saina/` | Saipa Saina (current) | 4-door sedan (NOT a hatchback) | 4.215 × 1.663 × 1.484 | 2.415 | 1 side, 2 front, 3 rear, 4 3/4 front, 5–6 rear 3/4 |
| `shahin/` | Saipa Shahin | 4-door sedan, modern | 4.460 × 1.768 × 1.501 | 2.650 | 1 3/4 front, 2 rear 3/4, 3 studio 3/4, 4–5 more views |
| `tiba/` | Saipa Tiba (sedan) | 4-door sedan, round 2000s shape | 4.105 × 1.635 × 1.484 | 2.410 | 1 rear, 2 front 3/4 |
| `quick/` | Saipa Quick | 5-door hatchback, roof rails, black arch cladding | 4.005 × 1.688 × 1.525 | 2.412 | 1 front 3/4, 2 rear 3/4, 3–4 side/rear 3/4 |
| `rana/` | IKCO Runna (Rana) | 4-door sedan (206-based, high trunk) | 4.292 × 1.684 × 1.453 | 2.445 | 1–3 front 3/4, 4 rear 3/4 |
| `rira/` | IKCO Reera | compact crossover SUV, black cladding | 4.334 × 1.808 × 1.638 | 2.590 | 1 front 3/4, 2 rear (EV trim, same body) |

Dimension sources: Wikipedia pages of each model and carsandbox.com (Quick). Check them again and say which you used.
Photos: Wikimedia Commons, transport.kg, autoreview.ru, autodato.com, planetcarsz.com (reference only, not shipped).

## How to work (follow every step)

1. **Study first.** Before code, write a spec: real dimensions, wheel size, ground clearance, body type, a side-silhouette list of key points in metres from the front bumper (bumper top, hood front, windshield base, roof front, roof peak, roof rear, rear window base, trunk/tailgate top, rear bumper), and the 5–8 features that make this car recognisable (headlight shape, grille, tail-lights, C-pillar, window-line kink, arches, rails, cladding, bumpers).
2. **Model** with a Blender 4.3 Python script (`blender -b -P script.py`). Body lofted from at least 10 real cross-sections, not boxes: tumblehome, taper at nose and tail, sloped hood, correct windshield rake, curved roof. Correct door count with thin dark seams, B and C pillars in the right place, wheel arches cut into the body, wheels at the right size and track. Lights, grille, bumpers, mirrors, handles, blank white plates shaped like the photos. No logos, no text.
3. **Verify.** Render side, front, rear and 3/4 views with Cycles on CPU (EEVEE fails headless without libEGL), 1024 px, grey background. Compare with the photos, list every difference, fix, render again. Repeat until it is clearly this car.
   Blender on Debian/Ubuntu: `sudo apt-get install -y blender python3-numpy` (numpy is needed by the glTF exporter). If you cannot run Blender, give the full script and say plainly that you have not seen the renders.

## Technical rules (all required)

- Metres. In Blender the front points +Y; the exported glTF is Y-up with the front facing −Z. Car left = −X.
- Origin at the car centre on the ground.
- Vertex colours only (`COLOR_0`), one material named `VertexColor`, no textures. Body paint white (the game tints it), glass dark blue-grey, tyres near black, rims silver.
- One GLB with two root empties `<car>_LOD0` and `<car>_LOD1`. Under each, exactly 9 single-surface meshes with the `_LOD0`/`_LOD1` suffix: `Body`, `Wheel_FL`, `Wheel_FR`, `Wheel_RL`, `Wheel_RR`, `Door_Left`, `Door_Right`, `Glass_FL`, `Glass_FR`.
- Wheel origin at the axle centre (spins about local X). Door origin on the front hinge line at the door bottom (opens about Y). `Glass_FL`/`Glass_FR` = left/right halves of the windshield; front door glass is part of the door; other glass is part of `Body`.
- LOD0 4,000–8,000 triangles; LOD1 about a third, same silhouette. No duplicate or hidden faces.
- No police, security, political or religious markings.

## Where to put the result

Do not change any game code or other files. Add only:

- `docs/design/cars_ref/out/<car>/<car>.glb`
- `docs/design/cars_ref/out/<car>/build_<car>.py`
- `docs/design/cars_ref/out/<car>/preview_side.png`, `preview_front.png`, `preview_rear.png`, `preview_34.png`
- `docs/design/cars_ref/out/<car>/README-fa.md` (Persian: spec, sources, measured size, triangle counts per LOD)

Use a branch named `cars-<car>` (for example `cars-saina`) and open a pull request; do not push to `main`, do not force-push, do not delete anything. Hark reviews the GLB and wires it into the game.

---

## راهنمای فارسی

عکس‌های مرجع شش ماشین در پوشه‌های همین‌جاست. هر هوش مصنوعی یک ماشین را بردارد (پیشنهاد: ChatGPT شاهین، کلود ساینا)، طبق مراحل بالا با دقت بسازد، خروجی را در `docs/design/cars_ref/out/<نام ماشین>/` روی شاخهٔ `cars-<نام>` بگذارد و Pull Request باز کند. به کد بازی دست نزند. بعد هارک بررسی و وارد بازی می‌کند.
