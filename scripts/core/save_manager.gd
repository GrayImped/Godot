class_name SaveManager
extends Node

signal save_completed(save_slot: int)
signal load_completed(save_slot: int)
signal save_failed(save_slot: int, error: String)
signal load_failed(save_slot: int, error: String)

const SAVE_DIR := "user://saves/"
const MAX_SAVE_SLOTS := 10
const SAVE_EXTENSION := ".save"

enum SaveType {
	MANUAL,
	AUTO,
	QUICK
}

var current_world_state: Dictionary = {}
var save_metadata: Dictionary = {}


func _ready() -> void:
	var dir := DirAccess.open("user://")
	if not dir.dir_exists("saves"):
		dir.make_dir("saves")


func save_game(slot: int, save_type: SaveType = SaveType.MANUAL) -> void:
	if slot < 1 or slot > MAX_SAVE_SLOTS:
		save_failed.emit(slot, "Invalid save slot")
		return
	
	var save_data := collect_world_state()
	save_data["metadata"] = {
		"timestamp": Time.get_unix_time_from_system(),
		"save_type": save_type,
		"game_version": ProjectSettings.get_setting("application/config/version", "1.0.0"),
		"world_seed": get_tree().get_current_scene().world_seed if get_tree().get_current_scene().has_method("get_world_seed") else 0,
		"player_position": get_player_position(),
		"playtime": get_playtime()
	}
	
	var filename := SAVE_DIR + "slot_" + str(slot) + SAVE_EXTENSION
	var file := FileAccess.open(filename, FileAccess.WRITE)
	
	if not file:
		save_failed.emit(slot, "Failed to create save file: " + filename)
		return
	
	file.store_var(save_data, true)  # Use compression
	file.close()
	
	save_completed.emit(slot)


func load_game(slot: int) -> void:
	if slot < 1 or slot > MAX_SAVE_SLOTS:
		load_failed.emit(slot, "Invalid save slot")
		return
	
	var filename := SAVE_DIR + "slot_" + str(slot) + SAVE_EXTENSION
	
	if not FileAccess.file_exists(filename):
		load_failed.emit(slot, "Save file does not exist: " + filename)
		return
	
	var file := FileAccess.open(filename, FileAccess.READ)
	
	if not file:
		load_failed.emit(slot, "Failed to open save file: " + filename)
		return
	
	var save_data := file.get_var(true)  # Decompress
	file.close()
	
	if not validate_save_data(save_data):
		load_failed.emit(slot, "Invalid or corrupted save data")
		return
	
	if not check_version_compatibility(save_data.metadata.game_version):
		load_failed.emit(slot, "Incompatible save version: " + str(save_data.metadata.game_version))
		return
	
	current_world_state = save_data
	apply_world_state(save_data)
	load_completed.emit(slot)


func collect_world_state() -> Dictionary:
	var world_state := {
		"entities": collect_entity_states(),
		"economy": collect_economy_state(),		"factions": collect_faction_states(),
		"terrain": collect_terrain_state(),			"time": collect_time_state(),
		"player": collect_player_state(),
		"settlements": collect_settlement_states(),
		"production": collect_production_state()
	}
	return world_state


func collect_entity_states() -> Array:
	var entities := []
	var entity_query := get_tree().get_nodes_in_group("savable_entities")
	
	for node in entity_query:
		if node.has_method("get_save_state"):
			entities.append({
				"node_path": node.get_path(),
				"scene_path": node.scene_file_path if "scene_file_path" in node else "",
				"state": node.get_save_state()
			})
	
	return entities


func collect_economy_state() -> Dictionary:
	# Global economy state
	var economy_manager = get_tree().get_first_node_in_group("economy_manager")
	if economy_manager and economy_manager.has_method("get_economy_state"):
		return economy_manager.get_economy_state()
	
	return {
		"market_prices": {},
		"supply_demand": {},
		"trade_routes": []
	}


func collect_faction_states() -> Dictionary:
	var faction_manager = get_tree().get_first_node_in_group("faction_manager")
	if faction_manager and faction_manager.has_method("get_all_faction_states"):
		return faction_manager.get_all_faction_states()
	
	return {}


func collect_terrain_state() -> Dictionary:
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("get_terrain_state"):
		return world.get_terrain_state()
	
	return {
		"modified_chunks": [],
		"building_states": []
	}


func collect_time_state() -> Dictionary:
	return {
		"day": get_tree().get_current_scene().current_day if get_tree().get_current_scene().has("current_day") else 1,
		"hour": get_tree().get_current_scene().current_hour if get_tree().get_current_scene().has("current_hour") else 0
	}


func collect_player_state() -> Dictionary:
	var player = get_tree().get_first_node_in_group("player")
	if player and player.has_method("get_save_state"):
		return player.get_save_state()
	
	return {
		"position": Vector3.ZERO,
		"inventory": [],
		"skills": {},
		"health": {}
	}


func collect_settlement_states() -> Dictionary:
	var settlements := {}
	var settlement_query := get_tree().get_nodes_in_group("settlements")
	
	for settlement in settlement_query:
		if settlement.has_method("get_save_state"):
			settlements[settlement.name] = settlement.get_save_state()
	
	return settlements


func collect_production_state() -> Dictionary:
	var production_states := {}
	var facility_query := get_tree().get_nodes_in_group("production_facilities")
	
	for facility in facility_query:
		if facility.has_method("get_save_state"):
			production_states[facility.name] = facility.get_save_state()
	
	return production_states


func apply_world_state(state: Dictionary) -> void:
	apply_entity_states(state.entities)
	apply_economy_state(state.economy)
	apply_faction_states(state.factions)
	apply_terrain_state(state.terrain)
	apply_time_state(state.time)
	apply_player_state(state.player)
	apply_settlement_states(state.settlements)
	apply_production_state(state.production)


func apply_entity_states(entities: Array) -> void:
	for entity_data in entities:
		var node_path := entity_data.node_path
		var node = get_node_or_null(node_path)
		
		if node and node.has_method("load_state"):
			node.load_state(entity_data.state)


func apply_economy_state(economy: Dictionary) -> void:
	var economy_manager = get_tree().get_first_node_in_group("economy_manager")
	if economy_manager and economy_manager.has_method("set_economy_state"):
		economy_manager.set_economy_state(economy)


func apply_faction_states(factions: Dictionary) -> void:
	var faction_manager = get_tree().get_first_node_in_group("faction_manager")
	if faction_manager and faction_manager.has_method("set_all_faction_states"):
		faction_manager.set_all_faction_states(factions)


func apply_terrain_state(terrain: Dictionary) -> void:
	var world = get_tree().get_first_node_in_group("world")
	if world and world.has_method("set_terrain_state"):
		world.set_terrain_state(terrain)


func apply_time_state(time_state: Dictionary) -> void:
	var scene = get_tree().get_current_scene()
	if "current_day" in scene:
		scene.current_day = time_state.get("day", 1)
	if "current_hour" in scene:
		scene.current_hour = time_state.get("hour", 0)


func apply_player_state(player_state: Dictionary) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player and player.has_method("load_state"):
		player.load_state(player_state)


func apply_settlement_states(settlements: Dictionary) -> void:
	for settlement_name in settlements:
		var settlement = get_tree().get_first_node_in_group("settlements").find_node(settlement_name)
		if settlement and settlement.has_method("load_state"):
			settlement.load_state(settlements[settlement_name])


func apply_production_state(production: Dictionary) -> void:
	var facility_query := get_tree().get_nodes_in_group("production_facilities")
	
	for facility in facility_query:
		if production.has(facility.name) and facility.has_method("load_state"):
			facility.load_state(production[facility.name])


func validate_save_data(save_data: Dictionary) -> bool:
	return save_data.has("entities") and \
		   save_data.has("economy") and \
		   save_data.has("factions") and \
		   save_data.has("terrain") and \
		   save_data.has("time") and \
		   save_data.has("player") and \
		   save_data.has("settlements") and \
		   save_data.has("production") and \
		   save_data.has("metadata")


func check_version_compatibility(save_version: String) -> bool:
	var current_version := ProjectSettings.get_setting("application/config/version", "1.0.0")
	var save_ver_parts := save_version.split(".")
	var curr_ver_parts := current_version.split(".")
	
	# Major version must match for compatibility
	if save_ver_parts.size() >= 1 and curr_ver_parts.size() >= 1:
		if save_ver_parts[0] != curr_ver_parts[0]:
			return false
	
	# Minor version can be older but not newer
	if save_ver_parts.size() >= 2 and curr_ver_parts.size() >= 2:
		if int(save_ver_parts[1]) > int(curr_ver_parts[1]):
			return false
	
	return true


func list_save_slots() -> Array:
	var saves := []
	var dir := DirAccess.open(SAVE_DIR)
	
	if dir:
		dir.list_dir_begin()
		var file_name := dir.get_next()
		
		while file_name != "":
			if file_name.ends_with(SAVE_EXTENSION):
				var slot_id := file_name.trim_prefix("slot_").trim_suffix(SAVE_EXTENSION)
				if slot_id.is_valid_int():
					saves.append(int(slot_id))
			file_name = dir.get_next()
		dir.list_dir_end()
	
	return saves.sort()


func delete_save(slot: int) -> Error:
	if slot < 1 or slot > MAX_SAVE_SLOTS:
		return ERR_INVALID_PARAMETER
	
	var filename := SAVE_DIR + "slot_" + str(slot) + SAVE_EXTENSION
	var dir := DirAccess.open(SAVE_DIR)
	
	if dir and dir.file_exists(filename):
		return dir.remove(filename)
	
	return ERR_FILE_NOT_FOUND


func get_player_position() -> Vector3:
	var player = get_tree().get_first_node_in_group("player")
	return player.global_position if player else Vector3.ZERO


func get_playtime() -> float:
	# Track playtime from OS.get_ticks_msec() or similar
	return 0.0  


func auto_save() -> void:
	# Find first available auto-save slot
	var available_slot := 0
	for slot in range(1, 4):  # Auto-save slots 1-3
		if not FileAccess.file_exists(SAVE_DIR + "slot_" + str(slot) + SAVE_EXTENSION):
			available_slot = slot
			break
	
	if available_slot == 0:
		available_slot = 1  # Overwrite oldest auto-save
	
	save_game(available_slot, SaveType.AUTO)


func quick_save() -> void:
	save_game(9, SaveType.QUICK)  # Dedicated quick save slot


func quick_load() -> void:
	load_game(9)  # Load from quick save slot