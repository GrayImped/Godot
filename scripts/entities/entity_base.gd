class_name EntityBase
extends Node3D

signal entity_destroyed(entity: EntityBase)
signal health_changed(current_health: int, max_health: int)
signal state_saved(state_data: Dictionary)
signal state_loaded(state_data: Dictionary)

@export var entity_id: String = ""
@export var entity_name: String = "Unnamed Entity"
@export var faction_id: String = "neutral"
@export var entity_version: String = "1.0.0"

@export_group("Health")
@export var max_health: int = 100
@export var current_health: int = 100
@export var health_regeneration: float = 0.0
@export var is_invulnerable: bool = false

@export_group("Flags")
@export var savable: bool = true
@export var interactable: bool = false
@export var damageable: bool = true
@export var physics_enabled: bool = true

# Kenshi-style limb damage system
var limb_damage := {
	"head": 0,
	"torso": 0,
	"left_arm": 0,
	"right_arm": 0,
	"left_leg": 0,
	"right_leg": 0
}

var status_effects := []  # Active buffs/debuffs
var current_lod: int = 0  # Current LOD level from SimulationManager

var state_data := {}  # General state data for saving/loading


func _ready() -> void:
	add_to_group("savable_entities")
	add_to_group("lod_entities")
	add_to_group("entities")
	
	# Initialize entity
	initialize_entity()


func _process(delta: float) -> void:
	if current_lod == 0:  # Only update in full simulation
		update_entity(delta)
		update_health_regeneration(delta)
		update_status_effects(delta)


func initialize_entity() -> void:
	# Override in subclasses for specific initialization
	pass


func update_entity(delta: float) -> void:
	# Override in subclasses for per-frame updates
	pass


# ============= HEALTH & DAMAGE SYSTEM =============

func take_damage(amount: int, damage_type: String = "physical", hit_location: String = "torso") -> void:
	if is_invulnerable or not damageable:
		return
	
	# Apply limb damage
	if limb_damage.has(hit_location):
		limb_damage[hit_location] = min(limb_damage[hit_location] + amount, 100)
	
	# Apply health damage
	var actual_damage := calculate_damage_after_resistances(amount, damage_type)
	current_health = max(0, current_health - actual_damage)
	
	on_health_changed()
	
	if current_health <= 0:
		on_death()


func calculate_damage_after_resistances(damage: int, damage_type: String) -> int:
	var resistance := get_damage_resistance(damage_type)
	var reduction := damage * (resistance / 100.0)
	return max(1, damage - int(reduction))


func get_damage_resistance(damage_type: String) -> int:
	# Override in subclasses for type-specific resistances
	return 0


func heal(amount: int) -> void:
	current_health = min(max_health, current_health + amount)
	on_health_changed()


func heal_limb(limb: String, amount: int) -> void:
	if limb_damage.has(limb):
		limb_damage[limb] = max(0, limb_damage[limb] - amount)


func update_health_regeneration(delta: float) -> void:
	if health_regeneration > 0 and current_health < max_health:
		heal(int(health_regeneration * delta))


func get_limb_health(limb: String) -> int:
	return limb_damage.get(limb, 0)


func get_total_affliction_level() -> int:
	var total := 0
	for limb in limb_damage.values():
		total += limb
	return total


func is_conscious() -> bool:
	# Check if entity can act (not KO'd from head damage, leg damage, etc)
	if current_health <= 0:
		return false
	
	if limb_damage["head"] >= 80:
		return false
	
	if limb_damage["left_leg"] >= 80 and limb_damage["right_leg"] >= 80:
		return false  # Can't stand
	
	return true


func on_health_changed() -> void:
	health_changed.emit(current_health, max_health)


func on_death() -> void:
	entity_destroyed.emit(self)
	queue_free()


# ============= STATUS EFFECTS =============

func add_status_effect(effect_id: String, duration: float, magnitude: float) -> void:
	var effect := {
		"id": effect_id,
		"duration": duration,
		"time_remaining": duration,
		"magnitude": magnitude
	}
	
	status_effects.append(effect)
	on_status_effect_added(effect_id)


func remove_status_effect(effect_id: String) -> void:
	for i in range(status_effects.size() - 1, -1, -1):
		if status_effects[i].id == effect_id:
			status_effects.remove_at(i)
			on_status_effect_removed(effect_id)


func update_status_effects(delta: float) -> void:
	for i in range(status_effects.size() - 1, -1, -1):
		var effect = status_effects[i]
		effect.time_remaining -= delta
		
		if effect.time_remaining <= 0:
			var effect_id = effect.id
			status_effects.remove_at(i)
			on_status_effect_removed(effect_id)


func has_status_effect(effect_id: String) -> bool:
	for effect in status_effects:
		if effect.id == effect_id:
			return true
	return false


func get_status_effect_magnitude(effect_id: String) -> float:
	for effect in status_effects:
		if effect.id == effect_id:
			return effect.magnitude
	return 0.0


func on_status_effect_added(effect_id: String) -> void:
	# Override in subclasses
	pass


func on_status_effect_removed(effect_id: String) -> void:
	# Override in subclasses
	pass


# ============= LOD & SIMULATION =============

func on_lod_changed(old_lod: int, new_lod: int) -> void:
	current_lod = new_lod
	
	match new_lod:
		0:  # FULL
			enable_full_simulation()
		1:  # MEDIUM
			enable_medium_simulation()
		2:  # ABSTRACT
			enable_abstract_simulation()
		3:  # FROZEN
			disable_simulation()


func enable_full_simulation() -> void:
	physics_enabled = true
	process_mode = Node.PROCESS_MODE_INHERIT
	
	if has_node("AnimationPlayer"):
		$AnimationPlayer.playback_active = true


func enable_medium_simulation() -> void:
	physics_enabled = true
	process_mode = Node.PROCESS_MODE_INHERIT
	
	if has_node("AnimationPlayer"):
		$AnimationPlayer.playback_active = false


func enable_abstract_simulation() -> void:
	physics_enabled = false
	process_mode = Node.PROCESS_MODE_DISABLED
	
	if has_node("AnimationPlayer"):
		$AnimationPlayer.playback_active = false


disable_simulation() -> void:
	physics_enabled = false
	process_mode = Node.PROCESS_MODE_DISABLED
	
	if has_node("AnimationPlayer"):
		$AnimationPlayer.playback_active = false


func set_physics_enabled(enabled: bool) -> void:
	physics_enabled = enabled
	
	if has_node("CollisionShape3D"):
		$CollisionShape3D.disabled = not enabled


func set_ai_enabled(enabled: bool) -> void:
	# Override in subclasses if entity has AI
	pass


func simulation_update(delta: float) -> void:
	# Called by SimulationManager for entities in full LOD
	if current_lod == 0:
		update_entity(delta)


func get_lod_state() -> Dictionary:
	return {
		"current_lod": current_lod,
		"physics_enabled": physics_enabled,
		"position": global_transform.origin if self is Node3D else Vector3.ZERO
	}


func get_abstract_state_data() -> Dictionary:
	return {
		"health": current_health,
		"faction": faction_id,
		"activity": "idle"
	}


# ============= INTERACTION =============

func can_interact() -> bool:
	return interactable and is_conscious()


func on_interact(interactor: Node) -> void:
	# Override in subclasses for interaction logic
	print(entity_name + " was interacted with by " + interactor.name)


# ============= INVENTORY =============

var inventory := []  # Array of item dictionaries


func add_item(item_data: Dictionary) -> void:
	inventory.append(item_data)
	on_item_added(item_data)


func remove_item(item_id: String, quantity: int = 1) -> bool:
	var remaining := quantity
	
	for i in range(inventory.size() - 1, -1, -1):
		if inventory[i].get("id") == item_id:
			var item_quantity := inventory[i].get("quantity", 1)
			
			if item_quantity <= remaining:
				remaining -= item_quantity
				var removed_item = inventory[i]
				inventory.remove_at(i)
				on_item_removed(removed_item)
				
				if remaining == 0:
					return true
			else:
				inventory[i].quantity = item_quantity - remaining
				return true
	
	return false


func has_item(item_id: String, quantity: int = 1) -> bool:
	var count := 0
	
	for item in inventory:
		if item.get("id") == item_id:
			count += item.get("quantity", 1)
			if count >= quantity:
				return true
	
	return false


func get_item_count(item_id: String) -> int:
	var count := 0
	
	for item in inventory:
		if item.get("id") == item_id:
			count += item.get("quantity", 1)
	
	return count


func clear_inventory() -> void:
	inventory.clear()


func get_inventory_weight() -> float:
	var total_weight := 0.0
	var data_manager = get_node_or_null("/root/DataManager")
	
	if data_manager:
		for item in inventory:
			var item_weight := data_manager.get_item_weight(item.get("id", ""))
			total_weight += item_weight * item.get("quantity", 1)
	
	return total_weight


func on_item_added(item_data: Dictionary) -> void:
	# Override in subclasses
	pass


func on_item_removed(item_data: Dictionary) -> void:
	# Override in subclasses
	pass


# ============= SKILLS & STATS (Kenshi-style) =============

var skills := {}  # Dictionary of skill_name: {level: int, xp: float}


func get_skill_level(skill_name: String) -> int:
	if not skills.has(skill_name):
		skills[skill_name] = {"level": 1, "xp": 0.0}
	
	return skills[skill_name].level


func get_skill_xp(skill_name: String) -> float:
	if not skills.has(skill_name):
		skills[skill_name] = {"level": 1, "xp": 0.0}
	
	return skills[skill_name].xp


func add_skill_xp(skill_name: String, amount: float) -> void:
	if not skills.has(skill_name):
		skills[skill_name] = {"level": 1, "xp": 0.0}
	
	skills[skill_name].xp += amount
	
	# Check for level up
	while skills[skill_name].xp >= get_xp_for_level(skills[skill_name].level + 1):
		skills[skill_name].level += 1
		on_skill_leveled_up(skill_name, skills[skill_name].level)


func get_xp_for_level(level: int) -> float:
	# XP curve: 100 * level^1.5
	return 100 * pow(level, 1.5)


func on_skill_leveled_up(skill_name: String, new_level: int) -> void:
	# Override in subclasses
	pass


func get_skill_modifier(skill_name: String) -> float:
	var level := get_skill_level(skill_name)
	return level * 0.02  # 2% bonus per level


func get_effective_stat(base_value: float, skill_name: String) -> float:
	var modifier := get_skill_modifier(skill_name)
	return base_value * (1.0 + modifier)


# ============= SAVING & LOADING =============

func get_save_state() -> Dictionary:
	var state := {
		"entity_id": entity_id,
		"entity_name": entity_name,
		"version": entity_version,
		"faction_id": faction_id,
		"health": current_health,
		"max_health": max_health,
		"limb_damage": limb_damage,
		"inventory": inventory,
		"skills": skills,
		"status_effects": status_effects,
		"position": global_transform.origin,
		"rotation": global_transform.basis.get_euler(),
		"savable": savable,
		"interactable": interactable,
		"damageable": damageable,
		"entity_type": get_entity_type_name()
	}
	
	# Add subclass-specific state
	var custom_state := get_custom_save_state()
	for key in custom_state:
		state[key] = custom_state[key]
	
	state_saved.emit(state)
	return state


func get_custom_save_state() -> Dictionary:
	# Override in subclasses to add custom save data
	return {}


func load_state(state_data: Dictionary) -> void:
	# Basic entity data
	entity_id = state_data.get("entity_id", entity_id)
	entity_name = state_data.get("entity_name", entity_name)
	entity_version = state_data.get("version", entity_version)
	faction_id = state_data.get("faction_id", faction_id)
	current_health = state_data.get("health", current_health)
	max_health = state_data.get("max_health", max_health)
	limb_damage = state_data.get("limb_damage", limb_damage)
	inventory = state_data.get("inventory", inventory)
	skills = state_data.get("skills", skills)
	status_effects = state_data.get("status_effects", status_effects)
	
	# Restore flags
	savable = state_data.get("savable", savable)
	interactable = state_data.get("interactable", interactable)
	damageable = state_data.get("damageable", damageable)
	
	# Restore position
	if state_data.has("position"):
		global_transform.origin = state_data.position
	if state_data.has("rotation"):
		var rotation := state_data.rotation
		global_transform.basis = Basis.from_euler(rotation)
	
	# Load subclass-specific state
	load_custom_state(state_data)
	
	state_loaded.emit(state_data)


func load_custom_state(state_data: Dictionary) -> void:
	# Override in subclasses to load custom data
	pass


func get_entity_type_name() -> String:
	# Override in subclasses
	return "entity_base"


# ============= UTILITY =============

func get_distance_to(target: Node) -> float:
	if target is Node3D:
		return global_transform.origin.distance_to(target.global_transform.origin)
	return INF


func is_in_bubble(bubble_center: Vector3, radius: float) -> bool:
	return global_transform.origin.distance_to(bubble_center) <= radius


func can_see(target: Node) -> bool:
	# Basic visibility check - override in subclasses for line of sight
	var distance := get_distance_to(target)
	return distance < 50.0  # 50 units visibility range


func get_movement_speed() -> float:
	# Base speed modified by leg damage
	var base_speed := 5.0
	var speed_penalty := 0.0
	
	if limb_damage["left_leg"] >= 50:
		speed_penalty += 0.3
	if limb_damage["right_leg"] >= 50:
		speed_penalty += 0.3
	
	return base_speed * (1.0 - speed_penalty)


func get_combat_effectiveness() -> float:
	# Affected by arm damage and visibility issues
	var effectiveness := 1.0
	
	if limb_damage["left_arm"] >= 50:
		effectiveness *= 0.7
	if limb_damage["right_arm"] >= 50:
		effectiveness *= 0.7
	
	if limb_damage["head"] >= 30:
		effectiveness *= 0.8
	
	return effectiveness