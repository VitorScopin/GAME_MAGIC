extends Node3D
## Monta o mundo inteiro por código: céu, terreno com colinas, lago, floresta,
## área de testes no centro e ruínas espalhadas para explorar.

const TERRAIN_SIZE := 256
const SEED := 1337

var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var player: Player
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial


func _ready() -> void:
	rng.seed = SEED
	noise.seed = SEED
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	_setup_input()
	_build_environment()
	_build_terrain()
	_build_water()
	_spawn_trees()
	_spawn_nature_decor()
	_build_grass()
	_build_playground()
	_spawn_ruins()
	_scatter_props()
	_spawn_player()
	_build_atmosphere()


# ---------- Controles ----------

func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "sprint": [KEY_SHIFT],
		"element_fire": [KEY_1], "element_ice": [KEY_2], "element_wind": [KEY_3],
		"clear_mix": [KEY_Q], "dash": [KEY_E, KEY_CTRL], "toggle_camera": [KEY_V], "swap_shoulder": [KEY_C], "advance_time": [KEY_T], "toggle_help": [KEY_F1],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


# ---------- Céu e luz ----------

func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 30.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.5
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 260.0
	env.fog_density = 0.6
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.3
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_length = 80.0
	env.volumetric_fog_anisotropy = 0.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.light_angular_distance = 0.6
	sun.light_volumetric_fog_energy = 1.5
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.rotation = Vector3(-0.9, 2.2, 0)
	moon.shadow_enabled = true
	add_child(moon)


func height_at(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 22.0
	var d := Vector2(x, z).length()
	var t := clampf((d - 22.0) / 45.0, 0.0, 1.0)  # centro plano para a área de testes
	h = lerpf(1.0, h, t * t * (3.0 - 2.0 * t))
	var edge := clampf((maxf(absf(x), absf(z)) - 95.0) / 30.0, 0.0, 1.0)
	h += edge * edge * 35.0  # montanhas nas bordas fecham o mapa
	return h


func _terrain_color(h: float, slope: float) -> Color:
	if h < Magic.WATER_LEVEL + 0.8:
		return Color(0.76, 0.7, 0.5)  # areia
	if h > 26.0:
		return Color(0.92, 0.94, 0.97)  # neve
	if slope > 0.55 or h > 18.0:
		return Color(0.45, 0.43, 0.4)  # rocha
	return Color(0.3, 0.52, 0.22).lerp(Color(0.42, 0.55, 0.25), clampf(h / 15.0, 0.0, 1.0))


func _build_terrain() -> void:
	var n := TERRAIN_SIZE + 1
	var half := TERRAIN_SIZE / 2.0
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for zi in n:
		for xi in n:
			heights[zi * n + xi] = height_at(xi - half, zi - half)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zi in n:
		for xi in n:
			var h := heights[zi * n + xi]
			var hl := heights[zi * n + maxi(xi - 1, 0)]
			var hr := heights[zi * n + mini(xi + 1, n - 1)]
			var hd := heights[maxi(zi - 1, 0) * n + xi]
			var hu := heights[mini(zi + 1, n - 1) * n + xi]
			var normal := Vector3(hl - hr, 2.0, hd - hu).normalized()
			st.set_normal(normal)
			st.set_color(_terrain_color(h, 1.0 - normal.y))
			st.add_vertex(Vector3(xi - half, h, zi - half))
	for zi in n - 1:
		for xi in n - 1:
			var i := zi * n + xi
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(i + n)
			st.add_index(i + 1)
			st.add_index(i + n + 1)
			st.add_index(i + n)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	for t in ["grass", "dirt", "rock", "sand", "snow"]:
		mat.set_shader_parameter(t + "_alb", Nature.tex(t + "_albedo"))
		mat.set_shader_parameter(t + "_nrm", Nature.tex(t + "_normal"))
	var macro := NoiseTexture2D.new()
	macro.seamless = true
	macro.width = 512
	macro.height = 512
	var mn := FastNoiseLite.new()
	mn.frequency = 0.01
	mn.fractal_octaves = 4
	macro.noise = mn
	mat.set_shader_parameter("macro_noise", macro)
	mat.set_shader_parameter("water_level", Magic.WATER_LEVEL)
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	add_child(mi)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	col.shape = shape
	body.add_child(col)
	# Chão extra (invisível) sob a área de testes: pilhas pesadas não afundam no heightmap.
	var slab := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(36, 4, 36)
	slab.shape = box
	slab.position.y = 1.0 - 2.0
	body.add_child(slab)
	add_child(body)


func _build_water() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	pm.subdivide_width = 200
	pm.subdivide_depth = 200
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("normal_a", Nature.tex("water_normal"))
	m.set_shader_parameter("use_depth", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = Magic.WATER_LEVEL
	add_child(mi)


func _spawn_trees() -> void:
	var placed := 0
	var tries := 0
	while placed < 260 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-118, 118)
		var z := rng.randf_range(-118, 118)
		if Vector2(x, z).length() < 22.0:
			continue
		var h := height_at(x, z)
		if h < Magic.WATER_LEVEL + 1.2 or h > 21.0:
			continue
		# florestas em manchas; pinheiros no alto, carvalhos embaixo
		var forest := noise.get_noise_2d(x * 3.0 + 500.0, z * 3.0)
		if forest < -0.08:
			continue
		var t := MagicTree.new()
		t.kind = "pine" if h + rng.randf_range(-4.0, 4.0) > 7.0 else "oak"
		t.variant = rng.randi()
		t.tree_scale = rng.randf_range(0.8, 1.25)
		add_child(t)
		t.position = Vector3(x, h - 0.15, z)
		t.rotation.y = rng.randf() * TAU
		placed += 1


## Pedras grandes (paradas) e arbustos para deixar o mundo mais cheio.
func _spawn_nature_decor() -> void:
	for i in 90:
		var x := rng.randf_range(-120, 120)
		var z := rng.randf_range(-120, 120)
		if Vector2(x, z).length() < 18.0:
			continue
		var h := height_at(x, z)
		if h < Magic.WATER_LEVEL - 1.0:
			continue
		var body := StaticBody3D.new()
		var rock := Nature.instance("rock", rng.randi())
		var s := rng.randf_range(0.8, 3.5)
		var sc := Vector3(s, s * rng.randf_range(0.6, 1.1), s)
		rock.scale = sc
		body.add_child(rock)
		var mi: MeshInstance3D = Nature.meshes(rock)[0]
		var col := CollisionShape3D.new()
		col.shape = mi.mesh.create_convex_shape(true, true)
		col.scale = sc
		body.add_child(col)
		add_child(body)
		body.position = Vector3(x, h - s * 0.15, z)
		body.rotation.y = rng.randf() * TAU
	for i in 160:
		var x := rng.randf_range(-118, 118)
		var z := rng.randf_range(-118, 118)
		var h := height_at(x, z)
		if h < Magic.WATER_LEVEL + 0.8 or h > 19.0 or Vector2(x, z).length() < 16.0:
			continue
		var bush := Nature.instance("bush", rng.randi())
		bush.scale = Vector3.ONE * rng.randf_range(0.8, 1.6)
		add_child(bush)
		bush.position = Vector3(x, h - 0.05, z)
		bush.rotation.y = rng.randf() * TAU


func _build_grass() -> void:
	var g := GrassField.new()
	g.height_fn = height_at
	g.half_size = TERRAIN_SIZE / 2.0 - 8.0
	g.water_level = Magic.WATER_LEVEL
	add_child(g)
	g.build()


func _build_atmosphere() -> void:
	var a := Atmosphere.new()
	a.sun = sun
	a.moon = moon
	a.env = env
	a.sky_mat = sky_mat
	add_child(a)


func spawn_prop(kind: String, size: Vector3, mat: int, pos: Vector3, rot_y: float = 0.0) -> MagicProp:
	var p := MagicProp.make(kind, size, mat)
	add_child(p)
	p.position = pos
	p.rotation.y = rot_y
	p.sleeping = true  # pilhas começam paradas até alguém mexer
	return p


func _ground(x: float, z: float) -> float:
	return height_at(x, z)


## Área de testes no centro do mapa: tudo pertinho para experimentar as magias.
func _build_playground() -> void:
	var g := 1.0
	# Pirâmide de caixas de madeira
	for row in 4:
		for i in 4 - row:
			spawn_prop("box", Vector3.ONE, MagicProp.Mat.WOOD,
				Vector3(8.0 + i * 1.02 + row * 0.51, g + 0.5 + row * 1.0, -6.0))
	# Torre de pedra
	for level in 10:
		spawn_prop("box", Vector3(1.6, 0.7, 1.6), MagicProp.Mat.STONE,
			Vector3(-8.0, g + 0.35 + level * 0.7, -8.0), level * 0.2)
	# Barris de metal
	for i in 6:
		spawn_prop("cylinder", Vector3(0.8, 1.2, 0.8), MagicProp.Mat.METAL,
			Vector3(4.0 + (i % 3) * 0.9, g + 0.6, 7.0 + (i / 3) * 0.9))
	# Dominós de madeira
	for i in 14:
		spawn_prop("box", Vector3(0.25, 2.0, 1.0), MagicProp.Mat.WOOD,
			Vector3(-14.0 + i * 1.1, g + 1.0, 4.0))
	# Bolas
	spawn_prop("sphere", Vector3(1.6, 1.6, 1.6), MagicProp.Mat.STONE, Vector3(-3.0, g + 0.8, -12.0))
	spawn_prop("sphere", Vector3(1.0, 1.0, 1.0), MagicProp.Mat.WOOD, Vector3(0.0, g + 0.5, -10.0))
	spawn_prop("sphere", Vector3(1.2, 1.2, 1.2), MagicProp.Mat.METAL, Vector3(3.0, g + 0.6, -12.0))
	# Bloco de gelo escorregadio
	spawn_prop("box", Vector3(1.5, 1.5, 1.5), MagicProp.Mat.ICE, Vector3(-4.0, g + 0.75, 8.0))
	# Cabaninha de madeira (paredes de tábuas + telhado) para incendiar
	var cx := 14.0
	var cz := 10.0
	for i in 5:
		spawn_prop("box", Vector3(0.3, 2.4, 1.0), MagicProp.Mat.WOOD, Vector3(cx - 2.0, g + 1.2, cz - 2.0 + i))
		spawn_prop("box", Vector3(0.3, 2.4, 1.0), MagicProp.Mat.WOOD, Vector3(cx + 2.0, g + 1.2, cz - 2.0 + i))
	for i in 3:
		spawn_prop("box", Vector3(1.0, 2.4, 0.3), MagicProp.Mat.WOOD, Vector3(cx - 1.0 + i, g + 1.2, cz + 2.5))
	spawn_prop("box", Vector3(4.8, 0.3, 5.4), MagicProp.Mat.WOOD, Vector3(cx, g + 2.6, cz))


## Ruínas de pedra espalhadas pelo mapa, com caixas e barris para descobrir.
func _spawn_ruins() -> void:
	var made := 0
	var tries := 0
	while made < 7 and tries < 200:
		tries += 1
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(40.0, 100.0)
		var x := cos(ang) * dist
		var z := sin(ang) * dist
		var h := height_at(x, z)
		if h < Magic.WATER_LEVEL + 1.0 or h > 18.0:
			continue
		var pillars := rng.randi_range(5, 8)
		for i in pillars:
			var a := TAU * i / pillars
			var px := x + cos(a) * 6.0
			var pz := z + sin(a) * 6.0
			var ph := height_at(px, pz)
			var levels := rng.randi_range(1, 5)
			for l in levels:
				spawn_prop("box", Vector3(1.2, 1.2, 1.2), MagicProp.Mat.STONE,
					Vector3(px, ph + 0.6 + l * 1.21, pz), a)
		for i in rng.randi_range(3, 6):
			var cx := x + rng.randf_range(-2.5, 2.5)
			var cz := z + rng.randf_range(-2.5, 2.5)
			var kind := "box" if rng.randf() < 0.6 else "cylinder"
			var m := MagicProp.Mat.WOOD if kind == "box" else MagicProp.Mat.METAL
			spawn_prop(kind, Vector3(0.9, 1.0, 0.9), m, Vector3(cx, height_at(cx, cz) + 0.6 + i * 0.05, cz))
		made += 1


func _scatter_props() -> void:
	for i in 70:
		var x := rng.randf_range(-110, 110)
		var z := rng.randf_range(-110, 110)
		var h := height_at(x, z)
		if h < Magic.WATER_LEVEL + 0.5 or Vector2(x, z).length() < 20.0:
			continue
		var r := rng.randf()
		if r < 0.45:
			var s := rng.randf_range(0.5, 1.3)
			var rk := MagicProp.make("rock", Vector3(s, s, s), MagicProp.Mat.STONE)
			rk.variant = rng.randi()
			add_child(rk)
			rk.position = Vector3(x, h + s * 0.9, z)
			rk.rotation.y = rng.randf() * TAU
		elif r < 0.8:
			spawn_prop("box", Vector3.ONE, MagicProp.Mat.WOOD, Vector3(x, h + 0.6, z), rng.randf() * TAU)
		else:
			spawn_prop("cylinder", Vector3(0.8, 1.2, 0.8), MagicProp.Mat.METAL, Vector3(x, h + 0.7, z))


# ---------- Jogador ----------

func _spawn_player() -> void:
	player = Player.new()
	player.spawn_point = Vector3(0, height_at(0, 14) + 1.0, 14)
	add_child(player)
	player.global_position = player.spawn_point
	var hud := Hud.new()
	hud.player = player
	add_child(hud)
