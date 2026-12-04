extends Node3D
## Piéton simple : marche en boucle sur le trottoir d'un pâté de maisons.
## (Placeholder avant un vrai NavigationAgent3D à l'étape 5.)

var points: Array = []
var speed := 1.3
var _target := 0
var anim: AnimationPlayer

func setup(model_path: String, path_points: Array, start_index: int, rng: RandomNumberGenerator) -> void:
	points = path_points
	_target = (start_index + 1) % points.size()
	position = points[start_index]
	speed = rng.randf_range(1.0, 1.6)
	var model: Node3D = (load(model_path) as PackedScene).instantiate()
	model.scale = Vector3.ONE * 2.5
	add_child(model)
	anim = model.get_node_or_null("AnimationPlayer")
	if anim and anim.has_animation("walk"):
		anim.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
		anim.play("walk")
		anim.speed_scale = speed / 2.2
		anim.seek(rng.randf() * 1.0, true)

func _process(delta: float) -> void:
	if points.is_empty():
		return
	var goal: Vector3 = points[_target]
	var to := goal - position
	to.y = 0
	if to.length() < 0.2:
		_target = (_target + 1) % points.size()
		return
	var step := to.normalized() * speed * delta
	position += step
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, 8.0 * delta))
