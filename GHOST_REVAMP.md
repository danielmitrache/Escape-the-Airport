# Ghost presentation revamp

The twelve passengers remain recognizable Roblox humans. Existing identities, collection entries,
rarities, mutations, specimen stats, unlocks and Miles rates are preserved. Existing saved ghosts
use the new appearance automatically when rebuilt; no profile migration or reroll is needed.

## Rarity progression

| Rarity | Body scale | Presentation |
| --- | ---: | --- |
| Common | 0.95 | Pajamas/sleep mask, adventure pack/map, child with balloon and hoodie |
| Uncommon | 1.08 | Tailored suit/watch/case; Hawaiian shirt, lei and full surfboard |
| Rare | 1.24 | Pink bob/phone/ring light; crew uniform/scarf and orbiting boarding passes |
| Epic | 1.44 | Captain's cape/rank stripes with an escort plane; neon DJ deck, speakers and animated equalizer |
| Legendary | 1.78 | Spectral cleaning equipment, twin power tanks, energized broom, animated cleaning sprites and seal |
| Mythic | 2.08 | Purple/gold timekeeper coat and fan mantle, a mechanical clock halo and floating departure-board fragments |
| Secret | 2.42 | Crown, luggage throne, Gate 0 portal, orbiting ancient boarding passes and a seated idle |

The child's visual scale has an additional 0.74 multiplier. Legacy per-type specimen height modifiers
remain separate from visual size. The same designs and animated mechanical details appear in UI previews.

## Geometry and motion

- `GhostRig` builds one deterministic blocky R15 rig with 15 body motors. A native cylinder replaces
  the dynamic head; there is no independently scaled head mesh. The full dressed model scales once.
- `GhostCostumes` paints the actual body parts and adds raised details. No stacked translucent clothing
  shells, old face decals, or near-coplanar surfboard overlays are reused.
- `GhostEffects` supplies physical shapes for the rarity silhouettes, which remain visible in ViewportFrames.
- `GhostPresentation` animates orbiting props, clock hands, boards and equalizer bars in-world and in previews.
  Distant world particles/lights/outlines are disabled beyond 95 studs. Body poses stay in HatchController.
- The throne keeps the passenger seated while roaming. Ground-prop checks include broom bristles.
- Each model publishes a conservative footprint, including the swept radius of its orbiting props.
  GhostRoam keeps that footprint inside the cell instead of letting larger ghosts protrude through walls.

## Ethereal aura progression

`GhostAura` adds native particles, curved aurora beams and orbiting comet trails in the world.
Common has subtle rising mist; Uncommon adds stardust; Rare gains an orbiting soul wisp.
Epic, Legendary, Mythic and Secret have respectively 1/2/3/4 tilted aurora rings and 2/3/4/5
comet trails. Mythic adds violet accents to gold; Secret mixes mint and lavender. The rings
counter-rotate and breathe slowly, with a thin luminous core and a wider soft halo. They add
no physical parts or layered body surfaces. Per-ghost emission grows from 4 to 43.25 particles
per second. Aura lights do not cast shadows. Particles, beams, trails, lights and highlights
disable beyond 95 studs; trails clear before resuming nearby. The swept aura radius is included
in the roaming footprint. Roblox ViewportFrames retain the costume and mechanical preview
animation; world particle/beam rendering is separate.

`ghostAuraTest` verifies all twelve designs, increasing particle budgets, ring/trail counts,
scaled beam widths, moving attachments, footprint bounds, and distance disable/re-enable.

## Existing geometry checks

Studio-only, using the existing ServerStorage/RunTester BindableFunction:

- `ghostGallery`: disposable world gallery containing all twelve designs; no awarded ghosts or profile changes.
- `ghostAudit`: all types exist, 15 body joints each, head/torso ratio 0.64 across rarities, no collision/query/touch,
  no second head mesh, at most 150 parts each (actual 31–125), and no flagged close parallel block faces.
- `ghostRoamTest`: 281 path samples for every type inside a detached mock cell, checking footprint bounds.

The face audit checks aligned block faces within 0.008 studs with overlapping surface area. It is a
regression check for the identified layering defects, not a guarantee for every moving intersection.
Visual playtests cover the world gallery, owned ghosts, the index and animated UI previews.
