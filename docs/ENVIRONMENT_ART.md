# Environment art and map performance guide

## Shipped arena set

### Practice Arena

A compact tournament field with inflatable-style bunkers, clear sight lines,
practice targets, field markings, fencing, and a low-poly woodland backdrop.

- Layout role: onboarding and fast Team/FFA matches
- Render content: about 9,800 triangles and 98 mesh instances
- Collision content: 34 static bodies

### Woodland Crossing

A wider natural field built around a shallow creek, central bridge, two trail
lanes, timber cover, boulders, and long flanking routes.

- Layout role: medium-range play and route choice
- Render content: about 9,100 triangles and 82 mesh instances
- Collision content: 36 static bodies

### Colorworks Depot

A roof-open paint-production facility divided into three visually distinct
departments: Solvent Bay, the central Mixing Floor, and Packing Bay. High factory
walls, open trusses, overhead pipes, containment tanks, fortified mixers, packing
racks, angled lane dividers, and asymmetric crate stacks give each route a clear
identity while preserving competitive sightlines.

- Layout role: close-to-medium engagements and hard cover
- Render content: about 6,000 triangles and 110 mesh instances
- Collision content: 37 static bodies

### Splashworks Warehouse

A 46-by-38-metre indoor arena with three ground routes, two elevated side
decks, paired crosswalks, four team-neutral ramps, open safety rails, loading
offices, machinery, and protected spawn exits.

- Layout role: ten-to-twelve-player vertical Team/FFA play
- Render content: about 5,300 triangles and 152 mesh instances
- Collision content: 54 static bodies
- Lighting: shared environment plus unshaded ceiling panels; no per-map lights

### Pinewatch Heights

A dense 96-by-76-metre forest with 52 solid playable tree trunks, paired neutral
tree forts, four ground-to-canopy ramps, a connecting bridge, brush-pile cover,
fallen logs, rocks, and three clearly marked forest routes.

- Layout role: vertical woodland combat with protected ground approaches
- Render content: about 11,500 triangles and 151 mesh instances
- Collision content: 45 static bodies, with trunks and rails grouped efficiently
- Objective layout: both tree forts plus the ground-level Fern Hollow

### Prismfall Citadel

A 112-by-92-metre outdoor paint fortress and the largest arena in the game. Its
lower arcade supports broad flanks beneath an H-shaped second-level rampart ring;
four wide ramps reach that ring, and two opposing ramps converge on the third-level
Prism Crown. Grouped supports and safety rails make every visible structure solid
without inflating the physics-body count.

- Layout role: large ten-to-twelve-player matches with sustained three-level movement
- Render content: about 5,300 triangles and 157 mesh instances
- Collision content: 46 static bodies, with supports and rails grouped efficiently
- Objective layout: Lower Arcade, the third-level Prism Crown, and Sun Rampart
- Traversal: four ground-to-rampart routes and two independent crown approaches

Hosts can select any of the six maps in the lobby. The chosen map identifier is
sanitized by the match configuration, replicated to clients, and instantiated by
the shared map loader before player spawning.

## Performance rules

The automated map test enforces these hard ceilings per arena:

- At most 160 mesh instances
- At most 64 static collision bodies
- At most 75,000 rendered triangles
- No per-map lights
- No runtime GPU particles
- Twelve unique in-bounds FFA spawns
- Opposing team spawn sides

All imported art uses lightweight glTF scenes. Godot automatically generates mesh
LOD data for imported glTF assets. Decorative meshes also receive conservative LOD
bias and far visibility limits at runtime. Gameplay collision stays primitive and
independent of the decorative model, keeping networking and physics deterministic.

## Graphics profiles

- Performance: shadows, SSAO, and environmental fog disabled; more aggressive LOD
- Balanced: one bounded directional shadow and light depth fog; recommended default
- Quality: longer shadow distance plus SSAO

The menu graphics button cycles and saves the selected profile. No profile adds
extra lights or unbounded particles.

## Included third-party art

The repository includes only the 29 models it uses, not entire downloaded packs.
All are CC0 and safe for personal and commercial use. Full provenance is recorded
in `assets/models/kenney/LICENSES.md`.

- Kenney Nature Kit: <https://kenney.nl/assets/nature-kit>
- Kenney Factory Kit: <https://kenney.nl/assets/factory-kit>

## Good candidates for later arenas

- Kenney City Kit (Industrial): warehouse exteriors for a larger dockyard map
- Kenney Modular Cave Kit: rock tunnels for an occlusion-friendly cave arena
- Kenney Modular Buildings: compact neighborhood or indoor CQB layouts
- Quaternius Ultimate Stylized Nature: additional CC0 foliage and rock variation

Before adding another pack, import a small curated subset, record its license, run
the model smoke test, and keep gameplay collision separate from model geometry.

## Next map concepts

1. **Canyon Relay** — two outer tunnels, an open central basin, and strong occlusion
   so only one combat pocket is normally visible at once.
2. **Splashdown Docks** — stacked cargo lanes, one low traversable catwalk, and
   rotating spawn-safe flank routes.
3. **Backyard Bash** — a playful suburban arena with sheds, picnic cover, hedges,
   and short family-friendly rounds.

Each map should have a recognizable landmark, three readable routes, protected
spawn exits, at least two ways to leave every major pocket, and no decorative
geometry that changes the authoritative collision silhouette.
