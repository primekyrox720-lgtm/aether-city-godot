extends Node3D
## Génère un quartier en grille : routes (MultiMesh), bâtiments avec LOD (visibility ranges),
## collisions simplifiées (boîtes) et sol. Tout est déterministe grâce à la graine.

const TILE := 8.0            # taille d'une case en mètres
const N := 37                # cases par côté (~296 m)
const ROAD_EVERY := 6        # une route toutes les 6 cases -> pâtés de 5x5 cases (40 m)
const LOD_DISTANCE := 70.0   # au-delà : version basse définition des bâtiments
const BUILDINGS := ["a","b","c","d","e","f","g","h","i","j","k","l","m","n"]
const SKYSCRAPERS := ["a","b","c","d","e"]

@export var seed_value := 1337

var rng := RandomNumberGenerator.new()
var _static: StaticBody3D
var _mesh_cache := {}

## Positions utiles pour le gameplay
var garage_position := Vector3.ZERO
var car_spawn := Vector3.ZERO
var player_spawn := Vector3.ZERO
var sidewalk_paths: Array = []   # liste de [Vector3 a, Vector3 b] pour les piétons

func _ready() -> void:
	rng.seed = seed_value
	_static = StaticBody3D.new()
	_static.name = "CityCollision"
	add_child(_static)
	_build_ground()
	_build_roads()
	_build_blocks()
	_build_bounds()
	var half := (N - 1) * TILE * 0.5
	player_spawn = to_world(ROAD_EVERY * 3, ROAD_EVERY * 3 - 1) + Vector3(0, 0.1, 0)
	car_spawn = to_world(ROAD_EVERY * 3, ROAD_EVERY * 3 - 2) + Vector3(1.8, 0.6, 0)
	garage_position = to_world(ROAD_EVERY * 5 + 3, ROAD_EVERY * 1 + 3)

func to_world(i: int, j: int) -> Vector3:
	var half := (N - 1) * TILE * 0.5
	return Vector3(i * TILE - half, 0.0, j * TILE - half)

func is_road(i: int, j: int) -> bool:
	return i % ROAD_EVERY == 0 or j % ROAD_EVERY == 0

# --- Chargement des maillages des .glb -------------------------------------------------

## Renvoie [Mesh, Transform3D local] du premier MeshInstance3D d'un glb.
func _mesh_of(path: String) -> Array:
	if _mesh_cache.has(path):
		return _mesh_cache[path]
	var scene: PackedScene = load(path)
	var root := scene.instantiate()
	var result := []
	var stack := [root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var t := Transform3D()
			var q: Node = n
			while q != root:
				t = (q as Node3D).transform * t
				q = q.get_parent()
			result = [(n as MeshInstance3D).mesh, t]
			break
		for c in n.get_children():
			stack.append(c)
	root.free()
	_mesh_cache[path] = result
	return result

# --- Sol --------------------------------------------------------------------------------

func _build_ground() -> void:
	var size := N * TILE + 200.0
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/concrete_floor_worn_001_diff_1k.jpg")
	mat.roughness_texture = load("res://assets/textures/concrete_floor_worn_001_rough_1k.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/concrete_floor_worn_001_nor_gl_1k.jpg")
	mat.uv1_scale = Vector3(size / 4.0, size / 4.0, 1)
	mat.albedo_color = Color(0.85, 0.85, 0.85)
	mi.material_override = mat
	mi.position.y = -0.01
	mi.name = "Ground"
	add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size, 1.0, size)
	cs.shape = box
	cs.position.y = -0.5
	_static.add_child(cs)

# --- Routes (MultiMesh : 1 draw call par type de tuile) --------------------------------

func _build_roads() -> void:
	var groups := {
		"straight": {"path": "res://assets/city-roads/road-straight.glb", "items": []},
		"crossroad": {"path": "res://assets/city-roads/road-crossroad.glb", "items": []},
	}
	for i in N:
		for j in N:
			if not is_road(i, j):
				continue
			var on_i := i % ROAD_EVERY == 0
			var on_j := j % ROAD_EVERY == 0
			var basis := Basis()
			var kind := "straight"
			if on_i and on_j:
				kind = "crossroad"
			elif on_i:
				# route orientée le long de Z
				basis = Basis(Vector3.UP, PI * 0.5)
			groups[kind]["items"].append(Transform3D(basis, to_world(i, j)))
	for kind in groups:
		var g = groups[kind]
		var md := _mesh_of(g["path"])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = md[0]
		mm.instance_count = g["items"].size()
		var scale_t := Transform3D(Basis.from_scale(Vector3(TILE, 1.0, TILE)), Vector3(0, 0.005, 0))
		for k in g["items"].size():
			mm.set_instance_transform(k, g["items"][k] * scale_t * md[1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = "Roads_" + kind
		add_child(mmi)

# --- Pâtés de maisons -------------------------------------------------------------------

func _build_blocks() -> void:
	var blocks := (N - 1) / ROAD_EVERY
	for bi in blocks:
		for bj in blocks:
			var i0 := bi * ROAD_EVERY + 1
			var j0 := bj * ROAD_EVERY + 1
			var center := to_world(i0 + 2, j0 + 2)
			# Bloc du garage (mission) : on le laisse en parking ouvert
			if bi == 5 and bj == 1:
				continue
			# Bloc de départ : petit square sans bâtiments au centre
			for di in 5:
				for dj in 5:
					var border := di == 0 or dj == 0 or di == 4 or dj == 4
					if border:
						_place_border_building(i0 + di, j0 + dj, di, dj, center)
			if rng.randf() < 0.65:
				var sp := "res://assets/city-commercial/building-skyscraper-%s.glb" % SKYSCRAPERS[rng.randi() % SKYSCRAPERS.size()]
				_place_building(sp, "", center, rng.randi() % 4 * PI * 0.5, _fit_scale(sp, TILE * rng.randf_range(1.8, 2.3)))
			# trottoirs pour les piétons : le long du bord du pâté
			var h := 2.5 * TILE + 1.2
			var c := center
			sidewalk_paths.append([c + Vector3(-h, 0, -h), c + Vector3(h, 0, -h)])
			sidewalk_paths.append([c + Vector3(h, 0, -h), c + Vector3(h, 0, h)])
			sidewalk_paths.append([c + Vector3(h, 0, h), c + Vector3(-h, 0, h)])
			sidewalk_paths.append([c + Vector3(-h, 0, h), c + Vector3(-h, 0, -h)])

func _place_border_building(i: int, j: int, di: int, dj: int, center: Vector3) -> void:
	if rng.randf() < 0.12:
		return # trou : ruelle / espace vide
	var pos := to_world(i, j)
	# façade (+Z du modèle) tournée vers la route la plus proche
	var dir := Vector3.ZERO
	if dj == 0: dir = Vector3(0, 0, -1)
	elif dj == 4: dir = Vector3(0, 0, 1)
	elif di == 0: dir = Vector3(-1, 0, 0)
	else: dir = Vector3(1, 0, 0)
	if (di == 0 or di == 4) and (dj == 0 or dj == 4) and rng.randf() < 0.5:
		dir = Vector3(-1 if di == 0 else 1, 0, 0)
	var yaw := atan2(dir.x, dir.z)
	var letter: String = BUILDINGS[rng.randi() % BUILDINGS.size()]
	var path := "res://assets/city-commercial/building-%s.glb" % letter
	_place_building(path, "res://assets/city-commercial/low-detail-building-%s.glb" % letter, pos, yaw, _fit_scale(path, TILE * 0.96))

## Échelle pour que l'emprise au sol du modèle tienne dans `footprint` mètres.
func _fit_scale(path: String, footprint: float) -> float:
	var md := _mesh_of(path)
	var ab: AABB = md[1] * (md[0] as Mesh).get_aabb()
	return footprint / maxf(ab.size.x, ab.size.z)

func _place_building(path: String, low_path: String, pos: Vector3, yaw: float, s: float) -> void:
	var md := _mesh_of(path)
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), pos) * md[1]
	var mi := MeshInstance3D.new()
	mi.mesh = md[0]
	mi.transform = xf
	add_child(mi)
	if low_path != "" and ResourceLoader.exists(low_path):
		mi.visibility_range_end = LOD_DISTANCE
		mi.visibility_range_end_margin = 4.0
		var lmd := _mesh_of(low_path)
		var low := MeshInstance3D.new()
		low.mesh = lmd[0]
		low.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), pos) * lmd[1]
		low.visibility_range_begin = LOD_DISTANCE
		low.visibility_range_begin_margin = 4.0
		low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(low)
	# collision : boîte englobante
	var aabb: AABB = xf * md[0].get_aabb()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = aabb.size
	cs.shape = box
	cs.position = aabb.get_center()
	_static.add_child(cs)

func _build_bounds() -> void:
	var half := (N * TILE) * 0.5 + 2.0
	for side in 4:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(half * 2.0, 20.0, 1.0)
		cs.shape = box
		cs.position = Basis(Vector3.UP, side * PI * 0.5) * Vector3(0, 10, half)
		cs.rotation.y = side * PI * 0.5
		_static.add_child(cs)
	# silhouettes au loin (basse définition, sans collision ni ombre)
	for k in 48:
		var ang := k * TAU / 48.0
		var r := half + rng.randf_range(20.0, 60.0)
		var md := _mesh_of("res://assets/city-commercial/low-detail-building-%s.glb" % BUILDINGS[rng.randi() % BUILDINGS.size()])
		var mi := MeshInstance3D.new()
		mi.mesh = md[0]
		var s := TILE * rng.randf_range(1.2, 2.2)
		mi.transform = Transform3D(Basis(Vector3.UP, -ang).scaled(Vector3(s, s * rng.randf_range(1.0, 2.5), s)), Vector3(cos(ang) * r, 0, sin(ang) * r)) * md[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
