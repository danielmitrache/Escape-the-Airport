# Analytics funnels

`Config.Analytics.Enabled` enables the server instrumentation. The code uses
Roblox AnalyticsService; no API key or client analytics remote is needed.

## Onboarding

`AnalyticsFunnels.Onboarding` records these server-validated milestones using
`LogOnboardingFunnelStepEvent`:

1. Tutorial started
2. Entered tutorial terminal
3. Opened first door
4. Used flashlight
5. Picked up pizza
6. Ate pizza
7. Entered staff room
8. Found keycard
9. Collected suitcase
10. Unlocked exit route
11. Extracted with suitcase
12. Bought battery upgrade
13. Bought malaise upgrade
14. Started hatching
15. Released first ghost
16. Learned terminal entry
17. Learned ghost income
18. Learned run upgrades
19. Learned rarity progression
20. Tutorial completed

Skipping emits the separate `TutorialSkipped` custom event with the current step
in `CustomField01`. It does not emit the final onboarding step: Roblox would
otherwise count every earlier tutorial step as completed.

## TerminalRunV1

`FunnelService` starts a fresh funnel session for each ordinary run and records:

1. Entered terminal
2. Opened first door
3. Collected suitcase
4. Extracted with loot

The run keeps one GUID across its steps. Each player's progress is independent;
tutorial runs are excluded. Fainting, leaving, and extracting without loot do not
emit successful extraction. `Config.Analytics.RunFunnelName` controls the name.

## Creator Hub setup

Publish the updated place and generate events in the published experience.
Studio deliberately skips network analytics calls. In Creator Hub, select this
experience and open **Analytics → Funnels** to inspect onboarding and add a tab
for **TerminalRunV1**. Use **Analytics → Custom Events** for `TutorialSkipped`.
Choose a date range after this tutorial update so older tutorial versions do not
mix with the new steps. Reports require actual published-game traffic to populate.

Keep milestone numbers stable. When changing the meaning/order of a recurring
funnel, give it a new versioned name rather than reusing its old step numbers.

Reference: [Roblox funnel events](https://create.roblox.com/docs/production/analytics/funnel-events).
