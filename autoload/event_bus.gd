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

## GameState / Inventory were reset to new-game values.
signal new_game_started

signal money_changed(new_amount: int)
signal day_changed(new_day: int)
signal gold_changed(new_grams: float)
signal tools_changed(tools: Array[String])
signal stamina_changed(current: float, maximum: float)
signal paydirt_changed(buckets: int, capacity: int)

## The deposit grid finished generating; listeners can query and deplete it.
signal deposits_generated(grid: DepositGrid)

## The player pressed dig while standing at `world_position`.
signal dig_requested(world_position: Vector2)
## A dig succeeded and filled one bucket of paydirt from `cell`.
signal dug(cell: Vector2i)
## A dig was refused; `reason` is player-facing text.
signal dig_failed(reason: String)

## The player pressed pan while standing at `world_position`.
signal pan_requested(world_position: Vector2)
## A pan finished: `grams` recovered, `fraction` of the bucket's gold kept.
signal panned(grams: float, fraction: float)
## A pan was refused; `reason` is player-facing text.
signal pan_failed(reason: String)

## A minigame took over input (player should stop moving), and gave it back.
signal minigame_started
signal minigame_ended

@warning_ignore_restore("unused_signal")
