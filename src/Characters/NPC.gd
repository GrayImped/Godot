extends Character
class_name NPC

enum State { IDLE, WORKING, FIGHTING, FLEEING, SLEEPING }

var current_state: State = State.IDLE
var task_queue: Array[Task] = []
var current_task: Task = null

var work_priorities = {
    "mining": 1,
    "farming": 1,
    "blacksmithing": 1,
    "hauling": 1
}

func _ready():
    super._ready()

func _physics_process(delta):
    if current_task:
        current_task.execute(self, delta)
        if current_task.is_completed:
            current_task = null
            _pick_next_task()
    else:
        _pick_next_task()
    
    super._physics_process(delta)

func _pick_next_task():
    if task_queue.is_empty():
        return
    
    # Sort task_queue by priority
    task_queue.sort_custom(func(a, b): return a.priority < b.priority)
    
    for task in task_queue:
        if task.is_possible(self):
            current_task = task
            task_queue.erase(task)
            break

func add_task(task: Task):
    task_queue.append(task)
