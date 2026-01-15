class_name DataManager
extends Node

signal resource_loaded(resource_type: String, resource_id: String, resource_data: Dictionary)
signal resource_unloaded(resource_type: String, resource_id: String)
signal data_validation_failed(resource_type: String, resource_id: String, errors: Array)

var version_control: VersionControl

var item_definitions := {}
var npc_definitions := {}
var recipe_definitions := {}
var building_definitions := {}
var faction_definitions := {}
var quest_definitions := {}

var loaded_resources := {}  # Track all loaded resources for quick access
var resource_paths := {}    # Map resource IDs to file paths


func _ready() -> void:
	version_control = get_node_or_null("/root/VersionControl")
	if not version_control:
		version_control = VersionControl.new()
		get_tree().root.call_deferred("add_child", version_control)
	
	load_all_resources()


func load_all_resources() -> void:
	load_resources_by_type("items", "res://data/items/", item_definitions)
	load_resources_by_type("npcs", "res://data/npcs/", npc_definitions)
	load_resources_by_type("recipes", "res://data/recipes/", recipe_definitions)
	load_resources_by_type("buildings", "res://data/buildings/", building_definitions)
	load_resources_by_type("factions", "res://data/factions/", faction_definitions)
	load_resources_by_type("quests", "res://data/quests/", quest_definitions)


func load_resources_by_type(resource_type: String, directory: String, definitions: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(directory):
		push_warning("Directory does not exist: " + directory)
		return
	
	var dir := DirAccess.open(directory)
	if not dir:
		push_warning("Failed to open directory: " + directory)
		return
	
	dir.list_dir_begin()
	var file_name := dir.get_next()
	
	while file_name != "":
		if file_name.ends_with(".json") or file_name.ends_with(".tres") or file_name.ends_with(".res"):
			var file_path := directory + file_name
			var resource_id := file_name.trim_suffix(".json").trim_suffix(".tres").trim_suffix(".res")
			
			var resource_data := load_resource_file(file_path, resource_type)
			
			if resource_data:
				var validation_result := validate_resource(resource_data, resource_type)
				
				if validation_result.is_empty():
					definitions[resource_id] = resource_data
					loaded_resources[resource_type + ":" + resource_id] = resource_data
					resource_paths[resource_type + ":" + resource_id] = file_path
					resource_loaded.emit(resource_type, resource_id, resource_data)
				else:
					data_validation_failed.emit(resource_type, resource_id, validation_result)
					push_warning("Validation failed for " + resource_type + "/" + resource_id + ": " + str(validation_result))
			
		file_name = dir.get_next()
	
	dir.list_dir_end()


func load_resource_file(file_path: String, resource_type: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	
	if file_path.ends_with(".json"):
		return load_json_resource(file_path)
	elif file_path.ends_with(".tres") or file_path.ends_with(".res"):
		return load_godot_resource(file_path)
	
	return {}


func load_json_resource(file_path: String) -> Dictionary:
	var file := FileAccess.open(file_path, FileAccess.READ)
	var content := file.get_as_text()
	file.close()
	
	var json := JSON.new()
	var parse_result := json.parse(content)
	
	if parse_result == OK:
		return json.data
	else:
		push_warning("Failed to parse JSON: " + json.get_error_message())
		return {}


func load_godot_resource(file_path: String) -> Dictionary:
	var res := ResourceLoader.load(file_path)
	if res and res.has_method("to_dict"):
		return res.to_dict()
	return {}


func validate_resource(resource_data: Dictionary, resource_type: String) -> Array:
	var errors := []
	var required_fields := get_required_fields_for_type(resource_type)
	
	# Check for version
	if not resource_data.has("version"):
		errors.append("Missing 'version' field")
	else:
		version_control.validate_resource(resource_data, resource_type)
	
	# Check required fields
	for field in required_fields:
		if not resource_data.has(field):
			errors.append("Missing required field: " + field)
	
	# Type-specific validation
	match resource_type:
		"items":
			errors.append_array(validate_item_data(resource_data))
		"npcs":
			errors.append_array(validate_npc_data(resource_data))
		"recipes":
			errors.append_array(validate_recipe_data(resource_data))
		"buildings":
			errors.append_array(validate_building_data(resource_data))
		"factions":
			errors.append_array(validate_faction_data(resource_data))
		"quests":
			errors.append_array(validate_quest_data(resource_data))
	
	return errors


func get_required_fields_for_type(resource_type: String) -> Array:
	match resource_type:
		"items":
			return ["id", "name", "type", "weight", "value"]
		"npcs":
			return ["id", "name", "race", "stats"]
		"recipes":
			return ["id", "name", "ingredients", "results", "crafting_time"]
		"buildings":
			return ["id", "name", "building_type", "cost", "size"]
		"factions":
			return ["id", "name", "relations"]
		"quests":
			return ["id", "name", "objectives"]
		_:
			return []


func validate_item_data(item_data: Dictionary) -> Array:
	var errors := []
	
	if item_data.has("weight"):
		var weight = item_data.weight
		if typeof(weight) != TYPE_FLOAT and typeof(weight) != TYPE_INT:
			errors.append("Weight must be a number")
	
	if item_data.has("durability"):
		var durability = item_data.durability
		if typeof(durability) != TYPE_INT or durability < 0:
			errors.append("Durability must be a non-negative integer")
	
	if item_data.has("quality"):
		var quality = item_data.quality
		if typeof(quality) != TYPE_INT or quality < 0 or quality > 100:
			errors.append("Quality must be an integer between 0 and 100")
	
	return errors


func validate_npc_data(npc_data: Dictionary) -> Array:
	var errors := []
	
	if npc_data.has("stats"):
		var stats = npc_data.stats
		if typeof(stats) != TYPE_DICTIONARY:
			errors.append("Stats must be a dictionary")
		else:
			for stat_name in stats:
				var stat_value = stats[stat_name]
				if typeof(stat_value) != TYPE_INT:
					errors.append("Stat '" + stat_name + "' must be an integer")
				elif stat_value < 0 or stat_value > 100:
					errors.append("Stat '" + stat_name + "' must be between 0 and 100")
	
	return errors


func validate_recipe_data(recipe_data: Dictionary) -> Array:
	var errors := []
	
	if recipe_data.has("ingredients"):
		var ingredients = recipe_data.ingredients
		if typeof(ingredients) != TYPE_ARRAY:
			errors.append("Ingredients must be an array")
		else:
			for ingredient in ingredients:
				if typeof(ingredient) != TYPE_DICTIONARY or not ingredient.has("item_id") or not ingredient.has("quantity"):
					errors.append("Each ingredient must have 'item_id' and 'quantity'")
	
	return errors


func validate_building_data(building_data: Dictionary) -> Array:
	var errors := []
	
	if building_data.has("size"):
		var size = building_data.size
		if typeof(size) != TYPE_ARRAY or size.size() != 2:
			errors.append("Size must be an array of two integers [width, height]")
		else:
			if typeof(size[0]) != TYPE_INT or typeof(size[1]) != TYPE_INT:
				errors.append("Size values must be integers")
	
	return errors


func validate_faction_data(faction_data: Dictionary) -> Array:
	var errors := []
	
	if faction_data.has("relations"):
		var relations = faction_data.relations
		if typeof(relations) != TYPE_DICTIONARY:
			errors.append("Relations must be a dictionary")
	
	return errors


func validate_quest_data(quest_data: Dictionary) -> Array:
	return []  # Basic validation for now


func get_resource(resource_type: String, resource_id: String) -> Dictionary:
	var key := resource_type + ":" + resource_id
	return loaded_resources.get(key, {})


func get_item_definition(item_id: String) -> Dictionary:
	return item_definitions.get(item_id, {})


func get_npc_definition(npc_id: String) -> Dictionary:
	return npc_definitions.get(npc_id, {})


func get_recipe_definition(recipe_id: String) -> Dictionary:
	return recipe_definitions.get(recipe_id, {})


func get_building_definition(building_id: String) -> Dictionary:
	return building_definitions.get(building_id, {})


func get_faction_definition(faction_id: String) -> Dictionary:
	return faction_definitions.get(faction_id, {})


func get_quest_definition(quest_id: String) -> Dictionary:
	return quest_definitions.get(quest_id, {})


func get_all_items_by_type(item_type: String) -> Array:
	var items := []
	
	for item_id in item_definitions:
		var item = item_definitions[item_id]
		if item.get("type") == item_type:
			items.append(item)
	
	return items


func get_all_items_by_category(category: String) -> Array:
	var items := []
	
	for item_id in item_definitions:
		var item = item_definitions[item_id]
		if item.get("category") == category:
			items.append(item)
	
	return items


func search_items(query: String) -> Array:
	var results := []
	query = query.to_lower()
	
	for item_id in item_definitions:
		var item = item_definitions[item_id]
		var name = item.get("name", "").to_lower()
		var description = item.get("description", "").to_lower()
		
		if name.contains(query) or description.contains(query):
			results.append(item)
	
	return results


func get_item_weight(item_id: String) -> float:
	var item = get_item_definition(item_id)
	return item.get("weight", 0.0)


func get_item_value(item_id: String) -> int:
	var item = get_item_definition(item_id)
	return item.get("value", 0)


func reload_resource(resource_type: String, resource_id: String) -> void:
	var key := resource_type + ":" + resource_id
	var file_path := resource_paths.get(key, "")
	
	if file_path.is_empty():
		push_warning("Resource path not found: " + key)
		return
	
	var resource_data := load_resource_file(file_path, resource_type)
	
	if resource_data:
		match resource_type:
			"items":
				item_definitions[resource_id] = resource_data
			"npcs":
				npc_definitions[resource_id] = resource_data
			"recipes":
				recipe_definitions[resource_id] = resource_data
			"buildings":
				building_definitions[resource_id] = resource_data
			"factions":
				faction_definitions[resource_id] = resource_data
			"quests":
				quest_definitions[resource_id] = resource_data
		
		loaded_resources[key] = resource_data
		resource_loaded.emit(resource_type, resource_id, resource_data)


func get_resource_stats() -> Dictionary:
	return {
		"total_items": item_definitions.size(),
		"total_npcs": npc_definitions.size(),
		"total_recipes": recipe_definitions.size(),
		"total_buildings": building_definitions.size(),
		"total_factions": faction_definitions.size(),
		"total_quests": quest_definitions.size()
	}


func export_resource_manifest() -> Dictionary:
	var manifest := {
		"game_version": ProjectSettings.get_setting("application/config/version", "1.0.0"),
		"exported_at": Time.get_datetime_string_from_system(),
		"resources": {
			"items": item_definitions.keys(),
			"npcs": npc_definitions.keys(),
			"recipes": recipe_definitions.keys(),
			"buildings": building_definitions.keys(),
			"factions": faction_definitions.keys(),
			"quests": quest_definitions.keys()
		}
	}
	
	return manifest