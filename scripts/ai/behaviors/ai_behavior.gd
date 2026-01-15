class_name AIBehavior
extends RefCounted

# Base class for all AI behaviors
# Behaviors define how AI entities execute specific tasks

func generate_tasks(entity: Node) -> Array:
	# Override in subclasses to generate available tasks
	return []


func can_execute(entity: Node) -> bool:
	# Override in subclasses to check if this behavior can be executed
	return true


func execute_task(entity: Node, task: AITask, delta: float) -> void:
	# Override in subclasses to execute specific task
	task.fail("Not implemented")


func get_task_duration(task: AITask) -> float:
	# Override to define how long this task takes
	return 10.0


func get_required_skills() -> Dictionary:
	# Override to define skill requirements
	return {}


func can_interrupt_current_task(task: AITask) -> bool:
	# Can this behavior interrupt the current task?
	return true