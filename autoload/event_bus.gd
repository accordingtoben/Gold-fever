extends Node
## Global signal hub. Systems emit and connect here instead of calling each
## other directly. This script only declares signals; it holds no state.

# Signals are emitted from other scripts, so silence "declared but unused".
@warning_ignore_start("unused_signal")

## The map has been generated: put the player here and keep the camera
## inside `world_bounds`.
signal player_spawn_requested(world_position: Vector2, world_bounds: Rect2)

## The map finished generating; listeners can query its terrain.
signal map_generated(map: WorldMap)

## Map, deposits and clues are all built and the player has spawned.
## SaveGame restores a loaded save at this point.
signal world_ready

## Ask SaveGame to save now (e.g. after resting for the night).
signal save_requested

## GameState / Inventory were reset to new-game values.
signal new_game_started

signal money_changed(new_amount: int)
signal day_changed(new_day: int)
signal gold_changed(new_grams: float)
signal tools_changed(tools: Array[String])
signal stamina_changed(current: float, maximum: float)
## In-game clock moved (hours since midnight). Emitted once per game minute.
signal time_changed(hour: float)
## The player stayed out past collapse_hour and passed out; it's now the
## next morning and they should be back in town.
signal passed_out
signal paydirt_changed(buckets: int, capacity: int)

## The deposit grid finished generating; listeners can query and deplete it.
signal deposits_generated(grid: DepositGrid)

## The player pressed dig while standing at `world_position`.
signal dig_requested(world_position: Vector2)
## A dig was accepted: the shovel goes to work for `seconds` before the
## bucket is filled (dug) or the dig is cancelled.
signal dig_started(seconds: float)
## Each time the shovel bites the ground during a dig (animation beat).
signal dig_stroke
## A dig in progress was cut short (e.g. the player passed out).
signal dig_cancelled
## A dig succeeded and filled one bucket of paydirt from `cell`.
signal dug(cell: Vector2i)
## A dig was refused; `reason` is player-facing text.
signal dig_failed(reason: String)

## The player pressed classify (F) while standing at `world_position`.
signal classify_requested(world_position: Vector2)
## `buckets` of paydirt were screened down into one pan load of concentrate.
signal classified(buckets: int)
## A classify was refused; `reason` is player-facing text.
signal classify_failed(reason: String)
## Number of classified pan loads carried changed.
signal pan_loads_changed(count: int)

## The player pressed pan while standing at `world_position`.
signal pan_requested(world_position: Vector2)
## A pan was accepted and the minigame opened.
signal pan_started
## The player started a tilt (pressed Space) during the panning minigame.
signal pan_swished
## A pan finished: `grams` recovered, `fraction` of the bucket's gold kept.
signal panned(grams: float, fraction: float)
## A pan was refused; `reason` is player-facing text.
signal pan_failed(reason: String)

## Clues (black sand, quartz outcrops, tailings) were placed on the map.
signal clues_generated(layer: ClueLayer)

## The player pressed sample (R) while standing at `world_position`.
signal sample_requested(world_position: Vector2)
## A soil sample was read: `reading` is the band name (e.g. "Fair colour"),
## `clue` the visible clue on that cell ("" if none).
signal sampled(cell: Vector2i, reading: String, clue: String)
## A sample was refused; `reason` is player-facing text.
signal sample_failed(reason: String)

## A minigame or shop window took over input (player should stop moving,
## no digging), and gave it back.
signal modal_opened
signal modal_closed

## Stop / restart the in-game clock (shop windows). Panning doesn't pause it.
signal clock_paused(paused: bool)

## Dollars per gram at the assay office changed (new day / new game).
signal gold_price_changed(price: float)

## The player pressed interact (E) while standing at `world_position`.
signal interact_requested(world_position: Vector2)

## General player-facing message for the HUD to show briefly.
signal message(text: String)

## Gold sold at the assay office.
signal gold_sold(grams: float, dollars: int)
## The player rested at the general store until morning.
signal rested
## A tool or upgrade was bought at the general store.
signal tool_bought(tool_id: String)

## The player pressed the tent key (T): pitch the tent in front of them,
## or pack it up if they're next to it.
signal tent_requested(world_position: Vector2, facing: Vector2)
signal tent_pitched(cell: Vector2i)
signal tent_packed
## Pitching / packing was refused; `reason` is player-facing text.
signal tent_failed(reason: String)
## Sleeping in the tent: the player walks to `door` and climbs in...
signal camp_sleep_started(door: Vector2)
## ...and tells the camp once they're inside (hidden).
signal player_in_tent
## Morning: the player climbs out at `door` and walks to `outside`...
signal camp_sleep_finished(door: Vector2, outside: Vector2)
## ...and tells the camp once they're out and can move again.
signal player_left_tent

## The player pressed the sluice key (B): set the sluice box in the water
## in front of them, or pack it up if they're next to it.
signal sluice_requested(world_position: Vector2, facing: Vector2)
signal sluice_placed(cell: Vector2i)
signal sluice_packed
## Placing / packing / running was refused; `reason` is player-facing text.
signal sluice_failed(reason: String)
## Pan loads are being shovelled into the sluice at `sluice_position` for
## `seconds`; the player works the shovel toward it.
signal sluice_run_started(seconds: float, sluice_position: Vector2)
## Each shovelful into the sluice (animation beat).
signal sluice_stroke
## A run finished: `loads` pan loads became one concentrate pan.
signal sluice_ran(loads: int)
## Number of concentrate pans carried changed.
signal concentrates_changed(count: int)

## Ditches (DitchSystem): V asks to dig (or fill in) the square in front;
## a square was dug (`dug` true) or filled in; why not; and the ditch
## squares whose water may have changed (all of them).
signal ditch_requested(world_position: Vector2, facing: Vector2)
signal ditch_dug(cell: Vector2i, dug: bool)
signal ditch_failed(reason: String)
signal ditches_changed(cells: Array[Vector2i])

## Coyote holes (CoyoteHoleSystem): K asks to sink a hole (or fill one
## in) in front; a hole was sunk / filled in; why not. Digging buckets of
## deep gravel from a hole starts (where the hole is) and finishes (how
## many buckets); a cave-in cut it short.
signal coyote_requested(world_position: Vector2, facing: Vector2)
signal coyote_sunk(cell: Vector2i)
signal coyote_filled(cell: Vector2i)
signal coyote_failed(reason: String)
signal coyote_run_started(hole_position: Vector2)
signal coyote_run_finished(buckets: int)
signal coyote_caved_in

## The long tom (LongTomSystem): L sets it up beside a watered ditch or
## packs it; shovelling buckets through it starts (how long, where) and
## finishes (how many buckets).
signal long_tom_requested(world_position: Vector2, facing: Vector2)
signal long_tom_placed(cell: Vector2i)
signal long_tom_packed
signal long_tom_failed(reason: String)
signal long_tom_run_started(seconds: float, long_tom_position: Vector2)
signal long_tom_ran(buckets: int)

## The water wheel rig (WaterWheelSystem): N sets it in the river or a
## watered ditch, or packs it; why not. Buckets tipped into its hopper,
## gold collected from it, and the hopper running empty.
signal water_wheel_requested(world_position: Vector2, facing: Vector2)
signal water_wheel_placed(cell: Vector2i)
signal water_wheel_packed
signal water_wheel_failed(reason: String)
signal water_wheel_loaded(buckets: int)
signal water_wheel_collected(grams: float)
signal water_wheel_done
## Health: food carried or a condition changed (read Health for the
## details); a symptom set in or got worse.
signal health_changed
signal health_worsened(symptom: String)
## Food bought at the general store (data/health.json provisions id).
signal food_bought(food_id: String)

## The arrastra (ArrastraSystem): X builds it and hitches the mule, or packs
## it up; why not. Sacks of ore tipped in, gold collected from it, and the
## floor running out of ore. A sack of quartz ore was dug from a vein.
signal arrastra_requested(world_position: Vector2, facing: Vector2)
signal arrastra_placed(cell: Vector2i)
signal arrastra_packed
signal arrastra_failed(reason: String)
signal arrastra_loaded(sacks: int)
signal arrastra_collected(grams: float)
signal arrastra_done
signal ore_dug(cell: Vector2i)
## Sacks of quartz ore carried (Inventory).
signal ore_changed(count: int)

## The rocker (RockerSystem): G sets it up by the river or packs it; E next
## to it starts the minigame. While working it: a scoop shovelled in, a
## bucket of water poured, a push to rock it. Finished with the gold caught.
signal rocker_requested(world_position: Vector2, facing: Vector2)
signal rocker_placed(cell: Vector2i)
signal rocker_packed
signal rocker_failed(reason: String)
signal rocker_started
signal rocker_shovelled
signal rocker_poured
signal rocker_rocked
signal rocker_finished(caught: float)

## Dry washing (DryWashSystem): Q away from water with a blanket. Started
## with how long it takes and where; a toss of the blanket; done (gold
## kept); or why it couldn't start.
signal dry_wash_requested(world_position: Vector2)
signal dry_wash_started(seconds: float, world_position: Vector2)
signal dry_wash_toss
signal dry_washed(grams: float)
signal dry_wash_failed(reason: String)

## Town tiers (TownTier forwards these): the town grew to a new tier, the
## Town Fund total changed, or a gameplay milestone was reached.
signal tier_changed(new_tier: int, tier_name: String)
signal town_fund_changed(total: int)
signal milestone_completed(milestone_id: String)

## The player moved or turned (sent every few pixels, not every frame).
signal player_moved(world_position: Vector2, facing: Vector2)

## Mute / unmute all sound (the Esc menu's Sound button).
signal mute_toggle_requested

## A setting changed in the Settings window (see the Settings autoload).
signal settings_changed

## The store keeper's introduction (IntroWindow): ask for it (the store's
## "Chat" button), it opened, and one syllable of his talking.
signal intro_requested
signal intro_started
signal intro_talk

@warning_ignore_restore("unused_signal")
