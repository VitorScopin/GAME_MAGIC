class_name WizardModel
extends Node3D
## Modelo do mago feito de formas simples, com animação procedural por código
## (parado, andar, correr, pular, cair, lançar magia, telecinese, esquiva).
## A frente do modelo é -Z.

const SKIN := Color(0.93, 0.76, 0.62)
const ROBE := Color(0.25, 0.2, 0.55)
const ROBE_DARK := Color(0.17, 0.13, 0.4)
const TRIM := Color(0.85, 0.7, 0.25)
const BEARD := Color(0.88, 0.88, 0.9)
const WOOD := Color(0.42, 0.28, 0.15)

var hips: Node3D
var torso: Node3D
var head: Node3D
var hat_tip: Node3D
var arm_l: Node3D
var arm_r: Node3D
var forearm_l: Node3D
var forearm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var cape: Node3D
var staff: Node3D
var orb: MeshInstance3D
var orb_light: OmniLight3D
var _orb_mat: StandardMaterial3D

var _phase := 0.0
var _cast_t := 0.0      # 1 -> 0 depois de lançar
var _land_t := 0.0      # amortecimento ao aterrissar
var _dash_t := 0.0
var _blink_t := 0.0
var _hat_sway := Vector2.ZERO


func _ready() -> void:
	_build()


# ---------- Construção ----------

func _mat(c: Color, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _part(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m


func _build() -> void:
	hips = _pivot(self, Vector3(0, 0.9, 0))

	# Pernas (o manto cobre quase tudo; aparecem as botas)
	leg_l = _pivot(hips, Vector3(-0.14, 0, 0))
	leg_r = _pivot(hips, Vector3(0.14, 0, 0))
	for leg in [leg_l, leg_r]:
		_part(leg, _capsule(0.1, 0.8), ROBE_DARK, Vector3(0, -0.42, 0))
		_part(leg, BoxMesh.new(), Color(0.3, 0.2, 0.12), Vector3(0, -0.84, -0.06)).scale = Vector3(0.18, 0.12, 0.3)

	torso = _pivot(hips, Vector3(0, 0.05, 0))
	# Manto: saia em cone + tronco
	_part(torso, _cyl(0.24, 0.42, 0.85), ROBE, Vector3(0, -0.35, 0))
	_part(torso, _cyl(0.2, 0.25, 0.55), ROBE, Vector3(0, 0.3, 0))
	_part(torso, _cyl(0.255, 0.255, 0.08), TRIM, Vector3(0, 0.05, 0))   # cinto
	_part(torso, _cyl(0.425, 0.425, 0.05), TRIM, Vector3(0, -0.76, 0))  # barra do manto

	# Capa nas costas
	cape = _pivot(torso, Vector3(0, 0.55, 0.2))
	var cape_mesh := _part(cape, BoxMesh.new(), ROBE_DARK, Vector3(0, -0.6, 0.02))
	cape_mesh.scale = Vector3(0.55, 1.2, 0.04)

	# Cabeça, barba, olhos, chapéu
	head = _pivot(torso, Vector3(0, 0.62, 0))
	_part(head, _sphere(0.17), SKIN, Vector3(0, 0.12, 0))
	_part(head, _cyl(0.0, 0.14, 0.32), BEARD, Vector3(0, -0.05, -0.08), Vector3(160, 0, 0))
	_part(head, _sphere(0.035), SKIN.darkened(0.1), Vector3(0, 0.1, -0.17))  # nariz
	for x in [-0.06, 0.06]:
		_part(head, _sphere(0.022), Color(0.1, 0.1, 0.15), Vector3(x, 0.16, -0.15))
	_part(head, _cyl(0.36, 0.36, 0.03), ROBE_DARK, Vector3(0, 0.26, 0))  # aba
	var hat := _pivot(head, Vector3(0, 0.27, 0))
	_part(hat, _cyl(0.1, 0.2, 0.3), ROBE_DARK, Vector3(0, 0.15, 0))
	_part(hat, _cyl(0.205, 0.205, 0.05), TRIM, Vector3(0, 0.03, 0))
	hat_tip = _pivot(hat, Vector3(0, 0.3, 0))
	_part(hat_tip, _cyl(0.0, 0.1, 0.35), ROBE_DARK, Vector3(0, 0.17, 0))

	# Braços: ombro -> antebraço -> mão
	arm_l = _pivot(torso, Vector3(-0.27, 0.48, 0))
	arm_r = _pivot(torso, Vector3(0.27, 0.48, 0))
	for side in [[arm_l, -1.0], [arm_r, 1.0]]:
		var arm: Node3D = side[0]
		_part(arm, _cyl(0.08, 0.1, 0.32), ROBE, Vector3(0, -0.16, 0))
		var fore := _pivot(arm, Vector3(0, -0.32, 0))
		_part(fore, _cyl(0.12, 0.08, 0.3), ROBE, Vector3(0, -0.14, 0))  # manga larga
		_part(fore, _sphere(0.06), SKIN, Vector3(0, -0.32, 0))
		if side[1] < 0.0:
			forearm_l = fore
		else:
			forearm_r = fore

	# Cajado na mão direita, com orbe que mostra o elemento
	staff = _pivot(forearm_r, Vector3(0, -0.32, -0.08))
	_part(staff, _cyl(0.025, 0.03, 1.7), WOOD, Vector3(0, 0.25, 0))
	_part(staff, _cyl(0.07, 0.035, 0.12), WOOD, Vector3(0, 1.1, 0))
	orb = _part(staff, _sphere(0.09), Color.WHITE, Vector3(0, 1.22, 0))
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.emission_enabled = true
	_orb_mat.emission_energy_multiplier = 3.0
	orb.material_override = _orb_mat
	orb_light = OmniLight3D.new()
	orb_light.omni_range = 3.0
	orb_light.light_energy = 0.8
	orb_light.position = orb.position
	staff.add_child(orb_light)
	set_orb_color(Color(1.0, 0.45, 0.1))


# ---------- API ----------

func set_orb_color(c: Color) -> void:
	_orb_mat.albedo_color = c
	_orb_mat.emission = c
	orb_light.light_color = c


func orb_global_position() -> Vector3:
	return orb.global_position


func play_cast() -> void:
	_cast_t = 1.0


func play_land(strength: float) -> void:
	_land_t = clampf(strength, 0.0, 1.0)


func play_dash() -> void:
	_dash_t = 1.0


## Chamado todo quadro pelo jogador.
## speed: velocidade horizontal; on_floor; vy: velocidade vertical;
## holding: telecinese ativa; aim_pitch: inclinação da câmera (rad).
func animate(delta: float, speed: float, on_floor: bool, vy: float, holding: bool, aim_pitch: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var run := clampf(speed / 10.0, 0.0, 1.0)
	_phase += delta * lerpf(0.0, 13.0, clampf(speed / 6.0, 0.0, 1.6))
	_cast_t = maxf(0.0, _cast_t - delta * 3.0)
	_land_t = maxf(0.0, _land_t - delta * 4.0)
	_dash_t = maxf(0.0, _dash_t - delta * 3.0)
	var k := 1.0 - exp(-14.0 * delta)

	var leg_swing := 0.0
	var arm_swing := 0.0
	var bob := 0.0
	var lean := 0.0
	var leg_l_x := 0.0
	var leg_r_x := 0.0
	if on_floor:
		var amp := lerpf(0.0, 0.75, clampf(speed / 6.0, 0.0, 1.0))
		leg_swing = sin(_phase) * amp
		arm_swing = sin(_phase) * amp * 0.7
		bob = absf(sin(_phase)) * 0.06 * clampf(speed / 6.0, 0.0, 1.0)
		bob += sin(t * 2.0) * 0.012 * (1.0 - run)  # respiração parado
		lean = run * 0.18
		leg_l_x = leg_swing
		leg_r_x = -leg_swing
	else:
		# no ar: pernas dobradas, subindo ou caindo
		var rising := clampf(vy / 8.0, -1.0, 1.0)
		leg_l_x = 0.7 if rising > 0.0 else 0.25
		leg_r_x = -0.3 if rising > 0.0 else 0.45
		lean = 0.1 - rising * 0.1
	lean += _dash_t * 0.5

	hips.position.y = lerpf(hips.position.y, 0.9 + bob - _land_t * 0.18, k)
	torso.rotation.x = lerpf(torso.rotation.x, -lean + _land_t * -0.2, k)
	torso.rotation.y = lerpf(torso.rotation.y, sin(_phase) * 0.08 * run, k)
	leg_l.rotation.x = lerpf(leg_l.rotation.x, leg_l_x, k)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, leg_r_x, k)
	head.rotation.x = lerpf(head.rotation.x, clampf(aim_pitch * 0.5, -0.5, 0.5) + lean * 0.5, k)

	# Braço esquerdo: balança andando, abre no ar, aponta ao segurar objeto
	var al := Vector3(-arm_swing, 0, -0.15)
	if not on_floor:
		al = Vector3(-0.3, 0, -0.9)
	if holding:
		al = Vector3(1.4 + aim_pitch, 0, 0.1) + Vector3(sin(t * 9.0) * 0.04, 0, 0)
	arm_l.rotation = arm_l.rotation.lerp(al, k)
	forearm_l.rotation.x = lerpf(forearm_l.rotation.x, 0.4 if holding else 0.25, k)

	# Braço direito (cajado): levanta e golpeia para frente ao lançar
	var ar := Vector3(arm_swing * 0.5 + 0.25, 0, 0.12)
	if not on_floor:
		ar = Vector3(0.5, 0, 0.5)
	if _cast_t > 0.0:
		var c := sin(_cast_t * PI)  # sobe e desce
		ar = Vector3(lerpf(0.4, 1.9 + aim_pitch, c), 0, 0.1)
	arm_r.rotation = arm_r.rotation.lerp(ar, k * 1.5)
	forearm_r.rotation.x = lerpf(forearm_r.rotation.x, 0.5 - _cast_t * 0.5, k)
	# O cajado fica quase em pé e inclina para o alvo ao lançar
	var staff_pitch := lerpf(-0.15, -1.2 + aim_pitch, sin(_cast_t * PI))
	staff.rotation.x = staff_pitch - arm_r.rotation.x - forearm_r.rotation.x - torso.rotation.x

	# Orbe pulsa, mais forte logo após lançar
	_orb_mat.emission_energy_multiplier = 2.5 + sin(t * 4.0) * 0.6 + _cast_t * 6.0
	orb_light.light_energy = 0.8 + _cast_t * 3.0

	# Capa e ponta do chapéu balançam com o movimento
	var cape_target := 0.15 + run * 0.6 + (0.5 if vy < -2.0 else 0.0) + _dash_t * 0.6
	cape.rotation.x = lerpf(cape.rotation.x, -cape_target - sin(t * 6.0 + _phase) * 0.05, k * 0.5)
	_hat_sway = _hat_sway.lerp(Vector2(run * 0.35 + clampf(-vy * 0.04, -0.3, 0.4), sin(t * 1.7) * 0.08), k * 0.4)
	hat_tip.rotation = Vector3(_hat_sway.x, 0, _hat_sway.y)
