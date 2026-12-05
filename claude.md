# Gold Fever

A solo 2D top-down gold prospecting game in Godot 4 (GDScript), set in the 1848-1850s California gold rush.

## Core loop
Scout -> prospect -> dig/pan -> sell gold -> upgrade tools -> advance the town tier.
Players start with minimal gear (tin pan, shovel) and upgrade over time.

## Conventions
- GDScript only, typed variables where practical.
- Systems communicate through signals on the EventBus autoload.
- All balance numbers (prices, yields, stamina costs, tier thresholds) live in data/*.json, never hardcoded.
- Folder layout: autoload/, data/, scenes/, scripts/, assets/.
- Write scripts and JSON; for scenes, tell me which nodes to add in the Godot editor and how to attach scripts.
- Make small changes and explain how to test each one.
- Autoload scripts must NOT use class_name (it clashes with the autoload name).

## SOLO DESIGN RULE
This is strictly a solo game. NO hired helpers, partners, crews or other people working for the player.
Progression comes from infrastructure and automation instead: ditches, water wheels, mules (animals only).
Core idea: each tier automates one step of the workflow (dig -> haul -> wash -> collect), so the player does
less manual work each tier, not more people's work.

## Key systems
- Deposit grid: hidden 2D array of gold richness, biased toward rivers and quartz.
- Scouting: clues (black sand, quartz, tailings) appear near rich cells.
- Prospecting: soil samples give vague richness readings ("show color").
- Panning minigame, then digging with stamina.
- Economy: sell at assay office, drifting gold price, buy upgrades.
- Town tiers (see below): gate which store items are available and scale store prices.

## Town tier system (data in data/tiers.json, logic in autoload/town_tier.gd)
A tier unlocks automatically when ALL THREE gates are met (all values are cumulative lifetime totals):
1. Lifetime gold sold reaches the threshold.
2. Town Fund (player investment in a town project, e.g. a bank) reaches the threshold.
3. A gameplay milestone is completed (e.g. "show_color", "strike_rich_pocket").

Store prices are multiplied by the tier's price_multiplier (high early scarcity, falling as supply improves).
Every item in data/tools.json has a "tier" field; the store only lists items where TownTier.is_tier_unlocked(item.tier).

| Tier | Name | Automates | Tools / methods | Bottleneck |
|------|------|-----------|-----------------|------------|
| 1 | Tent Camp (1848) | nothing, all by hand | tin pan, pick, shovel; dry washing (winnowing dirt in a blanket) for dry ground away from water | Your stamina and carry capacity |
| 2 | Boomtown (1849) | the wash step | rocker/cradle (shovel with one hand, rock with the other, bucket the water in); mule (an animal) for carry capacity; the pan becomes the cleanup tool for the rocker's concentrate | Hauling water and dirt; must work near water |
| 3 | Settlement (1850) | water delivery | ditch or flume from a stream to your claim; long tom fed by the ditch (you only shovel in; "your ditch does the work of a helper"); small hand-dug coyote hole for richer buried gravel | Shovelling; the ditch ties you to one claim |
| 4 | Prospector's Claim (1852) | processing | water wheel powering a rocking or sluice rig (load it and walk away); linked sluice boxes with quicksilver for fine gold (poisoning risk); small mule-driven arrastra grinds quartz while you dig | Capital, upkeep, steady water |

Stretch goal (disabled by default): hydraulic monitor (1850s, but fits "one person, big machine").

## Other planned systems
- Survival and health: food, scurvy, rest, quicksilver exposure.
- Claim staking: stake a claim, risk claim jumpers if you stay away too long.

## Build order (check off as done)
- [ ] 1. Player movement and camera
- [ ] 2. Tilemap map with a river
- [ ] 3. Autoloads: GameState, Inventory, EventBus
- [ ] 4. Deposit grid and debug overlay
- [ ] 5. Dig action with stamina
- [ ] 6. Panning minigame
- [ ] 7. Town: sell gold, buy upgrades
- [ ] 8. Clues and prospecting
- [ ] 9. Save/load
- [ ] 10. Polish: audio, day/night, tutorial

### Town tiers and solo mining methods
- [x] 11. TownTier autoload + data/tiers.json: add "tier" field to every item in tools.json, filter the shop by tier, scale prices with the tier multiplier, call TownTier.register_sale() from the assay office
- [x] 12. Town progress UI: show the three gates for the next tier and a Town Fund investment button (shop deducts money, then calls TownTier.add_to_fund())
- [ ] 13. Milestones: fire TownTier.complete_milestone() from gameplay ("show_color" when a pan shows gold, "strike_rich_pocket", "long_tom_100_loads")
- [x] 14. Tier 1: pick, and dry washing (winnow dirt in a blanket) for dry ground away from water
- [x] 15. Tier 2: rocker/cradle minigame (one hand shovels, other hand rocks, bucket water in); pan cleanup of the rocker's concentrate
- [x] 16. Tier 2: mule companion (animal only) that increases carry capacity
- [x] 17. Tier 3: ditch and flume from a stream to a claim; long tom fed by the ditch (equipment is tied to its claim)
- [x] 18. Tier 3: coyote hole, a small solo tunnel dig for richer buried gravel
- [x] 19. Tier 4: water wheel powering a rocking or sluice rig (load it and walk away); linked sluice boxes
- [x] 20. Tier 4: quicksilver (extra fine-gold yield, poisoning risk) and the small mule-driven arrastra that grinds quartz while you dig
- [ ] 21. Survival and health: food, scurvy, rest
- [ ] 22. Claim staking and claim jumpers
- [ ] 23. Stretch: hydraulic monitor
