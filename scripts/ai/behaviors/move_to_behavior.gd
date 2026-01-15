class_name MoveToBehavior
extends AIBehavior


func generate_tasks(entity: Node) -> Array:
	var tasks := []
	
	# If entity has a destination, create move task
	if entity.has_method("get_destination"):
		var dest = entity.get_destination()
		if dest != Vector3.ZERO:
			var task := AITask.new()
			task.task_id = "move_to_destination"
			task.behavior_name = "move_to"
			task.target_position = dest
			task.base_priority = 0.4
			task.considerations = ["distance", "safety", "path_clear"]
			tasks.append(task)
	
	return tasks


func can_execute(entity: Node) -> bool:
	return entity.has_method("set_movement_target") or entity.has_method("move_towards")


func execute_task(entity: Node, task: AITask, delta: float) -> void:
	if not entity.is_in_group("entities"):
		task.fail("Not a valid entity")
		return
	
	var distance := entity.global_transform.origin.distance_to(task.target_position)
	
	if distance < 2.0:
		// Reached destination
		task.complete()
		return
	
	// Move towards target
	if entity.has_method("move_towards"):
		entity.move_towards(task.target_position, delta)
	elif entity.has_method("set_movement_target"):
		entity.set_movement_target(task.target_position)
	else:
		// Simple move implementation
		var direction := (task.target_position - entity.global_transform.origin).normalized()
		entity.global_transform.origin += direction * entity.get_movement_speed() * delta


func get_task_duration(task: AITask) -> float:
	return 30.0  // Default 30 seconds to reach destination