\# Gold Fever



A solo 2D top-down gold prospecting game in Godot 4 (GDScript).



\## Core loop

Scout -> prospect -> dig/pan -> sell gold -> upgrade tools.

Players start with minimal gear (tin pan, shovel) and upgrade over time.



\## Conventions

\- GDScript only, typed variables where practical.

\- Systems communicate through signals on the EventBus autoload.

\- All balance numbers (prices, yields, stamina costs) live in data/\*.json, never hardcoded.

\- Folder layout: autoload/, data/, scenes/, scripts/, assets/.

\- Write scripts and JSON; for scenes, tell me which nodes to add in the Godot editor and how to attach scripts.

\- Make small changes and explain how to test each one.



\## Key systems

\- Deposit grid: hidden 2D array of gold richness, biased toward rivers and quartz.

\- Scouting: clues (black sand, quartz, tailings) appear near rich cells.

\- Prospecting: soil samples give vague richness readings.

\- Panning minigame, then digging with stamina.

\- Economy: sell at assay office, drifting gold price, buy upgrades.



\## Build order (check off as done)

\- \[x] 1. Player movement and camera

\- \[ ] 2. Tilemap map with a river

\- \[ ] 3. Autoloads: GameState, Inventory, EventBus

\- \[ ] 4. Deposit grid and debug overlay

\- \[ ] 5. Dig action with stamina

\- \[ ] 6. Panning minigame

\- \[ ] 7. Town: sell gold, buy upgrades

\- \[ ] 8. Clues and prospecting

\- \[ ] 9. Save/load

\- \[ ] 10. Polish: audio, day/night, tutorial

