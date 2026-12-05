extends Node3D
## Neon Bay : point d'entrée. Ambiance coucher de soleil, ville côtière, joueur armé,
## voiture, piétons, gang de la plage, ramassables, HUD, missions et réglages de qualité.

const CHAR_MODELS := ["character-female-a","character-female-b","character-female-c","character-female-d",
	"character-female-e","character-female-f","character-male-b","character-male-d",
	"character-male-e","character-male-f"]
const GANG_MODELS := ["character-male-b", "character-male-d", "character-male-f", "character-female-e"]
const MISSION_TIME := 90.0
## Paliers de qualité. "Bas" vise un téléphone d'entrée de gamme (ex. Moto G7 Power / Adreno 506) à 30 FPS.
const QUALITY := [
	{"name": "Bas", "scale": 0.75, "shadows": false, "shadow_dist": 0.0, "shadow_size": 1024, "msaa": Viewport.MSAA_DISABLED, "glow": false, "fps": 30, "peds": 14, "far": 260.0},
	{"name": "Moyen", "scale": 0.85, "shadows": true, "shadow_dist": 50.0, "shadow_size": 1024, "msaa": Viewport.MSAA_DISABLED, "glow": true, "fps": 60, "peds": 24, "far": 400.0},
	{"name": "Haut", "scale": 1.0, "shadows": true, "shadow_dist": 80.0, "shadow_size": 2048, "msaa": Viewport.MSAA_2X, "glow": true, "fps": 60, "peds": 30, "far": 600.0},
]

@onready var city: Node3D = $City
@onready var rig: Node3D = $CameraRig
@onready var sun: DirectionalLight3D = $Sun
@onready var env: WorldEnvironment = $WorldEnvironment
@onready var touch: Control = $UI/TouchControls
@onready var info: Label = $UI/Info
@onready var mission_label: Label = $UI/Mission
@onready var quality_btn: Button = $UI/QualityButton

var player: CharacterBody3D
var car: VehicleBody3D
var garage: Area3D
var driving := false
var quality_index := 1
var mission_state := "go_to_car"   # go_to_car -> drive -> gang -> free
var mission_timer := MISSION_TIME
var money := 0
var gang_left := 0
var pickups: Array = []            # [Node3D, type]
var _fps_timer := 0.0
var _hud: Dictionary = {}
var _hurt_flash := 0.0
var _respawn_timer := -1.0
var _toast_timer := 0.0

func _ready() -> void:
	_setup_input()
	_setup_environment()
	var args := OS.get_cmdline_user_args()
	quality_index = 0 if OS.has_feature("mobile") else 1
	if "--quality-high" in args: quality_index = 2
	if "--quality-low" in args: quality_index = 0
	player = preload("res://scripts/player.gd").new()
	player.name = "Player"
	add_child(player)
	player.global_position = city.player_spawn
	player.fired.connect(_on_shot_fired)
	player.hurt.connect(func(_a): _hurt_flash = 0.5)
	player.died.connect(_on_player_died)
	car = preload("res://scripts/car.gd").new()
	car.name = "Car"
	add_child(car)
	car.global_position = city.car_spawn
	car.rotation.y = PI  # face au nord
	_spawn_marker()
	_spawn_pedestrians(QUALITY[quality_index]["peds"])
	_spawn_gang()
	_spawn_pickups()
	rig.target = player
	rig.yaw = 0.0  # regarde vers le nord, comme la voiture
	rig.snap()
	touch.look.connect(rig.add_look)
	touch.visible = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or "--touch-ui" in args
	_build_hud()
	apply_quality(quality_index)
	quality_btn.pressed.connect(func(): apply_quality((quality_index + 1) % QUALITY.size()))
	_update_mission_text()
	_toast("Bienvenue à Neon Bay")

func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_Z, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_Q, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "interact": [KEY_E, KEY_F], "sprint": [KEY_SHIFT],
		"attack": [KEY_R, KEY_CTRL, KEY_ENTER], "switch_weapon": [KEY_TAB, KEY_X],
	}
	var axes := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
		"attack": [JOY_AXIS_TRIGGER_RIGHT, 1.0]}
	var buttons := {"jump": JOY_BUTTON_A, "interact": JOY_BUTTON_Y, "sprint": JOY_BUTTON_LEFT_STICK,
		"attack": JOY_BUTTON_X, "switch_weapon": JOY_BUTTON_RIGHT_SHOULDER}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.15)
		for k in keys[action]:
			var e := InputEventKey.new(); e.physical_keycode = k
			InputMap.action_add_event(action, e)
		if axes.has(action):
			var j := InputEventJoypadMotion.new(); j.axis = axes[action][0]; j.axis_value = axes[action][1]
			InputMap.action_add_event(action, j)
		if buttons.has(action):
			var b := InputEventJoypadButton.new(); b.button_index = buttons[action]
			InputMap.action_add_event(action, b)

func _setup_environment() -> void:
	var e := Environment.new()
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/hdri/qwantani_dusk_2_puresky_1k.hdr")
	sky_mat.energy_multiplier = 1.1
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.sky_rotation = Vector3(0, deg_to_rad(-80), 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.ambient_light_energy = 1.3
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.15
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_bloom = 0.08
	e.glow_hdr_threshold = 1.1
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color(0.98, 0.62, 0.55)
	e.fog_depth_begin = 80.0
	e.fog_depth_end = 300.0
	e.fog_density = 1.0
	e.fog_sky_affect = 0.0
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.22
	e.adjustment_contrast = 1.06
	env.environment = e
	# soleil bas à l'ouest, lumière chaude
	sun.rotation_degrees = Vector3(-22, 100, 0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.72, 0.5)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2

func apply_quality(i: int) -> void:
	quality_index = i
	var q: Dictionary = QUALITY[i]
	var vp := get_viewport()
	vp.scaling_3d_scale = q["scale"]
	vp.msaa_3d = q["msaa"]
	sun.shadow_enabled = q["shadows"]
	sun.directional_shadow_max_distance = maxf(q["shadow_dist"], 1.0)
	RenderingServer.directional_shadow_atlas_set_size(q["shadow_size"], true)
	env.environment.glow_enabled = q["glow"]
	env.environment.fog_depth_end = minf(300.0, q["far"] - 20.0)
	rig.cam.far = q["far"]
	Engine.max_fps = q["fps"]
	quality_btn.text = "Qualité : %s" % q["name"]

# --- Monde ------------------------------------------------------------------------------

func _spawn_marker() -> void:
	garage = Area3D.new()
	garage.name = "Marker"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new(); box.size = Vector3(10, 4, 10)
	cs.shape = box; cs.position.y = 2
	garage.add_child(cs)
	var marker := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 5.0; cyl.bottom_radius = 5.0; cyl.height = 0.08
	marker.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.2, 0.7, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = m
	marker.position.y = 0.05
	garage.add_child(marker)
	var beam := MeshInstance3D.new()
	var bc := CylinderMesh.new(); bc.top_radius = 0.4; bc.bottom_radius = 0.4; bc.height = 30
	beam.mesh = bc; beam.material_override = m; beam.position.y = 15
	garage.add_child(beam)
	add_child(garage)
	garage.global_position = city.beach_marker

func _spawn_pedestrians(count: int) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var paths: Array = city.sidewalk_paths
	for k in count:
		var block := rng.randi() % (paths.size() / 4)
		var loop := [paths[block * 4][0], paths[block * 4 + 1][0], paths[block * 4 + 2][0], paths[block * 4 + 3][0]]
		var p := preload("res://scripts/pedestrian.gd").new()
		add_child(p)
		p.setup("res://assets/mini-characters/%s.glb" % CHAR_MODELS[rng.randi() % CHAR_MODELS.size()], loop, rng.randi() % 4, rng)
		p.died.connect(_on_npc_died)

func _spawn_gang() -> void:
	gang_left = 0
	for k in city.gang_spots.size():
		var g := preload("res://scripts/gang.gd").new()
		add_child(g)
		g.setup("res://assets/mini-characters/%s.glb" % GANG_MODELS[k % GANG_MODELS.size()], city.gang_spots[k], k % 2 == 0, player)
		g.died.connect(_on_npc_died)
		gang_left += 1

func _spawn_pickups() -> void:
	for s in city.pickup_spots:
		_add_pickup(s[0], s[1])

func _add_pickup(pos: Vector3, kind: String, value := 0) -> void:
	var colors := {"ammo": Color(1.0, 0.75, 0.1), "health": Color(1.0, 0.2, 0.3), "cash": Color(0.2, 1.0, 0.4)}
	var texts := {"ammo": "MUNITIONS", "health": "SANTÉ", "cash": "$"}
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new(); box.size = Vector3(0.45, 0.45, 0.45)
	var m := StandardMaterial3D.new()
	m.albedo_color = colors[kind]
	m.emission_enabled = true; m.emission = colors[kind]; m.emission_energy_multiplier = 1.5
	box.material = m
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	var l := Label3D.new()
	l.text = texts[kind] if value == 0 else "$%d" % value
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 48; l.pixel_size = 0.006; l.outline_size = 10
	l.modulate = colors[kind]
	l.position.y = 0.6
	l.no_depth_test = false
	n.add_child(l)
	add_child(n)
	n.global_position = pos
	pickups.append([n, kind, value])

# --- Boucle -----------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("interact") and player.alive:
		if driving:
			_exit_car()
		elif player.global_position.distance_to(car.global_position) < 4.5:
			_enter_car()
	if not driving:
		player.camera_yaw = rig.yaw
	if driving:
		_check_run_over()
	_check_pickups(delta)
	_update_mission(delta)
	if _respawn_timer > 0.0:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()

func _check_run_over() -> void:
	var v := car.linear_velocity.length()
	if v < 4.0:
		return
	var cp := car.global_position
	for n in get_tree().get_nodes_in_group("damageable"):
		var t := n as Node3D
		if not t.get("alive"):
			continue
		var d := t.global_position - cp
		d.y = 0
		if d.length() < 2.4:
			t.call("take_damage", 200.0, cp, player)

func _check_pickups(delta: float) -> void:
	var pp := player.global_position
	for k in range(pickups.size() - 1, -1, -1):
		var n: Node3D = pickups[k][0]
		n.rotate_y(delta * 2.0)
		if driving or not player.alive or n.global_position.distance_to(pp + Vector3(0, 0.6, 0)) > 1.4:
			continue
		var kind: String = pickups[k][1]
		match kind:
			"ammo":
				player.ammo += 24
				_toast("+24 munitions")
			"health":
				if player.health >= player.max_health:
					continue
				player.health = player.max_health
				_toast("Santé au max")
			"cash":
				var v: int = pickups[k][2] if pickups[k][2] > 0 else 250
				money += v
				_toast("+$%d" % v)
		n.queue_free()
		pickups.remove_at(k)
		# les munitions et la santé réapparaissent au même endroit
		if kind != "cash":
			var pos := n.global_position
			get_tree().create_timer(45.0).timeout.connect(func(): _add_pickup(pos, kind))

func _on_shot_fired(at: Vector3) -> void:
	for p in get_tree().get_nodes_in_group("peds"):
		if (p as Node3D).global_position.distance_to(at) < 30.0:
			p.call("panic", at)

func _on_npc_died(npc: Node3D, by: Node) -> void:
	if npc.is_in_group("peds"):
		if by == player:
			_add_pickup(npc.global_position + Vector3(0, 0.4, 0), "cash", 10 + randi() % 30)
		_on_shot_fired(npc.global_position)
	else:
		gang_left -= 1
		_add_pickup(npc.global_position + Vector3(0, 0.4, 0), "cash", 60 + randi() % 60)
		if mission_state == "gang" and gang_left <= 0:
			mission_state = "free"
			money += 500
			_toast("Plage libérée ! +$500")

func _on_player_died() -> void:
	_toast("ÉLIMINÉ")
	_respawn_timer = 3.5

func _respawn() -> void:
	var lost := mini(money, 100)
	money -= lost
	player.respawn(city.player_spawn)
	rig.target = player
	rig.snap()
	_toast("Hôpital : -$%d" % lost)
	# le gang se calme
	for g in get_tree().get_nodes_in_group("hostile"):
		g.set("aggro", false)

func _enter_car() -> void:
	driving = true
	player.set_in_vehicle(true)
	car.active = true
	rig.target = car
	rig.driving = true
	touch.set_driving(true)
	if mission_state == "go_to_car":
		mission_state = "drive"
		mission_timer = MISSION_TIME

func _exit_car() -> void:
	if car.linear_velocity.length() > 4.0:
		return  # trop rapide pour sortir
	driving = false
	car.active = false
	var side := car.global_transform.basis.x.normalized()
	player.global_position = car.global_position + side * 2.2 + Vector3(0, 0.2, 0)
	player.set_in_vehicle(false)
	rig.target = player
	rig.driving = false
	touch.set_driving(false)

func _update_mission(delta: float) -> void:
	if mission_state == "drive":
		mission_timer -= delta
		if garage.overlaps_body(car) and car.linear_velocity.length() < 3.0:
			mission_state = "gang"
			if mission_timer > 0.0:
				var bonus := 100 + int(mission_timer) * 3
				money += bonus
				_toast("Arrivé à la plage ! +$%d" % bonus)
			garage.visible = false
			garage.monitoring = false
		elif mission_timer <= 0.0:
			mission_timer = 0.0
	_update_mission_text()

func _update_mission_text() -> void:
	match mission_state:
		"go_to_car": mission_label.text = "Mission : monte dans la voiture (bouton Monter / E)"
		"drive":
			var d := car.global_position.distance_to(garage.global_position)
			if mission_timer > 0.0:
				mission_label.text = "File à la plage (balise rose) : %d s pour le bonus · %d m" % [ceili(mission_timer), d]
			else:
				mission_label.text = "File à la plage (balise rose) · %d m" % d
		"gang": mission_label.text = "Le gang des Vipères tient la plage : élimine-les (%d restants)" % gang_left
		"free": mission_label.text = "Neon Bay est à toi. Balade-toi librement."

# --- HUD --------------------------------------------------------------------------------

func _build_hud() -> void:
	var ui: CanvasLayer = $UI
	var flash := ColorRect.new()
	flash.color = Color(1, 0, 0, 0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(flash)
	ui.move_child(flash, 0)
	_hud["flash"] = flash
	var money_l := _hud_label(ui, 34, Color(0.35, 1.0, 0.5))
	money_l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	money_l.position = Vector2(-260, 66)
	money_l.size = Vector2(240, 44)
	money_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud["money"] = money_l
	var weapon_l := _hud_label(ui, 22, Color(1, 1, 1))
	weapon_l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	weapon_l.position = Vector2(-300, 110)
	weapon_l.size = Vector2(280, 30)
	weapon_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud["weapon"] = weapon_l
	var bar := ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bar.position = Vector2(-240, 146)
	bar.size = Vector2(220, 16)
	bar.show_percentage = false
	bar.max_value = 100
	var fill := StyleBoxFlat.new(); fill.bg_color = Color(1.0, 0.25, 0.45)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.5)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bar)
	_hud["health"] = bar
	var toast := _hud_label(ui, 40, Color(1.0, 0.45, 0.85))
	toast.anchor_left = 0.0; toast.anchor_right = 1.0
	toast.offset_left = 0; toast.offset_right = 0
	toast.offset_top = 110; toast.offset_bottom = 170
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud["toast"] = toast

func _hud_label(parent: Node, fs: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _toast(text: String) -> void:
	if _hud.has("toast"):
		_hud["toast"].text = text
		_hud["toast"].modulate.a = 1.0
	_toast_timer = 2.5

func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer > 0.5:
		_fps_timer = 0.0
		var t := "%d fps · %d draw calls" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
		if driving:
			t += " · %d km/h" % int(car.speed_kmh())
		info.text = t
	if _hud.is_empty():
		return
	_hud["money"].text = "$%08d" % money
	var pistol: bool = player.weapon_name() == "pistol"
	_hud["weapon"].text = ("Pistolet · %d" % player.ammo) if pistol else "Poings"
	_hud["health"].value = player.health
	touch.set_label("attack", "Tirer" if pistol and player.ammo > 0 else "Frapper")
	_hurt_flash = maxf(0.0, _hurt_flash - delta)
	(_hud["flash"] as ColorRect).color.a = _hurt_flash * 0.5 + (0.35 if not player.alive else 0.0)
	_toast_timer -= delta
	if _toast_timer < 0.6:
		_hud["toast"].modulate.a = clampf(_toast_timer / 0.6, 0.0, 1.0)
