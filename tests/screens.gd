extends SceneTree
## Captures : xvfb-run godot --rendering-method mobile -s res://tests/screens.gd -- --touch-ui --quality-high
var main; var f := 0
func _init():
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
func _shot(name: String):
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/%s.png" % name)
	print("shot ", name, " fps=", Engine.get_frames_per_second(), " dc=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
func _process(_d):
	f += 1
	var rig = main.rig
	var p = main.player
	if f == 5:
		p.switch_weapon()
		p.global_position = Vector3(141, 0.2, -30)
		rig.yaw = 0.0; rig.pitch = -0.12; rig.snap()
	if f == 40: _shot("1_ocean_drive")
	if f == 42:
		p.global_position = main.city.gang_spots[1] + Vector3(-11, 0.2, -2)
		rig.yaw = -PI * 0.5; rig.pitch = -0.12; rig.snap()
		Input.action_press("attack")
	if f == 62: _shot("2_combat_plage")
	if f == 64:
		Input.action_release("attack")
		rig.set_process(false)
		rig.global_position = Vector3(60, 60, 90); rig.rotation = Vector3(-0.45, 0.6, 0)
		rig.arm.spring_length = 0.0
	if f == 90: _shot("3_vue_aerienne")
	if f == 92:
		rig.set_process(true); rig.target = p
		p.global_position = Vector3(2, 0.2, -40)
		rig.yaw = 0.0; rig.pitch = -0.1; rig.snap()
	if f == 120:
		_shot("4_boulevard")
		print("gun screen ", rig.cam.unproject_position(p.gun.global_position))
	return f > 122
