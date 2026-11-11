# Terminal departures

| Start gate | Successful extraction required | Design |
| --- | --- | --- |
| 1 | None | Silver framing, clear glass and blue boarding lights |
| 11 | 20+ | Violet flight trim, amethyst inlays and subtle window scans |
| 26 | 35+ | Industrial framing, brass vents, mint canisters and security stripes |
| 51 | 60+ | Gold framing, a working clock and small clockwork mechanisms |
| 81 | 90+ | Dark glass, obsidian framing, crystal cornice and etched constellations |

Rules live in `Config.Terminals` and `TerminalProgression`. Access is permanent and checked on the
server. `BestExtractionGate` is saved independently from `BestGate`: old depth records can include
failed runs and are not automatically treated as successful extractions. Tutorial runs do not
unlock departures.

Advanced runs generate directly from their starting gate. Their first two rooms have no suitcase,
wing, locked door, Queue or power cut. Their first exit is guaranteed six door advances after arrival;
no earlier exit is placed. Exit-compatible rooms and exits are also guaranteed at 20, 35, 60 and 90.
Loot retains the absolute gate's rarity/mutation tables. Run payments use only advances since an
advanced departure; gate-1 payments retain the original formula.

`TerminalGates` builds five adjacent glass boarding gates directly into the hangar's north wall.
`TerminalGallery` supplies the wall frontage and the short enclosed passages behind the doors,
replacing the previous north wall panels, central facade and separate transfer hall. The main
tutorial target points directly at the gate-1 door.

Both leaderboards share a records alcove against the rear-left side wall: bounding-box centers
(-98, 7.45, 68) and (-98, 7.45, 94), with the screens facing east into the hangar. Their wall-mounted
header and backing leave the central aisle open. The old nearby crate stack sits beyond the alcove.
Rebuilding the layout preserves board facing and position. Decorative wall signs are raised above
the gate canopies; nearby crates and drums are moved to the outer edges to keep the frontage clear.

The north wall copies the original `PH_HangarWall` material variant, including its custom texture.
Gate separators project six studs in depth, with deeper feet/capitals and recessed front panels.
The original live wall clock is mounted at (-76, 34.5, -74.3), above the left gate and clear of the piers.

`TerminalArt` and `TerminalBoardingGates` build a continuous airport frontage with twin sliding
glass leaves, side windows, departure signs, pass readers and visible boarding passages. Theme
details stay in the architectural trim, clockwork, crystal inlays and restrained cornice particles;
there are no portal surfaces. Gates are aligned at Z=-75.6, 32 studs apart.

`TerminalBackdrops` gives every passage a distinct scene: a daylight apron/lounge, abandoned
check-in board with amethyst displays, a security plant with tanks/fans, a midnight lounge with
three timezone clocks, and a lost-baggage vault with contained relics. Frosted boarding-pass/barcode
emblems replace the old aircraft marks on the glass. Advanced gates add travelling canopy lights,
cycling charge bars, ambient dust, and floor wisps; VFX run independently of personal unlocks.

An authorized door interaction opens the glass leaves, then starts the selected run after a short
boarding animation. Locked gates remain closed. The server checks access again before entering
and closes the doors afterward. `TerminalController` shows personal access requirements and
animates nearby clockwork, scan lines and constellation lights locally. Particles and decorative
lights are disabled at distance. No new external art uploads or remotes are required.

## Studio verification

Invoke the existing `ServerStorage.RunTester` BindableFunction from the server:

- `terminalTest`: generation at all five starts, sealed arrival, arrival safety, guaranteed exits,
  exact unlock boundaries, invalid departures and skipped-gate payment checks.
- `terminalIntegrationTest`: loaded Studio player required, outside a run. Tests server admission,
  actual arrivals, simulated attained depths, extraction payments, successive unlocks and fainting.
  Restores player attributes/progression and removes test payments, retaining normal passive income.
- `terminalGalleryTest`: new leaderboard positions/facing, glass gate geometry, absence of the old
  transfer hall/portal surfaces, and walking routes from spawn to all five gates and both boards.
- `enter, startGate`: enter an already unlocked departure through normal server validation.

The integration test simulates attained depths; it does not automate traversing every intervening
room. Session duration and the difficulty of each full unlock expedition still require playtesting.
