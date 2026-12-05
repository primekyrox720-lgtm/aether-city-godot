extends Node3D
## Piéton : marche en boucle sur le trottoir d'un pâté de maisons, panique et court
## quand ça tire ou qu'on le frappe, peut être mis K.O. puis réapparaît plus tard.
## (Pas de physique : déplacement le long du trottoir, donc très peu coûteux.)

signal died(npc: Node3D, by: Node)

var points: Array = []
var speed := 1.3
var base_speed := 1.3
var alive := true
var health := 30.0
var _target := 0
var _panic := 0.0
var _dead_time := 0.0
var anim: AnimationPlayer
var model: Node3D

func setup(model_path: String, path_points: Array, start_index: int, rng: RandomNumberGenerator) -> void:
	add_to_group("damageable")
	add_to_group("peds")
	points = path_points
	_target = (start_index + 1) % points.size()
	position = points[start_index]
	base_speed = rng.randf_range(1.0, 1.6)
	speed = base_speed
	model = People.spawn(model_path)
	model.scale = Vector3.ONE * rng.randf_range(0.86, 0.95)
	add_child(model)
	anim = model.get_node_or_null("AnimationPlayer")
	if anim:
		for a in ["walk", "sprint"]:
			if anim.has_animation(a):
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		anim.play("walk")
		anim.speed_scale = speed / 1.4
		anim.seek(rng.randf() * 1.0, true)

## Coup de feu ou bagarre à proximité.
func panic(_from: Vector3) -> void:
	if not alive:
		return
	if _panic <= 0.0 and anim and anim.has_animation("sprint"):
		anim.play("sprint", 0.1)
		anim.speed_scale = 1.0
		# demi-tour une fois sur deux
		if randf() < 0.5:
			_target = (_target + points.size() - 1) % points.size()
	_panic = 7.0
	speed = 5.0

func take_damage(amount: float, from: Vector3, by: Node = null) -> void:
	if not alive:
		return
	health -= amount
	if health <= 0.0:
		alive = false
		_dead_time = 0.0
		if anim and anim.has_animation("die"):
			anim.play("die", 0.05)
			anim.speed_scale = 1.0
		died.emit(self, by)
	else:
		panic(from)

func _process(delta: float) -> void:
	if points.is_empty():
		return
	if not alive:
		_dead_time += delta
		if _dead_time > 25.0:
			_revive()
		return
	if _panic > 0.0:
		_panic -= delta
		if _panic <= 0.0:
			speed = base_speed
			if anim:
				anim.play("walk", 0.3)
				anim.speed_scale = speed / 1.4
	var goal: Vector3 = points[_target]
	var to := goal - position
	to.y = 0
	if to.length() < 0.25:
		_target = (_target + 1) % points.size()
		return
	position += to.normalized() * minf(speed * delta, to.length())
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, 8.0 * delta))

func _revive() -> void:
	alive = true
	health = 30.0
	_panic = 0.0
	speed = base_speed
	position = points[randi() % points.size()]
	_target = (_target + 1) % points.size()
	if anim:
		anim.play("walk")
		anim.speed_scale = speed / 1.4
