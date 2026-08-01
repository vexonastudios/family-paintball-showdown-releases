# Game models

Gameplay collision stays on simple Godot primitives so imported art cannot change
authoritative movement or hit validation. Arena decoration uses a curated subset
of Kenney's Nature and Factory kits. Players use two compact animated rigs from
Kenney's Mini Characters pack, with paintball safety gear built from low-cost
primitive attachments at runtime.

The character controller synchronizes visual state flags only (sprint, aim, and
reload). It never replicates bones. The imported rig supplies idle, walk, sprint,
jump, fall, crouch, holding, firing, reload-style, and out animations locally.

Full provenance and license terms are in `kenney/LICENSES.md`.
