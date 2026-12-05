extends SceneTree
var main; var f := 0; var p0
func _init():
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
func _physics_process(_d):
	f += 1
	if f == 10:
		p0 = main.player.global_position
		Input.action_press("move_forward")
	if f == 70:
		var cam: Camera3D = main.rig.cam
		print("cam fwd=", -cam.global_basis.z, " moved=", (main.player.global_position - p0).normalized(), " camyaw=", main.player.camera_yaw, " rig.yaw=", main.rig.yaw)
	return f > 72
