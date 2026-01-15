class_name ProductionFacility
extends EntityBase

signal production_started(recipe_id: String, amount: int)
signal production_completed(recipe_id: String, amount: int)
signal production_failed(recipe_id: String, reason: String)
signal maintenance_required(required: bool)

@export var facility_type: String = "workshop"
@export var active_recipes: Array = []  # Recipe IDs this facility can produce
@export var worker_slots: int = 1
@export var power_required: float = 0.0
@export var craft_speed: float = 1.0

@export_group("Durability")
@export var max_durability: int = 100
@export var current_durability: int = 100
@export var durability_decay_rate: float = 0.1
@export var maintenance_interval: float = 600.0  # 10 minutes
@export var broken_threshold: int = 20

var current_workers := []  # Currently assigned workers
var input_inventory := []  # Input materials
var output_inventory := []  # Finished products

var current_production := null  # Currently active production batch
var production_queue := []  # Queued production jobs
var last_maintenance := 0.0
var is_broken := false
var is_powered := false

var facility_efficiency: float = 1.0  # Affected by durability and worker skill


func _ready() -> void:
	add_to_group("production_facilities")
	add_to_group("interactable")
	
	# Find power source if needed
	if power_required > 0:
		check_power_connection()
	
	last_maintenance = Time.get_unix_time_from_system()


func _process(delta: float) -> void:
	if not is_conscious() or current_lod > 1:  # Only process in full/medium LOD
		return
	
	update_facility_state(delta)
	process_production_queue(delta)
	update_durability(delta)
	check_maintenance_needed()


func update_facility_state(delta: float) -> void:
	# Check if facility is operational
	if not is_broken and current_durability > broken_threshold:
		facility_efficiency = calculate_efficiency()
	else:
		facility_efficiency = 0.0
		if not is_broken and current_durability <= broken_threshold:
			is_broken = true
			production_started.emit("", 0)  # Signal broken state


func calculate_efficiency() -> float:
	var efficiency := 1.0
	
	# Durability effect
	efficiency *= (current_durability / float(max_durability))
	
	# Worker skill effect
	var total_worker_skill := 0.0
	for worker in current_workers:
		if worker is EntityBase:
			total_worker_skill += worker.get_skill_level("crafting")
	
	var avg_worker_skill := total_worker_skill / max(1, current_workers.size())
	efficiency *= (0.5 + (avg_worker_skill / 100.0) * 0.5)
	
	# Power effect
	if power_required > 0 and not is_powered:
		efficiency = 0.0  # No power = no production
	
	return efficiency


func process_production_queue(delta: float) -> void:
	if facility_efficiency <= 0:
		return
	
	if current_production:
		# Continue current production
		current_production.time_elapsed += delta * craft_speed * facility_efficiency
		
		if current_production.time_elapsed >= current_production.total_time:
			complete_production()
	elif not production_queue.is_empty():
		# Start next production
		start_next_production()


func start_next_production() -> void:
	if production_queue.is_empty():
		return
	
	var next_job := production_queue.pop_front()
	
	# Check if we can start production
	if not can_start_production(next_job.recipe_id, next_job.amount):
		production_queue.push_front(next_job)  # Put it back
		return
	
	current_production = {
		"recipe_id": next_job.recipe_id,
		"amount": next_job.amount,
		"total_time": get_recipe_time(next_job.recipe_id) * next_job.amount,
		"time_elapsed": 0.0
	}
	
	# Consume input materials
	consume_recipe_inputs(next_job.recipe_id, next_job.amount)
	
	production_started.emit(next_job.recipe_id, next_job.amount)


func complete_production() -> void:
	if not current_production:
		return
	
	var recipe_id := current_production.recipe_id
	var amount := current_production.amount
	
	# Create output items
	var recipe_def := get_recipe_definition(recipe_id)
	
	for output in recipe_def.get("results", []):
		var item_id := output.item_id
		var quantity := output.quantity * amount
		
		# Apply quality bonus from facility efficiency
		var quality := 50 + int(facility_efficiency * 50)
		
		var item_data := {
			"id": item_id,
			"quantity": quantity,
			"quality": quality,
			"durability": 100
		}
		
		output_inventory.append(item_data)
	
	production_completed.emit(recipe_id, amount)
	current_production = null


func can_start_production(recipe_id: String, amount: int) -> bool:
	if is_broken:
		return false
	
	# Check recipe exists
	var recipe_def := get_recipe_definition(recipe_id)
	if not recipe_def:
		return false
	
	# Check required items
	for input in recipe_def.get("ingredients", []):
		var required_quantity := input.quantity * amount
		if not has_input_materials(input.item_id, required_quantity):
			return false
	
	// Check worker requirements
	if current_workers.size() < worker_slots:
		return false
	
	// Check power requirements
	if power_required > 0 and not is_powered:
		return false
	
	return true


func consume_recipe_inputs(recipe_id: String, amount: int) -> void:
	var recipe_def := get_recipe_definition(recipe_id)
	
	for input in recipe_def.get("ingredients", []):
		var required_quantity := input.quantity * amount
		remove_materials_from_input(input.item_id, required_quantity)
	

func has_input_materials(item_id: String, quantity: int) -> bool:
	var count := 0
	
	for item in input_inventory:
		if item.get("id") == item_id:
			count += item.get("quantity", 1)
			if count >= quantity:
				return true
	
	return false


func remove_materials_from_input(item_id: String, quantity: int) -> void:
	var remaining := quantity
	
	for i in range(input_inventory.size() - 1, -1, -1):
		if input_inventory[i].get("id") == item_id:
			var item_quantity := input_inventory[i].get("quantity", 1)
			
			if item_quantity <= remaining:
				remaining -= item_quantity
				input_inventory.remove_at(i)
				
				if remaining == 0:
					return
			else:
				input_inventory[i].quantity = item_quantity - remaining
				return


func add_to_production_queue(recipe_id: String, amount: int) -> bool:
	if not active_recipes.has(recipe_id):
		return false  // Recipe not supported by this facility
	
	var production_job := {
		"recipe_id": recipe_id,
		"amount": amount
	}
	
	production_queue.append(production_job)
	return true


func get_production_queue_size() -> int:
	return production_queue.size()


func cancel_production(index: int) -> void:
	if index >= 0 and index < production_queue.size():
		production_queue.remove_at(index)


clear_production_queue() -> void:
	production_queue.clear()
	if current_production:
		current_production = null


func assign_worker(worker: EntityBase) -> bool:
	if current_workers.size() >= worker_slots:
		return false
	
	if worker in current_workers:
		return false
	
	current_workers.append(worker)
	update_efficiency_label()
	return true


func remove_worker(worker: EntityBase) -> bool:
	var index := current_workers.find(worker)
	if index >= 0:
		current_workers.remove_at(index)
		update_efficiency_label()
		return true
	
	return false


func check_power_connection() -> void:
	if power_required <= 0:
		is_powered = true
		return
	
	// Simplified power check - in real implementation, check for power network
	var power_sources := get_tree().get_nodes_in_group("power_sources")
	for source in power_sources:
		var distance := global_transform.origin.distance_to(source.global_transform.origin)
		if distance < 50.0:  // Within power range
			is_powered = true
			return
	
	is_powered = false


func update_durability(delta: float) -> void:
	if current_durability <= 0:
		return
	
	var working_entities := current_workers.size()
	if current_production:
		working_entities = max(1, working_entities)
	
	// Decay based on usage
	var decay_amount := durability_decay_rate * delta * working_entities
	current_durability = max(0, current_durability - decay_amount)
	
	if current_durability == 0:
		is_broken = true


func perform_maintenance() -> void:
	if current_durability >= max_durability:
		return
	
	// Check if we have maintenance materials
	var repair_material := get_repair_material()
	var repair_amount := get_repair_amount()
	
	if not has_input_materials(repair_material, 1):
		return
	
	// Perform maintenance
	remove_materials_from_input(repair_material, 1)
	current_durability = min(max_durability, current_durability + repair_amount)
	
	if current_durability > broken_threshold:
		is_broken = false
	
	last_maintenance = Time.get_unix_time_from_system()


check_maintenance_needed() -> void:
	var time_since_maintenance := Time.get_unix_time_from_system() - last_maintenance
	var maintenance_needed := time_since_maintenance > maintenance_interval or current_durability < max_durability * 0.3
	
	maintenance_required.emit(maintenance_needed)


func get_repair_material() -> String:
	// Return material type based on facility type
	match facility_type:
		"workshop":
			return "wood"
		"forge":
			return "iron"
		"lab":
			return "copper"
		_:
			return "stone"


func get_repair_amount() -> int:
	return 20


func add_material_to_input(item_data: Dictionary) -> void:
	input_inventory.append(item_data)


func take_item_from_output(item_id: String, quantity: int) -> bool:
	var remaining := quantity
	
	for i in range(output_inventory.size() - 1, -1, -1):
		if output_inventory[i].get("id") == item_id:
			var item_quantity := output_inventory[i].get("quantity", 1)
			
			if item_quantity <= remaining:
				remaining -= item_quantity
				output_inventory.remove_at(i)
				
				if remaining == 0:
					return true
			else:
				output_inventory[i].quantity = item_quantity - remaining
				return true
	
	return false


func get_output_inventory_weight() -> float:
	var total_weight := 0.0
	var data_manager = get_node_or_null("/root/DataManager")
	
	if data_manager:
		for item in output_inventory:
			var item_weight := data_manager.get_item_weight(item.get("id", ""))
			total_weight += item_weight * item.get("quantity", 1)
	
	return total_weight


func get_recipe_time(recipe_id: String) -> float:
	var recipe_def := get_recipe_definition(recipe_id)
	return recipe_def.get("crafting_time", 10.0) / craft_speed


func get_recipe_definition(recipe_id: String) -> Dictionary:
	var data_manager = get_node_or_null("/root/DataManager")
	if data_manager:
		return data_manager.get_recipe_definition(recipe_id)
	return {}


func update_efficiency_label() -> void:
	// Update visual label if exists
	if has_node("EfficiencyLabel"):
		$EfficiencyLabel.text = "Efficiency: %d%%" % int(facility_efficiency * 100)


func get_save_state() -> Dictionary:
	var state := .get_save_state()
	
	state.merge({
		"facility_type": facility_type,
		"active_recipes": active_recipes,
		"worker_slots": worker_slots,
		"current_workers": [],
		"input_inventory": input_inventory,
		"output_inventory": output_inventory,
		"production_queue": production_queue,
		"current_production": current_production,
		"current_durability": current_durability,
		"max_durability": max_durability,
		"is_broken": is_broken,
		"is_powered": is_powered,
		"last_maintenance": last_maintenance
	})
	
	// Serialize worker references
	if not current_workers.is_empty():
		for i in range(current_workers.size()):
			if is_instance_valid(current_workers[i]):
				state.current_workers.append(str(current_workers[i].get_path()))
	
	return state


func load_state(state_data: Dictionary) -> void:
	.load_state(state_data)
	
	facility_type = state_data.get("facility_type", facility_type)
	active_recipes = state_data.get("active_recipes", active_recipes)
	worker_slots = state_data.get("worker_slots", worker_slots)
	input_inventory = state_data.get("input_inventory", input_inventory)
	output_inventory = state_data.get("output_inventory", output_inventory)
	production_queue = state_data.get("production_queue", production_queue)
	current_production = state_data.get("current_production", current_production)
	current_durability = state_data.get("current_durability", current_durability)
	max_durability = state_data.get("max_durability", max_durability)
	is_broken = state_data.get("is_broken", is_broken)
	is_powered = state_data.get("is_powered", is_powered)
	last_maintenance = state_data.get("last_maintenance", last_maintenance)
	
	// Restore worker references (will be resolved after loading)
	var worker_paths := state_data.get("current_workers", [])
	for worker_path in worker_paths:
		// Store path for later resolution
		if not has_meta("pending_workers"):
			set_meta("pending_workers", [])
		get_meta("pending_workers").append(worker_path)


func resolve_worker_references() -> void:
	if not has_meta("pending_workers"):
		return
	
	var worker_paths := get_meta("pending_workers")
	for path in worker_paths:
		var worker = get_node_or_null(path)
		if worker:
			current_workers.append(worker)
	
	remove_meta("pending_workers")


func get_production_stats() -> Dictionary:
	return {
		"items_in_queue": production_queue.size(),
		"is_active": current_production != null,
		"efficiency": facility_efficiency,
		"durability": current_durability,
		"workers": current_workers.size(),
		"worker_capacity": worker_slots
	}


// Interaction

func on_interact(interactor: Node) -> void:
	var ui_manager = get_tree().get_first_node_in_group("ui_manager")
	if ui_manager and ui_manager.has_method("show_production_ui"):
		ui_manager.show_production_ui(self, interactor)