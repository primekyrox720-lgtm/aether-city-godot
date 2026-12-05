class_name People
## Personnages réalistes low-poly (Quaternius Ultimate Modular, CC0), une seule surface chacun.
## Les animations sont partagées depuis anims.glb et renommées avec les noms utilisés par le jeu.

const ANIMS := "res://assets/people/anims.glb"
const RENAME := {
	"idle": "Idle_Neutral", "walk": "Walk", "sprint": "Run", "jump": "Roll", "fall": "Idle",
	"die": "Death", "holding-right": "Idle_Gun_Pointing", "holding-right-shoot": "Idle_Gun_Shoot",
	"run-shoot": "Run_Shoot", "attack-melee-right": "Punch_Right", "attack-melee-left": "Punch_Left",
	"attack-kick-right": "Kick_Right", "hit": "HitRecieve", "drive": "Idle", "wave": "Wave",
}
const LOOPS := ["idle", "walk", "sprint", "fall", "holding-right", "run-shoot", "drive"]

const MEN := ["man_beach", "man_casual_2", "man_casual_hoodie", "man_suit", "man_worker"]
const WOMEN := ["woman_casual", "woman_suit", "woman_formal"]
const GANG := ["man_punk", "woman_punk", "man_punk", "man_casual_hoodie"]

static var _lib: AnimationLibrary
static var _mat: StandardMaterial3D

static func path(name: String) -> String:
	return "res://assets/people/%s.glb" % name

static func _library() -> AnimationLibrary:
	if _lib:
		return _lib
	_lib = AnimationLibrary.new()
	var src: Node = (load(ANIMS) as PackedScene).instantiate()
	var ap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	for k in RENAME:
		if ap.has_animation(RENAME[k]):
			var a: Animation = ap.get_animation(RENAME[k]).duplicate()
			a.loop_mode = Animation.LOOP_LINEAR if k in LOOPS else Animation.LOOP_NONE
			_lib.add_animation(k, a)
	src.free()
	return _lib

## Instancie un personnage : renvoie le modèle (Node3D) avec un AnimationPlayer prêt à jouer.
static func spawn(model_path: String) -> Node3D:
	var model: Node3D = (load(model_path) as PackedScene).instantiate()
	var ap: AnimationPlayer = model.get_node_or_null("AnimationPlayer")
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		model.add_child(ap)
	if not ap.has_animation_library(""):
		ap.add_animation_library("", _library())
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.72
		_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _mat
		(mi as MeshInstance3D).visibility_range_end = 70.0
	return model

static func skeleton(model: Node) -> Skeleton3D:
	var s := model.find_children("*", "Skeleton3D", true, false)
	return s[0] if s.size() > 0 else null

## Pistolet tenu dans la main droite (os Wrist.R).
static func attach_gun(model: Node3D) -> Node3D:
	var skel := skeleton(model)
	if skel == null:
		return null
	var att := BoneAttachment3D.new()
	att.bone_name = "Wrist.R"
	skel.add_child(att)
	var gun: Node3D = (load("res://assets/weapons/pistol.glb") as PackedScene).instantiate()
	gun.scale = Vector3.ONE * GUN_SCALE
	gun.position = GUN_POS
	gun.rotation = GUN_ROT
	att.add_child(gun)
	return gun

static var GUN_SCALE := 0.45
static var GUN_POS := Vector3(0.0, 0.1, 0.0)
static var GUN_ROT := Vector3(0.0, 0.0, 0.0)
