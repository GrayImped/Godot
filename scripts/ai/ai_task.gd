class_name AITask
extends RefCounted

# Task identification
var task_id: String
var behavior_name: String

# Task targets
var target_entity: Node
var target_position: Vector3
var target_item: String
var recipe_id: String

# Task configuration
var base_priority: float = 0.5
var considerations: Array = []  # Array of consideration IDs
var required_skills: Dictionary = {}  # skill_name -> minimum_level
var required_items: Array = []  # Item IDs required
var blacklisted_items: Array = []  # Item IDs not allowed

# Task state
var is_active: bool = false
var start_time: float = 0.0
var duration: float = 0.0
var progress: float = 0.0
var failure_reason: String = ""

# Completion criteria
var completion_condition: Callable = Callable()
var interruptible: bool = true
var expiration_time: float = 0.0  # 0 means no expiration


func start(entity: Node) -> void:
	if is_active:
		return
	
	is_active = true
	start_time = Time.get_unix_time_from_system()
	progress = 0.0
	failure_reason = ""
	
	if entity.has_method("on_task_started"):
		entity.on_task_started(self)


func update(delta: float) -> void:
	if not is_active:
		return
	
	# Update progress
	if duration > 0:
		progress = min(1.0, (Time.get_unix_time_from_system() - start_time) / duration)
	
	# Check expiration
	if expiration_time > 0 and Time.get_unix_time_from_system() > expiration_time:
		fail("Task expired")
		return
	
	# Check completion condition
	if completion_condition.is_valid() and completion_condition.call():
		complete()


func complete() -> void:
	is_active = false
	
	if is_instance_valid(entity):
		if entity.has_method("on_task_completed"):
			entity.on_task_completed(self)


func fail(reason: String = "Unknown failure") -> void:
	is_active = false
	failure_reason = reason
	
	if is_instance_valid(entity):
		if entity.has_method("on_task_failed"):
			entity.on_task_failed(self, reason)


func interrupt() -> void:
	if not interruptible:
		return
	
	if is_active:
		fail("Interrupted")


func is_completed() -> bool:
	return not is_active and failure_reason.is_empty()


func is_failed() -> bool:
	return not is_active and not failure_reason.is_empty()


func get_progress() -> float:
	return progress


func get_time_remaining() -> float:
	if not is_active or duration <= 0:
		return 0.0
	
	var elapsed := Time.get_unix_time_from_system() - start_time
	return max(0.0, duration - elapsed)


func can_start(entity: Node) -> bool:
	# Check skill requirements
	for skill_name in required_skills.keys():
		var required_level := required_skills[skill_name]
		var actual_level := 1
		
		if entity.has_method("get_skill_level"):
			actual_level = entity.get_skill_level(skill_name)
		elif entity is EntityBase and entity.skills.has(skill_name):
			actual_level = entity.skills[skill_name].level
		
		if actual_level < required_level:
			return false
	
	# Check item requirements
	for item_id in required_items:
		if not entity.has_method("has_item") or not entity.has_item(item_id, 1):
			return false
	
	return true


func clone() -> AITask:
	var new_task := AITask.new()
	
	new_task.task_id = task_id + "_clone"
	new_task.behavior_name = behavior_name
	new_task.target_entity = target_entity
	new_task.target_position = target_position
	new_task.target_item = target_item
	new_task.recipe_id = recipe_id
	new_task.base_priority = base_priority
	new_task.considerations = considerations.duplicate()
	new_task.required_skills = required_skills.duplicate()
	new_task.required_items = required_items.duplicate()
	new_task.blacklisted_items = blacklisted_items.duplicate()
	new_task.duration = duration
	new_task.completion_condition = completion_condition
	new_task.interruptible = interruptible
	new_task.expiration_time = expiration_time
	
	return new_task


func to_dict() -> Dictionary:
	return {
		"task_id": task_id,
		"behavior_name": behavior_name,
		"target_position": target_position,
		"target_item": target_item,
		"recipe_id": recipe_id,
		"base_priority": base_priority,
		"considerations": considerations,
		"required_skills": required_skills,
		"required_items": required_items,
		"duration": duration,
		"interruptible": interruptible
	}


func from_dict(dict: Dictionary) -> void:
	task_id = dict.get("task_id", "")
	behavior_name = dict.get("behavior_name", "")
	target_position = dict.get("target_position", Vector3.ZERO)
	target_item = dict.get("target_item", "")
	recipe_id = dict.get("recipe_id", "")
	base_priority = dict.get("base_priority", 0.5)
	considerations = dict.get("considerations", [])
	required_skills = dict.get("required_skills", {})
	required_items = dict.get("required_items", [])
	duration = dict.get("duration", 0.0)
	interruptible = dict.get("interruptible", true)