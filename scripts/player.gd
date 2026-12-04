extends CharacterBody3D
## Personnage à la 3e personne : marche/course relative à la caméra, saut avec
## coyote time, animations Kenney (idle, walk, sprint, jump, fall).

const MODEL_PATH := "res://assets/mini-characters/character-male-a.glb"
const MODEL_SCALE := 2.6

@export var walk_speed := 2.4
@export var run_speed := 6.0
@export var accel := 18.0
@export var jump_velocity := 5.2
@export var gravity := 16.0

var camera_yaw := 0.0       # fourni par la caméra
var controls_enabled := true
var model: Node3D
var anim: AnimationPlayer
var _coyote := 0.0

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.75
	cs.name = "CollisionShape3D"
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	model = (load(MODEL_PATH) as PackedScene).instantiate()
	model.scale = Vector3.ONE * MODEL_SCALE
	add_child(model)
	anim = model.get_node_or_null("AnimationPlayer")
	if anim:
		for a in ["idle", "walk", "sprint", "drive", "fall"]:
			if anim.has_animation(a):
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50)

func _physics_process(delta: float) -> void:
	if not controls_enabled:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var strength := minf(input.length(), 1.0)
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, camera_yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var running := strength > 0.75 or Input.is_action_pressed("sprint")
	var speed := run_speed if running else walk_speed
	var target := Vector3.ZERO
	if dir.length() > 0.05:
		var k := 1.0 if running else clampf(strength / 0.75, 0.0, 1.0)
		target = dir.normalized() * speed * k
	var a := accel * (1.0 if is_on_floor() else 0.35)
	velocity.x = move_toward(velocity.x, target.x, a * delta)
	velocity.z = move_toward(velocity.z, target.z, a * delta)

	if is_on_floor():
		_coyote = 0.12
	else:
		_coyote -= delta
		velocity.y -= gravity * delta
	if Input.is_action_just_pressed("jump") and _coyote > 0.0:
		velocity.y = jump_velocity
		_coyote = 0.0
	move_and_slide()

	# orientation du modèle (le modèle Kenney regarde vers +Z)
	var hv := Vector2(velocity.x, velocity.z)
	if hv.length() > 0.3:
		var yaw := atan2(velocity.x, velocity.z)
		model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, 12.0 * delta))
	_update_animation(hv.length())

func _update_animation(hspeed: float) -> void:
	if anim == null:
		return
	var next := "idle"
	if not is_on_floor():
		next = "jump" if velocity.y > 0.5 else "fall"
	elif hspeed > 4.0:
		next = "sprint"
	elif hspeed > 0.3:
		next = "walk"
	if anim.current_animation != next and anim.has_animation(next):
		anim.play(next, 0.15)
	if next == "walk":
		anim.speed_scale = clampf(hspeed / walk_speed, 0.6, 1.6)
	else:
		anim.speed_scale = 1.0

## Cache/affiche le joueur quand il monte ou descend de voiture.
func set_in_vehicle(inside: bool) -> void:
	controls_enabled = not inside
	visible = not inside
	process_mode = Node.PROCESS_MODE_DISABLED if inside else Node.PROCESS_MODE_INHERIT
	velocity = Vector3.ZERO
	$CollisionShape3D.disabled = inside if has_node("CollisionShape3D") else false
