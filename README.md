# Paintball Party LAN

Paintball Party LAN is a cheerful, family-friendly first-person paintball game
for Godot 4.x, Windows 10/11, and Chromebooks with Android app support. The current runnable build includes the Phase 1
offline practice yard, Phase 2 home-LAN connection flow, and competitive Team
Paintball, Last Team Standing, Free-for-All, and Color Control for up to 12 total
players, including the adult's listen-server PC.

It needs no internet connection to play, account, subscription, relay,
analytics, Steam, Epic, or third-party multiplayer service. Packaged Windows
builds use internet access only to check GitHub for optional verified updates,
while public Chromebook builds use Google Play updates;
an unavailable update service never blocks LAN or offline play. It contains
colorful paint feedback instead of blood or injuries and uses wording such as
**Tagged** and **Out**.

> Current scope: LAN hosting, automatic discovery, manual-IP joining, the lobby,
> synchronized players, server-controlled paintballs, Team Paintball,
> Last Team Standing, Free-for-All, countdowns, timers, score limits, Out/respawn state, spawn
> protection, rounds, results, rematches, local profiles, and disconnect recovery
> are implemented. Six selectable low-poly arenas, including a multilevel indoor
> warehouse, crouching, local family portraits, safe real-height scaling, and saved
> graphics profiles are now implemented. Phase 4A adds three cohesive animated
> low-poly paintball rangers, team uniforms, compact identity plates, spatial
> footsteps, and responsive first-person marker motion. Phase 4B adds a saved
> display/audio/control/accessibility hub, safe key
> rebinding, toggle crouch, HUD comfort options, and a Very Low graphics tier.
> Phase 4C replaces placeholder tones with a tiny purpose-built gameplay/UI sound
> set, CC0 fallbacks, and bounded spatial impact audio. Intro playback, hardware acceptance, and
> packaging remain. Phase 5 adds real lobby Ready states, four quick family
> presets, balanced team shuffle, clear build compatibility, server-owned Easy /
> Normal / Challenging bots, and shared tactical waypoint navigation on all six
> arenas. Bots fill normal host-inclusive player slots and reuse the existing
> authoritative movement, ammo, projectile, tag, and match-rule pipeline. Phase 6
> adds three-zone Color Control, contested overtime, world/HUD objective feedback,
> objective-aware bots, and server-owned capture/scoring on every arena. Private
> one-click practice against three bots and teammate spectating while tagged out
> keep solo practice and family matches active and engaging. Standard controllers
> now work across gameplay and menus with analog movement/look, configurable stick
> response, controller-only visible-target aim assistance, and automatic prompt
> switching in guided training and match HUDs.
> Three server-owned pickup stations now add tactical variety on every map:
> Quick-Fill restores paint, Speed Splash gives a short movement burst, and the
> Rapid Marker temporarily equips a preloaded full-auto marker. Pickups use the
> established three-route layout, recharge visibly, clear when tagged, and can
> be deliberately pursued by bots.

## Requirements

- Godot 4.4 or newer (validated with Godot 4.6.3).
- Windows 10/11, or a Chromebook that supports Android apps.
- Mouse and keyboard, or a standard compatible controller.
- The game opens directly in borderless fullscreen on the current display.
- The same game build on every LAN PC.
- A home Wi-Fi router or Ethernet switch for multiplayer.

The project uses Godot's Compatibility renderer at 1280×720. Its selected
third-party environment models are bundled locally under the permissive CC0
license, so running or exporting the project has no package or download dependency.

## Open the project

1. Start a standard Godot 4.x Windows editor.
2. Choose **Import** and select `project.godot` in this folder.
3. Confirm the editor renderer says **Compatibility**.
4. Press **F5**.

The configured main scene is `scenes/menus/network_menu.tscn`. No scene assembly
or asset download is required. **Offline Practice** remains available on the
first screen.

## Quick family LAN setup

1. Connect every PC to the same normal home Wi-Fi or Ethernet network. Avoid an
   isolated guest network.
2. Run the same build on every PC.
3. On the adult's PC, enter a name, choose **Host LAN Game**, choose the server
   name and total capacity, then choose **Start Lobby**.
4. If Windows asks, allow the editor or game on **Private networks** only.
5. On each child's PC, enter the child's name, choose **Find LAN Games**, select
   the family game, and choose **Join Selected**.
6. If no game appears, enter the IPv4 address shown in the host lobby under
   **Join by IP**. The last valid address is stored only on that PC, reused as
   a discovery hint, and restored the next time the game opens.
7. Before joining, each player may choose a locally stored portrait and enter
   their real height. In the lobby, the adult chooses Team Paintball,
   Last Team Standing, Color Control, or Free-for-All, adjusts the
   map, time, score, respawn, paint, round, friendly-fire, and spawn-protection
   settings, chooses normalized or Family Heights, and optionally moves players
   between Red and Blue.
8. Each person chooses **I'm Ready**. Bots are always ready. Match-setting or
   team changes ask remote players to confirm again.
9. When everyone is ready, the adult chooses **Start Match**.

The host may choose zero to eleven bots, up to the selected total lobby capacity.
Real people take priority over bot seats. **Quick Family Match**, **Young
Players**, **Competitive**, and **Tournament Night** presets configure a safe
rule bundle while preserving the selected mode, map, and bot roster.

In **Color Control**, stand inside Alpha, Bravo, or Charlie for six uncontested
seconds to claim it. Each uncontested owned zone awards one team point per
second. Opposing players contest and pause capture and scoring; a contested zone at zero time triggers
overtime until the contest is resolved. Tags still mark players Out and record
personal statistics, but only objective control changes the team score.

In **Last Team Standing**, every Red and Blue player has one life. A tagged
player stays Out and watches active teammates through the spectator camera.
There are no respawns, no friendly fire, and no score target: the match ends as
soon as one team has no active players. If the safety timer expires first, the
team with more active players wins; equal survivor counts produce a draw.

Each map also contains three contested pickup stations. **Quick-Fill** instantly
fills the hopper and adds 12 reserve paintballs. **Speed Splash** adds 25 percent
movement speed for nine seconds. **Rapid Marker** equips a preloaded 20-ball,
full-auto, faster-loading marker for ten seconds. A collected station recharges
for 22 seconds. Timed effects end when the player is tagged, and a compact HUD
card shows only currently active boosts.

Two children may request the same name. The host assigns a readable temporary
suffix such as `Alex 2`; it does not overwrite the name remembered on that
child's computer.

## Remembered names and statistics

Each PC privately saves its own:

- player name and random local profile identifier;
- last-used host IP;
- team and appearance preference slots for later menus;
- real height and an optional circular 96-pixel family portrait;
- preferred hosted server name and capacity;
- the host's preferred sanitized match configuration;
- lifetime tags, times tagged, shots, hits, accuracy, and LAN sessions.

The data is stored under the local Godot `user://` folder. A selected photo is
cropped, resized, stripped of its original metadata through re-encoding, and
never uploaded. Only the small processed portrait is sent to participants in the
active LAN session. Lifetime counters are a family convenience;
the listen server never trusts them for live scoring. Round scores, match scores,
and winners are authoritative session state and reset for a rematch.

Several game windows on one PC normally share `user://`. Give each test player a
separate profile file with an argument after Godot's `--` separator:

```powershell
& $godot --path $project -- --profile=Kid1
```

## Controls

| Action | Keyboard & mouse | Controller |
| --- | --- | --- |
| Move | W, A, S, D | Left stick |
| Look | Mouse | Right stick |
| Launch paintball | Left mouse button | RT |
| Aim / tighten accuracy | Right mouse button | LT |
| Jump | Space | A |
| Sprint forward | Shift | Left-stick click |
| Crouch / hide behind low cover | C or Ctrl | B |
| Refill hopper | R | X |
| Scoreboard | Hold Tab | Hold Y |
| Local pause menu / release mouse | Escape | Menu / Start |

Escape never pauses the listen server for everyone else. **Settings** is
available from the main menu and both in-game pause menus. Each PC remembers its
window mode, resolution, VSync, four-tier graphics profile, master/effects
volume, mouse sensitivity, controller look speed/deadzone/aim assistance,
invert-Y, key bindings, crouch style, reduced motion, high-contrast HUD, larger
HUD text, and crosshair size. Duplicate keyboard/mouse bindings are rejected;
the standard controller layout remains available independently. Escape remains
reserved for pause/back. LAN settings are local and never pause the listen server.

The graphics choices are Very Low, Performance, Balanced, and Quality; Balanced
is the default. See [`docs/ENVIRONMENT_ART.md`](docs/ENVIRONMENT_ART.md) for the
arena budgets, art sources, and map-authoring rules.

## Networking architecture

- Lobby/gameplay transport: Godot `ENetMultiplayerPeer`, UDP **27840**.
- LAN discovery: small UDP request/reply packets on **27841**, sent through a
  remembered-host unicast route plus local-subnet broadcast, multicast, global
  broadcast, and same-PC loopback fallbacks.
- Host/listen server: peer `1`, also a playable participant.
- Capacity: 12 total players, meaning the host plus up to 11 clients.
- Network/build protocol: `7`; discovery labels incompatible builds **Update
  Needed** and registration explains both build versions.
- Topology: clients communicate with the host; server relay is disabled.
- Object decoding is disabled for multiplayer RPC data.

The host is authoritative for admitted identities, team assignment, sanitized
match settings, clamped family height profiles, movement simulation, crouching,
grounded jumps, fire rate, ammo, reload
timing, projectile collision, hit acceptance, tags, Out/respawn state, spawn
protection, round time, scores, results, and session statistics. Clients send
bounded movement/look intent and fire/reload requests. They do not send
positions, targets, hit claims, scores, respawn requests, time, or ammo.
Lobby, scene-change, snapshot, and gameplay RPCs are addressed only to peer IDs
that are both in the authoritative roster and still connected, so a pending or
rejected late joiner never receives match-scene traffic.

Bots use reserved server-only roster IDs and never receive RPC traffic. Each bot
owns one rate-limited decision node, while all bots share one collision-validated
tactical waypoint graph. Bot decisions feed the same bounded authoritative input
fields used by human clients; bots cannot submit positions, targets, hits, ammo,
or scores. Difficulty changes reaction time and aim error rather than visibility
or rule authority.

Match loading has a ready barrier so a faster PC does not start sending player
RPCs before slower PCs have created the arena. Missing clients time out cleanly.
Stale movement input stops on the host, and clients display a catching-up warning
when authoritative snapshots pause. After the barrier, a server-only tick-driven
rules object advances Countdown, Playing, Round Over, and Match Over. Compact
match snapshots are sent at 5 Hz, with reliable events for important state
changes and results.

Player snapshots also carry one compact visual bit field for sprint, aim, and
reload presentation. Every client animates its local rig from those states;
skeleton bones are never sent over the network. Fire presentation reuses the
accepted-shot event that already drives cosmetic paintballs.

The large coordinators keep stable scene and RPC entry points while delegating
focused work to small services: `match_config.gd` owns shared settings names and
validation, `lobby_roster.gd` owns lobby profiles and team balance,
`match_load_barrier.gd` owns cross-PC readiness, `match_snapshots.gd` owns match
snapshot ordering/encoding/presentation, and `match_results.gd` owns winners and
awards. UI formatting, styling, and lobby match-setting controls live in their
own scripts under `scripts/ui/`.

### Projectile and hit-detection choice

Accepted paintballs are visible pooled `Node3D` projectiles. The host applies
mild gravity and sweeps a ray from the previous position to the next position on
each physics tick. This prevents tunneling while retaining visible travel and is
lighter than networked rigid bodies. Only the host sweep and authoritative rules
can award a tag; self-tags, Out/protected targets, invalid match phases, and
disallowed friendly tags are rejected.

The authority pool contains 224 items and does not discard an active shot to
make room for a new one. Each client has a separate 72-item cosmetic pool. Paint
splats use a bounded 160-item pool. Offline Practice retains its smaller 40-shot
and 96-splat pools.

## Performance design

- Compatibility renderer and 1280×720 viewport.
- One shadowless directional light in each current arena.
- Primitive low-poly geometry and simple collision shapes.
- Static warehouse architecture with four ramps, open railings, and no per-map
  realtime lights.
- Animated characters use 5,034â€“6,268 triangles and 10â€“12 rendered meshes each,
  including paintball gear; an 11-player family group remains below 69,000
  character triangles.
- Character animation is evaluated locally from compact state flags; no bone or
  skin transforms are replicated.
- No post-processing, screen-space effects, dynamic shadows, or GPU particles.
- Fixed projectile and splat pools with temporary effects.
- Curated 44.1 kHz mono paint, movement, tagged-out, reload, UI, and spatial
  footstep cues on the Effects bus, with the documented CC0 set as fallback.
- Client input at 30 Hz and authoritative snapshots at 15 Hz.
- Compact authoritative match-state snapshots at 5 Hz.
- One shared bot waypoint graph per arena; bot decisions are staggered and run
  at approximately 3.3, 5.5, or 8.3 decisions per second by difficulty.

Automated tests prove bounded resources and network rules, not frame rate on
every PC. Test on the intended integrated Intel/AMD machines before claiming a
specific 30/60 FPS result.

## Automated validation

Run an import/parse check and the canonical Phase 3 wrapper from PowerShell:

```powershell
$godot = "C:\Projects\apps\godot-fps\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe"
$project = "C:\Projects\apps\multiplayer-fps"
& $godot --headless --path $project --editor --quit
& "$project\tests\run_phase3_tests.ps1" -GodotPath $godot
```

The Phase 3 wrapper isolates local save folders and coordinates seven separate
Godot processes. It covers sanitized and remembered host settings, balanced team
assignment, host-only team moves, FFA Solo assignment, client authority
rejection, countdown gating, server-owned shots/tags/scores, friendly-fire
rules, Out state, respawning, spawn protection, score-limit and timer endings,
multiple rounds, positive awards, exact duplicate-impact handling, rematch, and
return to the still-connected lobby. Its production scenario runs a real host
and client through the actual match scene and result HUD.

Current Phase 3 result: **258 assertions passed across seven Godot processes,
with zero script or engine errors**.

Run the Phase 2 and Phase 1 regression suites separately:

```powershell
& "$project\tests\run_phase2_tests.ps1" -GodotPath $godot
& "$project\tests\run_phase1_tests.ps1" -GodotPath $godot
```

Phase 2 covers profile write/read persistence, manual-IP
lobby convergence, duplicate names, host-only start, late-join rejection,
disconnect cleanup, repeated host/join cycles, loopback discovery, and the load
barrier. Its two-process gameplay scenario uses the production scene transition
and real client movement, aim, and fire inputs; it checks host-bounded movement
and stopping, snapshot convergence, a deterministic four-metre tag, exactly one
tag/time-tagged, server ammo `12 -> 11`, and matching client HUD ammo.
The capacity scenario admits the host plus 11 clients, compares the canonical
roster and zeroed starting statistics on all 12 peers, and confirms that a 13th
participant receives the readable `This game is full (12 players).` rejection
without disturbing the admitted family session.

The Phase 1 wrapper also runs the Phase 5 family/bot integration test. It covers
all four presets, Ready gating, balanced shuffle, bot-aware load barriers,
navigation graph generation on every map, a four-player host-plus-three-bot
match, authoritative bot movement, bounded decision cadence, and clean shutdown.

The wrapper also runs the Phase 6 objective test. It covers capture timing,
takeovers, contested overtime, objective-only scoring, every map's three-zone
contract, elevated warehouse objectives, bounded world/HUD presentation, bot
attack/defend destinations, a real host-plus-three-bot Color Control match, and
clean transport shutdown.

The wrapper runs a dedicated pickup test across all six maps. It validates
playable placement and floor/deck support, collision-free low-cost presentation,
host-owned collection and recharge, Quick-Fill ammo, Rapid Marker full-auto and
restoration, Speed Splash timing, compact HUD state, effect expiry, and bot
pickup routing.

The Phase 1 wrapper also runs the Phase 4A presentation checks: all three imported
character variants, required animation clips, uniform team materials, hidden
source weapons, bounded identity plates, per-player mesh/triangle ceilings, aim/fire/reload layers,
first-person movement, spatial footsteps, and the short Out animation. It also
runs the Phase 4B settings checks for persistence, conflict-safe rebinding,
toggle crouch, all four settings tabs, controller bindings and prompt detection,
reset behavior, and offline/LAN pause
semantics. The Phase 4C audio check validates all 21 production resources,
decoded lengths, deterministic variations, fixed spatial pooling, tactile UI
registration, tagged-out feedback, and the sub-224-KiB source budget.

In a current same-PC validation, the stopped host/client positions differed by
less than **0.1 cm**, both peers recorded the same tag totals, and both observed
**11** paintballs after the accepted shot. The 12-peer capacity snapshot converged
in **2.51 seconds** and used a summed **75.7 MiB** headless working set. These are
automated loopback measurements, not substitutes for the documented physical-LAN,
rendered-play, and representative-hardware tests. See `docs/PHASE_3.md` for the
complete test matrix and manual acceptance checklist.

## Test with several windows on one PC

```powershell
$godot = "C:\path\to\Godot_v4.x-stable_win64_console.exe"
$project = "C:\Projects\apps\multiplayer-fps"

Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Host")
Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Kid1")
Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Kid2")
```

Host in the first window, use automatic discovery in the second, and manually
join `127.0.0.1` in the third. Only the focused window receives keyboard/mouse
input. For a quick competitive check, set a one-minute round, score limit two,
and one-second respawn. Run Team Paintball, verify synchronized Out/respawn and
Round Over, choose Rematch, then Return to Lobby and run Free-for-All without
reconnecting.

Loopback testing cannot certify router broadcast behavior or Windows Firewall.
For physical acceptance, also test with at least two Windows PCs, internet
disconnected but the local router still running, first through discovery and
then through manual IP. Compare countdown, time, scores, Out/respawn, results,
and the scoreboard on every PC. Close a client and the host during play and
verify the remaining windows return or update cleanly. This repository has not
yet been certified on the user's physical home network.

## Find the host IPv4 address

The host lobby displays a detected local address. To verify it:

1. Press Windows+R, enter `cmd`, and press Enter.
2. Run `ipconfig`.
3. Find **IPv4 Address** under the active Wi-Fi or Ethernet adapter.

Home addresses commonly begin with `192.168.`, `10.`, or `172.16` through
`172.31`. Do not enter `127.0.0.1` on a different PC. Ignore `169.254.x.x`,
disconnected adapters, and usually VPN/virtual-machine adapters.

## Windows Firewall

When prompted, allow the Godot editor or exported game on **Private networks**.
Do not enable Public-network access for an ordinary home session. You can also
open **Windows Security > Firewall & network protection > Allow an app through
firewall** and enable the exact executable for Private networks.

Optional host-only rules from Administrator PowerShell are:

```powershell
New-NetFirewallRule -DisplayName "Paintball Party LAN - Game UDP 27840" -Direction Inbound -Action Allow -Protocol UDP -LocalPort 27840 -Profile Private
New-NetFirewallRule -DisplayName "Paintball Party LAN - Discovery UDP 27841" -Direction Inbound -Action Allow -Protocol UDP -LocalPort 27841 -Profile Private
```

No router port forwarding is needed or recommended.

## Windows export

The repository includes a Windows x86_64 export preset plus reproducible portable
and installer packaging scripts. Install export templates matching the Godot
editor version, then run:

```powershell
.\tools\package_windows_release.ps1
.\tools\build_windows_installer.ps1
```

The first command runs the local/content suite, exports one portable executable
with its PCK embedded, adds `START_HERE.txt`, and creates a versioned ZIP plus
separate EXE and ZIP SHA-256 checksums under `builds/`. The second command builds
the recommended per-user Windows installer with Start Menu and uninstall entries.
It requires Inno Setup 6. Use `-SkipTests` only when the same revision has already
passed. Supply a custom editor with `-GodotPath` when needed.

Version 0.8.0 is the one-time transition to the public binary update channel.
After installing it, the packaged game checks that channel at startup, downloads
new releases silently, verifies the separate checksum, and offers a safe
one-click restart. Players can also use **Settings > Updates** to check manually,
restart into a downloaded update, or open the release page. The previous EXE is
retained for rollback. Pushing a matching version tag such as `v0.8.0` runs all
three test phases, builds the portable package and installer, validates every
checksum, and publishes the normal latest release to both the private source
repository and the public binary-only channel.

For a manual editor export instead:

1. Open **Editor > Manage Export Templates** and install templates matching the
   editor version.
2. Open **Project > Export**.
3. Choose **Add… > Windows Desktop**.
4. Keep x86_64 and the Compatibility renderer.
5. Export to `builds/PaintballPartyLAN.exe`.
6. Copy the `.exe` and its `.pck` together unless **Embed PCK** was enabled.
7. Copy the same build to every PC and allow that executable through the Private
   firewall prompt on first launch.

## Chromebook export

Chromebooks with Google Play support can run the separate Android build. It uses
its own package ID, Android-only update presentation, ETC2/ASTC textures, and
`builds/chromebook/` output, while the Windows preset and updater remain
unchanged. Build the private test APK with:

```powershell
.\tools\package_chromebook_build.ps1
```

See `docs/CHROMEBOOK.md` for ADB installation, LAN testing, and the Google Play
release path. The test APK is debug-signed; a public Play Store edition requires
a separately protected release key and Android App Bundle.

## Replacing or extending art

- **Player rig:** extend `scripts/player/paintball_avatar_visual.gd` or replace the
  two curated GLBs while preserving their named clips and stable player capsule.
  Keep `CharacterBody3D`, `Head/Camera3D`, marker, muzzle, and timer interfaces.
- **Paintball gear:** adjust the runtime bone attachments in
  `paintball_avatar_visual.gd`; they do not affect authoritative collision.
- **Targets:** replace visuals beneath `Visuals` in
  `scenes/props/paint_target.tscn`; keep the root collision and script.
- **Arena:** replace props in `scripts/maps/practice_arena.gd`, or implement a
  scene with `get_player_spawn_transform()` and
  `get_match_spawn_transform(team, team_index, mode)`.
- **Splat art:** replace `assets/textures/paint_splat.svg` with a small
  transparent texture and preserve or update its resource path.
- **Sounds:** replace streams at the `FriendlyAudio` boundaries with original or
  clearly licensed soft paintball sounds. Avoid firearm, pain, or frightening
  audio.

## Troubleshooting

**No game appears in Find LAN Games**  
Wait three seconds, ensure both PCs use the same normal home network, allow UDP
27841 on Private networks, and disable guest/AP isolation. Entering the host IP
once also saves it as a direct discovery route for future searches.

**Manual joining times out**  
Verify the host's current IPv4 address, UDP 27840 Private-network access, the same
game build, and the same router. Do not use another PC's `127.0.0.1`.

**Port 27840 is already in use**  
Close an older host/game process. Only one host can use that port on one PC.

**Two players typed the same name**  
This is supported. The lobby uses temporary suffixes while each PC retains its
own requested name.

**The host closes or Wi-Fi drops**  
Clients display a host-left/lost message and return safely to the menu. The
current build does not migrate hosting to another PC.

**A child cannot change match settings or teams**  
This is intentional. Peer `1`, the adult listen-server host, owns lobby settings
and team moves. Children receive the canonical settings and results.

**A protected player does not count as a tag**  
Spawn protection is working. The server rejects the tag and shows the shooter a
short protection message. The host can turn protection off before the match.

**A connection warning remains visible**  
The client has not received recent authoritative snapshots. Check Wi-Fi signal,
host load, firewall rules, and router isolation; movement resumes and reconciles
when packets return.

**Performance is poor**  
Confirm Compatibility rendering, use 1280×720, close GPU-heavy programs, and
choose **Settings → Display & Audio → Very Low**. It disables shadows, fog, and
ambient occlusion and shortens distant mesh visibility for older PCs.

See `docs/PHASE_1.md` for the offline prototype, `docs/PHASE_2.md` for the LAN
transport and profile foundation, and `docs/PHASE_3.md` for the complete
competitive-rules file manifest, node contracts, architecture, automated test
record, manual acceptance checklists, and known limitations. Phase 4A character
architecture, the Phase 4B settings hub, and remaining polish are documented in
`docs/PHASE_4.md`.
