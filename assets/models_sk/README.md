# models_sk — owner's Sketchfab picks (Phase 10cj, not wired into the game yet)

Optimised offline with Blender 4.3 (`optimize.py`): decimated, textures 512 px JPEG, one GLB each.
Scale and facing are as the source files had them; normalise at load time like `CarModels` does
(scale to real length, front to −Z, wheels on the ground). Wheels are part of the body mesh (they do not spin).

| File | What | Tris | Real length to scale to | Use in game |
|---|---|---|---|---|
| civil_citybus.glb | city bus | 9.1k | 12.0 m | street traffic on main roads (not BRT lanes) |
| civil_garbage_truck.glb | garbage truck | 12.0k | 8.0 m | slow traffic, early morning more |
| civil_ambulance.glb | ambulance | 9.4k | 6.0 m | rare traffic |
| civil_fire_truck.glb | fire truck | 12.0k | 9.0 m | rare traffic / parked at a station |
| civil_towtruck.glb | tow truck | 8.0k | 7.0 m | rare traffic |
| civil_rdservtruck.glb | road service truck | 8.2k | 5.3 m | parked at roadworks |
| civil_postvan.glb | post van | 6.0k | 5.0 m | traffic, parked by post depot |
| civil_school_bus.glb | school bus | 11.5k | 9.0 m | morning/afternoon traffic |
| civil_taxi.glb | yellow taxi (generic) | 7.3k | 4.8 m | extra taxi body |
| car_peugeot3008.glb | Peugeot 3008 (CC-BY-NC) | 15.0k | 4.45 m | luxury traffic + drivable, top ~200 km/h |
| car_dodge_demon.glb | Dodge Challenger Demon | 15.1k | 5.0 m | rare drivable luxury, top ~320 km/h |
| car_fairlady_z.glb | Nissan 240Z 1978 (CC-BY-NC) | 15.1k | 4.1 m | rare classic, top ~210 km/h |
| car_peugeot_vgt.glb | Peugeot Vision GT race car | 15.1k | 4.8 m | very rare / race arch missions only, top ~330 km/h; has Peugeot/Total decals |
| bike_jawa.glb | café-racer motorbike | 8.7k | 2.0 m | second ridable bike (like motorbike_125) |
| helmet_arash.glb | motorbike helmet | 6.8k | 0.30 m tall | on Arash's head while riding |
| train_tangara.glb | 4-car train | 11.7k | as is (≈54 m) | runs on the metro viaduct (metro_viaduct.gd) |
| tree_park_1.glb, tree_park_2.glb | low-poly trees | 1.1k / 1.4k | 5–12 m tall (scale per instance) | parks and some boulevards |

Licences and authors: CREDITS.md. Police car of the civil pack deliberately not included.
