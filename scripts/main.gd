extends Node3D
## 骨折模拟器 Fracture Simulator — Godot 4, GDScript, iOS + Windows.
## Ragdoll falls/slides through detailed procedural scenes; impacts accumulate
## per-region fracture severity shown on an X-ray skeleton HUD.

const SkeletonHud := preload("res://scripts/skeleton_hud.gd")

# region_id -> [display_en, bone_count]  (counts sum to 206)
const REGIONS := {
	"skull": ["Skull", 22], "neck": ["Neck", 7],
	"l_collarbone": ["Left collarbone", 1], "r_collarbone": ["Right collarbone", 1],
	"ribs": ["Ribs", 24], "spine": ["Spine", 26], "pelvis": ["Pelvis", 4],
	"l_upper_arm": ["Left upper arm", 1], "l_forearm": ["Left forearm", 2], "l_hand": ["Left hand", 27],
	"r_upper_arm": ["Right upper arm", 1], "r_forearm": ["Right forearm", 2], "r_hand": ["Right hand", 27],
	"l_thigh": ["Left femur", 1], "l_shin": ["Left shin", 2], "l_foot": ["Left foot", 26],
	"r_thigh": ["Right femur", 1], "r_shin": ["Right shin", 2], "r_foot": ["Right foot", 26],
	"sternum": ["Sternum", 1], "shoulder_blades": ["Shoulder blades", 2],
	"kneecaps": ["Kneecaps", 2], "jaw": ["Jaw", 1], "tailbone": ["Tailbone", 1],
	"ear_bones": ["Ear bones", 6], "hyoid": ["Hyoid", 1],
}
const SCENES := ["城市陡坡", "混凝土楼梯", "采石场", "木箱堆场", "安全气垫", "屋顶坠落"]
const POSES := ["站立", "跳水式", "大字型", "抱膝", "超人式"]

var mats: Dictionary = {}
var world: Node3D
var ragdoll: Node3D
var parts: Dictionary = {}        # part_name -> RigidBody3D
var part_regions: Dictionary = {} # part_name -> Array of region ids
var camera: Camera3D
var sun: DirectionalLight3D

var state := "menu"  # menu / playing / paused / settle / hospital
var scene_idx := 0
var pose_idx := 0
var drop_height := 18.0
var severity: Dictionary = {}
var region_hurt: Dictionary = {}  # region -> hurt bone count
var max_speed_kmh := 0.0
var fall_start_y := 0.0
var lowest_y := 0.0
var play_time := 0.0
var still_time := 0.0
var score := 0
var closeup_queue: Array = []
var closeup_timer := 0.0
var cam_yaw := 0.0
var cam_pitch := 0.32
var cam_dist := 11.0
var dragging := false
var rng := RandomNumberGenerator.new()

# UI
var hud: Control
var skeleton: Control
var speed_label: Label
var menu_panel: PanelContainer
var pause_panel: PanelContainer
var settle_panel: PanelContainer
var hospital_panel: PanelContainer
var closeup_panel: PanelContainer
var closeup_title: Label
var closeup_sub: Label
var closeup_skeleton: Control
var menu_scene_btn: OptionButton
var menu_pose_btn: OptionButton
var menu_height: HSlider
var menu_height_label: Label
var settle_text: Label
var hospital_text: Label
var hospital_timer := 0.0
var hospital_step := 0

func _ready() -> void:
	rng.randomize()
	_build_materials()
	_build_environment()
	world = Node3D.new(); add_child(world)
	ragdoll = Node3D.new(); add_child(ragdoll)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 600.0
	add_child(camera)
	_build_ui()
	_reset_damage()
	_build_scene(scene_idx)
	_spawn_ragdoll(Vector3(0, 2.2, 0), true)
	_show_menu()

# ---------------------------------------------------------------- materials
func _tex(name: String) -> Texture2D:
	var p := "res://assets/textures/" + name
	if ResourceLoader.exists(p):
		return load(p)
	return null

func _mat(name: String, uv := Vector3(1, 1, 1), metallic := 0.0, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var alb := _tex(name + "_albedo.png")
	if alb:
		m.albedo_texture = alb
	m.albedo_color = tint
	m.uv1_scale = uv
	var nrm := _tex(name + "_normal.png")
	if nrm:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.85
	var rgh := _tex(name + "_rough.png")
	if rgh:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 0.92
	m.metallic = metallic
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _plain(color: Color, rough := 0.6, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	return m

func _build_materials() -> void:
	mats["asphalt"] = _mat("asphalt", Vector3(6, 60, 1))
	mats["asphalt_flat"] = _mat("asphalt", Vector3(24, 24, 1))
	mats["concrete"] = _mat("concrete", Vector3(10, 10, 1))
	mats["concrete_wall"] = _mat("concrete", Vector3(4, 2, 1))
	mats["brick"] = _mat("brick", Vector3(3, 2, 1))
	mats["facade"] = _mat("facade", Vector3(2, 3, 1))
	mats["facade2"] = _mat("facade", Vector3(2, 3, 1), 0.0, Color(0.92, 0.85, 0.78))
	mats["facade3"] = _mat("facade", Vector3(2, 3, 1), 0.0, Color(0.8, 0.84, 0.9))
	mats["shopglass"] = _mat("shopglass", Vector3(2, 1, 1), 0.55)
	mats["awning"] = _mat("awning", Vector3(2, 1, 1))
	mats["awning_blue"] = _mat("awning", Vector3(2, 1, 1), 0.0, Color(0.55, 0.7, 1.15))
	mats["crate"] = _mat("crate")
	mats["rock"] = _mat("rock", Vector3(6, 6, 1))
	mats["sign"] = _mat("sign")
	mats["white_paint"] = _plain(Color(0.94, 0.94, 0.92), 0.8)
	mats["yellow_paint"] = _plain(Color(0.98, 0.8, 0.16), 0.7)
	mats["red_cloth"] = _plain(Color(0.78, 0.12, 0.14), 0.85)
	mats["skin"] = _plain(Color(0.92, 0.72, 0.58), 0.65)
	mats["yellow_hat"] = _plain(Color(0.98, 0.78, 0.1), 0.45)
	mats["dark_pants"] = _plain(Color(0.16, 0.18, 0.26), 0.85)
	mats["shoe"] = _plain(Color(0.12, 0.12, 0.14), 0.5)
	mats["metal"] = _plain(Color(0.62, 0.66, 0.7), 0.35, 0.85)
	mats["barrier"] = _plain(Color(0.95, 0.45, 0.1), 0.6)
	mats["cushion"] = _plain(Color(0.15, 0.45, 0.95), 0.55)
	mats["cushion2"] = _plain(Color(0.98, 0.75, 0.12), 0.55)
	for i in 6:
		var cols := [Color(0.75,0.15,0.15), Color(0.15,0.3,0.75), Color(0.85,0.85,0.88),
			Color(0.1,0.1,0.12), Color(0.9,0.55,0.1), Color(0.2,0.55,0.35)]
		mats["car%d" % i] = _plain(cols[i], 0.22, 0.65)
	mats["car_glass"] = _plain(Color(0.1, 0.16, 0.22), 0.12, 0.8)
	mats["tire"] = _plain(Color(0.05, 0.05, 0.06), 0.95)

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.45, 0.78)
	sm.sky_horizon_color = Color(0.78, 0.85, 0.92)
	sm.ground_bottom_color = Color(0.32, 0.3, 0.28)
	sm.ground_horizon_color = Color(0.72, 0.74, 0.76)
	sm.sun_angle_max = 24.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.84, 0.9)
	env.fog_density = 0.0045
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 260.0
	sun.shadow_bias = 0.06
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 130, 0)
	fill.light_energy = 0.28
	fill.light_color = Color(0.75, 0.85, 1.0)
	add_child(fill)

# ---------------------------------------------------------------- primitives
func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material,
		rot := Vector3.ZERO, collide := true, bounce := 0.0, friction := 0.9) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	if not collide:
		parent.add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	mi.position = Vector3.ZERO
	mi.rotation = Vector3.ZERO
	body.add_child(mi)
	var pm := PhysicsMaterial.new()
	pm.bounce = bounce
	pm.friction = friction
	body.physics_material_override = pm
	parent.add_child(body)
	return body

func _cyl(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material,
		rot := Vector3.ZERO, collide := true) -> Node3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius; cm.bottom_radius = radius; cm.height = height
	cm.radial_segments = 20
	cm.material = mat
	mi.mesh = cm
	if not collide:
		mi.position = pos; mi.rotation = rot
		parent.add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.position = pos; body.rotation = rot
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius; shape.height = height
	cs.shape = shape
	body.add_child(cs)
	body.add_child(mi)
	parent.add_child(body)
	return body

func _car(parent: Node3D, pos: Vector3, yaw: float, color_idx: int) -> void:
	var car := Node3D.new()
	car.position = pos
	car.rotation.y = yaw
	parent.add_child(car)
	_box(car, Vector3(0, 0.55, 0), Vector3(1.8, 0.62, 4.3), mats["car%d" % color_idx])
	_box(car, Vector3(0, 1.08, -0.15), Vector3(1.62, 0.55, 2.2), mats["car_glass"])
	_box(car, Vector3(0, 1.38, -0.15), Vector3(1.66, 0.08, 2.3), mats["car%d" % color_idx])
	for wx in [-0.82, 0.82]:
		for wz in [-1.45, 1.45]:
			_cyl(car, Vector3(wx, 0.34, wz), 0.34, 0.24, mats["tire"], Vector3(0, 0, PI / 2))
	_box(car, Vector3(0, 0.62, 2.16), Vector3(1.5, 0.22, 0.05), mats["white_paint"], Vector3.ZERO, false)
	_box(car, Vector3(-0.55, 0.62, -2.16), Vector3(0.42, 0.16, 0.05), mats["barrier"], Vector3.ZERO, false)
	_box(car, Vector3(0.55, 0.62, -2.16), Vector3(0.42, 0.16, 0.05), mats["barrier"], Vector3.ZERO, false)

func _building(parent: Node3D, pos: Vector3, w: float, h: float, d: float, facade: String) -> void:
	_box(parent, pos + Vector3(0, h / 2, 0), Vector3(w, h, d), mats[facade])
	_box(parent, pos + Vector3(0, h + 0.18, 0), Vector3(w + 0.5, 0.36, d + 0.5), mats["concrete_wall"])
	# shopfront + awning + sign facing street (toward x=0)
	var dir := -signf(pos.x) if absf(pos.x) > 0.1 else 1.0
	var fx := pos.x + dir * (w / 2 + 0.06)
	_box(parent, Vector3(fx, 1.7, pos.z), Vector3(0.12, 3.4, d * 0.82), mats["shopglass"], Vector3.ZERO, false)
	_box(parent, Vector3(fx + dir * 0.85, 3.65, pos.z), Vector3(1.9, 0.1, d * 0.86),
		mats["awning"] if rng.randf() < 0.6 else mats["awning_blue"], Vector3(0, 0, dir * 0.32), false)
	_box(parent, Vector3(fx + dir * 0.1, 4.45, pos.z), Vector3(0.16, 0.95, d * 0.7), mats["sign"], Vector3.ZERO, false)

# ---------------------------------------------------------------- scenes
func _clear_world() -> void:
	for c in world.get_children():
		c.queue_free()
	for c in ragdoll.get_children():
		c.queue_free()
	parts.clear()

func _build_scene(idx: int) -> void:
	_clear_world()
	match idx:
		0: _scene_slope()
		1: _scene_stairs()
		2: _scene_quarry()
		3: _scene_crates()
		4: _scene_cushion()
		5: _scene_rooftop()

func _scene_slope() -> void:
	# Long steep city street: slope angle ~17 deg, length 340 m along -Z downhill.
	var ang := deg_to_rad(17.0)
	var length := 340.0
	var center := Vector3(0, -sin(ang) * length / 2 + 2.0, -cos(ang) * length / 2)
	_box(world, center, Vector3(13, 1.2, length), mats["asphalt"], Vector3(-ang, 0, 0))
	# sidewalks
	for sx in [-8.2, 8.2]:
		_box(world, center + Vector3(sx, 0.35, 0), Vector3(3.4, 1.4, length), mats["concrete"], Vector3(-ang, 0, 0))
	# center dashes + crosswalks following slope
	for i in range(0, 42):
		var t := float(i) / 42.0
		var z := -t * length * cos(ang)
		var y := 2.62 - t * length * sin(ang)
		_box(world, Vector3(0, y, z), Vector3(0.28, 0.04, 3.2), mats["yellow_paint"], Vector3(-ang, 0, 0), false)
		if i % 7 == 3:
			for s in range(-2, 3):
				_box(world, Vector3(s * 2.2, y + 0.01, z - 6), Vector3(1.5, 0.04, 4.2), mats["white_paint"], Vector3(-ang, 0, 0), false)
	# buildings, parked cars, barriers, lamps along both sides
	var facades := ["facade", "facade2", "facade3", "brick"]
	for i in range(26):
		var t := float(i) / 26.0
		var z := -t * length * cos(ang) + rng.randf_range(-3, 3)
		var y := 2.0 - t * length * sin(ang)
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.88:
				var h := rng.randf_range(13, 30)
				_building(world, Vector3(side * rng.randf_range(15.5, 18), y - 1.5, z),
					rng.randf_range(9, 12), h, rng.randf_range(10, 13), facades[rng.randi() % 4])
			if i % 2 == 0 and rng.randf() < 0.75:
				_car(world, Vector3(side * 4.9, y + 0.62, z + rng.randf_range(-4, 4)),
					(rng.randf() - 0.5) * 0.14 + (PI if side > 0 else 0.0), rng.randi() % 6)
			if i % 3 == 1:
				_box(world, Vector3(side * 6.6, y + 0.75, z), Vector3(0.35, 1.0, 2.2), mats["barrier"], Vector3(0, rng.randf_range(-0.2, 0.2), 0))
				_box(world, Vector3(side * 6.6, y + 1.05, z), Vector3(0.38, 0.28, 2.2), mats["white_paint"], Vector3.ZERO, false)
			if i % 4 == 2:  # street lamp
				_cyl(world, Vector3(side * 7.4, y + 3.2, z), 0.09, 6.4, mats["metal"])
				_box(world, Vector3(side * 6.7, y + 6.35, z), Vector3(1.5, 0.12, 0.3), mats["metal"], Vector3.ZERO, false)
	# start platform + end plaza
	_box(world, Vector3(0, 1.4, 7), Vector3(16, 2.8, 14), mats["concrete"])
	var end_y := 2.0 - length * sin(ang)
	var end_z := -length * cos(ang)
	_box(world, Vector3(0, end_y - 0.6, end_z - 26), Vector3(70, 1.2, 60), mats["concrete"])
	for i in 8:
		_car(world, Vector3(rng.randf_range(-16, 16), end_y + 0.6, end_z - rng.randf_range(8, 42)),
			rng.randf() * TAU, rng.randi() % 6)
	_box(world, Vector3(0, end_y + 1.0, end_z - 52), Vector3(46, 3.2, 2.5), mats["brick"])

func _scene_stairs() -> void:
	_box(world, Vector3(0, 24.5, 8), Vector3(18, 1, 14), mats["concrete"])
	for i in range(70):
		_box(world, Vector3(0, 24.0 - i * 0.34, -i * 0.92), Vector3(11, 0.5, 1.05), mats["concrete"])
	for sx in [-6.2, 6.2]:
		var ang := atan2(0.34, 0.92)
		_box(world, Vector3(sx, 12.4, -31), Vector3(1.1, 1.6, 72), mats["brick"], Vector3(-ang, 0, 0))
		for i in range(0, 70, 6):
			_cyl(world, Vector3(sx * 0.92, 24.6 - i * 0.34, -i * 0.92), 0.06, 1.1, mats["metal"])
	for i in 10:
		var z := -i * 7.0
		var y := 24.0 - (i * 7.0 / 0.92) * 0.34
		for side in [-1.0, 1.0]:
			_building(world, Vector3(side * 15, y - 8, z), 10, rng.randf_range(16, 26), 11,
				["facade", "facade2", "brick"][rng.randi() % 3])
	_box(world, Vector3(0, -0.6, -86), Vector3(60, 1.2, 44), mats["asphalt_flat"])
	for i in 6:
		_car(world, Vector3(rng.randf_range(-14, 14), 0.6, -74 - rng.randf_range(0, 20)), rng.randf() * TAU, rng.randi() % 6)

func _scene_quarry() -> void:
	_box(world, Vector3(0, 20.5, 10), Vector3(16, 1, 14), mats["rock"])
	for i in range(9):  # terraced benches
		var y := 18.0 - i * 2.2
		var z := -i * 11.0
		_box(world, Vector3(0, y - 1.1, z - 5), Vector3(64, 2.2, 11), mats["rock"])
		for j in range(7):  # boulders
			var r := rng.randf_range(0.7, 2.0)
			var b := _cyl(world, Vector3(rng.randf_range(-18, 18), y + r * 0.4, z - rng.randf_range(0, 10)),
				r, r * 1.3, mats["rock"], Vector3(rng.randf(), rng.randf(), rng.randf()))
			b.scale = Vector3(1, 1, rng.randf_range(0.7, 1.2))
	_box(world, Vector3(0, -1.6, -112), Vector3(80, 1.2, 40), mats["rock"])
	for sx in [-26, 26]:
		_box(world, Vector3(sx, 10, -48), Vector3(10, 42, 120), mats["rock"], Vector3(0, 0, signf(sx) * 0.18))

func _scene_crates() -> void:
	_box(world, Vector3(0, -0.6, -30), Vector3(70, 1.2, 110), mats["concrete"])
	_box(world, Vector3(0, 16.5, 12), Vector3(14, 1, 12), mats["concrete"])
	for sx in [-9, 9]:
		_box(world, Vector3(sx, 8, 12), Vector3(1.2, 17, 1.2), mats["metal"])
	for gx in range(-3, 4):
		for gz in range(7):
			var stack := rng.randi_range(1, 5)
			for s in range(stack):
				var sz := rng.randf_range(1.7, 2.3)
				_box(world, Vector3(gx * 4.6 + rng.randf_range(-0.5, 0.5), sz / 2 + s * 2.0,
					-6 - gz * 6.5 + rng.randf_range(-0.6, 0.6)),
					Vector3(sz, sz, sz), mats["crate"], Vector3(0, rng.randf_range(-0.16, 0.16), 0))
	for i in 5:
		_car(world, Vector3(rng.randf_range(-18, 18), 0.6, -58 - rng.randf_range(0, 14)), rng.randf() * TAU, rng.randi() % 6)

func _scene_cushion() -> void:
	_box(world, Vector3(0, -0.6, -10), Vector3(80, 1.2, 90), mats["asphalt_flat"])
	_box(world, Vector3(0, 1.1, -14), Vector3(17, 2.2, 17), mats["cushion"], Vector3.ZERO, true, 0.82, 0.35)
	_box(world, Vector3(0, 2.25, -14), Vector3(13, 0.25, 13), mats["cushion2"], Vector3.ZERO, false)
	for i in 12:
		var a := TAU * i / 12.0
		_cyl(world, Vector3(cos(a) * 15, 2.2, -14 + sin(a) * 15), 0.14, 4.4, mats["metal"])
	_building(world, Vector3(-24, 0, -16), 12, 26, 14, "facade")
	_building(world, Vector3(24, 0, -16), 12, 22, 14, "facade3")
	_box(world, Vector3(0, 30, 8), Vector3(12, 0.8, 10), mats["concrete"])

func _scene_rooftop() -> void:
	_box(world, Vector3(0, 27.5, 10), Vector3(26, 1, 22), mats["concrete"])
	_building(world, Vector3(0, 0, 12), 26, 27, 20, "facade2")
	_box(world, Vector3(-6, 28.9, 12), Vector3(4, 1.8, 3), mats["metal"])   # AC units
	_box(world, Vector3(5, 28.7, 6), Vector3(3, 1.4, 2.4), mats["metal"])
	_cyl(world, Vector3(8, 29.6, 16), 1.1, 3.2, mats["concrete_wall"])       # water tank
	_box(world, Vector3(0, -0.6, -34), Vector3(90, 1.2, 80), mats["asphalt_flat"])
	for i in range(12):
		var z := -8 - i * 5.5
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.8:
				_building(world, Vector3(side * 17, 0, z), 11, rng.randf_range(14, 30), 11,
					["facade", "facade3", "brick"][rng.randi() % 3])
			if rng.randf() < 0.6:
				_car(world, Vector3(side * 4.9, 0.6, z), (PI if side > 0 else 0.0), rng.randi() % 6)
	_box(world, Vector3(0, 1.0, -24), Vector3(2.4, 2.0, 9), mats["barrier"])  # bus-stop block
	_box(world, Vector3(0, 2.3, -24), Vector3(3.2, 0.18, 10), mats["shopglass"], Vector3.ZERO, false)

func _spawn_point() -> Vector3:
	match scene_idx:
		0: return Vector3(0, 3.2 + drop_height, 4)
		1: return Vector3(0, 25.6 + drop_height * 0.35, 6)
		2: return Vector3(0, 21.6 + drop_height * 0.4, 8)
		3: return Vector3(0, 17.6 + drop_height * 0.3, 10)
		4: return Vector3(0, 3.4 + drop_height, -14)
		5: return Vector3(0, 28.6 + drop_height * 0.25, 2)
	return Vector3(0, 3 + drop_height, 0)

# ---------------------------------------------------------------- ragdoll
func _part(name: String, pos: Vector3, radius: float, height: float, mass: float,
		mat: Material, regions: Array, frozen: bool) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = name
	body.position = pos
	body.mass = mass
	body.contact_monitor = true
	body.max_contacts_reported = 6
	body.set("continuous_cd", 2)  # cast-shape CCD if supported
	body.freeze = frozen
	var pm := PhysicsMaterial.new()
	pm.friction = 0.75
	pm.bounce = 0.08
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	cs.shape = cap
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	cm.radial_segments = 14
	cm.rings = 7
	cm.material = mat
	mi.mesh = cm
	body.add_child(mi)
	ragdoll.add_child(body)
	parts[name] = body
	part_regions[name] = regions
	body.body_entered.connect(_on_part_hit.bind(name))
	return body

func _joint(a: RigidBody3D, b: RigidBody3D, anchor: Vector3) -> void:
	var j := PinJoint3D.new()
	j.position = anchor
	ragdoll.add_child(j)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	j.set_param(PinJoint3D.PARAM_IMPULSE_CLAMP, 0.0)

func _spawn_ragdoll(origin: Vector3, frozen: bool) -> void:
	for c in ragdoll.get_children():
		c.queue_free()
	parts.clear()
	var o := origin
	# red top, yellow cap, dark pants — matches reference look
	var pelvis := _part("pelvis", o + Vector3(0, 0.95, 0), 0.17, 0.42, 12, mats["dark_pants"], ["pelvis", "tailbone"], frozen)
	var torso := _part("torso", o + Vector3(0, 1.42, 0), 0.20, 0.62, 16, mats["red_cloth"], ["ribs", "spine", "sternum", "shoulder_blades"], frozen)
	var head := _part("head", o + Vector3(0, 1.94, 0), 0.14, 0.34, 5, mats["skin"], ["skull", "jaw", "neck", "ear_bones", "hyoid"], frozen)
	# cap on head
	var cap := MeshInstance3D.new()
	var capm := SphereMesh.new()
	capm.radius = 0.155; capm.height = 0.2; capm.radial_segments = 16; capm.rings = 8
	capm.material = mats["yellow_hat"]
	cap.mesh = capm
	cap.position = Vector3(0, 0.09, 0)
	head.add_child(cap)
	var brim := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.2, 0.03, 0.16); bm.material = mats["yellow_hat"]
	brim.mesh = bm; brim.position = Vector3(0, 0.05, -0.2)
	head.add_child(brim)
	var limbs := {}
	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		limbs[side + "_upper_arm"] = _part(side + "_upper_arm", o + Vector3(sx * 0.34, 1.42, 0), 0.075, 0.36, 2.2,
			mats["red_cloth"], [side + "_upper_arm", side + "_collarbone"], frozen)
		limbs[side + "_forearm"] = _part(side + "_forearm", o + Vector3(sx * 0.40, 1.08, 0), 0.065, 0.34, 1.6,
			mats["skin"], [side + "_forearm", side + "_hand"], frozen)
		limbs[side + "_thigh"] = _part(side + "_thigh", o + Vector3(sx * 0.13, 0.58, 0), 0.10, 0.48, 6,
			mats["dark_pants"], [side + "_thigh", "kneecaps"], frozen)
		limbs[side + "_shin"] = _part(side + "_shin", o + Vector3(sx * 0.14, 0.16, 0), 0.08, 0.44, 3.4,
			mats["dark_pants"], [side + "_shin", side + "_foot"], frozen)
	# shoes
	for side in ["l", "r"]:
		var shoe := MeshInstance3D.new()
		var sm := BoxMesh.new(); sm.size = Vector3(0.11, 0.08, 0.27); sm.material = mats["shoe"]
		shoe.mesh = sm; shoe.position = Vector3(0, -0.24, -0.05)
		limbs[side + "_shin"].add_child(shoe)
	_joint(pelvis, torso, o + Vector3(0, 1.18, 0))
	_joint(torso, head, o + Vector3(0, 1.74, 0))
	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		_joint(torso, limbs[side + "_upper_arm"], o + Vector3(sx * 0.27, 1.60, 0))
		_joint(limbs[side + "_upper_arm"], limbs[side + "_forearm"], o + Vector3(sx * 0.38, 1.25, 0))
		_joint(pelvis, limbs[side + "_thigh"], o + Vector3(sx * 0.13, 0.82, 0))
		_joint(limbs[side + "_thigh"], limbs[side + "_shin"], o + Vector3(sx * 0.135, 0.37, 0))
	if not frozen:
		_apply_pose()

func _apply_pose() -> void:
	var fwd := Vector3(0, 0, -1)
	match scene_idx:
		4: fwd = Vector3.ZERO
		5: fwd = Vector3(0, 0, -0.6)
	var launch := fwd * rng.randf_range(2.5, 4.5)
	for name in parts:
		var b: RigidBody3D = parts[name]
		b.linear_velocity = launch
		match pose_idx:
			0: b.angular_velocity = Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))
			1: b.angular_velocity = Vector3(-2.6, 0, 0)          # dive
			2: b.angular_velocity = Vector3(0, 0, 1.8)           # star
			3: b.angular_velocity = Vector3(3.4, 0.6, 0)         # tuck roll
			4: b.angular_velocity = Vector3(-1.2, 0, 0)          # superman
	if pose_idx == 4 and parts.has("torso"):
		parts["torso"].linear_velocity += Vector3(0, 1.2, -3.5)

# ---------------------------------------------------------------- damage
func _reset_damage() -> void:
	severity.clear()
	region_hurt.clear()
	for r in REGIONS:
		severity[r] = 0
		region_hurt[r] = 0
	max_speed_kmh = 0.0
	score = 0
	play_time = 0.0
	still_time = 0.0
	closeup_queue.clear()
	closeup_timer = 0.0
	Engine.time_scale = 1.0
	_update_hud()

func _integrity() -> float:
	var hurt := 0
	for r in REGIONS:
		hurt += int(region_hurt[r])
	return clampf(100.0 * (1.0 - float(hurt) / 206.0), 0.0, 100.0)

func _on_part_hit(_body: Node, part_name: String) -> void:
	if state != "playing":
		return
	var b: RigidBody3D = parts.get(part_name)
	if b == null:
		return
	var speed := b.linear_velocity.length()
	# impact severity from speed + mass; thresholds tuned for satisfying breaks
	var energy := speed * sqrt(b.mass)
	if energy < 9.0:
		return
	var level := 1
	if energy > 42.0: level = 3
	elif energy > 22.0: level = 2
	var regions: Array = part_regions.get(part_name, [])
	for r in regions:
		_apply_region_damage(r, level, energy)

func _apply_region_damage(region: String, level: int, energy: float) -> void:
	var cur := int(severity.get(region, 0))
	var total: int = REGIONS[region][1]
	var frac: float = [0.0, 0.25, 0.55, 1.0][level]
	var new_hurt := mini(total, maxi(int(region_hurt[region]), int(ceil(total * frac))))
	if level <= cur and new_hurt <= int(region_hurt[region]):
		return
	region_hurt[region] = new_hurt
	if level > cur:
		severity[region] = level
		score += level * level * 120 + int(energy * 4)
		if level >= 2:
			var verb := "shattered" if level == 3 else "broken"
			var title := "%s %s" % [REGIONS[region][0], verb]
			if region == "ribs":
				title = "%d ribs %s" % [maxi(2, new_hurt / 3), verb]
			closeup_queue.append(title)
	_update_hud()

func _update_hud() -> void:
	if skeleton:
		skeleton.set_severity(severity, _integrity())
	if closeup_skeleton:
		closeup_skeleton.set_severity(severity, _integrity())

# ---------------------------------------------------------------- UI
func _style(bg: Color, radius := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = radius; s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius; s.corner_radius_bottom_right = radius
	s.content_margin_left = 22; s.content_margin_right = 22
	s.content_margin_top = 18; s.content_margin_bottom = 18
	return s

func _label(text: String, size_px: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

func _button(text: String, big := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 64 if big else 52)
	b.add_theme_font_size_override("font_size", 30 if big else 23)
	b.add_theme_stylebox_override("normal", _style(Color(0.78, 0.14, 0.16, 0.95) if big else Color(0.16, 0.2, 0.28, 0.92), 12))
	b.add_theme_stylebox_override("hover", _style(Color(0.92, 0.2, 0.22, 0.98) if big else Color(0.24, 0.3, 0.4, 0.95), 12))
	b.add_theme_stylebox_override("pressed", _style(Color(0.6, 0.1, 0.12, 0.98), 12))
	b.add_theme_color_override("font_color", Color.WHITE)
	return b

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(0.05, 0.08, 0.13, 0.88), 18))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.visible = false
	return p

func _options(items: Array, selected: int) -> OptionButton:
	var ob := OptionButton.new()
	for it in items:
		ob.add_item(it)
	ob.selected = selected
	ob.custom_minimum_size = Vector2(0, 54)
	ob.add_theme_font_size_override("font_size", 24)
	return ob

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	# top-left X-ray skeleton (only persistent HUD besides speed + pause)
	skeleton = SkeletonHud.new()
	skeleton.position = Vector2(14, 14)
	skeleton.size = Vector2(118, 208)
	hud.add_child(skeleton)
	# bottom-right speed
	speed_label = _label("0 km/h", 44)
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.position = Vector2(-252, -86)
	speed_label.size = Vector2(238, 64)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(speed_label)
	# top-right small pause button
	var pause_btn := _button("❚❚")
	pause_btn.custom_minimum_size = Vector2(58, 58)
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.position = Vector2(-72, 14)
	pause_btn.size = Vector2(58, 58)
	pause_btn.pressed.connect(_toggle_pause)
	hud.add_child(pause_btn)
	hud.visible = false

	# ---- main menu (settings live here / pause only, never over gameplay)
	menu_panel = _panel()
	layer.add_child(menu_panel)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 14)
	menu_panel.add_child(mv)
	var title := _label("骨折模拟器", 54, Color(1, 0.85, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(title)
	var sub := _label("FRACTURE SIMULATOR", 19, Color(0.65, 0.8, 0.95))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(sub)
	mv.add_child(_label("场景", 22, Color(0.8, 0.88, 0.96)))
	menu_scene_btn = _options(SCENES, scene_idx)
	menu_scene_btn.item_selected.connect(func(i): scene_idx = i; _preview_scene())
	mv.add_child(menu_scene_btn)
	mv.add_child(_label("坠落姿势", 22, Color(0.8, 0.88, 0.96)))
	menu_pose_btn = _options(POSES, pose_idx)
	menu_pose_btn.item_selected.connect(func(i): pose_idx = i)
	mv.add_child(menu_pose_btn)
	menu_height_label = _label("坠落高度 18 m", 22, Color(0.8, 0.88, 0.96))
	mv.add_child(menu_height_label)
	menu_height = HSlider.new()
	menu_height.min_value = 2; menu_height.max_value = 60; menu_height.value = drop_height
	menu_height.custom_minimum_size = Vector2(420, 44)
	menu_height.value_changed.connect(func(v):
		drop_height = v
		menu_height_label.text = "坠落高度 %d m" % int(v))
	mv.add_child(menu_height)
	var start_btn := _button("开始坠落", true)
	start_btn.pressed.connect(_start_run)
	mv.add_child(start_btn)
	var hint := _label("拖动旋转视角 · 双指/滚轮缩放 · Esc 暂停", 17, Color(0.62, 0.72, 0.84))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(hint)

	# ---- pause menu
	pause_panel = _panel()
	layer.add_child(pause_panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	pause_panel.add_child(pv)
	pv.add_child(_label("暂停", 36, Color(1, 0.85, 0.4)))
	var resume_btn := _button("继续")
	resume_btn.pressed.connect(_toggle_pause)
	pv.add_child(resume_btn)
	var restart_btn := _button("重新开始")
	restart_btn.pressed.connect(func(): pause_panel.visible = false; _start_run())
	pv.add_child(restart_btn)
	var end_btn := _button("结束滑落 · 结算")
	end_btn.pressed.connect(func(): pause_panel.visible = false; _settle())
	pv.add_child(end_btn)
	var to_menu_btn := _button("回主菜单（改场景/高度）")
	to_menu_btn.pressed.connect(func(): pause_panel.visible = false; _show_menu())
	pv.add_child(to_menu_btn)

	# ---- X-ray closeup (full screen, brief slow-mo)
	closeup_panel = PanelContainer.new()
	closeup_panel.add_theme_stylebox_override("panel", _style(Color(0.01, 0.03, 0.06, 0.82), 0))
	closeup_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	closeup_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closeup_panel.visible = false
	layer.add_child(closeup_panel)
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 8)
	closeup_panel.add_child(cv)
	closeup_skeleton = SkeletonHud.new()
	closeup_skeleton.custom_minimum_size = Vector2(230, 400)
	closeup_skeleton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cv.add_child(closeup_skeleton)
	closeup_title = _label("", 46, Color(1, 0.42, 0.3))
	closeup_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(closeup_title)
	closeup_sub = _label("", 20, Color(0.75, 0.86, 0.96))
	closeup_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(closeup_sub)

	# ---- settlement
	settle_panel = _panel()
	layer.add_child(settle_panel)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 12)
	settle_panel.add_child(sv)
	sv.add_child(_label("伤情结算", 38, Color(1, 0.85, 0.4)))
	settle_text = _label("", 23)
	sv.add_child(settle_text)
	var heal_btn := _button("送医修复", true)
	heal_btn.pressed.connect(_hospital)
	sv.add_child(heal_btn)
	var again_btn := _button("再来一次")
	again_btn.pressed.connect(func(): settle_panel.visible = false; _start_run())
	sv.add_child(again_btn)
	var sm_btn := _button("回主菜单")
	sm_btn.pressed.connect(func(): settle_panel.visible = false; _show_menu())
	sv.add_child(sm_btn)

	# ---- hospital cutscene
	hospital_panel = _panel()
	layer.add_child(hospital_panel)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 12)
	hospital_panel.add_child(hv)
	hv.add_child(_label("🚑 骨科医院", 36, Color(0.6, 0.95, 0.75)))
	hospital_text = _label("", 24)
	hv.add_child(hospital_text)
	var skip_btn := _button("跳过")
	skip_btn.pressed.connect(func(): hospital_panel.visible = false; _show_menu())
	hv.add_child(skip_btn)

func _preview_scene() -> void:
	_build_scene(scene_idx)
	_spawn_ragdoll(Vector3(0, 2.2, 0) if scene_idx == 0 else _spawn_point() - Vector3(0, drop_height, 0), true)

# ---------------------------------------------------------------- flow
func _show_menu() -> void:
	state = "menu"
	Engine.time_scale = 1.0
	get_tree().paused = false
	hud.visible = false
	menu_panel.visible = true
	pause_panel.visible = false
	settle_panel.visible = false
	closeup_panel.visible = false
	_preview_scene()

func _start_run() -> void:
	menu_panel.visible = false
	settle_panel.visible = false
	hospital_panel.visible = false
	pause_panel.visible = false
	_reset_damage()
	_build_scene(scene_idx)
	var sp := _spawn_point()
	fall_start_y = sp.y
	lowest_y = sp.y
	_spawn_ragdoll(sp, false)
	state = "playing"
	hud.visible = true
	cam_yaw = 0.0
	cam_pitch = 0.3
	cam_dist = 11.0

func _toggle_pause() -> void:
	if state == "playing":
		state = "paused"
		pause_panel.visible = true
		get_tree().paused = true
	elif state == "paused":
		state = "playing"
		pause_panel.visible = false
		get_tree().paused = false

func _settle() -> void:
	if state == "settle":
		return
	state = "settle"
	Engine.time_scale = 1.0
	closeup_panel.visible = false
	var hurt := 0
	var counts := {1: 0, 2: 0, 3: 0}
	var worst: Array = []
	for r in REGIONS:
		hurt += int(region_hurt[r])
		var lv := int(severity[r])
		if lv > 0:
			counts[lv] += int(region_hurt[r])
			worst.append([lv, REGIONS[r][0]])
	worst.sort_custom(func(a, b): return a[0] > b[0])
	var lines: Array = []
	lines.append("%d of 206 bones hurt" % hurt)
	lines.append("SHATTERED %d · BROKEN %d · CRACKED %d" % [counts[3], counts[2], counts[1]])
	lines.append("骨骼完整度 %d%% · 评分 %d" % [int(_integrity()), score])
	lines.append("最高速度 %d km/h · 最大坠落 %.0f m" % [int(max_speed_kmh), maxf(0.0, fall_start_y - lowest_y)])
	if worst.size() > 0:
		lines.append("最严重伤情：")
		for i in mini(5, worst.size()):
			lines.append("· %s %s" % [worst[i][1], ["", "cracked", "broken", "shattered"][worst[i][0]]])
	else:
		lines.append("奇迹！一根骨头都没伤到。")
	settle_text.text = "\n".join(lines)
	settle_panel.visible = true

func _hospital() -> void:
	settle_panel.visible = false
	state = "hospital"
	hospital_step = 0
	hospital_timer = 0.0
	hospital_panel.visible = true
	hospital_text.text = "担架转运中…\n救护车前往骨科医院"

func _process(delta: float) -> void:
	# camera target
	var target := Vector3(0, 2, 0)
	var speed_kmh := 0.0
	if parts.has("pelvis"):
		var pelvis: RigidBody3D = parts["pelvis"]
		target = pelvis.global_position
		speed_kmh = pelvis.linear_velocity.length() * 3.6
	if state == "playing":
		play_time += delta
		max_speed_kmh = maxf(max_speed_kmh, speed_kmh)
		lowest_y = minf(lowest_y, target.y)
		speed_label.text = "%d km/h" % int(speed_kmh)
		# closeup queue with slow motion
		if closeup_timer > 0.0:
			closeup_timer -= delta / maxf(Engine.time_scale, 0.01)
			if closeup_timer <= 0.0:
				closeup_panel.visible = false
				Engine.time_scale = 1.0
		elif closeup_queue.size() > 0:
			var title: String = closeup_queue.pop_front()
			closeup_title.text = title
			var others: Array = []
			for r in REGIONS:
				if int(severity[r]) >= 2:
					others.append(REGIONS[r][0])
			closeup_sub.text = " · ".join(others.slice(0, 6))
			closeup_panel.visible = true
			Engine.time_scale = 0.22
			closeup_timer = 1.5
		# auto-settle when stopped
		if play_time > 6.0 and speed_kmh < 3.0:
			still_time += delta
			if still_time > 3.0:
				_settle()
		else:
			still_time = 0.0
		if target.y < -80.0:
			_settle()
	elif state == "hospital":
		hospital_timer += delta
		if hospital_timer > 1.6:
			hospital_timer = 0.0
			hospital_step += 1
			var hurt_regions: Array = []
			for r in REGIONS:
				if int(severity[r]) > 0:
					hurt_regions.append(r)
			if hospital_step <= hurt_regions.size():
				var r: String = hurt_regions[hospital_step - 1]
				severity[r] = 0
				region_hurt[r] = 0
				_update_hud()
				hospital_text.text = "手术修复中… (%d/%d)\n%s ✓" % [hospital_step, hurt_regions.size(), REGIONS[r][0]]
			else:
				hospital_text.text = "全部修复完成！\n206 块骨头，完好如初。"
				hospital_step = 999
		if hospital_step == 999 and hospital_timer > 1.2:
			hospital_panel.visible = false
			_show_menu()
	# camera orbit follow + speed FOV
	var desired_fov := 62.0 + clampf(speed_kmh / 170.0, 0.0, 1.0) * 16.0
	camera.fov = lerpf(camera.fov, desired_fov, delta * 3.0)
	var offset := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch)) * cam_dist
	var desired := target + offset + Vector3(0, 1.2, 0)
	camera.global_position = camera.global_position.lerp(desired, clampf(delta * 5.0, 0.0, 1.0)) \
		if state == "playing" else desired
	camera.look_at(target + Vector3(0, 0.6, 0), Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if state == "playing" or state == "paused":
			_toggle_pause()
		return
	if event.is_action_pressed("restart") and state in ["playing", "paused", "settle"]:
		get_tree().paused = false
		_start_run()
		return
	# touch / mouse orbit
	if event is InputEventScreenDrag:
		cam_yaw -= event.relative.x * 0.006
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.005, -0.15, 1.25)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			cam_dist = clampf(cam_dist - 1.2, 5.0, 26.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			cam_dist = clampf(cam_dist + 1.2, 5.0, 26.0)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.006
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.005, -0.15, 1.25)
	elif event is InputEventMagnifyGesture:
		cam_dist = clampf(cam_dist / event.factor, 5.0, 26.0)
