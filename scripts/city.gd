extends Node3D
## Neon Bay : ville côtière années 80 générée en grille. Routes (MultiMesh), bâtiments pastel
## avec LOD, néons, palmiers (MultiMesh par zone), plage et océan à l'est.
## Collisions simplifiées (boîtes). Tout est déterministe grâce à la graine.

const TILE := 8.0            # taille d'une case en mètres
const N := 37                # cases par côté (~296 m)
const ROAD_EVERY := 6        # une route toutes les 6 cases -> pâtés de 5x5 cases (40 m)
const LOD_DISTANCE := 70.0   # au-delà : version basse définition des bâtiments
const BUILDINGS := ["a","b","c","d","e","f","g","h","i","j","k","l","m","n"]
const SKYSCRAPERS := ["a","b","c","d","e"]
const PASTELS := [Color(1.0, 0.78, 0.86), Color(0.74, 1.0, 0.9), Color(1.0, 0.86, 0.7), Color(0.86, 0.8, 1.0),
	Color(0.72, 0.94, 1.0), Color(1.0, 1.0, 1.0), Color(1.0, 0.96, 0.74)]
const NEONS := [Color(1.0, 0.15, 0.6), Color(0.1, 0.95, 1.0), Color(0.7, 0.25, 1.0)]
const PALMS := ["tree_palmTall", "tree_palmDetailedTall", "tree_palmBend", "tree_palm"]
const BEACH_X0 := 150.0      # début du sable (juste après Ocean Drive)
const WATER_X := 212.0       # ligne d'eau
const PALM_CHUNK := 80.0     # taille des zones de palmiers (culling par zone)

@export var seed_value := 1337

var rng := RandomNumberGenerator.new()
var _static: StaticBody3D
var _mesh_cache := {}

## Positions utiles pour le gameplay
var garage_position := Vector3.ZERO
var car_spawn := Vector3.ZERO
var player_spawn := Vector3.ZERO
var sidewalk_paths: Array = []   # liste de [Vector3 a, Vector3 b] pour les piétons
var beach_marker := Vector3.ZERO
var gang_spots: Array = []       # positions du gang sur la plage
var pickup_spots: Array = []     # [Vector3, type]
var _tint_cache := {}
var _palm_items := {}            # "type|chunk" -> Array[Transform3D]
var _neon_items := [[], [], []]

func _ready() -> void:
	rng.seed = seed_value
	_static = StaticBody3D.new()
	_static.name = "CityCollision"
	add_child(_static)
	beach_marker = Vector3(BEACH_X0 + 14.0, 0.0, -20.0)
	_build_ground()
	_build_roads()
	_build_blocks()
	_build_beach()
	_build_street_palms()
	_flush_palms()
	_flush_neons()
	_build_bounds()
	var half := (N - 1) * TILE * 0.5
	player_spawn = to_world(ROAD_EVERY * 3, ROAD_EVERY * 3 - 1) + Vector3(0, 0.1, 0)
	car_spawn = to_world(ROAD_EVERY * 3, ROAD_EVERY * 3 - 2) + Vector3(1.8, 0.6, 0)
	garage_position = to_world(ROAD_EVERY * 5 + 3, ROAD_EVERY * 1 + 3)
	for k in 6:
		gang_spots.append(Vector3(BEACH_X0 + 22.0 + (k % 3) * 9.0, 0.1, 10.0 + (k / 3) * 10.0 + k * 1.5))
	pickup_spots = [
		[player_spawn + Vector3(3, 0.6, 3), "ammo"], [to_world(18, 12) + Vector3(0, 0.6, 0), "health"],
		[Vector3(BEACH_X0 + 8, 0.6, -40), "ammo"], [Vector3(BEACH_X0 + 10, 0.6, 40), "health"],
		[to_world(6, 30) + Vector3(0, 0.6, 0), "ammo"], [to_world(30, 6) + Vector3(0, 0.6, 0), "cash"],
	]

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
	var x0 := -size * 0.5
	var width := BEACH_X0 + 0.5 - x0
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, size)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/concrete_floor_worn_001_diff_1k.jpg")
	mat.roughness_texture = load("res://assets/textures/concrete_floor_worn_001_rough_1k.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/concrete_floor_worn_001_nor_gl_1k.jpg")
	mat.uv1_scale = Vector3(width / 4.0, size / 4.0, 1)
	mat.albedo_color = Color(0.92, 0.86, 0.8)
	mi.material_override = mat
	mi.position = Vector3(x0 + width * 0.5, -0.01, 0)
	mi.name = "Ground"
	add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size + 200.0, 1.0, size)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	_static.add_child(cs)

# --- Plage et océan --------------------------------------------------------------------

func _build_beach() -> void:
	var size := N * TILE + 200.0
	var sand := StandardMaterial3D.new()
	sand.albedo_texture = load("res://assets/textures/aerial_beach_01_diff_1k.jpg")
	sand.roughness_texture = load("res://assets/textures/aerial_beach_01_rough_1k.jpg")
	sand.normal_enabled = true
	sand.normal_texture = load("res://assets/textures/aerial_beach_01_nor_gl_1k.jpg")
	sand.uv1_scale = Vector3(12, 40, 1)
	sand.albedo_color = Color(1.05, 0.95, 0.85)
	# partie plate puis pente douce qui plonge sous l'eau
	var flat := MeshInstance3D.new()
	var fp := PlaneMesh.new(); fp.size = Vector2(WATER_X - 6.0 - BEACH_X0, size)
	flat.mesh = fp; flat.material_override = sand
	flat.position = Vector3((BEACH_X0 + WATER_X - 6.0) * 0.5, 0.0, 0)
	flat.name = "Sand"
	add_child(flat)
	var slope := MeshInstance3D.new()
	var sp := PlaneMesh.new(); sp.size = Vector2(30.0, size)
	slope.mesh = sp; slope.material_override = sand
	slope.rotation.z = atan2(-1.5, 30.0)
	slope.position = Vector3(WATER_X - 6.0 + 15.0, -0.75, 0)
	add_child(slope)
	# océan : un seul plan subdivisé, shader léger (vagues + fresnel)
	var water := MeshInstance3D.new()
	var wp := PlaneMesh.new(); wp.size = Vector2(800, size + 400); wp.subdivide_width = 48; wp.subdivide_depth = 48
	water.mesh = wp
	var wm := ShaderMaterial.new()
	wm.shader = load("res://scripts/ocean.gdshader")
	water.material_override = wm
	water.position = Vector3(WATER_X - 8.0 + 400.0, -0.35, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.name = "Ocean"
	add_child(water)
	# palmiers sur la plage
	for k in 46:
		var p := Vector3(rng.randf_range(BEACH_X0 + 5.0, WATER_X - 14.0), 0, rng.randf_range(-size * 0.45, size * 0.45))
		if p.distance_to(beach_marker) < 9.0:
			continue
		_add_palm(p, rng.randf_range(6.0, 10.0))
	# bateaux au large (sans collision)
	var boats := ["boat-speed-a", "boat-sail-a", "boat-fishing-small", "boat-speed-a"]
	for k in boats.size():
		var md := _mesh_of("res://assets/boats/%s.glb" % boats[k])
		var b := MeshInstance3D.new()
		b.mesh = md[0]
		var s := 3.0
		b.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(WATER_X + 30.0 + k * 22.0, -0.5, -90.0 + k * 55.0)) * md[1]
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)

# --- Palmiers (MultiMesh regroupés par zone pour le culling) ---------------------------

func _add_palm(pos: Vector3, height: float, with_collision := true) -> void:
	var kind: String = PALMS[rng.randi() % PALMS.size()]
	var path := "res://assets/nature/%s.glb" % kind
	var md := _mesh_of(path)
	var ab: AABB = md[1] * (md[0] as Mesh).get_aabb()
	var s := height / maxf(ab.size.y, 0.01)
	var chunk := "%d_%d" % [floori(pos.x / PALM_CHUNK), floori(pos.z / PALM_CHUNK)]
	var key := kind + "|" + chunk
	if not _palm_items.has(key):
		_palm_items[key] = []
	_palm_items[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), pos) * md[1])
	if with_collision:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new(); cyl.radius = 0.3; cyl.height = 4.0
		cs.shape = cyl; cs.position = pos + Vector3(0, 2.0, 0)
		_static.add_child(cs)

func _build_street_palms() -> void:
	# Ocean Drive (bord de mer) des deux côtés + les deux grands boulevards
	var half := (N - 1) * TILE * 0.5
	var z := -half
	while z <= half:
		var j := roundi((z + half) / TILE)
		if j % ROAD_EVERY != 0:
			_add_palm(Vector3(half + 5.2, 0, z), rng.randf_range(7.0, 9.5))
			_add_palm(Vector3(half - 4.6, 0, z + 6.0), rng.randf_range(7.0, 9.5))
		z += 12.0
	for road: int in [ROAD_EVERY * 3]:
		var c: float = road * TILE - half
		var t := -half
		while t <= half:
			var k := roundi((t + half) / TILE)
			if k % ROAD_EVERY != 0:
				_add_palm(Vector3(c + 3.4, 0, t), rng.randf_range(6.0, 8.0))
				_add_palm(Vector3(t, 0, c - 3.4), rng.randf_range(6.0, 8.0))
			t += 16.0

func _flush_palms() -> void:
	for key in _palm_items:
		var kind: String = key.split("|")[0]
		var md := _mesh_of("res://assets/nature/%s.glb" % kind)
		var items: Array = _palm_items[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = md[0]
		mm.instance_count = items.size()
		for k in items.size():
			mm.set_instance_transform(k, items[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = 190.0
		mmi.name = "Palms_" + key.replace("|", "_")
		add_child(mmi)

func _flush_neons() -> void:
	for c in NEONS.size():
		var items: Array = _neon_items[c]
		if items.is_empty():
			continue
		var box := BoxMesh.new(); box.size = Vector3(1, 1, 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = NEONS[c] * 1.6
		box.material = m
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = items.size()
		for k in items.size():
			mm.set_instance_transform(k, items[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.name = "Neons_%d" % c
		add_child(mmi)

## Matériaux pastel partagés (un par couleur et par matériau d'origine => peu de variantes).
func _tinted(mat: Material, tint: int) -> Material:
	if mat == null or not (mat is BaseMaterial3D):
		return mat
	var key := "%d_%d" % [mat.get_instance_id(), tint]
	if not _tint_cache.has(key):
		var m: BaseMaterial3D = (mat as BaseMaterial3D).duplicate()
		m.albedo_color = m.albedo_color * PASTELS[tint]
		_tint_cache[key] = m
	return _tint_cache[key]

func _apply_tint(mi: MeshInstance3D, tint: int) -> void:
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, _tinted(mi.mesh.surface_get_material(s), tint))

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
	var ab := _place_building(path, "res://assets/city-commercial/low-detail-building-%s.glb" % letter, pos, yaw, _fit_scale(path, TILE * 0.96))
	if rng.randf() < 0.35:
		# enseigne néon horizontale sur la façade
		var front := absf(dir.dot(ab.size)) * 0.5 + 0.08
		var width := absf(dir.cross(Vector3.UP).dot(ab.size)) * rng.randf_range(0.55, 0.85)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(width, 0.32, 0.12))
		var h := clampf(ab.end.y - rng.randf_range(1.0, 3.0), 3.0, 30.0)
		var c := ab.get_center()
		_neon_items[rng.randi() % NEONS.size()].append(Transform3D(basis, Vector3(c.x, h, c.z) + dir * front))

## Échelle pour que l'emprise au sol du modèle tienne dans `footprint` mètres.
func _fit_scale(path: String, footprint: float) -> float:
	var md := _mesh_of(path)
	var ab: AABB = md[1] * (md[0] as Mesh).get_aabb()
	return footprint / maxf(ab.size.x, ab.size.z)

## Place un bâtiment (teinte pastel aléatoire) et renvoie sa boîte englobante.
func _place_building(path: String, low_path: String, pos: Vector3, yaw: float, s: float) -> AABB:
	var md := _mesh_of(path)
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), pos) * md[1]
	var tint := rng.randi() % PASTELS.size()
	var mi := MeshInstance3D.new()
	mi.mesh = md[0]
	mi.transform = xf
	_apply_tint(mi, tint)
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
		low.visibility_range_end = 260.0
		_apply_tint(low, tint)
		add_child(low)
	# collision : boîte englobante
	var aabb: AABB = xf * md[0].get_aabb()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = aabb.size
	cs.shape = box
	cs.position = aabb.get_center()
	_static.add_child(cs)
	return aabb

func _build_bounds() -> void:
	var half := (N * TILE) * 0.5 + 2.0
	var east := WATER_X + 2.0
	var walls := [
		[Vector3(-half, 10, 0), Vector3(1, 20, half * 2.0)],
		[Vector3(east, 10, 0), Vector3(1, 20, half * 2.0)],
		[Vector3((east - half) * 0.5, 10, -half), Vector3(east + half, 20, 1)],
		[Vector3((east - half) * 0.5, 10, half), Vector3(east + half, 20, 1)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = w[1]
		cs.shape = box
		cs.position = w[0]
		_static.add_child(cs)
	# silhouettes au loin, côté terre seulement (basse définition, sans collision ni ombre)
	for k in 48:
		var ang := PI * 0.5 + k * PI / 47.0
		var r := half + rng.randf_range(20.0, 60.0)
		var md := _mesh_of("res://assets/city-commercial/low-detail-building-%s.glb" % BUILDINGS[rng.randi() % BUILDINGS.size()])
		var mi := MeshInstance3D.new()
		mi.mesh = md[0]
		var s := TILE * rng.randf_range(1.2, 2.2)
		mi.transform = Transform3D(Basis(Vector3.UP, -ang).scaled(Vector3(s, s * rng.randf_range(1.0, 2.5), s)), Vector3(cos(ang) * r, 0, sin(ang) * r)) * md[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_tint(mi, rng.randi() % PASTELS.size())
		add_child(mi)
