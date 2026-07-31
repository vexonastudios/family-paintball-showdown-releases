# Phase 2 delivery: local-network multiplayer

## Outcome

Phase 2 turns the Phase 1 practice prototype into a playable home-LAN session.
One Windows PC hosts a listen server with Godot's built-in
`ENetMultiplayerPeer`; the host also plays. Other PCs can find that host by LAN
broadcast or join its local IPv4 address directly. No internet connection,
account, relay, subscription, external server, or third-party multiplayer
service is used.

The Phase 2 activity is deliberately named **LAN Practice**. It has synchronized
players, movement, paintball launches, server-resolved impacts, session tags,
disconnect handling, and a scoreboard, but it is not yet a timed competitive
match. Team Paintball, Free-for-All, round timers, out/respawn state, winners,
and round transitions remain Phase 3 work.

The project keeps the colorful, family-friendly Phase 1 language and effects.
Players are **Tagged**; there is no blood, injury, death state, corpse, or
realistic firearm audio.

Validated engine target: **Godot 4.6.3 stable**, Windows x86_64, Compatibility
renderer. Physical multi-PC LAN behavior still needs to be run on the intended
home router and Windows computers; local automated or same-PC results do not
substitute for that test.

## Easiest family workflow

The normal setup is intentionally short:

1. On the adult's PC, enter the adult's name once and choose **Host LAN Game**.
2. On each child's PC, enter the child's name once, choose **Find LAN Games**,
   select the family game, and choose **Join Selected Game**.
3. If discovery is blocked by the router, choose **Join by IP**, enter the IPv4
   address shown on the host screen, and join.
4. After everyone appears in the lobby, the host chooses **Start Match**.

The host is peer `1` and remains a player. The lobby supports 2 through 12 total
players, including the host. If two children request the same name, the server
keeps both by assigning a clear suffix such as `Alex 2`. A full game, a game that
has already started, a version mismatch, an unreachable host, and a host
disconnect all produce readable messages instead of leaving the UI frozen.

## Remembered child profiles and private local statistics

`SaveDataManager` writes one private `ConfigFile` in Godot's `user://` folder on
each computer. No profile data is uploaded. During a LAN session the client sends
only its requested display name and protocol number; the host assigns the visible
lobby color. Local identifiers, preferences, and lifetime counters stay on that
computer.

The local profile stores:

- display name;
- a random local profile identifier;
- last-used server IP;
- preferred team for later phases;
- character color, shirt style, and helmet style slots;
- preferred host server name and maximum player count;
- lifetime tags, times tagged, shots launched, successful hits, and LAN sessions.

The lifetime counters are convenience statistics for that computer. They are
not trusted for current-session scoring and cannot award points. Session tags
come only from the listen server's authoritative hit result.

The normal save file is:

```text
user://paintball_party_profile.cfg
```

Godot normally resolves that on Windows below:

```text
%APPDATA%\Godot\app_userdata\Paintball Party LAN\
```

Changing the name on a real child's PC updates that computer's own file. No
online account is necessary.

### Same-PC profile isolation

Several local game windows otherwise share one `user://` file. Phase 2 accepts a
test-only user argument to give each process a separate profile file:

```text
--profile=Host
--profile=Kid1
--profile=Kid2
```

Because this is a user argument, place it after Godot's `--` separator:

```powershell
& $godot --path $project -- --profile=Kid1
```

Only ASCII letters, digits, hyphen, and underscore are retained in the suffix,
which is limited to 24 characters. For example, `--profile=Kid1` writes:

```text
user://paintball_party_profile_Kid1.cfg
```

This hook is for local testing; separate physical computers already have
separate `user://` folders.

## Networking architecture

### Transport and ports

- Gameplay and lobby transport: Godot high-level multiplayer over ENet, UDP
  port **27840**.
- LAN discovery: small JSON request/reply packets over UDP port **27841**.
- Total supported players: 12, including the listen-server host.
- ENet channels: channel 0 for registration/input/state, channel 1 for reliable
  gameplay requests and results, and channel 2 for cosmetic shot/impact events.
- Movement input is sent at up to 30 Hz.
- The host simulates physics at the configured 60 Hz and sends player snapshots
  at 15 Hz.

`NetworkManager` is an autoload, so its RPC path is identical on every peer. It
owns ENet setup/teardown, canonical lobby membership, unique names, application
player limits, version checks, connection timeouts, match-start admission, and
disconnect messages. It replaces the active peer with `OfflineMultiplayerPeer`
when leaving, so repeated host/join cycles release the transport cleanly.
Every server fan-out intersects the authoritative roster with the currently
connected ENet peer IDs before addressing lobby, match-start, snapshot, shot,
impact, tag, or ready RPCs. A pending, rejected, or late raw connection therefore
never receives an RPC for a match node it has not created.

`LanDiscovery` is a child of `NetworkManager`. A finder binds an ephemeral IPv4
UDP port, broadcasts a nonce-bearing query to `255.255.255.255:27841`, and also
sends the query to loopback so same-PC multi-window testing is deterministic.
The host replies directly to the packet's source address and port. The finder
uses that source address as the join IP, validates protocol/magic/nonce fields,
limits packet size, deduplicates sessions, and expires stale results. Manual IP
join remains the reliable fallback for routers that block broadcast traffic.

### Server authority

Every network player explicitly keeps multiplayer authority on peer `1`.
Clients never receive authority over their own gameplay node. The owning client
sends bounded movement, view, jump, fire, and reload intent; RPC handlers derive
the sender from `multiplayer.get_remote_sender_id()` and reject a request sent to
another player's node.

The host controls:

- accepted lobby membership and canonical names;
- authoritative `CharacterBody3D` movement;
- movement speed, gravity, grounded jumps, and out-of-bounds reset;
- marker fire interval, spread, ammo, and reload timing;
- projectile creation and ballistic simulation;
- collision and hit validity;
- session tags and times tagged;
- the roster and disconnect/despawn result.

Clients do not send a final position, projectile origin, hit collider, target,
tag result, score, ammo value, or respawn request. Input sequence numbers must
increase, movement is limited to unit length, view values must be finite, pitch
is clamped, yaw changes are bounded, and input/fire request receive rates are
limited. Each reliable fire request carries a fresh view and aim sample that the
host validates before deriving the muzzle trajectory, so a missing movement
packet cannot make a normal click use stale server-facing aim. If a client's
input stops arriving, the host clears that movement after 600 ms. Clients locally
predict their own movement for responsive LAN play, then correct toward host
snapshots; remote players interpolate snapshots. A local warning appears after
an extended gap in authoritative snapshots.

### Projectile and hit-detection choice

Phase 2 retains Phase 1's visible ballistic projectile and swept-ray collision
instead of trusting a client raycast. This preserves visible travel and mild
drop while avoiding rigid-body tunneling and heavy physics overhead.

The listen server owns a fixed pool of 224 authoritative projectiles. It does
not recycle an active authoritative projectile when full; a launch must obtain a
free slot before ammo is consumed. Each physics tick the server applies gravity
and sweeps a ray from the previous position to the next position. Only that
server result can create a player tag or update session statistics.

Clients use a separate fixed pool of 72 cosmetic projectiles. An accepted server
shot supplies origin, direction, color, and a bounded visual event; client
projectiles cannot award tags. Impact splats and marker puffs are presentation
events and may be dropped without affecting authority. The shooter receives a
separate reliable, owner-only accepted-shot acknowledgement for its local lifetime
statistics. The scene also keeps a bounded 160-splat pool, so effects do not grow
without limit over a long session.

### Lobby and player lifecycle

The client sends its requested profile only after ENet reports
`connected_to_server`. The server validates protocol, lobby state, and capacity,
sanitizes the name, chooses a unique name and palette color, and sends the full
canonical roster. Unregistered peers time out. Rejected peers receive a readable
reason before the host disconnects them.

When practice starts, the authoritative roster changes every accepted peer to the
same network-practice scene. Each process reports that the scene is loaded. The
host waits until every accepted peer has reported ready, then releases gameplay
for those peers with reliable authority RPCs. A 12-second deadline removes peers
that never finish loading rather than holding the whole family in a frozen start.
Players are created beneath the stable `Players` node in sorted peer-ID order and
named by numeric peer ID rather than display name. Only the local player's camera
and first-person marker are active; other players use their bright third-person
body, label, and recreational marker.

If a client leaves, the host removes that peer's roster/stat entry and every
remaining peer immediately makes the corresponding body invisible,
non-colliding, and inactive. That retired node retains its RPC path for 0.45
seconds so an already-in-flight snapshot cannot race a normal disconnect; the
host also recycles that shooter's active authoritative projectiles. If the host
closes or the connection fails, clients stop accepting input and return to the
network menu with a clear explanation. Escape opens only a local overlay; it
does not pause the SceneTree or freeze the listen server for the other children.

## Files created or modified in Phase 2

The `.tscn` scenes are complete and checked in; no manual node assembly is
required. Godot-generated `.uid` files preserve stable script references and are
listed with their owning scripts where present.

### Project configuration and autoloads

- `project.godot` — registers `SaveDataManager` and `NetworkManager` and selects
  the Phase 2 menu entry scene while retaining Compatibility rendering and Phase
  1 input actions.
- `autoload/save_data_manager.gd` and `.uid` — per-computer profile, host
  preferences, last IP, local lifetime statistics, deferred saves, and the
  `--profile=` test hook.
- `autoload/network_manager.gd` and `.uid` — ENet listen-server lifecycle,
  authoritative lobby, admission/rejection, duplicate-name handling, discovery
  routing, scene transition, statistics, and disconnect recovery.

### Menus

- `scenes/menus/network_menu.tscn` — one large-button scene containing main,
  host, find, manual-IP, and lobby pages plus profile summary and errors.
- `scripts/ui/network_menu.gd` and `.uid` — switches those pages, binds remembered
  values, routes host/find/IP actions, renders discovered servers and the
  canonical lobby, and exposes host-only start and leave controls.

### Networking and gameplay

- `scripts/networking/lan_discovery.gd` and `.uid` — bounded UDP discovery
  request/reply implementation on port 27841.
- `scripts/networking/network_player.gd` and `.uid` — local input collection,
  owner verification, server movement, snapshots, interpolation/correction,
  camera ownership, player labels, and third-person marker.
- `scripts/networking/multiplayer_practice.gd` and `.uid` — roster spawning,
  authoritative/cosmetic projectile routing, marker-state delivery, impact/tag
  replication, session statistic updates, and leave handling.
- `scenes/player/network_player.tscn` — network wrapper around the Phase 1 player
  scene.
- `scenes/networking/multiplayer_practice.tscn` — LAN arena composition with
  separate server/cosmetic projectile pools, bounded splats, players root, and
  network HUD.

### HUD and reusable Phase 1 systems

- `scenes/ui/network_hud.tscn` — LAN HUD, ammo/reload state, event feed,
  connection warning, scoreboard, hit feedback, and non-pausing Escape menu.
- `scripts/ui/network_hud.gd` and `.uid` — local HUD presentation and input-menu
  gating.
- `scenes/ui/practice_hud.tscn` — changes the offline pause action to **Main
  Menu** so both practice paths return to the Phase 2 entry flow.
- `scripts/offline_practice.gd` — returns Offline Practice to the network main
  menu instead of exiting the application directly.
- `scripts/weapons/paintball_marker.gd` — adds an accepted-shot signal and remote
  muzzle/audio presentation while retaining the server-enforced Phase 1 marker
  rules.
- `scripts/weapons/projectile_pool.gd` — adds explicit/lazy pool initialization,
  sizes up to 256, and a non-recycling-on-full mode for authoritative shots.

### Tests and documentation

- `tests/phase2_profile_test.gd` and `.uid` — two-process persistence test for
  profile fields, local statistics, sanitization, accuracy, and `--profile=`.
- `tests/phase2_peer_test.gd` and `.uid` — multi-process ENet test peer used for
  host/client, duplicate-name, start/late-join, real two-process gameplay,
  disconnect, repeat-lifecycle, and 12-player-capacity/13th-rejection scenarios.
- `tests/phase2_scene_smoke_test.gd` and `.uid` — single-process host-path smoke
  covering loopback discovery, the match-load barrier, deterministic spawning,
  local view ownership, authoritative firing, bounded pools, and cleanup.
- `tests/run_phase2_tests.ps1` — repeatable Godot import/parse validation,
  isolated two-process profile persistence, multi-process ENet lobby scenarios,
  a production-scene movement/snapshot/fire/hit convergence scenario, and the
  full 12-player admission boundary.
- `docs/PHASE_2.md` — this complete Phase 2 delivery and test guide.
- `README.md` — updated project status, easy LAN workflow, ports, testing, and
  current phase boundary.

If a listed test or menu file is not present in a partial working copy, Phase 2
has not been fully assembled yet; use the final repository state as the source of
truth rather than recreating it manually from this prose.

## Complete code delivery index

These are links to the canonical complete files, not pseudocode excerpts.

### Configuration and autoload code

- [`project.godot`](../project.godot)
- [`autoload/save_data_manager.gd`](../autoload/save_data_manager.gd)
- [`autoload/network_manager.gd`](../autoload/network_manager.gd)

### Complete menus, scenes, and HUD

- [`scenes/menus/network_menu.tscn`](../scenes/menus/network_menu.tscn)
- [`scenes/networking/multiplayer_practice.tscn`](../scenes/networking/multiplayer_practice.tscn)
- [`scenes/player/network_player.tscn`](../scenes/player/network_player.tscn)
- [`scenes/ui/network_hud.tscn`](../scenes/ui/network_hud.tscn)
- [`scenes/ui/practice_hud.tscn`](../scenes/ui/practice_hud.tscn)

### Complete Phase 2 scripts

- [`scripts/ui/network_menu.gd`](../scripts/ui/network_menu.gd)
- [`scripts/ui/network_hud.gd`](../scripts/ui/network_hud.gd)
- [`scripts/networking/lan_discovery.gd`](../scripts/networking/lan_discovery.gd)
- [`scripts/networking/network_player.gd`](../scripts/networking/network_player.gd)
- [`scripts/networking/multiplayer_practice.gd`](../scripts/networking/multiplayer_practice.gd)
- [`scripts/offline_practice.gd`](../scripts/offline_practice.gd)
- [`scripts/weapons/paintball_marker.gd`](../scripts/weapons/paintball_marker.gd)
- [`scripts/weapons/projectile_pool.gd`](../scripts/weapons/projectile_pool.gd)

### Complete test code

- [`tests/phase2_profile_test.gd`](../tests/phase2_profile_test.gd)
- [`tests/phase2_peer_test.gd`](../tests/phase2_peer_test.gd)
- [`tests/phase2_scene_smoke_test.gd`](../tests/phase2_scene_smoke_test.gd)
- [`tests/run_phase2_tests.ps1`](../tests/run_phase2_tests.ps1)

Phase 1's complete code index remains in [`docs/PHASE_1.md`](PHASE_1.md).

## Scene contracts

### Network menu

The menu scene is the normal F5 entry point. Its main, host, find, and lobby pages
live in one scene so a connection does not destroy the stable UI bindings. Its
script reads `SaveDataManager` when ready, so the name, last server IP, host name,
and host capacity appear without re-entry. Host, discovery, and manual-IP actions
call `NetworkManager`; they do not create peers themselves.

### Network lobby

The lobby page listens to `NetworkManager.lobby_updated`, displays the canonical
server/player dictionaries, exposes **Start Match** only to peer `1`, and leaves
through `NetworkManager.leave_session()`. Starting changes every accepted peer to the
same network scene through an authority-only, call-local reliable RPC. The new
scene reports loaded through the autoload; players remain network-inactive until
the host releases `match_ready` for everyone.

### Multiplayer practice

```text
MultiplayerPractice (Node3D)
├── WorldEnvironment
├── SunLight (shadows off)
├── PracticeArena
├── AuthorityProjectiles (224, server only, no active recycling)
├── CosmeticProjectiles (72, clients only)
├── SplatPool (160)
├── Players
│   ├── 1
│   └── <client peer IDs>
└── NetworkHUD
```

Every peer instantiates the same canonical roster in peer-ID order. The server
connects only its authoritative pool to hit decisions. Clients initialize only
the cosmetic projectile pool.

## Automated testing

Set the local Godot 4.6.3 console executable and project path:

```powershell
$godot = "C:\Projects\apps\godot-fps\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe"
$project = "C:\Projects\apps\multiplayer-fps"
```

Run the Phase 2 wrapper:

```powershell
& "$project\tests\run_phase2_tests.ps1" -GodotPath $godot
```

The wrapper is the canonical test because it isolates each test profile under a
temporary `%APPDATA%`, supplies required result files, and coordinates several
Godot processes. These additional individual commands are useful for import,
syntax, the Phase 1 regression, and the complete host-scene smoke test:

```powershell
& $godot --headless --path $project --editor --quit
& $godot --headless --path $project --script res://tests/phase2_profile_test.gd --check-only
& $godot --headless --path $project --script res://tests/phase2_peer_test.gd --check-only
& $godot --headless --path $project --script res://tests/phase2_scene_smoke_test.gd -- --profile=scene-smoke
& $godot --headless --path $project --script res://tests/phase1_smoke_test.gd
```

The wrapper's profile write/read and peer scenarios do not have a safe one-line
equivalent: they require isolated data directories and cross-process marker/result
arguments. Do not invoke `phase2_peer_test.gd` as a scenario without those
role/scenario/result arguments. The wrapper covers the complete host-scene smoke,
manual-IP lobby convergence, duplicate-name suffixing, host-only start with
late-join rejection, graceful client departure, and a repeated host/join/leave
lifecycle. It also runs two real Godot processes through the production scene
transition and load barrier, drives client movement/aim/fire input, validates
host-bounded movement and stopping, compares authoritative/client snapshots,
and verifies a deterministic four-metre tag with exactly one tag, one
time-tagged, server ammo `12 -> 11`, and matching client HUD ammo. It gives tests
isolated app-data and profile paths so the automated run does not touch a child's
real save. Finally, it admits one host and 11 clients, compares the canonical
roster and zeroed starting statistics on all 12 peers, then verifies that a 13th
participant receives `This game is full (12 players).` without altering the
accepted session.

The latest loopback run differed by about **1.3 cm** at the stopped movement
snapshot and converged on the same tag and ammo results on both peers. Its
12-peer capacity snapshot converged in **2.03 seconds** with a summed **75.7 MiB**
headless working set, and the 13th process received the expected explicit
rejection. That is strong same-PC engine evidence, but it does not certify a
physical router, Windows Firewall behavior, Wi-Fi stability, rendered load, or
representative low-end hardware.

Run commands from a normal, non-administrator PowerShell unless testing firewall
rule administration. Headless tests verify engine/script contracts and the
12-process application capacity boundary; they do not certify physical Wi-Fi
discovery, Windows Firewall prompts, router behavior, rendered multi-PC
performance, or sustained 12-player performance on representative family
hardware.

## Same-PC multi-window test

Import/parse the project once before launching several processes. Then start
three independent windows with separate profile files:

```powershell
$godot = "C:\Projects\apps\godot-fps\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe"
$project = "C:\Projects\apps\multiplayer-fps"

Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Host")
Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Kid1")
Start-Process -FilePath $godot -ArgumentList @("--path", $project, "--", "--profile=Kid2")
```

Test this sequence:

1. In `Host`, enter `Adult`, choose **Host LAN Game**, and confirm the lobby shows
   peer 1 and a local IPv4 address.
2. In `Kid1`, enter `Alex`, choose **Find LAN Games**, wait for the host entry,
   and join it. The discovery code also queries loopback for this test.
3. In `Kid2`, enter `Alex` again, choose **Join by IP**, and join
   `127.0.0.1`. Confirm the server assigns a unique second name.
4. Confirm every lobby displays the same three-player roster.
5. Start practice from the host. Confirm every process reaches the same arena and
   sees three colored bodies in the scoreboard.
6. Focus each window in turn. Move, look, jump, launch, refill, and tag another
   player. Confirm host-resolved tags and ammo agree. Only the focused window can
   receive keyboard/mouse input.
7. Press Escape in the host window. Confirm its local menu opens without freezing
   movement in the other windows.
8. Close `Kid2`. Confirm it disappears from the other two scoreboards without an
   error or frozen body.
9. Close the host. Confirm `Kid1` receives a host-left/lost message and safely
   returns to the menu.
10. Restart all three processes and verify each `--profile` remembers its own name
    and counters independently.

Loopback tests do not exercise Windows Firewall or the router. They are necessary
but not sufficient for the physical-LAN acceptance gate.

## Physical Windows-PC LAN test

This procedure is required before claiming the multi-PC LAN requirement is
validated. It has not been assumed or claimed merely because same-PC tests pass.

1. Put the host and child PCs on the same home router or Ethernet switch. Avoid a
   guest Wi-Fi network; many guest networks isolate devices from one another.
2. Use the same exported game build on every computer. A protocol/build mismatch
   is intentionally rejected.
3. On every Windows PC, set the current trusted home connection to **Private** in
   **Settings > Network & internet > Wi-Fi/Ethernet > Network properties**.
4. Start the game on the adult's PC, choose **Host LAN Game**, and note the IPv4
   address shown in the lobby.
5. If Windows Security asks, allow the game on **Private networks**. Leave
   **Public networks** unchecked.
6. On one child PC, choose **Find LAN Games** and join the listed host.
7. On a second child PC, test the manual fallback using the displayed host IPv4
   address.
8. Start practice. Play for at least ten minutes, including simultaneous movement
   and frequent paintballs. Record disconnects, warning frequency, FPS, and any
   disagreement in tags or ammo.
9. Disconnect one child normally, close another abruptly, and finally close the
   host. Confirm the remaining processes recover with readable messages.
10. Repeat with as many available PCs as practical. A full 12-player capacity
    claim requires a host plus eleven clients or a separately documented bot/load
    test; a two- or three-PC test alone does not prove it.

## Finding the host's local IPv4 address

The host lobby shows Godot's preferred local IPv4 address. To verify it manually:

1. Press Windows+R, enter `cmd`, and press Enter.
2. Run:

   ```text
   ipconfig
   ```

3. Find the active **Wireless LAN adapter Wi-Fi** or **Ethernet adapter**.
4. Use its **IPv4 Address**, commonly `192.168.x.x`, `10.x.x.x`, or
   `172.16.x.x` through `172.31.x.x`.

Do not give children `127.0.0.1`; that means “this same computer.” Ignore
disconnected adapters, `169.254.x.x` self-assigned addresses, and usually VPN or
virtual-machine adapters. If the host UI lists the wrong adapter, enter the
active adapter's IPv4 address manually on the child PCs.

## Windows Firewall for UDP 27840 and 27841

The simplest safe option is the first-run Windows Security prompt: allow the
Godot editor or exported Paintball Party LAN executable on **Private networks**
only. Do not forward these ports on the internet router; LAN play needs no port
forwarding.

If the prompt was dismissed:

1. Open **Windows Security > Firewall & network protection**.
2. Choose **Allow an app through firewall**, then **Change settings**.
3. Add or locate the exact Godot/editor or exported game executable.
4. Check **Private** and leave **Public** unchecked.

For an explicit port-rule test, open PowerShell **as Administrator** on the host
and run:

```powershell
New-NetFirewallRule -DisplayName "Paintball Party LAN - Game UDP 27840" -Direction Inbound -Action Allow -Protocol UDP -LocalPort 27840 -Profile Private
New-NetFirewallRule -DisplayName "Paintball Party LAN - Discovery UDP 27841" -Direction Inbound -Action Allow -Protocol UDP -LocalPort 27841 -Profile Private
```

Remove those test rules later with:

```powershell
Remove-NetFirewallRule -DisplayName "Paintball Party LAN - Game UDP 27840"
Remove-NetFirewallRule -DisplayName "Paintball Party LAN - Discovery UDP 27841"
```

If discovery alone fails, UDP 27841 or router broadcast isolation is likely; use
manual IP. If manual join also fails, check UDP 27840, the host IP, the Private
network profile, and whether both PCs are on the same subnet.

## Troubleshooting

**The host button reports that port 27840 cannot be opened**  
Another host/game process is probably using the port. Close old host windows,
wait a few seconds, and try again. Only one host may bind UDP 27840 on one PC.

**Find LAN Games shows nothing**  
Wait at least three seconds, confirm UDP 27841 Private-network access, and avoid
guest Wi-Fi/client isolation. Use **Join by IP**; discovery is a convenience, not
a requirement.

**Manual IP join times out**  
Recheck `ipconfig`, ensure the host is still in its lobby, use the same build,
allow UDP 27840 on Private networks, and verify both addresses belong to the same
home network. Do not use the public internet address.

**The child sees “game already started”**  
Phase 2 intentionally blocks mid-practice joining. Return everyone to the lobby
and start together. Mid-round spectator/join policy belongs to later work.

**Two children entered the same name**  
This is supported. The server appends a number and broadcasts the canonical
unique name. Each computer still remembers the name originally entered locally.

**The connection warning appears briefly**  
Transient packet loss is tolerated. The server stops using stale movement and
new snapshots correct clients. A warning that remains visible indicates Wi-Fi
loss, host load, firewall interference, or router isolation.

**The host's Escape menu freezes everyone**  
That indicates the offline HUD or another scene was opened incorrectly. The LAN
HUD never sets `get_tree().paused`; its menu only disables local input.

**Local test windows keep sharing a name**  
Pass a distinct user argument after `--`, for example
`-- --profile=Kid1`. `--profile` placed before the separator is not an application
user argument.

**A profile did not save**  
Check the error log and confirm the Windows account can write to `%APPDATA%`.
The game emits a save error rather than sending data elsewhere.

## Known Phase 2 limitations

- LAN Practice is an open synchronized practice session, not Team Paintball or
  Free-for-All.
- There is no tagged-out state, respawn countdown, spawn invulnerability, round
  timer, score limit, winner, results screen, rematch, or next-map flow yet.
- The current practice arena is not one of the two final Phase 5 maps.
- Team assignment/balancing, friendly fire, host team moves, and competitive
  scoring rules are Phase 3.
- Players who arrive after practice begins are rejected until the next lobby.
- There is no automatic reconnect/resume after a complete disconnect; temporary
  packet loss is handled while ENet retains the connection.
- No voice chat is included, by design.
- Lifetime statistics are private, editable local convenience data and are not a
  secure identity or competitive ranking.
- LAN broadcast behavior and Private-network firewall prompts vary by router and
  Windows configuration; manual IPv4 entry remains necessary.
- Physical multi-PC, integrated-GPU, sustained 11/12-player, and long-duration
  Wi-Fi tests must be recorded on representative hardware before those quality
  gates can be claimed as passed.

These are explicit Phase 2 boundaries. Phase 3 should add the two requested match
modes, authoritative out/respawn/round state, timers, scoring limits, scoreboard
completion, and round results without moving authority away from peer `1`.
