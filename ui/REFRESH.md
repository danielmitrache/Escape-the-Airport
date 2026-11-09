# UI refresh — 2026-11-09

The references in `example_ui` define the visual direction: saturated headers,
dark cards, Fredoka typography, black outlines, bright action buttons, and ghost portraits.
`holding.theme.json` and `build_ui.py` generate the five Rojo window models in `src/ui`.
`UIStyle`/`UIStyleController` also style the existing index and Miles Desk; controllers
build the live shop and collection rows. Gear remains in owned inventory and is absent from SHOP.

## Illustrated revision

SHOP now uses one vertical ScrollingFrame with all four sections always present in order:
Featured, Passes, Revives, Miles. The side buttons scroll to section anchors and never filter cards.
In a run, the existing Miles-only restriction remains. The HUD wallet has no plus button.

The flat black body is replaced by a frosted charcoal glass image with blurred bokeh; the world behind
the shop gets a temporary local BlurEffect that resets on close or when another menu opens.
Starter Pack has a full illustrated airport background, a moving 3D Pilot portrait and pictured rewards.
Passes use saturated full-card backgrounds and large item art. Revive and Miles packs use progressively
larger icon piles, radial rays, striped surfaces and Good/Great/Best Value labels calculated from cost
per unit. No invented discount prices, scarcity, timers or unimplemented gifting buttons were added.

`ShopVisuals.luau` supplies layered buttons, hover/press feedback, drifting collectible art, rotating
rays, moving button glints and animated value ribbons. Motion pauses while closed and skips offscreen art.
The shared window style also uses smoked glass, textured controls and striped rarity portraits.
Asset provenance is in `ui/shop-art/SOURCES.md`.

## Collection, index and Miles Desk revision

- Diagonal stripes now use a continuous native UIGradient (`UITexture`), without tiled image seams.
- HUD menu buttons hide while a menu is open and return on close. Short landscape screens scale
  the shop section shortcuts to the available height; portrait screens use the full-width catalog.
- The index has the shop's red close button, a pink striped header, a floating book and an animated
  green discovery meter. The old luggage subtitle is removed.
- Collection follows `example_ui/your_collection`: pink header with only the ghost icon, capacity
  meter, separate active/storage groups, large rarity portraits, colored names, green Miles rates,
  blue Store/green Equip buttons and a fixed orange Equip Best button. The HUD ghost icon has no caption.
- Equip Best computes current rates on the server, respects capacity and hangar/data-ready restrictions,
  stages replacements before committing, moves displaced ghosts to storage, preserves active ghosts
  on equal income, and throttles repeated requests. IDs and specimen data remain intact.
- Miles Desk retains all existing upgrade prices and server purchase checks. Its two tabs now use
  illustrated colored cards, floating item art, rotating rays, progress meters and animated Miles buttons.
  Native window fitting fills portrait phones and leaves a whole offer visible on short landscape screens.
- Four additional icons (pizza, shoe, clover, energy) come from the supplied gvesster icon pack;
  their source paths, hashes and permanent IDs are recorded in `ui/icons` and `Shared/UIAssets`.

Studio validation: `RunTester:Invoke("equipBestTest")` operates on a disposable three-pad cell,
checking best selection, conservation across seven ghosts, repeated use, and equal-income stability.
The live collection button was checked for optimal active income. Phone landscape playtests cover
the shop, index, collection and both Miles Desk tabs; no new Luau errors were observed.

## Catalog

- Featured: Starter Pack and the existing one-hour double Miles boost.
- Passes: existing active passes, excluding the retired suitcase rack pass.
- Revives: 1, 3, 5, 10. Unused tokens remain saved.
- Miles: existing four Miles packs.
- Removed offers: VIP, Lucky Boost, Speed Hour, Anti-Malaise, Cleaner Repellent, Skip All Hatches.
- BiggerRack stays hidden in config to honor existing owners; a Miles replacement is deferred.
- Starter Pack: guaranteed Epic Pilot (normal mutation, in storage), 10,000 Miles, 3 revives, once per player.
  Uses existing developer product `3729561248`. Previous pack purchases remain marked owned.

## Creator Hub setup still needed

| Config ID | Type | Proposed Robux | Product ID |
| --- | --- | ---: | ---: |
| Revives3 | Developer Product | 95 | 0 |
| Revives5 | Developer Product | 149 | 0 |
| Revives10 | Developer Product | 279 | 0 |

Replace the zeros in `src/shared/Config.luau` with actual IDs. Zero disables purchase and displays
COMING SOON. Live configured products obtain display prices from MarketplaceService when available.
Rename/update the existing Starter Pack and Finish Hatch product descriptions in Creator Hub to match.
No new Finish Hatch ID is required: the existing SkipHatch product `3729561781` is reused.

## Finish Hatch

Only a running hatcher has the Finish Hatch proximity prompt. The owner must be nearby,
alive, loaded, and in the hangar. The server captures machine name and original ReadyAt before
opening Roblox's confirmation. Receipt fulfillment matches that target, never sorts other hatches.
If the target already finished, changed, or cannot be found, grant one saved FinishHatch credit;
the next chosen running hatcher consumes it. A canceled purchase grants nothing. Abandoned
dialogs clear on rejoin; any late receipt becomes a saved credit.

## Verification

- Rojo build to `ui/build/ui-refresh-check.rbxlx`.
- UI spec verifier for generated windows (no failures; spacing/aspect warnings remain).
- Studio: `game.ServerStorage.RunTester:Invoke("shopTest")`. Isolated test data;
  it does not change the player's profile. Covers nearby/distant targets, selected hatch,
  untouched longer hatch, invalid/stale/ready/expired targets, Epic Pilot storage,
  revive bundle amounts, late receipt credits, and Starter Pack once-only behavior.
- Visual playtests: SHOP featured/revives, ghost collection, ghost index.
- Illustrated revision: all 17 offers exist in the same scroll, section order and scaled anchor jumps
  verified in Studio; icon float, rotating rays, button hover and glint checked live. Closing pauses
  motion and clears the local world blur. Placeholder revive products remain disabled.
- Real Robux receipt delivery and device emulator checks still need manual verification.

Optional later monetization: ghost cosmetics, nameplate styles, cell decorations.
No extra purchases were added for these ideas.
