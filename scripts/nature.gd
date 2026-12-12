class_name Nature
extends RefCounted
## Carrega os modelos de natureza (feitos no Blender) e aplica os materiais com shader.

const TEX := "res://assets/textures/"
const TREES := {
	"oak": ["res://assets/nature/oak_1.glb", "res://assets/nature/oak_2.glb", "res://assets/nature/oak_3.glb"],
	"pine": ["res://assets/nature/pine_1.glb", "res://assets/nature/pine_2.glb", "res://assets/nature/pine_3.glb"],
	"bush": ["res://assets/nature/bush_1.glb", "res://assets/nature/bush_2.glb"],
	"rock": ["res://assets/nature/rock_1.glb", "res://assets/nature/rock_2.glb",
		"res://assets/nature/rock_3.glb", "res://assets/nature/rock_4.glb"],
}

static var _cache := {}
static var _mats := {}


static func tex(name: String) -> Texture2D:
	return load(TEX + name + ".png")


static func material(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m: Material
	match kind:
		"leaves", "needles", "bush_leaves":
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/foliage.gdshader")
			var src := "needles" if kind == "needles" else "leaves"
			sm.set_shader_parameter("albedo_tex", tex(src + "_albedo"))
			sm.set_shader_parameter("normal_tex", tex(src + "_normal"))
			if kind == "needles":
				sm.set_shader_parameter("tint", Color(0.9, 1.0, 0.95))
			elif kind == "bush_leaves":
				sm.set_shader_parameter("tint", Color(1.05, 1.1, 0.9))
				sm.set_shader_parameter("sway", 0.6)
			m = sm
		"bark":
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/bark.gdshader")
			sm.set_shader_parameter("albedo_tex", tex("bark_albedo"))
			sm.set_shader_parameter("normal_tex", tex("bark_normal"))
			m = sm
		"rock":
			var sm := StandardMaterial3D.new()
			sm.albedo_texture = tex("rock_albedo")
			sm.normal_enabled = true
			sm.normal_texture = tex("rock_normal")
			sm.normal_scale = 1.5
			sm.uv1_triplanar = true
			sm.uv1_world_triplanar = true
			sm.uv1_scale = Vector3(0.35, 0.35, 0.35)
			sm.roughness = 0.9
			m = sm
	_mats[kind] = m
	return m


## Material de objeto físico por material mágico (triplanar: serve para qualquer forma).
static func prop_material(mat_name: String) -> StandardMaterial3D:
	var sm := StandardMaterial3D.new()
	var src: String = {"wood": "wood_planks", "stone": "stone_bricks", "metal": "metal", "ice": "ice", "rock": "rock"}[mat_name]
	sm.albedo_texture = tex(src + "_albedo")
	sm.normal_enabled = true
	sm.normal_texture = tex(src + "_normal")
	sm.uv1_triplanar = true
	sm.uv1_scale = Vector3(0.5, 0.5, 0.5) if mat_name != "rock" else Vector3(0.3, 0.3, 0.3)
	sm.roughness = 0.85
	match mat_name:
		"metal":
			sm.metallic = 0.75
			sm.roughness = 0.45
		"ice":
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.roughness = 0.08
			sm.metallic_specular = 1.0
		"stone":
			sm.uv1_scale = Vector3(0.6, 0.6, 0.6)
	return sm


## Instancia um modelo da natureza com os materiais certos.
static func instance(kind: String, variant: int) -> Node3D:
	var list: Array = TREES[kind]
	var path: String = list[variant % list.size()]
	if not _cache.has(path):
		_cache[path] = load(path)
	var node: Node3D = (_cache[path] as PackedScene).instantiate()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("Leaves"):
			mi.material_override = material("needles" if kind == "pine" else ("bush_leaves" if kind == "bush" else "leaves"))
		elif n.begins_with("Trunk"):
			mi.material_override = material("bark")
		else:
			mi.material_override = material("rock")
	return node


static func meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		out.append(mi)
	return out
