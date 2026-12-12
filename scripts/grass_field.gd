class_name GrassField
extends Node3D
## Grama densa e flores espalhadas em pedaços (chunks) de 16 m.
## Cada pedaço só é desenhado perto da câmera, então dá para ter muita grama.

const CHUNK := 16.0
const CLUMPS_PER_CHUNK := 520
const FLOWERS_PER_CHUNK := 26

var height_fn: Callable   # (x, z) -> altura do terreno
var half_size := 128.0
var water_level := -3.0


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var clump := _clump_mesh(rng)
	var flower := _flower_mesh(rng)
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/grass.gdshader")
	var flower_mat := ShaderMaterial.new()
	flower_mat.shader = grass_mat.shader
	flower_mat.set_shader_parameter("base_color", Color(0.12, 0.22, 0.06))
	flower_mat.set_shader_parameter("tip_color", Color(1, 1, 1))
	var n := int(half_size * 2.0 / CHUNK)
	for cz in n:
		for cx in n:
			var origin := Vector3(-half_size + cx * CHUNK, 0, -half_size + cz * CHUNK)
			_chunk(origin, clump, grass_mat, CLUMPS_PER_CHUNK, rng, false)
			_chunk(origin, flower, flower_mat, FLOWERS_PER_CHUNK, rng, true)


func _chunk(origin: Vector3, mesh: Mesh, mat: Material, count: int, rng: RandomNumberGenerator, flowers: bool) -> void:
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for i in count:
		var x := origin.x + rng.randf() * CHUNK
		var z := origin.z + rng.randf() * CHUNK
		var h: float = height_fn.call(x, z)
		if h < water_level + 0.6 or h > 19.0:
			continue
		var slope := absf(height_fn.call(x + 1.0, z) - h) + absf(height_fn.call(x, z + 1.0) - h)
		if slope > 0.7:
			continue
		# grama em manchas: mais densa em alguns lugares
		var patch := sin(x * 0.11 + sin(z * 0.07) * 2.0) * cos(z * 0.09 + x * 0.03)
		if rng.randf() > 0.55 + patch * 0.45:
			continue
		var s := rng.randf_range(0.7, 1.35)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		xforms.append(Transform3D(b, Vector3(x, h - 0.03, z)))
		if flowers:
			colors.append([Color(1, 1, 0.95), Color(1, 0.85, 0.2), Color(0.75, 0.45, 1.0), Color(1, 0.45, 0.5)][rng.randi() % 4])
		else:
			var dry := rng.randf()
			colors.append(Color(1, 1, 1).lerp(Color(1.25, 1.1, 0.6), dry * dry * 0.7))
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 75.0
	mmi.visibility_range_end_margin = 5.0
	add_child(mmi)


## Um tufo: várias lâminas finas e curvas.
func _clump_mesh(rng: RandomNumberGenerator) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 12:
		var a := rng.randf() * TAU
		var r := rng.randf() * 0.22
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var h := rng.randf_range(0.25, 0.55)
		var w := rng.randf_range(0.018, 0.034)
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0, sin(face)) * w
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.2)
		var shade := Color(1, 1, 1) * rng.randf_range(0.8, 1.1)
		# 2 segmentos, afinando até a ponta
		var p0l := base - side
		var p0r := base + side
		var mid := base + Vector3.UP * h * 0.55 + lean * 0.4
		var p1l := mid - side * 0.6
		var p1r := mid + side * 0.6
		var tip := base + Vector3.UP * h + lean
		for tri in [[p0l, p0r, p1r], [p0l, p1r, p1l], [p1l, p1r, tip]]:
			for v in tri:
				st.set_color(shade)
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	return st.commit()


## Flor: cabinho e pétalas em cruz.
func _flower_mesh(rng: RandomNumberGenerator) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color(0.3, 0.6, 0.2)
	var h := 0.42
	var stem := [Vector3(-0.008, 0, 0), Vector3(0.008, 0, 0), Vector3(0.0, h, 0)]
	for v in stem:
		st.set_color(green)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	for k in 5:
		var a := TAU * k / 5.0
		var d := Vector3(cos(a), 0.15, sin(a)) * 0.055
		var n := Vector3(-sin(a), 0, cos(a)) * 0.025
		var c := Vector3(0, h, 0)
		for v in [c, c + d + n, c + d * 1.6, c, c + d * 1.6, c + d - n]:
			st.set_color(Color(1, 1, 1))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()
