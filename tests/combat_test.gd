extends SceneTree
## Test headless du combat : tir auto-visé sur le gang, riposte, mission.
var main; var f := 0
func _init():
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
func _physics_process(_d):
	f += 1
	var p = main.player
	if f == 20:
		main.mission_state = "gang"
		p.global_position = main.city.gang_spots[0] + Vector3(-14, 0.2, 0)
		p.switch_weapon()
		p.ammo = 60
		main.rig.yaw = -PI * 0.5  # caméra vers l'est (la plage)
		print("gang=", main.gang_left, " ammo=", p.ammo, " weapon=", p.weapon_name())
	if f > 25 and f < 900:
		Input.action_press("attack")
	if f % 120 == 0:
		print("f=", f, " gang_left=", main.gang_left, " hp=", p.health, " ammo=", p.ammo, " money=", main.money, " state=", main.mission_state, " alive=", p.alive)
	if f == 900:
		Input.action_release("attack")
	return f > 960
