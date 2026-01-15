class_name VersionControl
extends Node

signal version_conflict_detected(resource_path: String, resource_version: String, expected_version: String)
signal version_check_completed(warnings: Array)

const VERSION_CONFIG_PATH := "res://data/version_config.json"
const CURRENT_GAME_VERSION := "1.0.0"

var version_config: Dictionary = {}
var compatibility_rules: Dictionary = {}


func _ready() -> void:
	load_version_config()


func load_version_config() -> void:
	if FileAccess.file_exists(VERSION_CONFIG_PATH):
		var file := FileAccess.open(VERSION_CONFIG_PATH, FileAccess.READ)
		var json_text := file.get_as_text()
		file.close()
		
		var json := JSON.new()
		var parse_result := json.parse(json_text)
		
		if parse_result == OK:
			version_config = json.data
			compatibility_rules = version_config.get("compatibility_rules", {})
		else:
			push_warning("Failed to parse version config: " + json.get_error_message())
			version_config = create_default_config()
	else:
		version_config = create_default_config()
		save_version_config()


func create_default_config() -> Dictionary:
	return {
		"game_version": CURRENT_GAME_VERSION,
		"minimum_compatible_version": "1.0.0",
		"compatibility_rules": {
			"major_version_must_match": true,
			"allow_newer_minor": false,
			"allow_older_minor": true,
			"max_minor_version_gap": 2
		},
		"resource_types": {
			"items": {"current_version": "1.0.0", "migration_script": ""},
			"npcs": {"current_version": "1.0.0", "migration_script": ""},
			"recipes": {"current_version": "1.0.0", "migration_script": ""},
			"buildings": {"current_version": "1.0.0", "migration_script": ""},
			"factions": {"current_version": "1.0.0", "migration_script": ""}
		}
	}


func save_version_config() -> void:
	var json_text := JSON.stringify(version_config, "\t")
	var file := FileAccess.open(VERSION_CONFIG_PATH, FileAccess.WRITE)
	file.store_string(json_text)
	file.close()


func validate_resource(resource_data: Dictionary, resource_type: String) -> bool:
	if not resource_data.has("version"):
		version_conflict_detected.emit("", "unknown", version_config.resource_types[resource_type].current_version)
		return false
	
	var resource_version := resource_data.version
	var expected_version := version_config.resource_types.get(resource_type, {}).get("current_version", "1.0.0")
	
	return check_version_compatibility(resource_version, expected_version)


func check_version_compatibility(resource_version: String, expected_version: String) -> bool:
	var resource_parts := resource_version.split(".")
	var expected_parts := expected_version.split(".")
	
	if resource_parts.size() < 3 or expected_parts.size() < 3:
		return false
	
	var r_major := int(resource_parts[0])
	var r_minor := int(resource_parts[1])
	var r_patch := int(resource_parts[2])
	
	var e_major := int(expected_parts[0])
	var e_minor := int(expected_parts[1])
	var e_patch := int(expected_parts[2])
	
	# Major version must match if rule is enabled
	if compatibility_rules.get("major_version_must_match", true):
		if r_major != e_major:
			return false
	
	# Check minor version compatibility
	if r_minor > e_minor:
		if not compatibility_rules.get("allow_newer_minor", false):
			return false
	elif r_minor < e_minor:
		if not compatibility_rules.get("allow_older_minor", true):
			return false
		
		var max_gap := compatibility_rules.get("max_minor_version_gap", 2)
		if e_minor - r_minor > max_gap:
			return false
	
	return true


func get_resource_version(resource_type: String) -> String:
	return version_config.resource_types.get(resource_type, {}).get("current_version", "1.0.0")


func update_resource_version(resource_type: String, new_version: String) -> void:
	if not version_config.resource_types.has(resource_type):
		version_config.resource_types[resource_type] = {}
	
	version_config.resource_types[resource_type].current_version = new_version
	save_version_config()


func check_mod_compatibility(mod_data: Dictionary) -> Dictionary:
	var warnings := []
	var errors := []
	
	if not mod_data.has("mod_version") or not mod_data.has("compatible_game_version"):
		errors.append("Missing required version fields in mod manifest")
		return {"warnings": warnings, "errors": errors, "compatible": false}
	
	var mod_version := mod_data.mod_version
	var compatible_version := mod_data.compatible_game_version
	
	if not check_version_compatibility(compatible_version, CURRENT_GAME_VERSION):
		errors.append("Mod version " + mod_version + " is not compatible with game version " + CURRENT_GAME_VERSION)
		return {"warnings": warnings, "errors": errors, "compatible": false}
	
	if mod_data.has("resources"):
		for resource_type in mod_data.resources:
			var resources := mod_data.resources[resource_type]
			for resource in resources:
				if not validate_resource(resource, resource_type):
					warnings.append("Resource " + resource.get("id", "unknown") + " has version mismatch")
	
	version_check_completed.emit(warnings)
	return {"warnings": warnings, "errors": errors, "compatible": errors.is_empty()}


func generate_resource_manifest() -> Dictionary:
	var manifest := {
		"game_version": CURRENT_GAME_VERSION,
		"generated_at": Time.get_datetime_string_from_system(),
		"resources": {}
	}
	
	var resource_types := ["items", "npcs", "recipes", "buildings", "factions"]
	
	for resource_type in resource_types:
		manifest.resources[resource_type] = scan_resource_versions(resource_type)
	
	return manifest


func scan_resource_versions(resource_type: String) -> Array:
	var versions := []
	var dir_path := "res://data/" + resource_type + "/"
	
	if not DirAccess.dir_exists_absolute(dir_path):
		return versions
	
	var dir := DirAccess.open(dir_path)
	if not dir:
		return versions
	
	dir.list_dir_begin()
	var file_name := dir.get_next()
	
	while file_name != "":
		if file_name.ends_with(".json") or file_name.ends_with(".tres") or file_name.ends_with(".res"):
			var file_path := dir_path + file_name
			var version := extract_resource_version(file_path)
			
			versions.append({
				"file": file_name,
				"version": version,
				"path": file_path
			})
		
		file_name = dir.get_next()
	
	dir.list_dir_end()
	return versions


func extract_resource_version(file_path: String) -> String:
	if file_path.ends_with(".json"):
		if FileAccess.file_exists(file_path):
			var file := FileAccess.open(file_path, FileAccess.READ)
			var content := file.get_as_text()
			file.close()
			
			var json := JSON.new()
			if json.parse(content) == OK:
				return json.data.get("version", "1.0.0")
	elif file_path.ends_with(".tres") or file_path.ends_with(".res"):
		var res := ResourceLoader.load(file_path)
		if res and res.has_method("get_version"):
			return res.get_version()
	
	return "1.0.0"