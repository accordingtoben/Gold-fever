extends Node
## TownTier autoload.
## Tracks which town tier the player has reached and gates shop items.
## Tier data lives in res://data/tiers.json (no balance numbers in code).
##
## A tier unlocks automatically once ALL THREE gates are met:
##   1. lifetime_gold_sold >= requirement
##   2. town_fund          >= requirement
##   3. the tier's milestone has been completed
##
## Do NOT give this script a class_name (it would clash with the autoload name).

signal tier_changed(new_tier: int, tier_name: String)
signal progress_changed()
signal milestone_completed(milestone_id: String)

const TIERS_PATH := "res://data/tiers.json"

var tiers: Array = []
## Milestone settings by id (description, thresholds), from tiers.json.
var milestones: Dictionary = {}
var current_tier: int = 1
var lifetime_gold_sold: int = 0
var town_fund: int = 0
var completed_milestones: Array[String] = []


func _ready() -> void:
	_load_tiers()
	add_to_group("saveable") # SaveGame saves and loads it with everything else


## Back to a fresh Tent Camp (GameState.new_game calls this).
func new_game() -> void:
	current_tier = 1
	lifetime_gold_sold = 0
	town_fund = 0
	completed_milestones.clear()
	progress_changed.emit()


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------

func _load_tiers() -> void:
	if not FileAccess.file_exists(TIERS_PATH):
		push_error("TownTier: missing %s" % TIERS_PATH)
		return
	var file := FileAccess.open(TIERS_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("tiers"):
		push_error("TownTier: %s is not valid tier data" % TIERS_PATH)
		return
	tiers = parsed["tiers"]
	milestones = parsed.get("milestones", {})


# ---------------------------------------------------------------------------
# Queries (use these from the shop, HUD, etc.)
# ---------------------------------------------------------------------------

func get_tier_data(tier: int) -> Dictionary:
	for t in tiers:
		if int(t["id"]) == tier:
			return t
	return {}


func get_max_tier() -> int:
	return tiers.size()


func get_tier_name() -> String:
	return String(get_tier_data(current_tier).get("name", "Unknown"))


func get_price_multiplier() -> float:
	return float(get_tier_data(current_tier).get("price_multiplier", 1.0))


## Store price for an item, scaled by the current tier's price multiplier.
func get_price(base_price: int) -> int:
	return maxi(1, roundi(base_price * get_price_multiplier()))


## True if an item that needs `required_tier` can be sold in the store now.
func is_tier_unlocked(required_tier: int) -> bool:
	return current_tier >= required_tier


## All tool ids the player has unlocked so far (current tier and below).
func get_unlocked_tool_ids() -> Array[String]:
	var ids: Array[String] = []
	for t in tiers:
		if int(t["id"]) <= current_tier:
			for tool_id in t["unlocks"]["tools"]:
				ids.append(String(tool_id))
	return ids


## Settings for a milestone from tiers.json ({} if unknown).
func get_milestone(milestone_id: String) -> Dictionary:
	return milestones.get(milestone_id, {})


func is_milestone_done(milestone_id: String) -> bool:
	return milestone_id in completed_milestones


func has_feature(feature_id: String) -> bool:
	for t in tiers:
		if int(t["id"]) <= current_tier:
			if feature_id in t["unlocks"]["features"]:
				return true
	return false


## Progress toward the NEXT tier. Empty dictionary if already at max tier.
## Handy for a progress bar: each gate has have / need / met.
func get_progress() -> Dictionary:
	var next_data := get_tier_data(current_tier + 1)
	if next_data.is_empty():
		return {}
	var req: Dictionary = next_data["requirements"]
	var need_gold := int(req["lifetime_gold_sold"])
	var need_fund := int(req["town_fund"])
	var need_milestone: Variant = req["milestone"]
	var milestone_met := need_milestone == null or String(need_milestone) in completed_milestones
	return {
		"next_tier": current_tier + 1,
		"next_name": String(next_data["name"]),
		"fund_project": next_data["fund_project"],
		"gold": {"have": lifetime_gold_sold, "need": need_gold, "met": lifetime_gold_sold >= need_gold},
		"fund": {"have": town_fund, "need": need_fund, "met": town_fund >= need_fund},
		"milestone": {"id": need_milestone, "met": milestone_met},
	}


# ---------------------------------------------------------------------------
# Progress inputs (call these from gameplay code)
# ---------------------------------------------------------------------------

## Call from the assay office whenever the player sells gold. `value` is the money earned.
func register_sale(value: int) -> void:
	if value <= 0:
		return
	lifetime_gold_sold += value
	_after_progress_change()


## Call AFTER the shop/UI has already deducted `amount` from the player's money.
## TownTier only records the contribution; it never touches the player's wallet.
func add_to_fund(amount: int) -> void:
	if amount <= 0:
		return
	town_fund += amount
	_notify_event_bus("town_fund_changed", [town_fund])
	_after_progress_change()


## Call from gameplay when a milestone happens, e.g. complete_milestone("show_color").
func complete_milestone(milestone_id: String) -> void:
	if milestone_id in completed_milestones:
		return
	completed_milestones.append(milestone_id)
	milestone_completed.emit(milestone_id)
	_notify_event_bus("milestone_completed", [milestone_id])
	_after_progress_change()


# ---------------------------------------------------------------------------
# Advancing
# ---------------------------------------------------------------------------

## Debug only (F9/F10 in the HUD): jump straight to a tier, ignoring the
## gates. The store restocks and reprices the next time it opens.
func debug_set_tier(tier: int) -> void:
	tier = clampi(tier, 1, get_max_tier())
	if tier == current_tier:
		EventBus.message.emit("Town tier is already %d (%s)." % [tier, get_tier_name()])
		return
	current_tier = tier
	tier_changed.emit(current_tier, get_tier_name())
	_notify_event_bus("tier_changed", [current_tier, get_tier_name()])
	progress_changed.emit()
	EventBus.message.emit("Debug: town tier set to %d (%s)." % [current_tier, get_tier_name()])


func _after_progress_change() -> void:
	_check_advance()
	progress_changed.emit()


func _check_advance() -> void:
	# Loop in case one big sale clears more than one tier at once.
	while _can_advance():
		current_tier += 1
		var tier_name := get_tier_name()
		tier_changed.emit(current_tier, tier_name)
		_notify_event_bus("tier_changed", [current_tier, tier_name])


func _can_advance() -> bool:
	var p := get_progress()
	if p.is_empty():
		return false
	return p["gold"]["met"] and p["fund"]["met"] and p["milestone"]["met"]


## Forwards to the EventBus autoload if it declares a matching signal,
## so this script still works before EventBus is updated.
func _notify_event_bus(signal_name: StringName, args: Array) -> void:
	var bus := get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(signal_name):
		bus.callv("emit_signal", [signal_name] + args)


# ---------------------------------------------------------------------------
# Save / load (SaveGame calls save_key/save_state/load_state on the
# "saveable" group; they wrap the two functions below)
# ---------------------------------------------------------------------------

func save_key() -> String:
	return "town_tier"


func save_state() -> Dictionary:
	return get_save_data()


func load_state(data: Dictionary) -> void:
	load_save_data(data)


func get_save_data() -> Dictionary:
	return {
		"current_tier": current_tier,
		"lifetime_gold_sold": lifetime_gold_sold,
		"town_fund": town_fund,
		"completed_milestones": completed_milestones.duplicate(), # a copy, so a reset can't wipe the save
	}


func load_save_data(data: Dictionary) -> void:
	current_tier = int(data.get("current_tier", 1))
	lifetime_gold_sold = int(data.get("lifetime_gold_sold", 0))
	town_fund = int(data.get("town_fund", 0))
	completed_milestones.clear()
	for id in data.get("completed_milestones", []):
		completed_milestones.append(String(id))
	progress_changed.emit()
