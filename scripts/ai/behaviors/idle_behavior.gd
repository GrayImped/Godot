class_name IdleBehavior
extends AIBehavior


func generate_tasks(entity: Node) -> Array:
	var tasks := []
	
	// Always available idle task
	var task := AITask.new()
	task.task_id = "idle_" + str(Time.get_unix_time_from_system())
	task.behavior_name = "idle"
	task.base_priority = 0.1
	task.considerations = ["is_safe", "is_bored"]
	task.duration = randf_range(5.0, 15.0)
	
	tasks.append(task)
	return tasks


func can_execute(entity: Node) -> bool:
	return true  // Idle is always available


func execute_task(entity: Node, task: AITask, delta: float) -> void:
	// Simple idle - just wait
	task.update(delta)
	
	// Occasionally look around
	if randf() < 0.01 and entity.has_method("look_around"):
		entity.look_around()


func get_task_duration(task: AITask) -> float:
	return randf_range(5.0, 15.0)