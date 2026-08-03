# Phase 6 - Color Control

## Status

Phase 6 is implemented as build `0.6.0-dev` and LAN protocol `5`. Color Control
is selectable beside Team Paintball and Free-for-All in the authoritative host
lobby. It supports people, server bots, all six arenas, rounds, rematches,
results, reconnect-safe snapshots, and the existing 12-player capacity.

## Match rules

Every map supplies three named zones. A zone captures after six uncontested
seconds. A second friendly player accelerates capture by 35 percent and further
players are capped at double speed. Empty capture progress returns toward zero;
opposing occupants mark the zone contested and pause progress.

Each uncontested owned zone awards one team point per server second. Contesting
also denies that zone's scoring tick. Paintball tags still
record tags, hits, accuracy, Out state, respawn, and awards, but do not add to the
Color Control team score. The configured objective score limit ends the round.
If time reaches zero while any zone is contested, the server holds the match in
overtime until that contest is resolved.

## Authority and networking

`PaintballColorControlRules` is a pure server-side simulation. It accepts only
the current authoritative player positions, team assignments, and active/Out
state supplied by `PaintballMatchRules`. It owns no scene nodes, areas, collision,
or RPC endpoints.

The listen server:

- samples real `NetworkPaintballPlayer` positions during the shared match tick;
- sanitizes a maximum of five map definitions (shipping maps use three);
- calculates occupancy, capture, ownership, scoring, and overtime;
- includes objective state in the existing ordered match snapshots;
- sends capture announcements reliably on the existing gameplay event channel;
- ends rounds and builds results through the existing match-rule pipeline.

Clients cannot request capture, ownership, points, overtime, or zone placement.
World rings and labels contain no collision and render only replicated state.

## Map objectives

| Arena | Alpha | Bravo | Charlie |
| --- | --- | --- | --- |
| Practice Arena | Snake Side | Center Field | Temple Side |
| Woodland Crossing | West Trail | Creek Bridge | East Trail |
| Colorworks Depot | Solvent Bay | Mixing Floor | Packing Bay |
| Splashworks Warehouse | West Catwalk | Mixing Floor | East Catwalk |
| Pinewatch Heights | West Tree Fort | Fern Hollow | East Tree Fort |
| Prismfall Citadel | Lower Arcade | Prism Crown | Sun Rampart |

The warehouse uses both upper catwalks plus the ground floor; Pinewatch similarly
uses both tree forts plus Fern Hollow. Objective points are also tactical
navigation seeds, so the shared bot graph can route between levels without
runtime navigation-mesh baking.
Prismfall deliberately spreads its objectives across the lower arcade,
second-level rampart, and third-level crown.

## Bot tactics

Server bots retain combat awareness and ordinary authoritative movement. When an
opponent is not visible, they prioritize:

1. contested zones;
2. neutral or opponent-owned zones;
3. friendly zones that may need defending.

Distance and a small deterministic per-bot bias spread destinations. Bots still
cannot set positions, claim occupancy, award points, or bypass collision.

## Presentation and performance

Each zone uses two low-segment meshes and one billboard label. Materials are
created once and updated in place. Objectives add no lights, particles, physics
areas, collision objects, per-frame ray queries, or client simulation. The HUD
shows all three zone states and a clear overtime banner. Capture announcements
use the existing bounded five-line event feed.

## Validation

Run the focused suite:

```powershell
& $godot --headless --path $project --script res://tests/phase6_color_control_test.gd -- --profile=phase6-color-control
```

It validates mode sanitization, exact capture timing, takeover, contesting,
objective scoring, score-limit results, overtime, map bounds and IDs, elevated
warehouse zones, presentation budgets, objective HUD behavior, bot destinations,
a real four-player host-plus-bots match, capture announcements, and cleanup.
The canonical Phase 1 wrapper runs this suite automatically. Phase 2 and Phase 3
two-process LAN regressions remain unchanged and must also pass before release.

## Remaining hands-on acceptance

Automated coverage cannot replace physical play. On the target family PCs, test
all maps with 5v5, confirm the six-second capture pace, check that catwalk labels
remain readable, and tune bot rotations only after observing actual matches.
No Phase 6 changes should be pushed as a release checkpoint until that playtest
and the ordinary Windows Firewall/router acceptance pass are complete.
