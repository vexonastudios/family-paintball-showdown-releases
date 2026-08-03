# Phase 3 delivery: competitive matches

## Outcome

Phase 3 turns LAN Practice into a complete, runnable competitive match loop. The
listen-server host can run **Team Paintball**, **Last Team Standing**, or
**Free-for-All**, configure the
match in the connected lobby, and keep the same group connected through rounds,
a rematch, or a return to the lobby. Countdown, round time, team and personal
scores, Out state, respawning, spawn protection, results, and positive awards
are controlled by the server and synchronized to every admitted player.

The Phase 1 Offline Practice and all Phase 2 connection paths remain available.
The game still uses Godot's built-in ENet transport and local UDP discovery; it
does not require internet access, accounts, a relay, subscriptions, Steam, Epic,
or any third-party multiplayer service.

All player-facing match language remains family friendly. A paintball creates a
colorful splat, a player is **Tagged** and marked **Out**, and the interface says
**Respawning**, **Round Over**, and **Match Over**. There is no blood, injury,
corpse, pain reaction, death language, frightening imagery, or realistic firearm
audio.

Validated engine target: **Godot 4.6.3 stable**, Windows x86_64, Compatibility
renderer. The current automated Phase 3 suite passes 250 assertions across seven
separate Godot processes with no script or engine errors. Physical multi-PC LAN
and representative low-powered-PC acceptance tests must still be run on the
intended home equipment.

## Finished game modes

### Team Paintball

- Every admitted player is assigned to **Red** or **Blue** before the match.
- The host can select a lobby player and request Auto, Red, or Blue. A move that
  would unbalance a two-sided roster swaps another player when possible.
- Automatic balancing keeps team counts within one player of each other.
- Red and Blue use fixed bright jersey/paint colors as well as written team names
  in the lobby and scoreboard.
- Tagging an opposing player awards one personal tag and one team point.
- Friendly fire is off by default. When enabled, a friendly tag marks the
  teammate Out but awards no point and does not increase the shooter's tag total.
- A round ends when a team reaches the score limit or when the authoritative
  timer reaches zero. The higher score wins; an equal score is a positive draw.
- The default is eight minutes, 30 points, one round, and a three-second respawn.

### Free-for-All

- Every player is assigned the written team value **Solo** and retains the local
  appearance color rather than a Red/Blue team color.
- Each valid tag awards one personal point.
- A round ends when a player reaches the score limit or when time expires. The
  highest score wins; equal leaders share a draw.
- The live HUD and Round Over panel use the current round score. Across a
  multi-round match, round wins decide the winner, with cumulative personal tags
  as the tie-breaker; Match Over reports cumulative scores.
- Friendly fire is not applicable and is forced off by the authority.
- The default is eight minutes, 15 points, one round, and a three-second respawn.

### Last Team Standing

- Red and Blue players each receive one life for one decisive round.
- A tagged player stays Out, receives no respawn deadline, and watches active
  teammates through the existing chase spectator camera.
- The compact HUD reports active Red and Blue player counts instead of tag points.
- Friendly fire, score limit, respawn delay, and additional rounds are removed
  from this mode's lobby contract.
- The round ends immediately when either team has no active players. The ordinary
  winner showcase and match results then clearly present the surviving team.
- The time limit remains as a safety stop; survivor count decides a timeout, with
  equal active-player counts producing a draw.

## Host match settings

Only peer `1`, the listen-server host, can change the match configuration. The
lobby sends each accepted change through `NetworkManager`, sanitizes it, saves
the host's preferred configuration locally, and broadcasts the canonical result
to all connected players. A client calling the same mutation methods is rejected.

The shipped lobby exposes:

| Setting | Authoritative range/default |
| --- | --- |
| Mode | Team Paintball (default), Last Team Standing, Color Control, or Free-for-All |
| Time limit | 1-30 minutes; default 8 |
| Score limit | 1-100; default 30 Team / 15 FFA |
| Respawn delay | 1-10 seconds; default 3 |
| Paint supply | Limited (default) or infinite |
| Friendly fire | Off by default; Team Paintball only |
| Round count | 1-7; default 1 |
| Spawn protection | On by default; two seconds |
| Map | Practice Arena in Phase 3 |

The server also sanitizes the countdown to 0-10 seconds and spawn-protection
duration to 0.5-5 seconds. The current large-button lobby intentionally exposes
the protection toggle, not a separate duration control. The default countdown is
three seconds.

Limited paint starts each player with a 12-ball hopper and 48 reserve paintballs.
Respawning supplies a fresh hopper and reserve. Infinite paint still uses the
hopper and the normal refill action, but replenishes the reserve supply instead
of leaving the player permanently empty.

## Authoritative round lifecycle

```text
Connected Lobby
    -> shared scene-load barrier
    -> Countdown
    -> Playing
    -> Round Over
       -> next configured round, or
       -> Match Over
          -> Rematch, or
          -> Return to the connected lobby
```

`PaintballMatchRules` is a server-only, tick-driven `RefCounted` rules object.
After every admitted PC reports the match scene loaded, the host begins the
countdown. Movement, jumps, firing, reload requests, and tags are disabled until
the phase becomes Playing. The host advances the timer and owns every phase
transition.

A valid paintball hit follows this sequence:

1. The server's projectile sweep collides with an active player body.
2. The rules reject self-tags, unknown peers, shots outside Playing, an Out
   shooter or target, protected targets, and disallowed friendly tags.
3. An accepted target becomes **Out**, its gameplay collision and visible body
   are disabled, and all peers receive reliable Out feedback.
4. The target's HUD shows **OUT** and a **Respawning in...** countdown.
5. At the server-owned deadline, the player is moved to a rotating team or FFA
   spawn, receives fresh paint, becomes active, and optionally receives temporary
   spawn protection.

Round score, match score, tags, times tagged, accepted shots, scoring hits, round
wins, and positive award inputs are all generated by the host. A late duplicate
impact cannot add another point after Round Over. A disconnected player's body
and in-flight authoritative paintballs are retired, while the remaining players
continue under the same server clock.

Round Over displays the winner or draw, final scores, **Most Accurate**, **Most
Tags**, and **Best Teamwork**. The host can advance immediately with **Next
Round**; otherwise the default eight-second result intermission advances on the
server. After the configured final round, Match Over remains until the host
chooses **Rematch** or **Return to Lobby**. Children see the same result plus a
clear wait-for-host message and cannot invoke host actions.

Rematch resets match totals, round wins, Out states, splats, projectiles, and
round number without disconnecting anyone. Return to Lobby also preserves the
ENet session and roster, reopens the lobby on every PC, and lets the host edit the
next match configuration.

## Networking and projectile architecture

### Transport and synchronization

- Lobby/gameplay: Godot `ENetMultiplayerPeer`, UDP port **27840**.
- LAN discovery: bounded UDP request/reply broadcasts on **27841**.
- Listen server: peer `1`; host is also a playable participant.
- Current network protocol: version `4`; every PC must run the same Phase 5 build.
- Capacity: 12 total players, including the host.
- Clients send bounded movement/look intent and fire/reload requests. They never
  send positions, targets, hit claims, scores, respawn requests, or match time.
- Authoritative player transforms continue at 15 Hz; input is bounded to 30 Hz.
- During a match, the host sends compact match snapshots at 5 Hz on an
  unreliable-ordered channel for timer, score, Out, respawn, and protection
  convergence.
- Phase changes, initial state, accepted tags, Out/respawn events, round resets,
  results, and return-to-lobby transitions use reliable messages.
- Every server fan-out targets only peers that are both admitted to the canonical
  roster and still connected.

`NetworkManager` owns lobby admission, sanitized host settings, balanced team
assignment, the scene-load barrier, shared session statistics, and the connected
return-to-lobby transition. `PaintballMatchRules` owns the competitive state but
does not perform networking or scene work. `MultiplayerPractice` is the bridge:
it feeds authoritative projectile outcomes into the rules, applies Out/respawn
state to player nodes, and replicates compact snapshots and reliable events.
The rules layer preserves the canonical, already-balanced host-selected teams it
receives from `NetworkManager`; it does not silently undo a valid lobby swap.

### Projectile and hit-detection choice

Phase 3 retains the visible-projectile design from Phase 2. Accepted shots use a
bounded server-side pool of 224 lightweight `Node3D` paintballs. On each physics
tick, the host applies mild gravity and sweeps a ray from the projectile's
previous position to its next position. This prevents tunneling while keeping
visible travel and projectile drop, without synchronizing rigid bodies.

Clients render shots in a separate 72-item cosmetic pool. Cosmetic projectiles
cannot report hits or award points. The 160-item splat pool is also bounded and
reuses temporary effects. Protected and Out players cannot become valid scoring
targets, and only the host can accept the resulting tag.

## Local profiles and match statistics

Each PC continues to remember its own display name, last host IP, appearance
preferences, preferred team slot, and lifetime tags, times tagged, accepted
shots, hits, accuracy, and LAN-session count under `user://`. Phase 3 additionally
saves the host's preferred sanitized match configuration.

Live round and match scores are intentionally session state. They are never
loaded from a child's save file and reset for a rematch. This keeps scoring under
server authority while still letting each computer remember family convenience
statistics. Nothing is uploaded and no analytics are collected.

See [`PHASE_2.md`](PHASE_2.md) for the exact profile location and `--profile=`
same-PC isolation hook.

## Files created or modified in Phase 3

The `.tscn` files are complete; no manual scene assembly is required. The
`.godot/` directory is generated editor state and is not part of the delivery.

### New files

- `scripts/game_modes/match_rules.gd` and `.uid` - standalone typed,
  server-authoritative rules engine for Team Paintball, FFA, countdown, timer,
  scoring, Out/respawn, protection, rounds, results, and awards.
- `tests/phase3_network_test.gd` and `.uid` - deterministic direct-rules,
  persistence, real two-process lobby, and production-match validation.
- `tests/run_phase3_tests.ps1` - canonical seven-process Phase 3 test wrapper
  with isolated save roots and retained failure artifacts.
- `docs/PHASE_3.md` - this delivery, architecture, scene, and test guide.

### Modified autoloads and gameplay

- `autoload/save_data_manager.gd` - saves and restores the host's preferred
  match settings in the existing private local profile.
- `autoload/network_manager.gd` - canonical match settings and sanitization,
  Team/Solo assignments, host-only team moves, expanded server-owned statistics,
  and connected return-to-lobby support.
- `scripts/maps/practice_arena.gd` - balanced Red/Blue spawn lanes and twelve
  rotating FFA spawn transforms behind a replaceable map contract.
- `scripts/networking/network_player.gd` - competitive input gate, Out collision
  and visibility state, spawn protection, and authoritative respawn application.
- `scripts/networking/multiplayer_practice.gd` - rules ownership, server clock,
  score/out/respawn integration, 5 Hz state replication, results, rematch, next
  round, and return-to-lobby flow.

### Modified menu and HUD

- `scenes/menus/network_menu.tscn` - adds the lobby roster team controls and
  host/client match-settings presentation.
- `scripts/ui/network_menu.gd` - binds settings, applies mode defaults, debounces
  host updates, renders team assignments, and prevents client mutations.
- `scenes/ui/network_hud.tscn` - adds match timer, round and score labels, spawn
  protection, Out/respawn overlay, and full result overlay with awards/actions.
- `scripts/ui/network_hud.gd` - renders authoritative match snapshots,
  family-friendly event feedback, scoreboard data, and host/client result states.

### Modified regression tests and documentation

- `tests/phase2_peer_test.gd` - keeps Phase 2 gameplay assertions compatible with
  the Phase 3 countdown and competitive state gate.
- `tests/phase2_scene_smoke_test.gd` - keeps the host-scene regression aligned
  with the Phase 3 match lifecycle.
- `README.md` - updates the runnable status, setup, architecture, test commands,
  and current phase boundary.

## Complete code delivery index

These links open the canonical complete files; they are not pseudocode excerpts.

### Rules, authority, and gameplay

- [`scripts/game_modes/match_rules.gd`](../scripts/game_modes/match_rules.gd)
- [`autoload/save_data_manager.gd`](../autoload/save_data_manager.gd)
- [`autoload/network_manager.gd`](../autoload/network_manager.gd)
- [`scripts/maps/practice_arena.gd`](../scripts/maps/practice_arena.gd)
- [`scripts/networking/network_player.gd`](../scripts/networking/network_player.gd)
- [`scripts/networking/multiplayer_practice.gd`](../scripts/networking/multiplayer_practice.gd)

### Complete menu and HUD files

- [`scenes/menus/network_menu.tscn`](../scenes/menus/network_menu.tscn)
- [`scripts/ui/network_menu.gd`](../scripts/ui/network_menu.gd)
- [`scenes/ui/network_hud.tscn`](../scenes/ui/network_hud.tscn)
- [`scripts/ui/network_hud.gd`](../scripts/ui/network_hud.gd)

### Complete test files

- [`tests/phase3_network_test.gd`](../tests/phase3_network_test.gd)
- [`tests/run_phase3_tests.ps1`](../tests/run_phase3_tests.ps1)
- [`tests/phase2_peer_test.gd`](../tests/phase2_peer_test.gd)
- [`tests/phase2_scene_smoke_test.gd`](../tests/phase2_scene_smoke_test.gd)

Phase 1 and Phase 2 complete indexes remain in [`PHASE_1.md`](PHASE_1.md) and
[`PHASE_2.md`](PHASE_2.md).

## Scene and node setup

Godot loads all scripts and packed scenes directly from the repository. Do not
create duplicate nodes in the editor.

### Lobby additions

```text
NetworkMenu
└── LobbyPage/LobbyCard/.../LobbyContent
    ├── RosterColumn
    │   ├── LobbyList
    │   └── TeamMoveRow
    │       ├── MoveAutoButton
    │       ├── MoveRedButton
    │       └── MoveBlueButton
    └── MatchSettingsPanel
        └── .../VBox
            ├── HostSettingsControls
            │   ├── ModeOption
            │   ├── TimeLimitSpin
            │   ├── ScoreLimitSpin
            │   ├── RespawnDelaySpin
            │   ├── RoundCountSpin
            │   ├── InfinitePaintballsCheck
            │   ├── FriendlyFireCheck
            │   └── SpawnInvulnerabilityCheck
            └── ClientSettingsSummary
```

`MatchSettingsDebounce` prevents a SpinBox drag from flooding reliable lobby
updates. Host controls are hidden from clients; clients receive a readable
canonical summary.

### Match scene

```text
MultiplayerPractice (Node3D; multiplayer_practice.gd)
├── WorldEnvironment
├── SunLight (shadows off)
├── PracticeArena
├── AuthorityProjectiles (224; host only)
├── CosmeticProjectiles (72; clients only)
├── SplatPool (160)
├── Players
│   ├── 1
│   └── <admitted client peer IDs>
└── NetworkHUD
```

`PaintballMatchRules` is deliberately not a scene node. The host creates it as a
plain rules object from the sanitized lobby dictionary, synchronizes the roster,
connects its signals, and ticks it only after the Phase 2 scene-load barrier.

The existing `network_player.tscn` inherits the Phase 1 character scene. Its
script now changes the inherited collision, avatar, first-person marker, and
input behavior for Countdown, Out, protected, and Playing states; no replacement
character hierarchy is required.

### HUD additions

```text
NetworkHUD/Root
├── TopBar (... RoundLabel, MatchTimerLabel, LocalScoreLabel)
├── Crosshair/HitMarker
├── EventPanel
├── ConnectionWarning
├── SpawnProtectionPanel
├── OutOverlay (... OutTitleLabel, RespawnLabel)
├── AmmoPanel
├── Scoreboard
├── LocalMenu
└── ResultsOverlay
    └── .../ResultsPanel/.../VBox
        ├── ResultsTitleLabel
        ├── WinnerLabel
        ├── FinalScoresLabel
        ├── Awards (Most Accurate, Most Tags, Best Teamwork)
        ├── HostActions (Rematch, Next Round, Return to Lobby)
        └── WaitingLabel
```

The scoreboard's **QUAL** column shows **HOST** for the listen server and changes
the local child's row from **GOOD** to **SLOW** when authoritative snapshots have
stalled long enough to raise the visible connection warning. This is a practical
host-link health indicator for the listen-server topology, not an internet speed
test.

## Automated testing

Set the Godot console executable and project path in PowerShell:

```powershell
$godot = "C:\Projects\apps\godot-fps\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe"
$project = "C:\Projects\apps\multiplayer-fps"
```

Run an import/parse check, then the canonical Phase 3 wrapper:

```powershell
& $godot --headless --path $project --editor --quit
& "$project\tests\run_phase3_tests.ps1" -GodotPath $godot
```

The wrapper creates a unique temporary artifact directory, isolates `%APPDATA%`
for each process, checks every process result JSON, and rejects unexpected
`SCRIPT ERROR` or `ERROR:` log lines. It runs:

1. direct deterministic Team/FFA rules, including invalid-input sanitization;
2. a write/relaunch/read test for remembered host settings;
3. a real two-process lobby test for team balance, host swaps, FFA Solo state,
   authoritative settings replication, and client mutation rejection; and
4. a real two-process production-scene match for Out, collision removal,
   respawn, exact score-limit handling, Round Over, Match Over, positive awards,
   rematch reset, and connected return to lobby.

Current result: **250 assertions passed across seven Godot processes, with zero
script or engine errors**. The wrapper prints the retained temporary artifact
path after each run.

Run the earlier suites as regressions:

```powershell
& "$project\tests\run_phase2_tests.ps1" -GodotPath $godot
& "$project\tests\run_phase1_tests.ps1" -GodotPath $godot
```

The Phase 2 suite remains the canonical test for discovery, duplicate names,
late/full rejection, disconnect cleanup, movement/snapshot convergence, repeated
host cycles, and 12-player capacity. Automated loopback tests do not certify a
specific router, Windows Firewall configuration, rendered layout, or frame rate.

## Manual two-window test on one PC

Use separate local profile suffixes so each process remembers its own name and
statistics:

```powershell
$godot = "C:\path\to\Godot_v4.x-stable_win64_console.exe"
$project = "C:\Projects\apps\multiplayer-fps"

Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Adult")
Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Kid1")
```

1. Host in the Adult window and join `127.0.0.1` from Kid1.
2. In the lobby, select each player and verify the Red/Blue buttons swap the
   assignments while leaving one player on each team.
3. For a short test, set one minute, score limit two, one-second respawn, one
   round, and optionally disable spawn protection.
4. Start Team Paintball. Verify both windows show the same countdown, timer,
   Red/Blue score, event feed, scoreboard, Out/respawn state, and result.
5. At Match Over, choose Rematch and verify scores reset. Finish again, choose
   Return to Lobby, and verify neither process disconnects.
6. Switch the same lobby to Free-for-All. Verify both players show Solo, the HUD
   shows personal score, and the score limit ends the round for the leader.
7. Close the child during play and verify the host keeps running. In a new test,
   close the host and verify the child returns to the menu with a clear message.

Only the focused game window receives keyboard and mouse input. Use Escape to
release the mouse locally; it does not pause the listen server.

## Manual test on several Windows PCs

1. Copy the same project/export to the host and child PCs.
2. Connect all PCs to the same non-guest Wi-Fi or Ethernet network, then
   disconnect internet access if you want to prove the session is LAN-only.
3. Allow the exact editor/game executable on Windows **Private networks**.
4. Host from the adult PC. Join one child with **Find LAN Games** and another
   with the displayed local IPv4 address to test both paths.
5. Run a short Team match and a short FFA match. Compare countdown, timer,
   scores, Out/respawn, protection, result, and scoreboard on every screen.
6. Disconnect one child during Playing and another during Round Over. Verify the
   roster updates and the remaining match does not freeze.
7. Return the group to the connected lobby, change a setting, and start again.
8. Close the host and confirm each child receives a readable host-left message.
9. Repeat with the intended 11-player family group and, separately, the 12-player
   capacity boundary.

The README contains local-IP, firewall, export, and failed-connection guidance.

## Known limitations after Phase 4B

- Six arenas are selectable: Practice Arena, Woodland Crossing, Colorworks
  Depot, the multilevel Splashworks Warehouse, and the tree-fort-focused
  Pinewatch Heights, plus the three-tier Prismfall Citadel. Automatic map
  rotation remains later work.
- Animated CC0 player rigs, local animation state, paintball safety gear,
  first-person marker motion, and spatial footsteps are implemented. Phase 4C
  replaces the synthesized tones with a documented, curated CC0 gameplay/UI set
  and bounded spatial impact pool.
- Saved graphics, display, audio, mouse, safe key rebinding, crouch style,
  accessibility, reset-to-defaults, and the Very Low profile are implemented in
  the shared Phase 4B settings overlay.
- There is no host migration. If the listen server closes, clients return safely
  to the menu and another adult must host a new lobby.
- Joining after a match starts remains intentionally blocked; the player waits
  for the host to return the group to the lobby.
- Match and round scores intentionally reset and are not persistent career
  rankings. Per-PC lifetime convenience counters remain local.
- The current lobby lets the host move teams; it does not yet expose a separate
  client-side team-preference editor or finished character-style picker.
- There is no built-in voice chat by design; the intended players are together
  in the same home.
- Automated same-PC tests do not replace rendered UI inspection, physical-router
  broadcast testing, Windows Firewall testing, or sustained 12-player testing on
  the target low-powered PCs.

Phase 4A character presentation, the Phase 4B settings/accessibility hub, and
Phase 4C final audio are implemented and described in `docs/PHASE_4.md`.
Physical acceptance on at least one real Windows LAN pair and the intended
low-powered family PCs is still required before a release claim.
