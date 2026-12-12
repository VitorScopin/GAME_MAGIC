class_name WizardModel
extends Node3D
## Modelo do mago feito no Blender (assets/characters/wizard/wizard.glb),
## gerado por tools/blender/build_wizard.py. Este script escolhe a animação
## certa a cada quadro e controla o brilho do cristal do cajado.
## A frente do modelo é -Z.

const MODEL := preload("res://assets/characters/wizard/wizard.glb")
const LOOPS := ["Idle", "Walk", "Run", "Hold", "Fall"]

const VIEW_PARTS := ["Staff", "Orb", "Hand_R"]
const VIEW_LAYER := 3

## true = versão "de primeira pessoa": só mão direita, manga e cajado,
## presa na câmera e visível apenas por ela.
var viewmodel := false

var anim: AnimationPlayer
var skeleton: Skeleton3D
var orb_marker: Node3D
var orb_light: OmniLight3D
var _orb_mat: StandardMaterial3D
var _orb_color := Color(1.0, 0.45, 0.1)

var _cast_t := 0.0
var _land_t := 0.0
var _dash_t := 0.0
var _current := ""


func _ready() -> void:
	var inst := MODEL.instantiate()
	inst.rotation.y = PI  # o glTF olha para +Z; o jogo usa -Z como frente
	add_child(inst)
	anim = inst.find_children("*", "AnimationPlayer", true, false)[0]
	skeleton = inst.find_children("*", "Skeleton3D", true, false)[0]
	for a_name in LOOPS:
		if anim.has_animation(a_name):
			anim.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR
	_setup_orb()
	if viewmodel:
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name) in VIEW_PARTS:
				mi.layers = 1 << (VIEW_LAYER - 1)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.visible = false
		orb_light.shadow_enabled = false
	_play("Idle", 0.0)


## Prende uma luz no cristal do cajado, que acompanha a mão direita.
func _setup_orb() -> void:
	var orb := skeleton.find_child("Orb", true, false) as MeshInstance3D
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.emission_enabled = true
	_orb_mat.roughness = 0.05
	_orb_mat.metallic_specular = 1.0
	if orb:
		orb.material_override = _orb_mat
	var att := BoneAttachment3D.new()
	att.bone_name = "hand.R"
	skeleton.add_child(att)
	orb_marker = Node3D.new()
	att.add_child(orb_marker)
	if orb:
		var center := orb.transform * orb.get_aabb().get_center()
		var bone := skeleton.find_bone("hand.R")
		orb_marker.position = skeleton.get_bone_global_rest(bone).affine_inverse() * center
	orb_light = OmniLight3D.new()
	orb_light.omni_range = 3.5
	orb_light.light_energy = 0.8
	orb_marker.add_child(orb_light)
	set_orb_color(_orb_color)


# ---------- API usada pelo jogador ----------

func set_orb_color(c: Color) -> void:
	_orb_color = c
	if _orb_mat:
		_orb_mat.albedo_color = c
		_orb_mat.emission = c
	if orb_light:
		orb_light.light_color = c


func orb_global_position() -> Vector3:
	return orb_marker.global_position


func play_cast() -> void:
	_cast_t = 0.66
	_play("Cast", 0.08, true)


func play_land(strength: float) -> void:
	if strength > 0.15:
		_land_t = 0.35
		_play("Land", 0.05, true)


func play_dash() -> void:
	_dash_t = 0.33
	_play("Dash", 0.05, true)


## Chamado todo quadro pelo jogador.
func animate(delta: float, speed: float, on_floor: bool, vy: float, holding: bool, _aim_pitch: float) -> void:
	_cast_t = maxf(0.0, _cast_t - delta)
	_land_t = maxf(0.0, _land_t - delta)
	_dash_t = maxf(0.0, _dash_t - delta)

	var t := Time.get_ticks_msec() / 1000.0
	_orb_mat.emission_energy_multiplier = 2.5 + sin(t * 4.0) * 0.6 + _cast_t * 8.0
	orb_light.light_energy = 0.8 + _cast_t * 4.0

	if _dash_t > 0.0 or _cast_t > 0.0:
		return
	if holding:
		_play("Hold", 0.2)
	elif not on_floor:
		_play("Jump" if vy > 1.0 else "Fall", 0.2)
	elif _land_t > 0.0:
		return
	elif speed > 7.5:
		_play("Run", 0.2)
		anim.speed_scale = clampf(speed / 10.0, 0.7, 1.5)
		return
	elif speed > 0.6:
		_play("Walk", 0.2)
		anim.speed_scale = clampf(speed / 5.0, 0.5, 1.4)
		return
	else:
		_play("Idle", 0.3)
	anim.speed_scale = 1.0


func _play(a_name: String, blend: float, restart: bool = false) -> void:
	if _current == a_name and not restart:
		return
	_current = a_name
	anim.speed_scale = 1.0
	anim.play(a_name, blend)
	if restart:
		anim.seek(0.0, true)
