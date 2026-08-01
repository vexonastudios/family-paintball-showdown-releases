# Phase 4 — Presentation, settings, and release polish

## Current status

Phase 4A character presentation, Phase 4B settings/accessibility, and Phase 4C
final presentation audio are implemented. Remaining Phase 4 work is
intro-video playback, physical multi-PC acceptance, and Windows release
packaging. Phase 5 family-ready lobby flow and server-owned bots were implemented
after this presentation pass; see `docs/PHASE_5.md`.

## Phase 4A: animated paintball rangers

The stable `CharacterBody3D`, capsule, first-person camera, marker rules, and
server authority are unchanged. `paintball_avatar_visual.gd` owns a cosmetic
third-person layer beneath the player scene.

- Three curated styles come from Quaternius' Toon Shooter Game Kit.
- The source is CC0 and recorded in
  `assets/models/quaternius/toon_shooter/LICENSE.md`.
- Source silhouettes are normalized to the same safe gameplay dimensions.
- Each source includes a cohesive helmet/mask, padded uniform, hands, and boots.
  All imported weapon meshes are disabled; a hopper-fed recreational marker is
  attached to the proven animated hand socket using lightweight primitives.
- Team colors and local family portraits remain presentation-only. One compact,
  distance-fading overhead plate combines the name, team accent, and optional
  portrait without duplicating a chest/floating badge.

The imported animation set supplies idle, walk, sprint-with-marker, jump, fall,
crouch, hit reaction, fire, and Out clips. A local `AnimationTree` blends the
locomotion state with filtered upper-body aim, fire, and reload layers. The Out
clip plays briefly after collision is disabled, then the model hides until the
authoritative respawn.

## Network and performance contract

Movement and hit validation remain server-authoritative. The existing 15 Hz
player snapshot gained one integer bit field containing sprint, aim, and reload.
Clients derive all bone motion locally. Accepted-shot replication triggers the
fire one-shot, so no second shot protocol is required.

Per-player presentation budget, measured by the automated test:

- 5,034 to 6,268 triangles, depending on style;
- 10 to 12 rendered meshes, including the marker;
- one imported skeleton and local animation tree;
- one spatial audio player that is idle except for bounded footsteps;
- zero GPU particles and zero replicated bones.

At 11 players the worst-case character total remains below 69,000 triangles.
Hidden source equipment creates no draw calls, and physical integrated-GPU
testing remains the release authority.

## First-person game feel

The local marker now interpolates between hip and aimed positions, adds bounded
movement bob, crouch offset, recoil recovery, muzzle-puff decay, and a timed
reload arc. These transforms are cosmetic and never modify camera aim, the
server view sample, muzzle authority, spread, or projectile direction.

Soft spatial footsteps use a bounded set of CC0 transients through the existing
Effects bus, with different cadence and volume for walk, sprint, and crouch.
Paint, reload, and empty-hopper cues retain small pitch variation so repeated
actions feel less mechanical.

## Phase 4B: settings and accessibility

One reusable full-screen overlay is available from the front menu, offline
practice pause, and the local LAN pause menu. Offline practice remains paused
under it. LAN play never pauses the `SceneTree`, so the listen server, network
polling, other players, timers, and authoritative match state continue normally.

The settings file now remembers:

- Very Low, Performance, Balanced, and Quality graphics profiles;
- Windowed, borderless, and fullscreen modes, three window resolutions, and
  VSync;
- master and Effects-bus volume;
- mouse sensitivity and invert-Y;
- keyboard/mouse bindings for movement, jump, sprint, crouch, fire, aim, refill,
  and scoreboard;
- hold/toggle crouch, reduced motion, high-contrast HUD feedback, larger core HUD
  text, and crosshair size.

Binding capture accepts keyboard keys and standard mouse buttons. It rejects
duplicates, unsupported inputs, and Escape, which always remains pause/back.
Reset Defaults restores the complete schema and the two default crouch bindings.
The loader accepts the earlier single-event binding format and repairs the brief
development format that omitted Ctrl from the default crouch pair.

Very Low is a new stable profile ID, leaving the earlier numeric Performance,
Balanced, and Quality save values unchanged. It disables shadows, fog, and SSAO,
uses a more aggressive LOD bias, and shortens mesh visibility without changing
collision, player authority, or match rules.

## Phase 4C: final presentation audio

The six original runtime tones are replaced in normal play by 17 curated CC0
files from Kenney Impact Sounds, RPG Audio, and Interface Sounds. Exact source
names, official pack pages, processing, and the CC0 declaration are recorded in
`assets/audio/kenney/LICENSES.md`.

The shipping set includes:

- two pneumatic marker-pop variations;
- three soft paint-impact variations;
- four understated footstep variations;
- separate jump-takeoff and controlled-landing cues;
- separate hopper-open and latch-close reload cues;
- one empty-hopper warning and two positive tag confirmations;
- muted, deliberately non-tonal UI hover, confirm, and back cues;
- a close padded-jersey paint impact and a soft tagged-out stumble cue.

All files are 44.1 kHz mono Ogg Vorbis and total approximately 149 KiB before
Godot import metadata. They were trimmed, faded, and attenuated at the source,
then pass through the saved Effects-bus volume. The local marker, remote avatar,
practice targets, and HUD retain their existing audio boundaries. Local
tagged-out feedback is derived from the accepted server tag: paint impact plays
immediately, the gear stumble follows after 110 ms, and teammate spectating
waits briefly for the nonviolent camera drop to read.

The complete set is prewarmed at application startup. This removes first-shot,
first-impact, and first-menu cache work from live input and network packet paths.

Every paint impact now uses a six-voice `AudioStreamPlayer3D` pool owned by the
fixed splat pool. Rapid fire recycles those players and never allocates new
audio nodes. UI sounds use two persistent players so a confirmation transient
can finish after a scene change. No sound is replicated as a new network event:
clients derive it from the already-authoritative shot, impact, and tag flow.

`FriendlyAudio` retains small generated fallbacks only for a missing or damaged
import, ensuring presentation audio can never block gameplay. Normal builds load
the curated assets and cycle variations deterministically.

## Validation

```powershell
$godot = "C:\Projects\apps\godot-fps\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe"
$project = "C:\Projects\apps\multiplayer-fps"

& "$project\tests\run_phase1_tests.ps1" -GodotPath $godot
& "$project\tests\run_phase2_tests.ps1" -GodotPath $godot
& "$project\tests\run_phase3_tests.ps1" -GodotPath $godot
```

The focused character check is also runnable directly:

```powershell
& $godot --headless --path $project --script res://tests/character_presentation_test.gd
& $godot --headless --path $project --script res://tests/settings_accessibility_test.gd
& $godot --headless --path $project --script res://tests/audio_presentation_test.gd
```

For rendered inspection, run without `--headless`:

```powershell
& $godot --path $project --script res://tests/capture_character_gallery.gd
& $godot --path $project --resolution 1280x720 --script res://tests/capture_settings_preview.gd
```

## Remaining Phase 4 sequence

1. Add optional intro-video playback with skip, mute, first-launch preference,
   and a static fallback for unsupported video hardware.
2. Run sustained Team and FFA matches on a real Windows LAN pair, then the
   intended 11-player group and one low-powered integrated-GPU PC.
3. Export one signed/versioned Windows build and verify firewall, clean install,
   saved profile, host/join, disconnect, and uninstall behavior.

The lobby still chooses between the two lightweight ranger silhouettes by a
stable peer-derived style seed. A self-service character-style picker remains a
separate UI task; portraits, height, and team colors already identify players.
