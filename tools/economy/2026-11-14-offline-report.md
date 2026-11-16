# Base upgrades, offline and Robux update - 2026-11-14

Current base prices:
- Ghost Space: 5M / 8B Miles (second level was 800M).
- Incubators: 30M / 30B Miles (second level was 3B).
- Rack Space: 750K / 2B Miles (second level was 150M).

Offline simulation follows the real 2-hour income cap. Cash is claimed once at login from the ghosts active at logout. Hatches advance in calendar time; newly released ghosts earn only after login. No Robux in these scenarios. 120 players per scenario; runs may exceed the session threshold before returning home.

| Scenario | All base expansions: active hours | Entire shop: active hours | Entire shop: calendar days |
|---|---:|---:|---:|
| Continuous | 12.5 | 25.4 | 1.1 |
| 1h sessions / 12h away | 7.9 | 15.4 | 7.1 |
| 2h sessions / 22h away | 8.6 | 17.4 | 8.1 |

These are model estimates. Reach, survival and player purchasing strategy remain assumptions, detailed in the earlier report. Continuous play is a comparison case; offline income is now explicitly modeled. The earlier 7.8-hour continuous-expansion result is superseded by these higher base prices.

Reproduce: `python tools/econ_sim.py --players 120 --session-hours 1 --offline-hours 12`.

Robux grants applied: Starter Pack 1M Miles + Legendary Jet Lag + 3 revives. Miles packs: 500K / 1.5M / 5M / 50M, same existing product IDs and Robux prices. Keycard Xray uses game pass 2088290673; the former product ID remains only for legacy receipt compatibility.

2x Miles (1 hour): Config price changed to 19. Creator Hub price remains 79; Roblox rejected the update because developer-product:write is not granted. The shop still fetches the real price so it does not advertise 19 while Roblox charges 79. Revive IDs now configured: 1x 3730003409 (35 R$), 3x 3730003504 (89 R$), 5x 3730003567 (135 R$), 10x 3730003633 (249 R$).

Verified in Studio: current-room-only Xray, next/previous/rotated-room boundaries, pass toggle; centered 1% button animation and containment at 620/900 widths; all 14 Jet Lag afterimage parts visible, effect roots hidden; actual 1M Starter grant once only and revive grants on disposable test data.
