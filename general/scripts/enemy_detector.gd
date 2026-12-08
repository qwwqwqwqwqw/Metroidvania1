@icon("res://general/ions/enemy.svg")
class_name EnemyDetector extends Area2D
## 敌人扫描器：检测视野范围内的目标，并维护目标的确认 / 记忆 / 遗忘。
##
## 只负责「报数据 + 发信号」，不驱动移动 —— 移动由宿主敌人自行决定。
## 确认目标后持有目标节点引用，宿主可每帧读取其 global_position 实现实时追踪。
##
## 用法：
##   1. 加一个 Area2D 节点，挂上本脚本，配置 collision_mask 为目标所在层；
##   2. 视野形状可自备（拖入 CollisionPolygon2D / CollisionShape2D），
##      也可什么都不加 —— 脚本会按 sight_range / sight_half_width 自动生成三角形视野锥。

## 目标首次进入视野并确认时发出
signal target_confirmed(target: Node2D)
## 目标离开视野、进入记忆期时发出（target 引用仍保留，位置实时可读）
signal target_lost(target: Node2D)
## 记忆计时结束或目标失效、彻底遗忘时发出
signal target_forgotten

## 要检测的目标所在分组
@export var target_group: StringName = &"Player"
## 视野锥长度（像素）；仅在场景未自带形状时用于自动生成
@export var sight_range: float = 120.0
## 视野锥末端半宽（像素）；仅在场景未自带形状时用于自动生成
@export var sight_half_width: float = 40.0
## 目标离开视野后，仍持续追踪多久（秒）
@export var memory_time: float = 2.0
## 判定「目标已离开视野」需持续不可见多久（秒）。
## 敌人掉头需要数帧，期间目标会短暂脱离视野；宽限期可避免误判。
@export var lost_grace_time: float = 0.15

## 当前目标节点；记忆期内保留引用，宿主每帧读它的实时位置
var target: Node2D = null
## 目标此刻是否处于视野内
var is_target_visible: bool = false

## 是否处于「已确认目标」状态。
## 单独用布尔记录而不是靠 target != null 判断：
## 目标被 queue_free 后，target 引用可能已被引擎置空，此时仍需发出遗忘信号。
var _has_target: bool = false
var _memory_timer: float = 0.0
var _unseen_timer: float = 0.0


func _ready() -> void:
	_ensure_collision_shape()


func _physics_process(delta: float) -> void:
	# 目标引用已失效（被 queue_free）：立即遗忘，避免宿主追一个无效引用
	if _has_target and not _is_target_alive():
		_forget()
		return

	var found := _find_target_in_sight()
	is_target_visible = found != null

	if is_target_visible:
		# 视野内：持续重置记忆计时与宽限计时
		_memory_timer = memory_time
		_unseen_timer = 0.0
		if not _has_target:
			target = found
			_has_target = true
			target_confirmed.emit(target)
		return

	# 视野外
	if not _has_target:
		return
	_unseen_timer += delta
	if _unseen_timer < lost_grace_time:
		# 宽限期内视为仍可见，避免敌人掉头时误判
		return
	if _unseen_timer - delta < lost_grace_time:
		# 宽限期刚满：进入记忆期
		target_lost.emit(target)
	_memory_timer -= delta
	if _memory_timer <= 0.0:
		_forget()


func _ensure_collision_shape() -> void:
	# 场景里已自备形状（任意形状都算）：直接沿用，不覆盖用户的配置
	for child in get_children():
		if child is CollisionPolygon2D or child is CollisionShape2D:
			return
	# 没有形状：按参数自动生成三角形视野锥，尖端在锚点、朝 +x 展开
	var poly := CollisionPolygon2D.new()
	poly.name = "CollisionPolygon2D"
	poly.polygon = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(sight_range, -sight_half_width),
		Vector2(sight_range, sight_half_width),
	])
	add_child(poly)


func _is_target_alive() -> bool:
	return target != null and is_instance_valid(target)


func _find_target_in_sight() -> Node2D:
	# 轮询重叠列表而非用 body_entered/exited 信号：
	# 记忆计时需要每帧知道「目标是否仍在视野内」，边沿信号做不到；
	# 且同一个目标可能同时以 body 和 area 出现，信号会被重复触发。
	# 对象释放后重叠列表可能仍残留引用，必须用 is_instance_valid 过滤。
	for body in get_overlapping_bodies():
		if is_instance_valid(body) and body.is_in_group(target_group):
			return body
	for area in get_overlapping_areas():
		if is_instance_valid(area) and area.is_in_group(target_group):
			return area
	return null


func _forget() -> void:
	target = null
	_has_target = false
	is_target_visible = false
	_memory_timer = 0.0
	_unseen_timer = 0.0
	target_forgotten.emit()
