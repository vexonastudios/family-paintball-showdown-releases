# Phase 5 — Family match flow and server-owned bots

## Current status

Phase 5A family lobby flow and Phase 5B playable bot foundation are implemented.
The game can now create useful Team or FFA sessions when fewer family members are
available, without changing the home-LAN trust or performance model.

## Family-ready lobby

Each human roster profile has an authoritative Ready state. The host starts
ready; a joining child starts in Getting Ready and controls only their own state
through a reliable request to the host. Bots are always ready and do not inflate
the Ready denominator.

The host cannot start until every connected person is ready. Any actual match
setting, selected-team, or team-shuffle change keeps the host ready and resets
remote confirmations. This prevents a match from opening while a child is still
changing controls or while the host has silently changed the rules.

The lobby now includes:

- human Ready totals and per-row Ready status;
- one-button balanced team shuffle;
- Quick Family Match, Young Players, Competitive, and Tournament Night presets;
- bot count and Easy, Normal, or Challenging difficulty;
- build version in the connected lobby;
- an Update Needed discovery state for protocol mismatches;
- a 30-second lobby reconnect reservation keyed by the private local profile ID,
  restoring the temporary lobby identity, team preference, and session stats if
  the same PC reconnects before the reservation expires.

Presets keep the selected arena and current bot roster. Young Players enables
infinite paint and short respawns. Competitive and Tournament Night normalize
height for equal silhouettes. Friendly fire remains off in every preset.

## Bot roster and authority

Bots use stable IDs beginning at `1000`, outside real ENet peer IDs used by the
session. They occupy the same host-inclusive capacity as people. When a real
person joins a full bot-assisted lobby, a bot yields its place before the host
considers rejecting the person.

Only the listen server creates bot brains. A bot is otherwise a normal
`NetworkPaintballPlayer` and uses the existing server-owned:

- `CharacterBody3D` movement and collision;
- crouch capsule and height profile;
- marker ammo, refill timing, fire-rate gate, and spread;
- pooled paintball sweep and impact validation;
- friendly-fire, spawn-protection, Out, respawn, scoring, and result rules;
- 15 Hz presentation snapshots sent to real connected peers.

A bot brain supplies bounded movement, sprint, aim, crouch, yaw, and pitch
intent. It cannot set its transform, claim a target or impact, replenish ammo,
change score, or bypass match phases. Shots still originate from the server
marker and can score only through the authoritative projectile collision path.

Difficulty deliberately changes only think interval, reaction delay, firing
cadence, and aim error:

| Level | Think interval | Reaction | Aim error |
| --- | ---: | ---: | ---: |
| Easy | 0.30 s | 0.62 s | 7.0° |
| Normal | 0.18 s | 0.34 s | 3.5° |
| Challenging | 0.12 s | 0.20 s | 1.7° |

Line-of-sight is checked against real world and player collision. Protected,
Out, disabled, and same-team players are not valid targets.

## Tactical navigation

Every arena exposes a bounded set of tactical seed points. One shared
`PaintballBotNavigation` graph filters seeds and connections against the actual
procedural collision world at match load. All bots query that graph instead of
building per-bot navigation data.

The warehouse adds explicit lower and upper ramp landings, side-deck lanes, and
crosswalk points so the graph can connect both floors. Short forward collision
probes choose a safe alternate steering angle when a moving bot encounters
nearby cover.

The graph is built once by the host. Clients do not build bot AI state, receive
paths, or simulate decisions; they render bots from the existing authoritative
snapshots.

## Load and network contracts

Server bots are excluded from the cross-PC scene load barrier and from timed-out
peer rejection. RPC recipient lists still come only from admitted, connected
ENet peers, so no code addresses a synthetic bot ID over the network.

This phase bumps the application protocol to `4` and identifies development
builds as `0.5.0-dev`. Every computer in one LAN session must use the same
protocol.

## Validation

Run the focused test directly:

```powershell
& $godot --headless --path $project --script res://tests/phase5_family_bots_test.gd -- --profile=phase5-family-bots
```

The test validates presets, Ready gating, team shuffle, bot-aware load barriers,
all four arena graphs, a real host-plus-three-bot match, authoritative bot
movement, decision-rate bounds, and transport cleanup. It is also part of the
canonical Phase 1 wrapper.

For lobby visual QA at 1280×720:

```powershell
& $godot --path $project --resolution 1280x720 --script res://tests/capture_phase5_lobby.gd -- --profile=phase5-lobby-preview
```

## Next production sequence

> Update: items 2 and 3 are implemented. See `docs/PHASE_6.md` for Color
> Control; controller support is covered by the Phase 1 and settings suites.

1. Run the new bots on the target low-powered family PC and tune the three
   difficulty levels from observed play, not desktop development hardware.
2. Add Color Control as the first objective mode, using host-owned zone state and
   the same map/objective contract on all five arenas. **Completed in Phase 6.**
3. Add controller navigation, analog look, per-controller sensitivity/deadzone,
   prompt switching, and optional mild controller-only aim assistance.
   **Completed: standardized gameplay/menu bindings, a dedicated settings tab,
   input-method-aware prompts, and visible-target-only input-driven assistance.**
4. Add the short interactive tutorial and optional intro-video playback.
5. Complete sustained physical LAN acceptance and the signed/versioned Windows
   release package.
