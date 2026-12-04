extends Node3D
## Point d'entrée du prototype : environnement, ville, joueur, voiture, caméra,
## contrôles tactiles, mission et réglages de qualité.

const CHAR_MODELS := ["character-female-a","character-female-b","character-female-c","character-female-d",
	"character-female-e","character-female-f","character-male-b","character-male-c","character-male-d",
	"character-male-e","character-male-f"]
const MISSION_TIME := 120.0
const QUALITY := [
	{"name": "Bas", "scale": 0.6, "shadow_dist": 40.0, "shadow_size": 1024, "msaa": Viewport.MSAA_DISABLED, "glow": false},
	{"name": "Moyen", "scale": 0.8, "shadow_dist": 60.0, "shadow_size": 2048, "msaa": Viewport.MSAA_DISABLED, "glow": true},
	{"name": "Haut", "scale": 1.0, "shadow_dist": 80.0, "shadow_size": 2048, "msaa": Viewport.MSAA_2X, "glow": true},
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
var mission_state := "go_to_car"   # go_to_car -> drive -> success / failed
var mission_timer := MISSION_TIME
var _fps_timer := 0.0

func _ready() -> void:
	_setup_input()
	_setup_environment()
	player = preload("res://scripts/player.gd").new()
	player.name = "Player"
	add_child(player)
	player.global_position = city.player_spawn
	car = preload("res://scripts/car.gd").new()
	car.name = "Car"
	add_child(car)
	car.global_position = city.car_spawn
	car.rotation.y = PI  # face au nord
	_spawn_garage()
	_spawn_pedestrians()
	rig.target = player
	rig.yaw = PI
	rig.snap()
	touch.look.connect(rig.add_look)
	var args := OS.get_cmdline_user_args()
	touch.visible = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or "--touch-ui" in args
	quality_index = 0 if OS.has_feature("mobile") else 1
	if "--quality-high" in args: quality_index = 2
	apply_quality(quality_index)
	quality_btn.pressed.connect(func(): apply_quality((quality_index + 1) % QUALITY.size()))
	_update_mission_text()

func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_Z, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_Q, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "interact": [KEY_E, KEY_F], "sprint": [KEY_SHIFT],
	}
	var axes := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0]}
	var buttons := {"jump": JOY_BUTTON_A, "interact": JOY_BUTTON_Y, "sprint": JOY_BUTTON_LEFT_STICK}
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
	sky_mat.panorama = load("res://assets/hdri/kloofendal_48d_partly_cloudy_puresky_1k.hdr")
	sky_mat.energy_multiplier = 1.0
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.ambient_light_energy = 1.0
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.35
	e.glow_bloom = 0.05
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Color(0.72, 0.8, 0.9)
	e.fog_depth_begin = 90.0
	e.fog_depth_end = 320.0
	e.fog_density = 1.0
	e.fog_sky_affect = 0.0
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.08
	e.adjustment_contrast = 1.05
	env.environment = e
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.96, 0.9)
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
	sun.directional_shadow_max_distance = q["shadow_dist"]
	RenderingServer.directional_shadow_atlas_set_size(q["shadow_size"], true)
	env.environment.glow_enabled = q["glow"]
	quality_btn.text = "Qualité : %s" % q["name"]

func _spawn_garage() -> void:
	garage = Area3D.new()
	garage.name = "Garage"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new(); box.size = Vector3(10, 4, 10)
	cs.shape = box; cs.position.y = 2
	garage.add_child(cs)
	var marker := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 5.0; cyl.bottom_radius = 5.0; cyl.height = 0.08
	marker.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.75, 0.1, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true; m.emission = Color(1.0, 0.6, 0.05); m.emission_energy_multiplier = 2.5
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = m
	marker.position.y = 0.05
	garage.add_child(marker)
	var beam := MeshInstance3D.new()
	var bc := CylinderMesh.new(); bc.top_radius = 0.4; bc.bottom_radius = 0.4; bc.height = 30
	beam.mesh = bc; beam.material_override = m; beam.position.y = 15
	garage.add_child(beam)
	add_child(garage)
	garage.global_position = city.garage_position

func _spawn_pedestrians() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var paths: Array = city.sidewalk_paths
	for k in 24:
		var block := rng.randi() % (paths.size() / 4)
		var loop := [paths[block * 4][0], paths[block * 4 + 1][0], paths[block * 4 + 2][0], paths[block * 4 + 3][0]]
		var p := preload("res://scripts/pedestrian.gd").new()
		add_child(p)
		p.setup("res://assets/mini-characters/%s.glb" % CHAR_MODELS[rng.randi() % CHAR_MODELS.size()], loop, rng.randi() % 4, rng)

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("interact"):
		if driving:
			_exit_car()
		elif player.global_position.distance_to(car.global_position) < 4.5:
			_enter_car()
	if not driving:
		player.camera_yaw = rig.yaw + PI
	_update_mission(delta)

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
		if garage.overlaps_body(car) and car.linear_velocity.length() < 2.0:
			mission_state = "success"
		elif mission_timer <= 0.0:
			mission_state = "failed"
	_update_mission_text()

func _update_mission_text() -> void:
	match mission_state:
		"go_to_car": mission_label.text = "Mission : monte dans la voiture (bouton Monter / E)"
		"drive":
			var d := car.global_position.distance_to(garage.global_position)
			mission_label.text = "Amène la voiture au garage (balise orange) : %d s · %d m" % [ceili(mission_timer), d]
		"success": mission_label.text = "Mission réussie ! Il restait %.1f s" % mission_timer
		"failed": mission_label.text = "Temps écoulé… Recommence en reprenant la voiture"

func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer > 0.5:
		_fps_timer = 0.0
		var t := "%d fps · %d draw calls" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
		if driving:
			t += " · %d km/h" % int(car.speed_kmh())
		info.text = t
	if mission_state == "failed" and driving == false and Input.is_action_just_pressed("interact"):
		mission_state = "go_to_car"
