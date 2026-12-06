class_name EdgeDetector extends RayCast2D
signal edge_detected

var colliding: bool = true
 

func _ready() -> void:
	set_collision_mask_value(1, true)
	set_collision_mask_value(2, true)
	
	pass


func _physics_process(_delta: float) -> void:
	var _is_colliding: bool = is_colliding()
	# 电平触发：每帧对比，避免边沿信号只发一次导致状态锁死
	if colliding != _is_colliding:
		colliding = _is_colliding
		if not colliding:
			edge_detected.emit()
