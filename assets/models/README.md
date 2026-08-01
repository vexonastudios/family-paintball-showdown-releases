# Game models

Gameplay collision stays on simple Godot primitives so imported art cannot change
authoritative movement or hit validation. Arena decoration uses a curated subset
of Kenney's Nature and Factory kits. Players use three compact animated styles
from Quaternius' CC0 Toon Shooter Game Kit. The selected helmeted styles share one
animation contract; every bundled weapon mesh is disabled, and a compact
recreational paintball marker is built from low-cost primitives at runtime.

The character controller synchronizes visual state flags only (sprint, aim, and
reload). It never replicates bones. The imported rig supplies idle, walk, sprint,
jump, fall, crouch, hit-reaction, firing, and Out animations locally.

Full provenance and license terms are in `kenney/LICENSES.md` and
`quaternius/toon_shooter/LICENSE.md`.
