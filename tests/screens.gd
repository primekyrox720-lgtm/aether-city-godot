extends SceneTree
## Captures : xvfb-run godot --rendering-method mobile -s res://tests/screens.gd -- --touch-ui --quality-high
var main; var f := 0
func _init():
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
func _shot(name: String):
	var img = root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/%s.png" % name)
	print("shot ", name, " fps=", Engine.get_frames_per_second())
func _process(_d):
	f += 1
	var rig = main.rig
	if f == 40:
		rig.yaw = PI * 0.75; rig.pitch = -0.2; rig.snap()
	if f == 60: _shot("1_a_pied")
	if f == 62: main._enter_car(); Input.action_press("move_forward", 1.0)
	if f == 200:
		_shot("2_conduite")
	if f == 202:
		Input.action_release("move_forward")
		main._exit_car()
		var cam: Camera3D = rig.cam
		rig.set_process(false)
		rig.global_position = Vector3(-60, 45, 40); rig.rotation = Vector3(-0.5, -0.8, 0)
		rig.arm.spring_length = 0.0
	if f == 230: _shot("3_vue_quartier")
	if f == 232:
		rig.set_process(true); rig.target = main.player
		main.player.global_position = Vector3(-2, 0.1, -60)
		rig.yaw = 0.3; rig.pitch = -0.1; rig.snap()
	if f == 262: _shot("4_rue")
	return f > 264
