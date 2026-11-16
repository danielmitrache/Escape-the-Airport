# CLOSED CIRCUIT — phase 1

These fifteen room models were authored as Instances in Roblox Studio through its
MCP connection and exported with `SerializationService:SerializeInstancesAsync`.
The binary data is transferred through the tool response, without localhost HTTP.
There are no room constructors or startup geometry fixes for this sector.

ThePoolrooms table layout was corrected directly in its model on 2026-11-16.
The interior partitions are shortened from 44 to 38 studs at their projecting ends,
leaving 4.5 studs between the partitions and the tables. Tables and towels retain
their original positions. All twelve tables were checked against both partitions.

PayphoneCorridor's sixteen telephone enclosures now mount against the wall trim,
with upper and lower spacers ending at the actual wall/cladding surfaces. Phone
controls retain their operating height. The enclosures and mounting pieces were
checked against surrounding furniture and wall surfaces without intersections.

| Model | Space |
| --- | --- |
| SecurityOffice | Fixed arrival at gate 51; monitoring console, desks, VCRs and shift records |
| DeadEscalators | Vertical (down 32). Dark; stopped escalators into level B, machine room under the landing |
| CrewBriefing | Cabin trainer mock-up with static in the windows, safety demo screen, crew lockers |
| ArrivalsAtrium | Vertical (up 28). Two stair runs, galleries, bridge over the void, static skylight |
| StairThree | Vertical (up 40.5). Square stairwell, nine flights, every landing says LEVEL 3 |
| FoodCourt | Vertical (down 16). Upper kiosk, grand stair, stalls under the overhang, dining hall |
| InterfaithChapel | Pews facing a CRT, abstract stained glass, electric candles, prayer board |
| FirstAidStation | Curtained bays, flatline monitors, X-ray of a suitcase, NOW SERVING 317 |
| PagingDesk | Courtesy phones, deflated meeting point, PAGING board, glass PA booth with ON AIR |
| DutyFree | Anti-theft gates, perfume and spirits gondolas, snow globes, register |

The second batch (Claude, 2026-11-13) follows the revised look in the vault: dark, static,
no blood and no human figures. Cosmetic horror is driven by attributes that
`ClosedCircuitController` reads: `CCEyes` (models), `CCStatic` (ImageLabels/Textures),
`CCRandom` + `CCMin`/`CCMax`/`CCVolume` (positional Sounds), `CCCreepTarget` (Vector3 in
entrance space) + `CCCreepSteps` (objects that come closer while unseen), `CCFlicker`.
Vertical rooms set `CCBottom` (studs below the entrance floor). Geometry never extends past
the entrance plane (z > 0), or the generator rejects the room for overlapping its neighbour.
| WaitingArea94 | Linked plastic seating, suspended CRT, vending and abandoned luggage |
| PayphoneCorridor | Recessed payphones, directories, calling-card machine and rare ringing |
| ElectronicsStore | Loaded TV shelves, display islands, walkmans and cash register |
| ClosedArcade | Coin-operated cabinets, change machine and abandoned airplane ride |
| LostFoundCounter | Grilled claim counter, umbrella rack and loaded property shelves |
| CustomsHall | Unique customs hall, queue ribbons, inspection stations and desks |
| SmokingLounge | Bronze glass enclosure, ashtrays, seating and extraction grille |
| StaffBreakRoom | Kitchenette, refrigerator, meal trays, television and VCR |
| MovingWalkway | Two working travelators with opposing belt directions |
| KidsPlayZone | Empty ball pit, plastic slide, rocking airplane and parent seating |
| YellowOffices | UNRECORDED; three offset yellow partitions and airline back offices |
| EndlessStaffCorridor | UNRECORDED; three repeated staff bays with a real side exit |
| ThePoolrooms | UNRECORDED; warm white tile, clear shallow water and offset passages |
| ParkingLevel | UNRECORDED; incorrectly numbered pillars, covered vehicles and barriers |

All templates belong only to district 4, have entrance floor height zero, a 12×12
Entrance PrimaryPart, Exit, Door/Panel with prompt, Spawns, Seats, hidden card support,
two pizza positions, an extraction spot and three wing-door positions. The large
Customs Hall, Poolrooms and Parking Level are unique. Recording gaps occur every
5–6 gates; an ordinary fallback may delay a gap if no gap template fits. They never
occur consecutively, including placement fallback.

Custom materials are persisted separately in `../closedcircuit-materials.rbxm`:
CC94GeometricCarpet, CC94WalnutLaminate and CCWarmIvoryTile, together with the reused
finishes (twelve variants total, with each part's matching BaseMaterial). Each room contains its
own verified sound prototypes; ClosedCircuitController only plays/animates authored
content. DistrictLook supplies a clear, lightly desaturated fluorescent profile.
Existing ordinary blackouts, keycards and entities retain their gameplay rules.
HP_TerrazzoFloor was regenerated for this sector after its old engine texture pack
failed to load; the new material is included in the same library.
The sedan mesh is asset 103130166766839 (mesh 126718686976493), generated for this
sector. The four copies keep simple invisible collision hulls.

`../closedcircuit-locked-door-kit.rbxm` is a Studio-authored variant of the existing
card-reader kit, with STAFF ONLY below the gate header. KeycardService selects it
for these rooms; it preserves the gate number and UNRECORDED destination label.

Excluded from this phase: CCTV gameplay and live feeds, SIGNAL READER, THE TAPE
ARCHIVE, THE CONTROL ROOM at 60 and LIVE BROADCAST at 80. Gates 60 and 80 use the
ordinary sector pool while retaining existing extraction and progression rules.
No new Malaise multiplier or VHS transition effect is introduced.

Edit geometry, door positions, surfaces or signs in Studio and re-export the model.
Use the repository's pinned Rojo 7.7.1 to read current Studio serialization.
Live reimports can clear Model.PrimaryPart after recreating marker children.
After the final sync, the editable models were rebound in Studio to their own
Entrance, Door/Panel and fan Spindle, then saved. The binary assets and a fresh
Rojo build retain these references. If a later live reimport clears them again,
rebind them in Studio before Play; no startup repair module is provided.

Validation: fifteen templates pass spawn support, entrance swing, exit clearance
and SurfaceGui aspect checks. All 75 main/extraction/wing door views pass with
real prefabs temporarily mounted, including non-colliding decor in clearance
checks. All fifteen exit routes pass pathfinding without jumping. Six fixed
seeds generate gates 51–85 (210 gates; 180 in sector 4), preserve unique rooms,
gate labels and guaranteed exits, and use only this pool in sector 4.
Player-height reference images are in
`scratch/closedcircuit/screenshots/review` in the repository workspace.
Open `index.html` there for the gallery. The Studio place was saved as version 395.
All 165 scripts compile; the final Output has no new SpawnCheck warnings or script
errors. The pre-existing asset-type warning for 203785492 remains outside this phase.

Validation results and any remaining limitations are recorded under the sector 4
section of `D:/roblox_games/vault/games/test/revamp-run-uri.md`.

Revision 2026-11-16 (seating): `RoomDetailFixes.UsableChairs` turns decor chairs (a pad and
a back, no Seat) into real Seats at server start: FoodCourt dining chairs (turned to face their
table; the toppled ones stay decor), the PagingDesk PA booth, the DeadEscalators watch chair,
CrewBriefing folding/cabin seats, the uncovered chapel pews and StairThree's chair facing the wall.
Studio also held a stale second copy of nine templates (FoodCourt, PagingDesk, ArrivalsAtrium,
InterfaithChapel, StairThree, DeadEscalators, CrewBriefing, DutyFree, FirstAidStation); the
copies not created by Rojo were deleted and all 24 templates were re-synced from these files.
`RoomDetailFixes.SeatPayphones` sets every Payphone booth back against its wall and down on the
floor (they stood ~5 studs out and 1.8 studs up), slides a booth along the wall when it blocks
the room's door or a side-exit spot, and drops a wing-door spot the booth now covers (CustomsHall
`WingDoor2`). `AlignLinkedSeats` gives each linked plastic bench one Seat per backrest
(PagingDesk had eight misaligned Seats on six places, two overlapping).
`CoveredVehicles`: ParkingLevel's `DrapedSedan` was a local, never-uploaded mesh and exported as
an empty MeshPart (a white box). Each such car is rebuilt at start as a low-poly parked sedan
(body, sloped glass cabin, wheels, bumpers, lamps; faded paint varies per car). Re-uploading the
real mesh as an asset would allow restoring the original drape.
`CardSpots`: keycards were almost always in the drawer block left of the entrance (the only
hidden spot in 15 rooms). Each room now gets up to four `Item_Card*` spots found on its own
furniture tops and on the floor beside furniture (fallback: the foot of the walls), at least
22 studs past the entrance and clear of doors. `Item_Drawer` remains a card spot only in
SecurityOffice and LostFoundCounter. Four seeded runs from gate 51: 27 of 32 locked rooms used
a new spot, 2 the drawer.
