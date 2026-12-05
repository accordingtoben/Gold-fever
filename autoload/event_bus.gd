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

@warning_ignore_restore("unused_signal")
