class_name UtilityAI
extends Node

signal task_selected(task: AITask, utility: float)
signal task_completed(task: AITask)
signal task_failed(task: AITask, reason: String)

var entity: Node
var current_task: AITask
var task_queue: Array = []

var behaviors := {}  # Dictionary of behavior_name -> AIBehavior
var considerations := {}  # Dictionary of consideration_name -> AIConsideration

var decision_cooldown := 1.0  # Seconds between decisions
var last_decision_time := 0.0

var ignore_list := []  # Tasks to temporarily ignore


func _init(ai_entity: Node) -> void:
	entity = ai_entity
	add_to_group("ai_entities")
	
	# Add default behaviors
	add_behavior("idle", IdleBehavior.new())
	add_behavior("move_to", MoveToBehavior.new())
	add_behavior("gather", GatherBehavior.new())
	add_behavior("craft", CraftBehavior.new())
	add_behavior("combat", CombatBehavior.new())
	add_behavior("flee", FleeBehavior.new())
	add_behavior("eat", EatBehavior.new())
	add_behavior("sleep", SleepBehavior.new())


func _process(delta: float) -> void:
	if not current_task or current_task.is_completed() or current_task.is_failed():
		select_new_task()
	elif current_task:
		update_current_task(delta)


func add_behavior(behavior_name: String, behavior: AIBehavior) -> void:
	behaviors[behavior_name] = behavior


func remove_behavior(behavior_name: String) -> void:
	behaviors.erase(behavior_name)


func add_consideration(consideration_name: String, consideration: AIConsideration) -> void:
	considerations[consideration_name] = consideration


func select_new_task() -> void:
	var current_time := Time.get_unix_time_from_system()
	
	if current_time - last_decision_time < decision_cooldown:
		return
	
	last_decision_time = current_time
	
	# Get available tasks
	var available_tasks := get_available_tasks()
	
	if available_tasks.is_empty():
		# Fallback to idle
		assign_task(create_idle_task())
		return
	
	# Score each task
	var best_task: AITask = null
	var best_utility := -INF
	
	for task in available_tasks:
		if ignore_list.has(task.task_id):
			continue
		
		var utility := score_task(task)
		
		if utility > best_utility:
			best_utility = utility
			best_task = task
	
	# Select best task
	if best_task and best_utility > 0:
		assign_task(best_task)
		task_selected.emit(best_task, best_utility)
	else:
		assign_task(create_idle_task())


func get_available_tasks() -> Array:
	var tasks := []
	
	# Get tasks from behaviors
	for behavior_name in behaviors.keys():
		var behavior := behaviors[behavior_name]
		if behavior.can_execute(entity):
			var behavior_tasks := behavior.generate_tasks(entity)
			tasks.append_array(behavior_tasks)
	
	# Add compound tasks from world
	var world_tasks := get_world_tasks()
	tasks.append_array(world_tasks)
	
	return tasks


func get_world_tasks() -> Array:
	var tasks := []
	
	# Get player-assigned tasks
	if entity.has_method("get_assigned_tasks"):
		var assigned_tasks := entity.get_assigned_tasks()
		tasks.append_array(assigned_tasks)
	
	# Check for urgent tasks (low health, enemies, etc.)
	var urgent_tasks := get_urgent_tasks()
	tasks.append_array(urgent_tasks)
	
	return tasks


func get_urgent_tasks() -> Array:
	var tasks := []
	var entity_base := entity as EntityBase
	
	if not entity_base:
		return tasks
	
	# Low health - need healing
	if entity_base.current_health < entity_base.max_health * 0.3:
		tasks.append(create_eat_task())
		
	// Critical limb damage
	for limb in entity_base.limb_damage.keys():
		if entity_base.limb_damage[limb] > 80:
			tasks.append(create_heal_limb_task(limb))
			break
	
	return tasks


func score_task(task: AITask) -> float:
	var final_score := task.base_priority
	
	# Apply considerations
	for consideration_id in task.considerations:
		if considerations.has(consideration_id):
			var consideration := considerations[consideration_id]
			var score := consideration.score(entity, task)
			final_score *= score
		else:
			# Check for method-based consideration
			var method_name := "consider_" + consideration_id
			if entity.has_method(method_name):
				var score := entity.call(method_name, task)
				final_score *= max(0.0001, score)  # Prevent zero-scoring
	
	return final_score


func assign_task(task: AITask) -> void:
	if current_task and not current_task.is_completed():
		# Interrupt current task
		current_task.interrupt()
	
	current_task = task
	task.start(entity)


func update_current_task(delta: float) -> void:
	if not current_task:
		return
	
	current_task.update(delta)
	
	if current_task.is_completed():
		task_completed.emit(current_task)
		current_task = null
	elif current_task.is_failed():
		task_failed.emit(current_task, current_task.failure_reason)
		add_to_ignore_list(current_task.task_id, 30.0)  # Ignore for 30 seconds
		current_task = null


func add_to_ignore_list(task_id: String, duration: float) -> void:
	ignore_list.append(task_id)
	
	# Remove after duration
	await get_tree().create_timer(duration).timeout
	ignore_list.erase(task_id)


func create_idle_task() -> AITask:
	var task := AITask.new()
	
task.task_id = "idle_" + str(Time.get_unix_time_from_system())
	task.behavior_name = "idle"
	task.target_position = entity.global_transform.origin if entity is Node3D else Vector3.ZERO
	task.base_priority = 0.1
	task.considerations = ["is_safe"]
	
	return task


func create_move_task(target_pos: Vector3) -> AITask:
	var task := AITask.new()
	
task.task_id = "move_" + str(Time.get_unix_time_from_system())
	task.behavior_name = "move_to"
	task.target_position = target_pos
	task.base_priority = 0.5
	task.considerations = ["distance", "path_clear"]
	
	return task


func create_gather_task(resource_node: Node) -> AITask:
	var task := AITask.new()
	
task.task_id = "gather_" + str(resource_node.get_instance_id())
	task.behavior_name = "gather"
	task.target_entity = resource_node
	task.target_position = resource_node.global_transform.origin
	task.base_priority = 0.4
	task.considerations = ["distance", "inventory_space", "tool_available"]
	
	return task


func create_craft_task(recipe_id: String) -> AITask:
	var task := AITask.new()
	
task.task_id = "craft_" + recipe_id
	task.behavior_name = "craft"
	task.recipe_id = recipe_id
	task.base_priority = 0.3
	task.considerations = ["has_materials", "crafting_station_nearby", "skill_level"]
	
	return task


func create_combat_task(target: Node) -> AITask:
	var task := AITask.new()
	
task.task_id = "combat_" + str(target.get_instance_id())
	task.behavior_name = "combat"
	task.target_entity = target
	task.target_position = target.global_transform.origin
	task.base_priority = 0.8
	task.considerations = ["threat_level", "ally_count", "enemy_health"]
	
	return task


func create_flee_task(threat: Node) -> AITask:
	var task := AITask.new()
	
task.task_id = "flee_" + str(threat.get_instance_id())
	task.behavior_name = "flee"
	task.target_entity = threat
	task.base_priority = 0.9
	task.considerations = ["threat_level", "escape_routes"]
	
	return task


func create_eat_task() -> AITask:
	var task := AITask.new()
	
task.task_id = "eat_" + str(Time.get_unix_time_from_system())
	task.behavior_name = "eat"
	task.base_priority = 0.7
	task.considerations = ["has_food", "hunger_level"]
	
	return task


func create_heal_limb_task(limb: String) -> AITask:
	var task := AITask.new()
	
task.task_id = "heal_" + limb
	task.behavior_name = "heal"
	task.limb_name = limb
	task.base_priority = 0.85
	task.considerations = ["has_medical_supplies", "limb_damage"]
	
	return task


func create_sleep_task() -> AITask:
	var task := AITask.new()
	
task.task_id = "sleep_" + str(Time.get_unix_time_from_system())
	task.behavior_name = "sleep"
	task.base_priority = 0.6
	task.considerations = ["fatigue_level", "safe_location"]
	
	return task


func interrupt_current_task() -> void:
	if current_task:
		current_task.interrupt()
		current_task = null


func get_current_task_info() -> Dictionary:
	if not current_task:
		return {}
	
	return {
		"task_id": current_task.task_id,
		"behavior_name": current_task.behavior_name,
		"progress": current_task.get_progress(),
		"is_completed": current_task.is_completed(),
		"is_failed": current_task.is_failed()
	}


func is_task_urgent() -> bool:
	if not current_task:
		return false
	
	return current_task.base_priority > 0.7


func add_task_to_queue(task: AITask) -> void:
	task_queue.append(task)


func clear_task_queue() -> void:
	task_queue.clear()