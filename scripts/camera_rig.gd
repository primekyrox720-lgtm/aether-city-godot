extends Node3D
## Caméra 3e personne : suit une cible, orbite au doigt (moitié droite de l'écran) ou à
## la souris/manette, recule automatiquement derrière la voiture quand on conduit.

var target: Node3D
var driving := false
var yaw := 0.0
var pitch := -0.25
var _since_look := 10.0
@onready var arm: SpringArm3D = $SpringArm3D
@onready var cam: Camera3D = $SpringArm3D/Camera3D

func _ready() -> void:
	arm.spring_length = 5.0
	arm.margin = 0.3
	top_level = true

func add_look(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.006
	pitch = clampf(pitch - delta_px.y * 0.004, -1.1, 0.35)
	_since_look = 0.0

func _process(delta: float) -> void:
	if target == null:
		return
	_since_look += delta
	# stick droit de la manette
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() > 0.2:
		add_look(rs * 600.0 * delta)
	var height := 1.55
	var length := 3.8
	if driving:
		height = 1.6
		length = 9.0
		var body := target as RigidBody3D
		var spd := body.linear_velocity.length() if body else 0.0
		# revient derrière la voiture si on ne touche pas la caméra
		if _since_look > 1.5 and spd > 2.0:
			var car_yaw := target.global_transform.basis.get_euler().y + PI
			yaw = lerp_angle(yaw, car_yaw, minf(1.0, 2.5 * delta))
			pitch = lerpf(pitch, -0.22, minf(1.0, 2.0 * delta))
		length += clampf(spd * 0.08, 0.0, 2.5)
		cam.fov = lerpf(cam.fov, 70.0 + clampf(spd * 0.4, 0.0, 12.0), minf(1.0, 3.0 * delta))
	else:
		cam.fov = lerpf(cam.fov, 70.0, minf(1.0, 3.0 * delta))
	arm.spring_length = lerpf(arm.spring_length, length, minf(1.0, 4.0 * delta))
	var goal := target.global_position + Vector3(0, height, 0)
	global_position = global_position.lerp(goal, minf(1.0, 14.0 * delta))
	rotation = Vector3(pitch, yaw, 0)

func snap() -> void:
	if target:
		global_position = target.global_position + Vector3(0, 1.5, 0)
		rotation = Vector3(pitch, yaw, 0)
