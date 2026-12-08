@icon("res://general/ions/enemy.svg")
class_name Slime extends CharacterBody2D

const HIT_FLASH_SHADER := preload("res://materialsAndshaders/hit_flash_pure_white.gdshader")

## 最大血量；受击时按攻击方 damage 扣减，低于 0 时死亡
@export var health: float = 3
@export var move_speed: float = 30
@export var face_left_on_start: bool = false
@export var death_sound: AudioStream
## 眩晕中再次受击时的击退初速度（像素/秒）
@export var knockback_speed: float = 180.0
## 击退速度衰减到 0 所需时间（秒）
@export var knockback_duration: float = 0.25
## 受击白闪保持时长（秒）；仅在受击瞬间变白，随后恢复
@export var hit_flash_duration: float = 0.08
## 追击目标时的移动速度（像素/秒）
@export var chase_speed: float = 60.0
## 追击时离地多久判定为「掉下平台」并停止追击（秒）
@export var chase_airborne_limit: float = 0.2

var dir: float = 1.0
var move_tween: Tween
var is_stunned: bool = false
var is_dead: bool = false
var is_chasing: bool = false
var knockback_velocity: float = 0.0
var knockback_tween: Tween
var _hit_flash_material: ShaderMaterial
var _hit_flash_tween: Tween
var _airborne_time: float = 0.0

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var sprite_2d: Sprite2D = $Sprite2D
@onready var hazard_area: HazardArea = $HazardArea
@onready var damage_area: DamageArea = $DamageArea
@onready var edge_detector: EdgeDetector = $EdgeDetector
@onready var enemy_detector: EnemyDetector = $EnemyDetector


func _ready() -> void:
	animation_player.play("walk")
	edge_detector.edge_detected.connect(_on_edge_detected)
	damage_area.damage_taken.connect(_on_damage_taken)
	animation_player.animation_finished.connect(_on_animation_finished)
	enemy_detector.target_confirmed.connect(_on_target_confirmed)
	enemy_detector.target_forgotten.connect(_on_target_forgotten)
	_hit_flash_material = ShaderMaterial.new()
	_hit_flash_material.shader = HIT_FLASH_SHADER
	if face_left_on_start:
		change_direction(-1.0)


func _physics_process(delta: float) -> void:
	if is_dead:
		# 死亡动画期间不再移动，避免尸体继续滑行
		return
	if is_on_wall():
		change_direction(-dir)
	velocity += get_gravity() * delta
	# 追击时关掉了平台折返，走下平台会一路掉出关卡；离地过久即放弃追击
	if is_chasing:
		_airborne_time = 0.0 if is_on_floor() else _airborne_time + delta
		if _airborne_time > chase_airborne_limit:
			_stop_chasing()
	if is_stunned:
		# 眩晕/击退优先于追击
		velocity.x = knockback_velocity
	elif is_chasing and is_instance_valid(enemy_detector.target):
		# 实时追踪：每帧读目标当前位置，不是「最后出现位置」快照
		var to_target := signf(
			enemy_detector.target.global_position.x - global_position.x
		)
		if to_target != 0.0 and to_target != dir:
			change_direction(to_target)
		velocity.x = dir * chase_speed
	else:
		velocity.x = dir * move_speed
	move_and_slide()


func _stop_chasing() -> void:
	is_chasing = false
	_airborne_time = 0.0


func _on_target_confirmed(_target: Node2D) -> void:
	if is_dead:
		return
	is_chasing = true
	_airborne_time = 0.0


func _on_target_forgotten() -> void:
	_stop_chasing()


func change_direction(new_dir: float) -> void:
	dir = new_dir
	# 射线必须跟着前进方向翻转，否则只会探到身后的一侧
	edge_detector.position.x = absf(edge_detector.position.x) * dir
	# 视野锥尖端在锚点，翻转 scale.x 即可镜像，始终扫前进方向
	enemy_detector.scale.x = dir
	if dir < 0:
		sprite_2d.flip_h = true
	elif dir > 0:
		sprite_2d.flip_h = false


func _on_edge_detected() -> void:
	if is_dead:
		return
	# 追击时关闭平台折返，允许走下平台（由 chase_airborne_limit 兜底）
	if is_chasing:
		return
	# 只在站在地面上时才折返，避免下落过程中误判
	if not is_on_floor():
		return
	change_direction(-dir)


func _on_damage_taken(attack_area: AttackArea) -> void:
	# 死亡后忽略后续受击，避免重复触发死亡流程
	if is_dead:
		return
	# 受击瞬间白闪
	start_hit_flash()
	if attack_area != null and is_instance_valid(attack_area):
		health -= attack_area.damage
	if health < 0.0:
		die()
		return
	# 受击：先 stop 再 play，强制 stun 从第一帧重新开始。
	# AnimationPlayer.play() 对正在播放的同名动画不会重启，必须显式 stop。
	var was_stunned := is_stunned
	is_stunned = true
	animation_player.stop()
	animation_player.play("stun")
	# 只有眩晕中再次受击才击退，首次受击只眩晕
	if was_stunned:
		_apply_knockback(attack_area)


func start_hit_flash() -> void:
	# 受击白闪：立即置白，保持极短时间后无条件归零。
	# kill() 不发 finished，旧补间直接作废，避免连续受击时白闪卡住。
	if _hit_flash_tween != null and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	if sprite_2d.material != _hit_flash_material:
		sprite_2d.material = _hit_flash_material
	_set_hit_flash_amount(1.0)
	if hit_flash_duration <= 0.0:
		_set_hit_flash_amount(0.0)
		return
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_interval(hit_flash_duration)
	_hit_flash_tween.tween_callback(_end_hit_flash)


func _set_hit_flash_amount(amount: float) -> void:
	if _hit_flash_material != null:
		_hit_flash_material.set_shader_parameter("flash_amount", amount)


func _end_hit_flash() -> void:
	# 归零那一帧无条件回写，避免白闪残留
	_set_hit_flash_amount(0.0)


func die() -> void:
	# 死亡：先播完死亡动画，再由 _on_animation_finished 移除节点。
	# 这里不直接 queue_free，否则动画会被立即中断、根本看不到。
	if is_dead:
		return
	is_dead = true
	is_stunned = false
	_stop_chasing()
	knockback_velocity = 0.0
	if knockback_tween != null and knockback_tween.is_valid():
		knockback_tween.kill()
	if _hit_flash_tween != null and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	_set_hit_flash_amount(0.0)
	# 停止受伤与伤人：关掉两个区域的碰撞，避免尸体继续伤害玩家
	damage_area.set_deferred("monitorable", false)
	hazard_area.set_deferred("monitoring", false)
	if death_sound != null:
		Audio.play_spatial_sound(death_sound, global_position)
	animation_player.stop()
	animation_player.play("death")


func _apply_knockback(attack_area: AttackArea) -> void:
	# 朝远离攻击者的方向击退；攻击方位置不可用时退化为背离当前朝向
	var direction := -dir
	if attack_area != null and is_instance_valid(attack_area):
		var offset := global_position.x - attack_area.global_position.x
		if not is_zero_approx(offset):
			direction = signf(offset)
	# kill() 不发 finished，旧补间直接作废，避免多次受击时击退叠加失控
	if knockback_tween != null and knockback_tween.is_valid():
		knockback_tween.kill()
	knockback_velocity = direction * knockback_speed
	knockback_tween = create_tween()
	knockback_tween.tween_property(self, "knockback_velocity", 0.0, knockback_duration)


func _on_animation_finished(anim_name: StringName) -> void:
	# 死亡动画播完：从场景树中移除整个敌人节点
	if anim_name == &"death":
		queue_free()
		return
	# 状态守卫：只有 stun 真正播完才恢复行走，避免中途切换动画后旧回调仍执行
	if anim_name != &"stun":
		return
	is_stunned = false
	knockback_velocity = 0.0
	animation_player.play("walk")
