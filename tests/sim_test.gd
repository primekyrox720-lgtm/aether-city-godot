extends SceneTree
## Test de simulation headless : godot --headless --fixed-fps 60 -s res://tests/sim_test.gd
var main: Node
var frame := 0
var log := []
var p0: Vector3
var c0: Vector3
var phase := "settle"
var t0 := 0

func _init() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)

func _process(_d: float) -> bool:
	frame += 1
	var player: CharacterBody3D = main.player
	var car: VehicleBody3D = main.car
	match phase:
		"settle":
			if frame == 90:
				print("player y=%.2f on_floor=%s | car y=%.2f vel=%.2f" % [player.global_position.y, player.is_on_floor(), car.global_position.y, car.linear_velocity.length()])
				for w in car.wheels: print("  wheel ", w.name, " contact=", w.is_in_contact(), " pos=", w.position)
				var body_mi: MeshInstance3D = car.get_child(0).get_node("body")
				print("  body bottom world y=%.2f" % (car.global_transform * (car.get_child(0).transform * body_mi.get_aabb().position)).y)
				p0 = player.global_position
				Input.action_press("move_forward", 1.0)
				phase = "walk"; t0 = frame
		"walk":
			if frame - t0 == 120:
				Input.action_release("move_forward")
				print("walk 2s: moved %.2f m, anim=%s" % [p0.distance_to(player.global_position), player.anim.current_animation])
				player.global_position = car.global_position + Vector3(2.5, 0.2, 0)
				phase = "enter"; t0 = frame
		"enter":
			if frame - t0 == 10:
				var ev := InputEventAction.new(); ev.action = "interact"; ev.pressed = true
				Input.parse_input_event(ev)
			if frame - t0 == 14:
				var ev2 := InputEventAction.new(); ev2.action = "interact"; ev2.pressed = false
				Input.parse_input_event(ev2)
				print("driving=", main.driving, " mission=", main.mission_state)
				c0 = car.global_position
				Input.action_press("move_forward", 1.0)
				phase = "drive"; t0 = frame
		"drive":
			if frame - t0 == 240:
				print("drive 4s: dist %.1f m, speed %.1f km/h, dir=%s" % [c0.distance_to(car.global_position), car.speed_kmh(), (car.global_position - c0).normalized()])
				Input.action_press("move_left", 1.0)
				phase = "steer"; t0 = frame; c0 = car.global_position
		"steer":
			if frame - t0 == 90:
				Input.action_release("move_left"); Input.action_release("move_forward")
				print("steer 1.5s: yaw=%.1f deg, up.y=%.2f (1=à plat)" % [rad_to_deg(car.rotation.y), car.global_transform.basis.y.y])
				Input.action_press("move_back", 1.0)
				phase = "brake"; t0 = frame
		"brake":
			if frame - t0 == 120:
				Input.action_release("move_back")
				print("brake 2s: speed %.1f km/h, up.y=%.2f" % [car.speed_kmh(), car.global_transform.basis.y.y])
				print("car pos ", car.global_position, " garage ", main.garage.global_position)
				return true
	return false
