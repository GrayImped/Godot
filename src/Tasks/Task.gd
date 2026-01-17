extends Resource
class_name Task

enum PriorityLevel {
	CRITICAL = 10,
	HIGH = 30,
	MEDIUM = 60,
	LOW = 90,
	BACKGROUND = 110
}

@export var task_name: String = ""
@export var priority: int = PriorityLevel.MEDIUM
var is_completed: bool = false

func execute(_npc: Character, _delta: float):
	pass

func is_possible(_npc: Character) -> bool:
	return true
