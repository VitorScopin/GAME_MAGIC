class_name MagicProp
extends RigidBody3D
## Objeto com física que reage à magia de acordo com o material.
##   Madeira: pega fogo, espalha fogo e vira cinzas.
##   Pedra:   pesada, não queima.
##   Metal:   muito pesado, esquenta e brilha.
##   Gelo:    escorregadio, derrete com fogo.

enum Mat { WOOD, STONE, METAL, ICE }

# Cor multiplicada pela textura (branco = textura pura)
const COLORS := {
	Mat.WOOD: Color(1.0, 1.0, 1.0),
	Mat.STONE: Color(1.0, 1.0, 1.0),
	Mat.METAL: Color(1.0, 1.0, 1.0),
	Mat.ICE: Color(0.95, 1.0, 1.0, 0.8),
}
const MAT_NAMES := {Mat.WOOD: "wood", Mat.STONE: "stone", Mat.METAL: "metal", Mat.ICE: "ice"}
const DENSITY := {Mat.WOOD: 0.5, Mat.STONE: 2.2, Mat.METAL: 3.5, Mat.ICE: 0.9}
const BURN_TIME := 9.0
const FROZEN_TINT := Color(0.6, 0.85, 1.0)

var mat: int = Mat.WOOD
var kind := "box"          # box, sphere, cylinder, rock (modelo do Blender)
var variant := 0
var size := Vector3.ONE    # para sphere: size.x = diâmetro; cylinder: x = diâmetro, y = altura
var base_color := Color.WHITE
var permanent_ice := false # paredes/pilares de gelo criados por magia

var burning := false
var burn_left := 0.0
var heat := 0.0
var frozen_left := 0.0

var _surface: StandardMaterial3D
var _fire: CPUParticles3D
var _light: OmniLight3D
var _spread_timer := 0.0


static func make(p_kind: String, p_size: Vector3, p_mat: int) -> MagicProp:
	var p := MagicProp.new()
	p.kind = p_kind
	p.size = p_size
	p.mat = p_mat
	p.base_color = COLORS[p_mat]
	return p


func _ready() -> void:
	add_to_group("magic")
	var mi := MeshInstance3D.new()
	var col := CollisionShape3D.new()
	match kind:
		"rock":
			var rock_model := Nature.instance("rock", variant)
			var rock_mesh: Mesh = Nature.meshes(rock_model)[0].mesh
			rock_model.free()
			mi.mesh = rock_mesh
			mi.scale = size
			col.shape = rock_mesh.create_convex_shape(true, true)
			col.scale = size
		"sphere":
			var sm := SphereMesh.new()
			sm.radius = size.x / 2.0
			sm.height = size.x
			mi.mesh = sm
			var ss := SphereShape3D.new()
			ss.radius = size.x / 2.0
			col.shape = ss
		"cylinder":
			var cm := CylinderMesh.new()
			cm.top_radius = size.x / 2.0
			cm.bottom_radius = size.x / 2.0
			cm.height = size.y
			mi.mesh = cm
			var cs := CylinderShape3D.new()
			cs.radius = size.x / 2.0
			cs.height = size.y
			col.shape = cs
		_:
			var bm := BoxMesh.new()
			bm.size = size
			mi.mesh = bm
			var bs := BoxShape3D.new()
			bs.size = size
			col.shape = bs
	_surface = Nature.prop_material("rock" if kind == "rock" else MAT_NAMES[mat])
	_surface.albedo_color = base_color
	mi.material_override = _surface
	add_child(mi)
	add_child(col)

	mass = maxf(0.5, _volume() * DENSITY[mat] * 20.0)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.03 if mat == Mat.ICE else 0.8
	pm.bounce = 0.05
	physics_material_override = pm
	if permanent_ice:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true


func _volume() -> float:
	match kind:
		"sphere":
			return 4.0 / 3.0 * PI * pow(size.x / 2.0, 3)
		"cylinder":
			return PI * pow(size.x / 2.0, 2) * size.y
		"rock":
			return 3.0 * size.x * size.y * size.z
	return size.x * size.y * size.z


# ---------- Reações à magia ----------

func ignite() -> void:
	if mat == Mat.ICE:
		melt()
		return
	if frozen_left > 0.0:
		thaw()
		return
	match mat:
		Mat.WOOD:
			if not burning:
				burning = true
				burn_left = BURN_TIME
				_spread_timer = 0.8
				_show_fire(true)
		Mat.METAL:
			heat = 6.0


func chill(t: float) -> void:
	if burning:
		extinguish()
		return
	heat = 0.0
	if mat == Mat.ICE:
		return
	frozen_left = maxf(frozen_left, t)
	freeze = true
	_refresh_color()


func thaw() -> void:
	if frozen_left <= 0.0:
		return
	frozen_left = 0.0
	freeze = false
	_refresh_color()


func extinguish() -> void:
	if not burning:
		return
	burning = false
	_show_fire(false)
	_refresh_color()


func melt() -> void:
	Fx.burst(get_parent(), global_position, Color(0.8, 0.9, 1.0, 0.8), 30, 4.0, 1.0)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.05, 0.05, 0.05), 0.6)
	tw.tween_callback(queue_free)


# ---------- Simulação ----------

func _physics_process(delta: float) -> void:
	if burning:
		burn_left -= delta
		_spread_timer -= delta
		if _spread_timer <= 0.0:
			_spread_timer = 0.7
			_spread_fire()
		_refresh_color()
		if global_position.y < Magic.WATER_LEVEL:
			extinguish()
		elif burn_left <= 0.0:
			_burn_out()
			return
	if frozen_left > 0.0:
		frozen_left -= delta
		if frozen_left <= 0.0:
			thaw()
	if heat > 0.0:
		heat -= delta
		_refresh_color()
	if global_position.y < -80.0:
		queue_free()


func _spread_fire() -> void:
	var reach := size.length() * 0.5 + 1.3
	for n in Magic.nodes_in_radius(get_tree(), global_position, reach):
		if n != self and n.has_method("ignite") and randf() < 0.45:
			n.ignite()


func _burn_out() -> void:
	Fx.burst(get_parent(), global_position, Color(1.0, 0.5, 0.1), 40, 3.0, 1.2)
	Fx.burst(get_parent(), global_position, Color(0.15, 0.15, 0.15, 0.8), 30, 2.0, 1.5)
	queue_free()


func _show_fire(on: bool) -> void:
	if on and _fire == null:
		_fire = Fx.fire_emitter(size * 0.5)
		add_child(_fire)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.55, 0.15)
		_light.light_energy = 2.0
		_light.omni_range = 5.0
		add_child(_light)
	elif not on and _fire:
		_fire.queue_free()
		_light.queue_free()
		_fire = null
		_light = null


func _refresh_color() -> void:
	var c := base_color
	if burning:
		c = c.lerp(Color(0.08, 0.06, 0.05), 1.0 - burn_left / BURN_TIME)
	if frozen_left > 0.0:
		c = c.lerp(FROZEN_TINT, 0.65)
	_surface.albedo_color = c
	if mat == Mat.METAL and heat > 0.0:
		_surface.emission_enabled = true
		_surface.emission = Color(1.0, 0.25, 0.05)
		_surface.emission_energy_multiplier = clampf(heat / 3.0, 0.0, 2.0)
	elif mat == Mat.METAL:
		_surface.emission_enabled = false
