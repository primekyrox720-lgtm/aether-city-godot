extends CharacterBody3D
## Membre de gang : traîne sur son spot, attaque le joueur quand il approche ou se fait
## agresser. Armé (pistolet, tir imprécis) ou au corps à corps.

signal died(npc: Node3D, by: Node)

var alive := true
var health := 100.0
var armed := false
var home := Vector3.ZERO
var aggro := false
var player: Node3D
var model: Node3D
var anim: AnimationPlayer
var gun: Node3D
var _skel: Skeleton3D
var _hand_bone := -1
## pistolet dans la main droite (repère de l'os du bras), canon vers l'avant
var _cooldown := 0.0
var _lock := 0.0
var _gravity := 16.0

func setup(model_path: String, spot: Vector3, is_armed: bool, target: Node3D) -> void:
	add_to_group("damageable")
	add_to_group("hostile")
	home = spot
	armed = is_armed
	player = target
	position = spot
	collision_layer = 2   # pas sur la couche du décor : les traçantes du joueur ne s'y arrêtent pas
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new(); cap.radius = 0.35; cap.height = 1.75
	cs.shape = cap; cs.position.y = 0.875
	add_child(cs)
	model = (load(model_path) as PackedScene).instantiate()
	model.scale = Vector3.ONE * 2.6
	model.rotation.y = randf() * TAU
	add_child(model)
	anim = model.get_node_or_null("AnimationPlayer")
	if anim:
		for a in ["idle", "walk", "sprint", "holding-right"]:
			if anim.has_animation(a):
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
		anim.seek(randf(), true)
	if armed:
		_attach_gun()
	# bandana rouge = signe du gang
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new(); bm.top_radius = 0.27; bm.bottom_radius = 0.28; bm.height = 0.1; bm.radial_segments = 10
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.85, 0.05, 0.1)
	bm.material = m
	band.mesh = bm
	band.position = Vector3(0, 1.62, 0)
	add_child(band)

func _attach_gun() -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] if model.find_children("*", "Skeleton3D", true, false).size() > 0 else null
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

func take_damage(amount: float, _from: Vector3, by: Node = null) -> void:
	if not alive:
		return
	health -= amount
	aggro = true
	# alerte les copains
	for g in get_tree().get_nodes_in_group("hostile"):
		if g != self and (g as Node3D).global_position.distance_to(global_position) < 25.0:
			g.set("aggro", true)
	if health <= 0.0:
		alive = false
		remove_from_group("hostile")
		for c in get_children():
			if c is CollisionShape3D:
				c.disabled = true
		if anim and anim.has_animation("die"):
			anim.play("die", 0.05)
			anim.speed_scale = 1.0
		died.emit(self, by)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_cooldown -= delta
	_lock -= delta
	if not is_on_floor():
		velocity.y -= _gravity * delta
	var target_ok := player != null and player.visible and bool(player.get("alive"))
	var to := Vector3.ZERO
	var d := INF
	if target_ok:
		to = player.global_position - global_position
		to.y = 0
		d = to.length()
		if d < 16.0:
			aggro = true
	var move := Vector3.ZERO
	var next_anim := "holding-right" if armed else "idle"
	if aggro and target_ok:
		var want := 12.0 if armed else 1.2
		if d > want:
			move = to.normalized() * (4.2 if d > want + 4.0 else 2.2)
			next_anim = "sprint" if d > want + 4.0 else "walk"
		_face(to)
		if _cooldown <= 0.0:
			if armed and d < 26.0:
				_shoot(d)
			elif not armed and d < 1.7:
				_punch()
	elif aggro:
		# joueur en voiture ou mort : on retourne au spot
		var back := home - global_position; back.y = 0
		if back.length() > 1.0:
			move = back.normalized() * 2.0
			next_anim = "walk"
			_face(back)
	velocity.x = move.x
	velocity.z = move.z
	move_and_slide()
	if _lock <= 0.0 and anim and anim.current_animation != next_anim and anim.has_animation(next_anim):
		anim.play(next_anim, 0.15)
		anim.speed_scale = 1.0

func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(dir.x, dir.z), 0.2)

func _shoot(d: float) -> void:
	_cooldown = randf_range(0.7, 1.2)
	_lock = 0.3
	if anim and anim.has_animation("holding-right-shoot"):
		anim.play("holding-right-shoot", 0.05)
	var a := global_position + Vector3(0, 1.25, 0)
	var b := player.global_position + Vector3(0, 1.1, 0)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, [get_rid()]))
	if not hit.is_empty() and hit.collider != player:
		return  # pas de ligne de vue
	if randf() < clampf(0.65 - d / 50.0, 0.2, 0.55):
		player.call("take_damage", 8.0, global_position, self)
	else:
		b += Vector3(randf_range(-1.5, 1.5), randf_range(-0.5, 1.0), randf_range(-1.5, 1.5))
	Fx.tracer(get_parent(), a + (b - a).normalized() * 0.5, b, Color(1.0, 0.4, 0.3))

func _punch() -> void:
	_cooldown = 1.0
	_lock = 0.4
	if anim and anim.has_animation("attack-melee-right"):
		anim.play("attack-melee-right", 0.05)
	get_tree().create_timer(0.2).timeout.connect(func():
		if alive and is_instance_valid(player) and player.global_position.distance_to(global_position) < 2.0:
			player.call("take_damage", 9.0, global_position, self))
