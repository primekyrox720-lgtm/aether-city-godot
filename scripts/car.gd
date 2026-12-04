extends VehicleBody3D
## Voiture pilotable basée sur VehicleBody3D (Jolt). Les roues du modèle Kenney sont
## replacées sous des VehicleWheel3D pour tourner et braquer avec la physique.

const MODEL_PATH := "res://assets/car/sedan.glb"
const S := 1.8   # échelle du modèle : ~4,6 m de long

@export var max_engine_force := 3400.0
@export var max_brake := 120.0
@export var max_steer := 0.55
@export var max_speed := 28.0   # m/s (~100 km/h)

var active := false
var _steer := 0.0
var wheels: Array[VehicleWheel3D] = []

func _ready() -> void:
	mass = 1200.0
	can_sleep = false
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.15, 0)
	var model: Node3D = (load(MODEL_PATH) as PackedScene).instantiate()
	model.scale = Vector3.ONE * S
	add_child(model)
	# collision : boîte autour de la carrosserie
	var body: MeshInstance3D = model.get_node("body")
	var aabb := body.get_aabb()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(aabb.size.x * 0.9, aabb.size.y * 0.55, aabb.size.z * 0.95) * S
	cs.shape = box
	cs.position = Vector3(0, (body.position.y + aabb.position.y + aabb.size.y * 0.5) * S, (body.position.z + aabb.position.z + aabb.size.z * 0.5) * S)
	add_child(cs)
	# roues
	for wname in ["wheel-front-left", "wheel-front-right", "wheel-back-left", "wheel-back-right"]:
		var wm: MeshInstance3D = model.get_node_or_null(wname)
		if wm == null:
			continue
		var wpos := model.transform * wm.position
		var w := VehicleWheel3D.new()
		w.name = wname
		w.position = wpos + Vector3(0, 0.05, 0)
		var front: bool = wname.contains("front")
		w.use_as_steering = front
		w.use_as_traction = not front
		w.wheel_radius = 0.3 * S
		w.wheel_rest_length = 0.15
		w.suspension_travel = 0.25
		w.suspension_stiffness = 55.0
		w.suspension_max_force = 20000.0
		w.damping_compression = 1.6
		w.damping_relaxation = 2.2
		w.wheel_friction_slip = 2.6 if front else 2.4
		w.wheel_roll_influence = 0.04
		add_child(w)
		var keep_basis := wm.transform.basis
		wm.get_parent().remove_child(wm)
		w.add_child(wm)
		wm.transform = Transform3D(keep_basis.scaled(Vector3.ONE * S), Vector3.ZERO)
		wheels.append(w)

func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer_in := 0.0
	var handbrake := false
	if active:
		var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		throttle = -v.y
		steer_in = -v.x
		handbrake = Input.is_action_pressed("jump")
	var fwd_speed := linear_velocity.dot(global_transform.basis.z)
	# braquage plus doux à haute vitesse
	var steer_limit := lerpf(max_steer, max_steer * 0.22, clampf(absf(fwd_speed) / max_speed, 0, 1))
	_steer = move_toward(_steer, steer_in * steer_limit, 2.5 * delta)
	steering = _steer
	var b := 0.0
	var force := 0.0
	if throttle > 0.05:
		if fwd_speed < -1.0: b = max_brake * throttle
		elif fwd_speed < max_speed: force = max_engine_force * throttle
	elif throttle < -0.05:
		if fwd_speed > 1.0: b = max_brake * -throttle
		elif fwd_speed > -8.0: force = max_engine_force * 0.6 * throttle
	else:
		b = 4.0 if active else 25.0  # frein moteur / frein de parking
	if handbrake:
		b = max_brake * 0.8
		for w in wheels:
			if not w.use_as_steering:
				w.engine_force = 0.0
	engine_force = force
	brake = b
	# frein à main : seulement les roues arrière perdent l'adhérence
	for w in wheels:
		if not w.use_as_steering:
			w.wheel_friction_slip = 1.1 if handbrake else 2.4

func speed_kmh() -> float:
	return linear_velocity.length() * 3.6
