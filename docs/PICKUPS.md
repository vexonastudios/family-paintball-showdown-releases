# Gameplay Pickups

Implemented in build `0.7.0-dev` and LAN protocol `6`.

## Design goals

Pickups add short tactical decisions without replacing the readable paintball
rules, introducing lethal weapon language, or permanently advantaging one
player. Every map uses its three proven objective-route locations, keeping the
stations out of spawn rooms and making each benefit contestable.

| Pickup | Effect | Active time | Station recharge |
| --- | --- | ---: | ---: |
| Quick-Fill | Instantly fills the hopper and adds 12 reserve paintballs | Instant | 22 seconds |
| Speed Splash | Increases non-crouched movement speed by 25 percent | 9 seconds | 22 seconds |
| Rapid Marker | Equips a preloaded 20-ball full-auto marker with a 0.10-second fire interval and 0.82-second reload | 10 seconds | 22 seconds |

Rapid Marker is a temporary alternate marker rather than a permanent loadout.
Its gold hopper makes the state visible in first person. When it expires, the
standard 12-ball hopper, semi-auto input, 0.18-second fire interval, and
1.35-second reload return automatically.

## Competitive behavior

- The listen server alone decides collection, effect expiry, ammo changes, and
  station recharge.
- Clients predict only their own timed movement/marker presentation after the
  reliable server event; late joiners receive a complete pickup snapshot.
- A player cannot consume Quick-Fill while already fully supplied or take a
  timed pickup whose matching effect is still active.
- Timed effects clear when tagged, between rounds, and when competition stops.
- Stations have no collision, realtime lights, or particles. Players and
  paintballs can pass through the visibly open presentation.
- Outside Color Control, bots deliberately route toward nearby useful pickups.
  Color Control objectives retain priority in the objective mode.

## Presentation

Each station uses a small rotating low-poly icon, effect-colored floor ring,
plain-language world label, short collection sound, and visible recharge
countdown. The HUD adds a compact bottom-left timer only while a timed effect is
active; ordinary pickup confirmation reuses the restrained notification card.

## Automated coverage

`tests/pickup_gameplay_test.gd` validates all five maps, floor/deck support,
standing-player clearance, bounded presentation, authoritative collection,
ammo and marker values, held-fire behavior, HUD state, expiry, recharge, and bot
routing. The canonical `tests/run_phase1_tests.ps1` wrapper runs it automatically.
