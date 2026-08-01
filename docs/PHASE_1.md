# Phase 1 delivery: playable offline prototype

## Outcome

Phase 1 is a runnable Godot project, not a design-only scaffold. In the current
Phase 2 project, F5 opens the LAN menu and **Offline Practice** starts this
first-person practice session with movement, mouse look, aiming,
sprinting, jumping, semi-automatic paintball launching, mild projectile drop,
target tags, temporary splats, ammo, refill, HUD, scorecard, pause, restart, and
original procedural placeholder audio. Phase 4C later replaced the normal
runtime path with the curated CC0 set documented in `docs/PHASE_4.md`; the
procedural generator remains only as a missing-asset fallback.

Validated engine: **Godot 4.6.3 stable**, Windows x86_64, Compatibility renderer.
The supported target is Godot 4.4 through the current Godot 4.x line.

## Files created in Phase 1

Every required implementation is complete at the listed path; there are no
pseudocode files or missing scene-generation steps.

### Project and documentation

- `.gitignore` — excludes Godot cache and local exports.
- `project.godot` — renderer, window, physics, layers, autoloads, and all Phase 1
  input actions. Phase 2 later changed its configured main scene to the LAN menu.
- `README.md` — opening, controls, architecture, testing, export, replacement,
  status, and troubleshooting instructions.
- `docs/PHASE_1.md` — this phase report.

### Assets

- `assets/textures/icon.svg` — original colorful project icon.
- `assets/textures/icon.svg.import` — Godot-generated texture import metadata.
- `assets/textures/paint_splat.svg` — original 64×64 alpha splat shape.
- `assets/textures/paint_splat.svg.import` — Godot-generated texture import
  metadata.
- `assets/audio/README.md` — records the current curated audio layout and license trail.
- `assets/models/README.md` — explains primitive placeholder models.

### Autoload

- `autoload/settings_manager.gd` — local config load/save plus Master and Effects
  bus volume application.
- `autoload/settings_manager.gd.uid` — Godot stable script UID.

### Scenes

- `scenes/main.tscn` — complete offline game composition.
- `scenes/maps/practice_arena.tscn` — arena root, spawn, and six target instances.
- `scenes/player/player.tscn` — capsule player, camera, avatar, marker model, muzzle,
  audio, and timers.
- `scenes/weapons/paintball_projectile.tscn` — pooled low-poly visible paintball.
- `scenes/props/paint_target.tscn` — collision, cheerful target mesh, labels,
  feedback timer, and audio.
- `scenes/effects/paint_splat.tscn` — Compatibility-safe alpha quad.
- `scenes/ui/practice_hud.tscn` — HUD, crosshair, hit marker, instructions,
  scorecard, and pause menu.

### Scripts

- `scripts/offline_practice.gd` — Phase 1 game authority, score, hit routing, reset.
- `scripts/maps/practice_arena.gd` — optimized primitive arena construction.
- `scripts/player/player_controller.gd` — movement, gravity, jump, look, aim input.
- `scripts/weapons/paintball_marker.gd` — ammo, refill, semi-auto rate, spread,
  launch requests, feedback.
- `scripts/weapons/paintball_projectile.gd` — visible ballistic motion and swept-ray
  collision.
- `scripts/weapons/projectile_pool.gd` — fixed 40-projectile pool.
- `scripts/gameplay/paint_target.gd` — tag reaction and target reset.
- `scripts/effects/paint_splat.gd` — orientation, lifetime, fade, reuse.
- `scripts/effects/splat_pool.gd` — fixed 96-splat pool and oldest-first recycling.
- `scripts/effects/friendly_audio.gd` — curated sound loader, variation cycle, and safe fallback synthesis.
- `scripts/ui/practice_hud.gd` — HUD presentation, pause, scorecard, UI signals.

Godot generated these stable UID files, which preserve references across renames:

- `autoload/settings_manager.gd.uid`
- `scripts/effects/friendly_audio.gd.uid`
- `scripts/effects/paint_splat.gd.uid`
- `scripts/effects/splat_pool.gd.uid`
- `scripts/gameplay/paint_target.gd.uid`
- `scripts/maps/practice_arena.gd.uid`
- `scripts/offline_practice.gd.uid`
- `scripts/player/player_controller.gd.uid`
- `scripts/ui/practice_hud.gd.uid`
- `scripts/weapons/paintball_marker.gd.uid`
- `scripts/weapons/paintball_projectile.gd.uid`
- `scripts/weapons/projectile_pool.gd.uid`
- `tests/capture_phase1_preview.gd.uid`
- `tests/phase1_smoke_test.gd.uid`

The `.godot/` import/editor cache is generated locally and intentionally ignored.

### Tests

- `tests/phase1_smoke_test.gd` — framework-free engine integration suite.
- `tests/phase1_smoke_test.gd.uid` — Godot stable test-script UID.
- `tests/run_phase1_tests.ps1` — repeatable import, integration, and boot runner.
- `tests/capture_phase1_preview.gd` — optional rendered screenshot helper.
- `tests/capture_phase1_preview.gd.uid` — Godot stable preview-script UID.

## Complete code delivery index

The links below are the canonical, complete Phase 1 source—not excerpts. Opening a
link shows every line required by that project resource.

### Configuration and assets

- [`project.godot`](../project.godot)
- [`autoload/settings_manager.gd`](../autoload/settings_manager.gd)
- [`assets/textures/icon.svg`](../assets/textures/icon.svg)
- [`assets/textures/paint_splat.svg`](../assets/textures/paint_splat.svg)

### Complete scenes

- [`scenes/main.tscn`](../scenes/main.tscn)
- [`scenes/maps/practice_arena.tscn`](../scenes/maps/practice_arena.tscn)
- [`scenes/player/player.tscn`](../scenes/player/player.tscn)
- [`scenes/props/paint_target.tscn`](../scenes/props/paint_target.tscn)
- [`scenes/weapons/paintball_projectile.tscn`](../scenes/weapons/paintball_projectile.tscn)
- [`scenes/effects/paint_splat.tscn`](../scenes/effects/paint_splat.tscn)
- [`scenes/ui/practice_hud.tscn`](../scenes/ui/practice_hud.tscn)

### Complete gameplay code

- [`scripts/offline_practice.gd`](../scripts/offline_practice.gd)
- [`scripts/maps/practice_arena.gd`](../scripts/maps/practice_arena.gd)
- [`scripts/player/player_controller.gd`](../scripts/player/player_controller.gd)
- [`scripts/weapons/paintball_marker.gd`](../scripts/weapons/paintball_marker.gd)
- [`scripts/weapons/paintball_projectile.gd`](../scripts/weapons/paintball_projectile.gd)
- [`scripts/weapons/projectile_pool.gd`](../scripts/weapons/projectile_pool.gd)
- [`scripts/gameplay/paint_target.gd`](../scripts/gameplay/paint_target.gd)
- [`scripts/effects/paint_splat.gd`](../scripts/effects/paint_splat.gd)
- [`scripts/effects/splat_pool.gd`](../scripts/effects/splat_pool.gd)
- [`scripts/effects/friendly_audio.gd`](../scripts/effects/friendly_audio.gd)
- [`scripts/ui/practice_hud.gd`](../scripts/ui/practice_hud.gd)

### Complete test code

- [`tests/phase1_smoke_test.gd`](../tests/phase1_smoke_test.gd)
- [`tests/capture_phase1_preview.gd`](../tests/capture_phase1_preview.gd)
- [`tests/run_phase1_tests.ps1`](../tests/run_phase1_tests.ps1)

### Reserved project folders

The requested professional structure is present. `scenes/menus/`,
`scripts/networking/`, `scripts/game_modes/`, and `resources/` are intentionally
empty in Phase 1; adding code there now would cross the agreed phase boundary.

## Scene and node hierarchy

No manual node creation is required—the checked-in `.tscn` files are complete.
For modification or reconstruction, use these exact contracts.

### `scenes/main.tscn`

```text
OfflinePractice (Node3D, offline_practice.gd)
├── WorldEnvironment
├── SunLight (DirectionalLight3D, shadows off)
├── PracticeArena (practice_arena.tscn)
├── ProjectilePool (Node3D, projectile_pool.gd)
├── SplatPool (Node3D, splat_pool.gd)
├── Player (player.tscn)
└── PracticeHUD (practice_hud.tscn)
```

`OfflinePracticeGame` is the sole Phase 1 scoring authority. It connects marker,
pool, target, and HUD signals in `_ready()`.

### `scenes/player/player.tscn`

```text
Player (CharacterBody3D, player_controller.gd)
├── CollisionShape3D (CapsuleShape3D)
├── Avatar
│   ├── Jersey
│   └── Helmet
└── Head
    └── Camera3D
        └── PaintballMarker (paintball_marker.gd)
            ├── Body / Barrel / Hopper / Grip
            ├── Muzzle
            │   └── PaintPuff
            ├── PuffTimer
            ├── ReloadTimer
            └── ActionAudio
```

Keep `Head` as pitch and the player root as yaw. Keep marker requests separate
from impact decisions so networking can replace the authority without rewriting
input or visuals.

### `scenes/maps/practice_arena.tscn`

```text
PracticeArena (Node3D, practice_arena.gd)
├── Geometry (runtime primitive children)
├── PlayerSpawn (Marker3D)
└── Targets
    ├── CenterPal
    ├── LeftPal
    ├── RightPal
    ├── FarPal
    ├── FortPalLeft
    └── FortPalRight
```

The arena script adds a floor, four boundaries, a spawn backstop, forts, low
walls, angled center cover, hay-style cover, barrels, ramps, and lane signs. Each
solid prop has a matching primitive collision shape.

### `scenes/ui/practice_hud.tscn`

```text
PracticeHUD (CanvasLayer, always processes pause input)
├── Root
│   ├── TopBar / Margin / HBox / labels
│   ├── Crosshair
│   │   ├── Top / Bottom / Left / Right
│   │   └── HitMarker / SlashA / SlashB
│   ├── FeedbackLabel
│   ├── InstructionPanel / Margin / Text
│   ├── AmmoPanel / Margin / VBox / labels
│   ├── StatsOverlay / Margin / StatsText
│   └── PauseOverlay / Center / PausePanel / Margin / VBox / buttons
├── FeedbackTimer
└── FeedbackAudio
```

The CanvasLayer and feedback timer use `PROCESS_MODE_ALWAYS`, which lets Escape
resume the tree while gameplay nodes remain paused. `Root` fills the viewport;
the crosshair is center-anchored, instructions are bottom-left, and ammo is
bottom-right at the 1280×720 design size.

### `scenes/props/paint_target.tscn`

```text
PaintTarget (StaticBody3D, paint_target.gd, layer: Paint Targets)
├── CollisionShape3D (BoxShape3D)
├── Visuals
│   ├── Jersey / Head / Mask
│   ├── LeftArm / RightArm / Stand / Base
│   ├── NameLabel
│   └── FeedbackLabel
├── FeedbackTimer (one-shot, 0.75 seconds)
└── FeedbackAudio (AudioStreamPlayer3D)
```

Keep hit collision on the root so the swept-ray collider exposes
`receive_paintball_hit()`. Visual reactions stay under `Visuals`; they never award
their own score.

### `scenes/weapons/paintball_projectile.tscn`

```text
PaintballProjectile (Node3D, paintball_projectile.gd)
└── BallMesh (MeshInstance3D, low-poly SphereMesh, shadows off)
```

The pool owns scene instances. Do not add a rigid body or per-projectile timer;
the script advances velocity and sweeps a ray with a World/Player/Target mask.

### `scenes/effects/paint_splat.tscn`

```text
PaintSplat (Node3D, paint_splat.gd)
└── SplatMesh (MeshInstance3D, 0.58 m QuadMesh, shadows off)
```

The script supplies the transparent unshaded material, imported splat texture,
surface-normal orientation, 22-second display, 3-second fade, and pool reuse.

## Exact automated test record

Run on the delivery workspace with Godot 4.6.3:

```text
Godot editor/import parse: PASS (exit 0)
Configured main-scene boot: PASS (exit 0)
Phase 1 integration suite: PASS (exit 0)
Compatibility OpenGL render and screenshot: PASS (exit 0)
```

The integration suite passed checks for:

- Compatibility renderer and 1280×720 settings.
- Eleven required input actions.
- Main scene load and typed root instantiation.
- CharacterBody3D, capsule, active camera, muzzle, and HUD contracts.
- Exactly 40 pooled projectiles and 96 pooled splats.
- One shadowless light and no default GPU particle nodes.
- Six practice targets.
- Forward movement, grounded stability, sprint advantage, and jump.
- Mouse yaw and clamped pitch.
- Valid single shot, ammo decrement, and immediate fire-rate rejection.
- One projectile producing exactly one target tag and one recycled projectile.
- HUD ammo synchronization.
- Refill start, fire block, completion, capacity, and reserve transfer.
- Forward projectile travel and downward ballistic drop.
- Splat stress recycling with a fixed node count.
- Full practice restart cleanup.

## Manual test procedure

1. Import `project.godot` in Godot 4.4+ and verify **Compatibility** in the editor.
2. Press F5 and choose **Offline Practice**. Confirm a bright arena, centered
   crosshair, instructions, score bar, paintball counter, visible marker, and six
   cheerful targets.
3. Walk with each WASD key and diagonals. Press against every wall and cover prop.
   Confirm no floor sinking, flying, wall passage, or diagonal speed boost.
4. Hold Shift while moving forward. Confirm a controlled speed increase.
5. Press Space on the floor, then press repeatedly while airborne. Confirm one
   grounded jump and no air jumping.
6. Move the mouse slowly and quickly to every edge. Confirm smooth yaw/pitch, no
   roll, and no vertical flip.
7. Single-click left mouse while still, walking, sprinting, and aiming. Confirm one
   soft pop and one visible colored paintball per accepted click.
8. Compare grouping on a wall about 12 meters away: place five splats while
   standing still without aiming, restart and place five while moving sideways,
   then restart and place five while holding right mouse. Confirm moving produces
   the widest grouping and aimed/still produces the tightest grouping.
9. Hold left mouse. Confirm the semi-automatic marker does not continuously launch.
10. Watch a longer shot. Confirm a mild downward arc.
11. Tag near, side, and far targets. Confirm a colored splat, target color flash,
    friendly chime, target wobble, hit marker, **TAGGED!**, total, and accuracy.
12. Launch paintballs at the floor, walls, barrels, and cover. Confirm temporary
    colored splats and no tag score.
13. Empty the 12-paintball hopper. Confirm no negative ammo or phantom launch.
14. Press R. Confirm **REFILLING HOPPER...**, blocked launch during refill, correct
    hopper/reserve values, and completion sound.
    Repeat until the reserve is also empty; confirm dry-fire then explains that
    practice can be restarted from Escape instead of suggesting an unavailable
    refill.
15. Hold Tab. Confirm the scorecard appears only while held.
16. Press Escape. Confirm the pointer releases and pause buttons work. Resume,
    restart, then quit.
17. Continue launching for 3–5 minutes. Confirm old splats fade around 22–25
    seconds and the game does not progressively slow down.

## Low-powered-PC performance test

Headless tests cannot certify frame rate. On a representative Windows PC with
integrated Intel or AMD graphics and 4 GB RAM:

1. Set Windows display scaling normally and run at the configured 1280×720.
2. Close browsers and other GPU-heavy programs.
3. Warm up for 30 seconds, then play for at least five minutes while generating
   many splats.
4. Use Godot's **Debugger > Monitors > Time > FPS** in an editor run, or a trusted
   local frame counter in an export.
5. Record CPU, GPU, RAM, minimum FPS, average FPS, and one-percent-low FPS.
6. Pass the Phase 1 performance gate only if play remains responsive and sustained
   rate is at least 30 FPS; 60 FPS is the target when possible.

The current visual validation machine used an NVIDIA GPU, so integrated-graphics
performance remains a required hardware check rather than an unsupported claim.

## Known Phase 1 limitations

- Offline practice only; no ENet peer, listen server, LAN discovery, IP join,
  lobby, replicated player, disconnect recovery, or firewall port yet.
- No Team Paintball or Free-for-All match rules, timers, rounds, respawns, results,
  or map rotation yet.
- One practice arena, not the two finished multiplayer maps.
- Primitive placeholder player, marker, targets, props, SVG splat, and synthesized
  tones; no production animation rig.
- The settings autoload supports local persistence, but Phase 1 has no screen that
  changes or saves mouse, invert-Y, audio, or key-binding values yet.
- No graphics presets or live audio sliders yet.
- No Windows export preset checked in; README documents a manual Phase 1 export.
- No integrated-GPU performance certification has been made from the available
  high-end validation machine.

These are deliberate phase boundaries, not hidden failures. Phase 2 should begin
only from this passing baseline.
