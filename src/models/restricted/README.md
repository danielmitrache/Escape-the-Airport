# Restricted Terminal / Inspection Ward

These twenty `.rbxm` files are models authored in Roblox Studio and exported using
`SerializationService:SerializeInstancesAsync`. They include geometry, markers,
seats, lights, signs and attributes. No room constructor runs when the game starts.
Rojo maps each asset into `ServerStorage.Rooms` while retaining the other templates.

ObservationBend was updated directly in the model on 2026-11-16: four seats sit
along the exit corridor walls, two on each side, clear of the door. The corner
wall rail is thicker and continuous; its return and the cladding meet without
intersecting or leaving the corner uncovered. These corrections are baked into
the `.rbxm`, including the moved prop/search markers.

RecordsStairwell now keeps its lower archive shelf clear of the first stair flight
and its two seats against the upper landing wall. Dedicated `MasterKey`,
`Battery_UnderStairs` and `Pizza_UnderStairs` attachments reserve guaranteed supplies
beneath the rear flight. ItemService and KeycardService honor these points; the
pizza point leaves room for four separate slices in co-op.

InspectionSweep now places RELEASED PROPERTY above the rear lockers and adds a
second pair of seats along the left wall near the entrance. Both rooms were checked
for intersections around the changed furniture, pickups and sign.

VentilationAtrium has four seats beside the lower entrance, two on each side of the
door. Beneath the rear right stair flight, `Pizza_UnderStairs` supplies one slice
per player and two `Battery_UnderStairs_*` points guarantee batteries. No guaranteed
master-key point is added. The obsolete search point belonging to the old seating
was removed; the two other hiding places remain. Solo/co-op supply counts and
furniture/pickup clearance were checked at three room rotations.

| Model | Role |
| --- | --- |
| InspectionIntake | Fixed arrival at gate 26, inspection desk and scanner arch |
| SterilePassage | Compact corridor with hygiene stations and ventilation |
| ObservationBend | Left turn and a glass observation booth |
| ClearanceBend | Right turn and sealed specimen lockers |
| DecontaminationBay | Air-wash portals, floor drain and observation lab |
| ConfiscatedArchive | Unique hall with evidence shelving and optional loot |
| XRayGallery | Unique scanner hall with a connected raised observation route |
| ObservationTheatre | Unique hall with two viewing decks and an empty subject chair |
| InspectionSweep | Gate 40 challenge: The Audit |
| RecordsStairwell | 40-stud hall, two flights of stairs and an exit 14 studs above arrival |
| VentilationAtrium | 46-stud plant hall, two stair routes, crossbridge and an exit 18 studs above arrival |
| DualIsolation | Split circulation around a partition; both circuits release the door |
| AuthorizationArchive | Archive hall; its old A-C-B terminals are dead decor (WardFixes) |
| TimedTransfer | Capacitor hall; contacts isolated, no mechanism (WardFixes) |
| PressureReservoir | Two relief valves release the gate and lower the visible water |
| StaffBreakLoop | Warm staff room with an island, two routes and abandoned equipment |
| CableAccess | Compact technical corridor with cable banks and supported overhead trays |
| SpecimenSplit | Two routes around a framed specimen enclosure |
| ShutterCrossing | Plant crossing; shutters locked open, no mechanism (WardFixes) |
| DeadLetterOffice | Desks, telephones, shelving aisles and clock ambience |

District 3 uses only its own authored templates. The ordinary terminal pool stays
outside gates 26–50. Existing departure unlocks and guaranteed extractions remain
controlled by `TerminalProgression`.

The Audit has 90 seconds, 7-second movement windows, a 2-second warning, and
3-second stationary scans. Three clearance consoles release the gate and grant
one bonus suitcase. One scan can count only one movement violation per player;
three violations or an expired timer cause fainting through `ExitService`.
The server validates run ownership, room, distance, phase and repeat activation.

Materials vary between clinical, archive, plant, electrical and reservoir rooms.
The three custom maps are uploaded and applied; material instances are persisted
in `src/models/restricted-materials.rbxm`. Existing Poly Haven maps provide timber,
plaster, concrete, brick and several metal finishes. Texture sources and asset IDs
are in `textures/restricted`.

`WardService` validates the ordinary escape mechanisms independently from The Audit.
Both the main door and side extraction require clearance. Puzzle rooms do not stack
random key locks or The Queue. Switches reject other runs, distant players, future
rooms and repeated activation. Timed controls reset after expiry; sequence controls
reset on an incorrect choice. Shutters open upward without closing on the player.

`WardSoundBank` records measured audio durations. Clinical hum, archive clock,
plant ventilation, electrical machinery and water each have their own room mix;
sounds fade out when leaving. Authored fans animate only in the nearby local run.

Art revision 2 replaces the sparse presentation with room-specific equipment:
roller inspection tables and lead curtains at intake; three individually clamped
specimen capsules; twin tall air scrubbers and roof exhausts in the atrium; a
multi-storey records lift; a radiograph display and scan tunnel; a restraint ring
in the theatre; pump manifolds, flanges and gauges at the reservoir. Archives have
loaded racks, packing stations and file folders. The dead-letter office has
typewriters, pigeonholes and pneumatic receivers; the staff room has an espresso
machine, vending display, meal trays and abandoned shift notices. Service rooms
include lockers, hanging protective suits, wash equipment and cable drums.

Three optional inspection prompts let players operate the X-ray terminal, read
the containment log and answer the internal telephone. They reveal local flavour
without changing run progress or rewards. The telephone receiver moves together
with its end pieces. The radiograph scan line animates near the player's run.

Validation: 6 seeds / 414 gates through generation QA with the expanded pool;
spawn support and door-swing checks on all 20 models; collision/raycast traversal
to every exit, control and raised route; visible-part support audit with zero
unattached components. A live traversal of gates 26–51 exercised all five ordinary
mechanisms, including distance/repeat rejection, incorrect sequence reset,
12-second contact expiry, side-exit gating and shutter clearance. Existing Audit
checks cover clearance, movement violations and timeout. Rojo build passed;
all 154 game scripts compiled in Studio without syntax errors.
The art pass was checked against Baggage Halls and reviewed at player height in
Play mode. After dressing: all 20 exit/control routes and spawn/door clearances
passed again; generation and the five mechanisms passed again. All three exhibit
prompts were activated in a live owned run, including the telephone lift.

Revision 2026-11-12: `src/server/Util/WardFixes.luau` patches these templates at
server start (idempotent): DeadLetterOffice's pigeonhole cabinet no longer blocks the
exit, every SurfaceGui canvas follows its face's proportions, and only DualIsolation
and PressureReservoir keep a clearance mechanism (two controls, no order, timer or
reset; at most one such room per run).

Revision 2026-11-16: `RoomLayout` runs after dressing in `RoomService.Init`.
It removes the repeated search cabinet, fits cabinet fronts to their actual bodies,
joins the intake observation screen to the right wall, removes wellness panels that
cover mirrors, and places waiting benches against walls with floor, headroom and
door clearance checks. Office chairs remain at desks; theatre galleries face the
subject dais. Each ward template has 3–16 separated search spots on existing
furniture, shelves, trolleys or beneath seats. These search-only points do not
receive batteries. `DoorPlacement` reserves extraction space before choosing a
Cleaner/Lab door. Duplicate geometry and coplanar faces are repaired across the
whole room pool; the wet-floor prefab now opens at its feet instead of its top.

Validation: all 20 ward templates pass spawn support, entrance swing and exit
clearance checks. Generation passed 207 gates across three seeds; six ward seeds
kept their planned 1–2 labs and one Cleaner wing. Live traversal passed gates
26–51 and the ward mechanisms. Rojo build and Studio syntax checks passed.

Revision 2026-11-16 (visual sweep, `WardFixes` step 8, applied to the templates at server start):
both bends' side walls now reach the walls of the turn (no notch in the convex corners) and
ClearanceBend takes ObservationBend's corrected rail/wainscot/skirt, mirrored. The Audit's
timer and status boards sit higher so the timer no longer covers the exit's GATE number.
VentilationAtrium keeps one guaranteed battery under the stairs (`Battery_UnderStairs_2`
removed); both stair rooms still give one slice per player there. The ObservationBend booth
monitor stands above the CRT instead of inside it, DeadLetterOffice typewriters slide clear of
the desk monitors, and loose forms stacked at the same height are raised apart to stop flicker.
Note: Studio held older copies of RecordsStairwell, VentilationAtrium, InspectionSweep and
ObservationBend than these files; they were re-synced from disk on 2026-11-16.
