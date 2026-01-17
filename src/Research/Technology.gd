extends Resource
class_name Technology

@export var tech_name: String = ""
@export var description: String = ""
@export var base_research_time: float = 100.0
@export var prerequisites: Array[Technology] = []

var is_researched: bool = false
var research_progress: float = 0.0

func can_be_researched() -> bool:
	for pre in prerequisites:
		if not pre.is_researched:
			return false
	return true
