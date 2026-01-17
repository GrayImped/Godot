extends Character
class_name Player

func _physics_process(_delta):
	var direction = Input.get_vector("ui_left", "ui_right", "ui_top", "ui_down")
	velocity = direction * move_speed
	move_and_slide()
