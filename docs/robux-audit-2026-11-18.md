# Robux audit — 2026-11-18

Scope: all configured purchase paths in Escape the Airport [TESTING], universe 10774722779.
No real purchases were made and no player profiles were edited by the audit.

## Catalog verification

Read the live Roblox catalog through MarketplaceService.GetProductInfoAsync and GetDeveloperProductsAsync.
All configured IDs and prices matched. Every advertised pass/product was for sale. BiggerRack is hidden
and off sale; its existing-owner entitlement was also tested. The universe lists 14 developer products:
12 current products and the two legacy IDs already handled by the game.

| Category | Entries checked |
| --- | --- |
| Passes | DoubleMiles, FastHatch, BiggerRack, BigBackpack, NightVision, QueueMask, GuardianAngel, KeycardXray, PizzaXray |
| Current products | StarterPack, MilesS, MilesM, MilesL, MilesXL, SkipHatch, DoubleOfflineMiles, SecondWind, Revives3, Revives5, Revives10, DoubleMilesHour |
| Legacy receipt routing | Revive 3729561878; KeycardXray unlock 3729563453 |

## Problems corrected

- Starter Pack: a second distinct paid receipt previously acknowledged the payment without granting
  anything because Bought.StarterPack was already set. The shop still hides the one-time offer;
  every distinct paid receipt now delivers all its benefits. Re-delivery of the same receipt grants nothing twice.
- Starter Pack: failing ghost delivery after awarding cash previously duplicated the cash on retry.
  Prepare the ghost before currency, use a receipt-specific storage key, and defer presentation callbacks.
- Receipts: the last-100 history previously forgot older purchase IDs. Added a persistent ReceiptLedger,
  imported the existing recent history, and acknowledge only after persistence confirms the receipt.
- Hour boost: offline earnings previously ignored a purchased boost if it had expired before reconnecting.
  Integrate the bonus over its actual remaining lifetime within the capped offline earning period,
  without applying an active boost twice. Preserve expired deadlines until accrual completes.
- Cash pass: restore known permanent ownership and finish cash-pass verification before offline accrual.
  Guard session closure while that verification yields. Studio revoke/reset also clears cached entitlements.
- Revive follow-up: a valid solo purchase could arrive between the downed timer's ticks and be rejected
  despite the checkout pause. Check the live checkout pause directly when accepting its token.
  Also preserve tokens if the character, live humanoid or root disappeared before run cleanup.

## Regression results

All 12 suites passed, with **1,158 assertions**:

| Suite | Assertions |
| --- | ---: |
| Monetization: all grants, receipt retry/persistence, late/external purchases, offline and boost cases | 91 |
| Cash pack formulas, saved offers, cancellation and quote validation | 49 |
| Game pass ownership, API failures and purchase prompts | 23 |
| Shop ownership and ON/OFF button behavior | 8 |
| Real benefit consumers: hatch times, selected hatch, rack, backpack, Starter ghost and Night Vision | 27 |
| Saved pass toggles and server guards | 31 |
| Keycard XRAY scope, repeat sweeps and toggles | 7 |
| Pizza XRAY scope, ownership, state changes and cleanup | 23 |
| Solo/co-op revival, Guardian Angel, shields, paid tokens, missing characters and simultaneous rescues | 128 |
| Eye gaze/attack and mask regression coverage | 676 |
| Run cash, cash multipliers, character death and flashlight | 68 |
| Repeated faint cards and completion | 27 |

The test harnesses execute production source with mocked Marketplace/profile/network boundaries and
private, disposable Roblox instances. Real Marketplace prompts, payment settlement and production
DataStore outages were not exercised by a live paid transaction. This is verified regression coverage,
not a guarantee that no undiscovered bug exists.

All **213 production scripts** compiled in Studio. Rojo build and git diff --check also passed.

Receipt behavior was checked against the official [MarketplaceService / ProcessReceipt reference](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService#ProcessReceipt).
