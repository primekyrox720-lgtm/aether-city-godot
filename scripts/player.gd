extends CharacterBody3D
## Héros à la 3e personne : marche/course relative à la caméra, saut, poings et pistolet
## avec visée automatique (pensée pour le tactile), points de vie et mort.

signal fired(at: Vector3)          # un coup de feu (fait fuir les piétons)
signal died
signal hurt(amount: float)

const MODEL_PATH := "res://assets/mini-characters/character-male-a.glb"
const MODEL_SCALE := 2.6
const WEAPONS := ["fists", "pistol"]

@export var walk_speed := 2.4
@export var run_speed := 6.0
@export var accel := 18.0
@export var jump_velocity := 5.2
@export var gravity := 16.0

var camera_yaw := 0.0       # fourni par la caméra
var controls_enabled := true
var model: Node3D
var anim: AnimationPlayer
var gun: Node3D
var _skel: Skeleton3D
var _hand_bone := -1
## pistolet dans la main droite (repère de l'os du bras), canon vers l'avant
var health := 100.0
var max_health := 100.0
var alive := true
var weapon := 0             # index dans WEAPONS
var ammo := 36
var _coyote := 0.0
var _cooldown := 0.0
var _action_lock := 0.0     # durée pendant laquelle une anim d'attaque n'est pas interrompue
var _punch_left := false
var _aim_yaw_lock := 0.0
var _aim_yaw := 0.0

func _ready() -> void:
	add_to_group("player")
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
		for a in ["idle", "walk", "sprint", "drive", "fall", "holding-right"]:
			if anim.has_animation(a):
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
	_attach_gun()
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50)

func _attach_gun() -> void:
	var skel := _find_skeleton(model)
	if skel == null:
		return
	_skel = skel
	_hand_bone = skel.find_bone("arm-right")
	gun = (load("res://assets/weapons/pistol.glb") as PackedScene).instantiate()
	# posé dans l'espace du modèle, au bout de la main droite tendue (pose « holding-right »)
	gun.scale = Vector3.ONE * 0.26
	gun.rotation = Vector3(0, PI, 0)
	gun.position = Vector3(-0.10, 0.29, 0.33)
	model.add_child(gun)
	gun.visible = false

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null

func weapon_name() -> String:
	return WEAPONS[weapon]

func switch_weapon() -> void:
	weapon = (weapon + 1) % WEAPONS.size()
	if gun:
		gun.visible = weapon_name() == "pistol"

func _physics_process(delta: float) -> void:
	_cooldown -= delta
	_action_lock -= delta
	_aim_yaw_lock -= delta
	if not alive:
		velocity.x = move_toward(velocity.x, 0, 20 * delta)
		velocity.z = move_toward(velocity.z, 0, 20 * delta)
		velocity.y -= gravity * delta
		move_and_slide()
		return
	if not controls_enabled:
		return
	if Input.is_action_just_pressed("switch_weapon"):
		switch_weapon()
	if Input.is_action_pressed("attack") and _cooldown <= 0.0:
		_attack()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var strength := minf(input.length(), 1.0)
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, camera_yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var running := strength > 0.75 or Input.is_action_pressed("sprint")
	var speed := run_speed if running else walk_speed
	if _action_lock > 0.0:
		speed *= 0.35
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

	# orientation du modèle (le modèle Kenney regarde vers +Z) : vers la cible pendant un tir
	var hv := Vector2(velocity.x, velocity.z)
	if _aim_yaw_lock > 0.0:
		model.rotation.y = lerp_angle(model.rotation.y, _aim_yaw, minf(1.0, 20.0 * delta))
	elif hv.length() > 0.3:
		var yaw := atan2(velocity.x, velocity.z)
		model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, 12.0 * delta))
	_update_animation(hv.length())

# --- Combat -----------------------------------------------------------------------------

func facing() -> Vector3:
	return Vector3(sin(model.rotation.y), 0, cos(model.rotation.y))

## Cible la plus pertinente devant le joueur (cône + distance + ligne de vue).
func find_target(max_dist: float, cone_deg: float) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	var fwd := facing()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input.length() < 0.1:
		fwd = Vector3(0, 0, -1).rotated(Vector3.UP, camera_yaw)  # immobile : là où regarde la caméra
	var origin := global_position + Vector3(0, 1.2, 0)
	var space := get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("damageable"):
		var t := n as Node3D
		if t == null or not t.get("alive"):
			continue
		var to := t.global_position - global_position
		to.y = 0
		var d := to.length()
		if d > max_dist or d < 0.01:
			continue
		var ang := rad_to_deg(fwd.angle_to(to / d))
		if ang > cone_deg:
			continue
		var q := PhysicsRayQueryParameters3D.create(origin, t.global_position + Vector3(0, 1.0, 0), 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.collider != t:
			continue
		# priorité aux ennemis armés et proches du centre
		var score := d + ang * 0.25 - (8.0 if t.is_in_group("hostile") else 0.0)
		if score < best_score:
			best_score = score
			best = t
	return best

func _attack() -> void:
	if weapon_name() == "pistol" and ammo > 0:
		_shoot()
	else:
		_punch()

func _punch() -> void:
	_cooldown = 0.5
	_action_lock = 0.4
	_punch_left = not _punch_left
	var a := "attack-melee-left" if _punch_left else "attack-melee-right"
	if anim and anim.has_animation(a):
		anim.play(a, 0.05)
		anim.speed_scale = 1.6
	var t := find_target(2.2, 70.0)
	if t:
		_face(t.global_position)
		get_tree().create_timer(0.15).timeout.connect(func():
			if is_instance_valid(t) and t.get("alive") and t.global_position.distance_to(global_position) < 2.6:
				t.call("take_damage", 22.0, global_position, self))

func _shoot() -> void:
	_cooldown = 0.4
	_action_lock = 0.3
	ammo -= 1
	if anim and anim.has_animation("holding-right-shoot"):
		anim.play("holding-right-shoot", 0.05)
		anim.speed_scale = 1.5
	var t := find_target(38.0, 55.0)
	var muzzle := global_position + Vector3(0, 1.25, 0)
	var end: Vector3
	if t:
		_face(t.global_position)
		end = t.global_position + Vector3(0, 1.1, 0)
		var dist := global_position.distance_to(t.global_position)
		if randf() < clampf(1.05 - dist / 60.0, 0.5, 0.97):
			t.call("take_damage", 34.0, global_position, self)
		else:
			end += Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1))
	else:
		var f := facing() if Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.1 else Vector3(0, 0, -1).rotated(Vector3.UP, camera_yaw)
		_face(global_position + f)
		end = muzzle + f * 40.0
		var q := PhysicsRayQueryParameters3D.create(muzzle, end, 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			end = hit.position
	muzzle += facing() * 0.5
	Fx.tracer(get_parent(), muzzle, end, Color(1.0, 0.85, 0.4))
	fired.emit(global_position)

func _face(p: Vector3) -> void:
	var to := p - global_position
	_aim_yaw = atan2(to.x, to.z)
	_aim_yaw_lock = 0.45

func take_damage(amount: float, _from: Vector3, _by: Node = null) -> void:
	if not alive:
		return
	health -= amount
	hurt.emit(amount)
	if health <= 0.0:
		health = 0.0
		alive = false
		if anim and anim.has_animation("die"):
			anim.play("die", 0.1)
			anim.speed_scale = 1.0
		died.emit()

func respawn(at: Vector3) -> void:
	alive = true
	health = max_health
	global_position = at
	velocity = Vector3.ZERO
	if anim:
		anim.play("idle")

func _update_animation(hspeed: float) -> void:
	if anim == null or _action_lock > 0.0:
		return
	var next := "idle"
	if weapon_name() == "pistol" and gun:
		next = "holding-right"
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
