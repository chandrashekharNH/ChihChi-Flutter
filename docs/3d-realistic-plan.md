# Realistic 3D for ChihChi (Flutter) — plan and progress

Started 2026-10-24. Goal from the owner: make ChihChi look realistic 3D, game by game, on Android and
iOS from this Flutter app. Turbo Race first, then every other game.

## Decisions (owner)

- **Look:** photo-realistic.
- **Drivers:** realistic 3D animals (each racer's animal) in the cars.
- **Models:** AI-generated (Meshy/Tripo); the owner generates them from prompts we write, we convert
  and fit them. Until then the cars use the CC-BY Khronos car below.
- **Platform:** this Flutter app is the future for both Android and iOS; the native iOS app gets no
  new 3D work.

## Engine: flutter_scene

Compared on 2026-10-24 with a throwaway test (same car, ground and sky in each engine):

| | flutter_scene 0.24.3 (Flutter GPU) | Thermion 0.5.0 (Filament) |
|---|---|---|
| iPhone 15 Pro Max | 72 fps, 45–50 fps once warm (one car, full post-processing) | stalled, no frames reported |
| Android emulator (GLES) | 3–30 fps, sky drew black | 50–58 fps, sky and shadows correct |
| Setup | needs Flutter 3.47+, Flutter GPU switched on | plugin needed a compileSdk override |

Chosen: **flutter_scene** (works on a real iPhone, maintained by the Flutter GPU author, draws
inside Flutter so the HUD overlays need no changes). To check on a real Android phone: the black
sky (likely the emulator's OpenGL ES path).

Setup it needs:
- Flutter **3.47.8** or newer (this Mac had 3.44.1; run `flutter upgrade`).
- `flutter pub add flutter_scene` and `dart run flutter_scene:init --no-skills`.
- Flutter GPU on: iOS `Info.plist` `FLTEnableFlutterGPU = true`; Android manifest
  `<meta-data android:name="io.flutter.embedding.android.EnableFlutterGPU" android:value="true" />`.
- Read the package's agent skills (`skills/flutter_scene-*` in the package) before writing code:
  `vector_math.dart` (not `_64`), whole-value transforms, `SceneView`, `scene.environmentSettings`.

## Done

- `assets/models/race_car.glb` (43k triangles, 2.3 MB) for the player and
  `assets/models/race_car_far.glb` (13.7k triangles, 1.1 MB) for rivals, from Khronos
  **CarConcept** (Eric Chadwick, © Darmstadt Graphics Group, **CC-BY 4.0** — credit in the app's
  About page is required). Source: github.com/KhronosGroup/glTF-Sample-Assets, Models/CarConcept.
  Layout: `Car` › `Body` (one draw per material) + `WheelFrontL/R`, `WheelRearL/R` (origin at the
  hub, spin/steer these). Material **`Paint`** is the body colour, recoloured per racer.
- `tools/models/optimize_car.mjs` (gltf-transform): strips interior, keeps wheels, joins by
  material, simplifies, tinted glass instead of transmission, 1024 px WebP textures.
  `cd tools/models && npm install && node optimize_car.mjs in.glb out.glb [--ratio 0.25] [--error 0.002]`
  (rivals: `--ratio 0.06 --error 0.012`).

- **3D Turbo Race, first version (2026-12-06, branch `3d/turbo-race`)**:
  `lib/game/scenes/turbo_race_world_3d.dart` builds the race in real 3D with flutter_scene: textured
  road (asphalt, grass and paving textures made in code), kerbs, lines, barriers, bridge decks, the
  start gantry, boost pads (pulsing glow), every piece of scenery `TurboRaceScene` places (houses with
  roofs, towers with windows lit at sunset, low-poly trees, lamps, traffic lights, parked cars,
  pillars), sunlight with shadows, fog, and the CarConcept cars (racer colours, wheels that roll and
  steer, rivals see-through when right behind ChihChi).
  - `TurboRaceScene` keeps the camera and, with `world3D` on, draws only what sits on top with the
    same camera: gates, stars, name tags, boost flames, sparks, speed lines, confetti, the gantry
    banner words. It also paints the sky behind the 3D world (`paintSkyBehind3D`): the engine's sky
    shader drew black on the Android emulator. The physical sky still lights the scene.
  - The race's coordinates are right-handed and flutter_scene's left-handed: points are mirrored
    (x → −x) on the way in.
  - On: Android and iOS phones and tablets (`DeviceProfile.supports3D`). Off: TVs, low-power devices,
    web, Windows, or `--dart-define=TURBO_3D=false`. If the world fails to build (no Flutter GPU) or
    takes over 12 s, the race falls back to the 2.5D drawing.
  - Flutter GPU is switched on in `AndroidManifest.xml` and `Info.plist`; `hook/build.dart` converts
    the .glb models at build time (`flutter_scene_generated/` holds the output, never committed).
  - Checked on the Pixel 9 Pro emulator (`integration_test/turbo_3d_test.dart` drives race 1; screen
    captured with `adb exec-out screencap`, since the in-app layer capture can't see the 3D view).
    Still to check on a real phone: frame rate, the look of the shadows, and the iPhone.
  - Not yet: the child's face in the helmet (the CarConcept car has a closed roof), gates as 3D
    objects (they are drawn on top, so a building can't hide them), animal drivers.

## Next steps

1. **3D Turbo Race renderer** (new `lib/game/scenes/turbo_race_3d.dart`), drawing from the
   existing `TurboRaceSimulation` (rules unchanged), keeping `TurboRaceScene` (2.5D painter) as the
   fallback where Flutter GPU is unavailable:
   - sky: HDR per `TurboSky` (Poly Haven CC0, e.g. `kloofendal_48d_partly_cloudy_puresky`)
   - road ribbon with asphalt texture (Poly Haven `asphalt_01`), kerbs, barriers, lane paint
     (`depthLayer` to avoid z-fighting), grass (`aerial_grass_rock`), start gantry
   - scenery from `_buildScenery` as lit 3D props (later replaced by models)
   - gates (text/shape panels via textures from Flutter images), stars, boost pads
   - cars: GLB instances, per-racer `Paint`, spinning/steering wheels, boost flames, shadows
   - chase and intro cameras as in `TurboRaceScene`; name tags and confetti as Flutter overlay
   - look: start from the package's "showcase" preset, profile on phone, adaptive quality on
2. **The 9 missing worlds (races 6–50):** Forest Town, Underground City, Coastal City, Desert
   Kingdom, Snow City, Mountain Kingdom, Dino Valley, Future City, Magic Kingdom — new
   `TurboEnvironment`/`TurboSky` cases, scenery, surfaces and weather, race definitions
   (see the iOS Turbo Race plan phases 2–4).
3. **AI model prompts** for the owner: 8 racer cars (no wheels) + 1 wheel, 8 animal drivers,
   scenery per world.
4. **Other games, one at a time:** Catch Letter, Catch World, Learn Blaster, Build the Picture,
   AR Explorer, the child's character.

Tests for each step: `flutter analyze`, `flutter test`, Android emulator, the owner's iPhone.
