class_name Player
extends CharacterBody3D
## Mago jogável: movimento, câmera 1ª/3ª pessoa, mistura de elementos e telecinese.

const WALK := 6.0
const SPRINT := 10.5
const JUMP := 7.5
const GRAVITY := 20.0
const MAX_MANA := 100.0
const MANA_REGEN := 14.0
const TK_RANGE := 30.0

var mouse_sens := 0.0025
var third_person := true
var mana := MAX_MANA
var mix: Array[String] = ["fire"]
var cooldown := 0.0
var held: RigidBody3D = null
var hold_dist := 4.5
var message := ""
var message_time := 0.0
var spawn_point := Vector3.ZERO

const DASH_SPEED := 19.0
const COYOTE := 0.12
const JUMP_BUFFER := 0.12

const EYE_HEIGHT := 1.6
const TP_MIN := 1.6       # aproximar mais que isso com a roda do mouse vira 1ª pessoa
const TP_MAX := 7.0
const HEAD_LAYER := 2     # camada de render da cabeça: a câmera em 1ª pessoa não a vê

var cam_yaw: Node3D       # gira com o mouse (horizontal); segue o jogador
var cam_pitch: Node3D     # gira com o mouse (vertical)
var spring: SpringArm3D   # braço da câmera em 3ª pessoa, com colisão
var cam_tp: Camera3D      # câmera em 3ª pessoa (sobre o ombro)
var cam_fp: Camera3D      # câmera em 1ª pessoa (olhos do mago)
var camera: Camera3D      # a câmera ativa
var viewmodel: WizardModel  # mão + cajado vistos em 1ª pessoa
var tp_distance := 3.5
var shoulder := 1.0       # 1 = ombro direito, -1 = esquerdo
var _bob_phase := 0.0
var model: WizardModel

var _air_jumps := 1
var _coyote := 0.0
var _jump_buffer := 0.0
var _dash_time := 0.0
var _dash_cd := 0.0
var _face_aim_time := 0.0
var _prev_vy := 0.0
var _was_on_floor := true


func _ready() -> void:
	add_to_group("player")
	floor_snap_length = 0.3
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)

	model = WizardModel.new()
	add_child(model)

	cam_yaw = Node3D.new()
	cam_yaw.top_level = true  # segue o jogador com suavidade (ver _update_camera)
	add_child(cam_yaw)
	cam_yaw.global_position = global_position + Vector3.UP * EYE_HEIGHT
	cam_pitch = Node3D.new()
	cam_yaw.add_child(cam_pitch)

	# 3ª pessoa: braço com colisão para a câmera não atravessar paredes
	spring = SpringArm3D.new()
	spring.spring_length = tp_distance
	spring.margin = 0.15
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	spring.shape = probe
	spring.position = Vector3(0.6, 0.15, 0)
	spring.add_excluded_object(get_rid())
	cam_pitch.add_child(spring)
	cam_tp = Camera3D.new()
	cam_tp.fov = 72.0
	spring.add_child(cam_tp)

	# 1ª pessoa: nos olhos, um pouco à frente para não ver o rosto por dentro
	cam_fp = Camera3D.new()
	cam_fp.fov = 80.0
	cam_fp.near = 0.04
	cam_fp.position = Vector3(0, 0.08, -0.13)
	cam_fp.cull_mask = 0xFFFFF & ~(1 << (HEAD_LAYER - 1))
	cam_pitch.add_child(cam_fp)
	cam_tp.cull_mask = 0xFFFFF & ~(1 << (WizardModel.VIEW_LAYER - 1))

	# Em 1ª pessoa você vê a própria mão segurando o cajado no canto da tela
	viewmodel = WizardModel.new()
	viewmodel.viewmodel = true
	viewmodel.position = Vector3(0.05, -1.4, -1.05)
	cam_fp.add_child(viewmodel)

	_hide_head_from_fp()
	_set_view(true)
	_update_orb()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- Entrada ----------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_yaw.rotate_y(-event.relative.x * mouse_sens)
		cam_pitch.rotation.x = clampf(cam_pitch.rotation.x - event.relative.y * mouse_sens, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if held:
					_throw_held()
				else:
					_cast()
			MOUSE_BUTTON_RIGHT:
				_grab()
			MOUSE_BUTTON_WHEEL_UP:
				if held:
					hold_dist = clampf(hold_dist + 0.5, 2.0, 15.0)
				else:
					_zoom(-0.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				if held:
					hold_dist = clampf(hold_dist - 0.5, 2.0, 15.0)
				else:
					_zoom(0.5)
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_release()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("element_fire"):
		_add_element("fire")
	elif event.is_action_pressed("element_ice"):
		_add_element("ice")
	elif event.is_action_pressed("element_wind"):
		_add_element("wind")
	elif event.is_action_pressed("clear_mix"):
		mix.clear()
		_update_orb()
		flash("Mistura limpa")
	elif event.is_action_pressed("toggle_camera"):
		_set_view(not third_person)
		flash("Câmera: 3ª pessoa" if third_person else "Câmera: 1ª pessoa")
	elif event.is_action_pressed("swap_shoulder"):
		shoulder = -shoulder
	elif event.is_action_pressed("dash"):
		_dash()


func _add_element(e: String) -> void:
	mix.append(e)
	while mix.size() > 2:
		mix.remove_at(0)
	_update_orb()


## O orbe do cajado mostra a mistura atual (mistura de duas cores).
func _update_orb() -> void:
	if mix.is_empty():
		model.set_orb_color(Color(0.8, 0.8, 0.8))
		if viewmodel:
			viewmodel.set_orb_color(Color(0.8, 0.8, 0.8))
		return
	var c: Color = Spells.ELEMENTS[mix[0]].color
	if mix.size() > 1:
		c = c.lerp(Spells.ELEMENTS[mix[1]].color, 0.5)
	model.set_orb_color(c)
	if viewmodel:
		viewmodel.set_orb_color(c)


func flash(msg: String) -> void:
	message = msg
	message_time = 2.0


# ---------- Movimento ----------

func _physics_process(delta: float) -> void:
	var on_floor := is_on_floor()
	var in_water := global_position.y < Magic.WATER_LEVEL - 0.6
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (cam_yaw.global_transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0.0
	dir = dir.normalized()
	var sprinting := Input.is_action_pressed("sprint") and input.length() > 0.1
	var speed := SPRINT if sprinting else WALK

	# Pulo com "coyote time" (ainda dá para pular logo depois de sair da borda)
	# e buffer (apertar pulo um pouco antes de tocar o chão também vale).
	_coyote = COYOTE if on_floor else maxf(0.0, _coyote - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER
	if on_floor:
		_air_jumps = 1

	if in_water:
		speed *= 0.6
		velocity.y = lerpf(velocity.y, 0.0, 2.0 * delta) - 2.0 * delta
		if Input.is_action_pressed("jump"):
			velocity.y = 4.0
	else:
		if not on_floor:
			velocity.y -= GRAVITY * delta
		if _jump_buffer > 0.0:
			if _coyote > 0.0:
				velocity.y = JUMP
				_coyote = 0.0
				_jump_buffer = 0.0
			elif _air_jumps > 0 and mana >= 5.0:
				# Pulo duplo mágico
				_air_jumps -= 1
				mana -= 5.0
				velocity.y = JUMP * 0.9
				_jump_buffer = 0.0
				Fx.burst(get_parent(), global_position, Color(0.75, 0.6, 1.0, 0.8), 24, 3.0, 0.5, 0.3)
		# Segurar pulo = pulo mais alto; soltar cedo = pulo curto
		if velocity.y > 0.0 and not Input.is_action_pressed("jump"):
			velocity.y -= GRAVITY * 0.8 * delta

	_dash_time = maxf(0.0, _dash_time - delta)
	_dash_cd = maxf(0.0, _dash_cd - delta)
	if _dash_time <= 0.0:
		var accel := 12.0 if on_floor else 2.5
		var w := 1.0 - exp(-accel * delta)
		velocity.x = lerpf(velocity.x, dir.x * speed, w)
		velocity.z = lerpf(velocity.z, dir.z * speed, w)
	_prev_vy = velocity.y
	move_and_slide()

	if is_on_floor() and not _was_on_floor and _prev_vy < -7.0:
		model.play_land((-_prev_vy - 7.0) / 10.0)
		if viewmodel:
			viewmodel.play_land((-_prev_vy - 7.0) / 10.0)
	_was_on_floor = is_on_floor()

	_update_facing(delta, dir)
	_update_camera(delta, sprinting)
	var hv := Vector2(velocity.x, velocity.z).length()
	model.animate(delta, hv, is_on_floor(), velocity.y, held != null, cam_pitch.rotation.x)
	if viewmodel:
		viewmodel.animate(delta, hv, is_on_floor(), velocity.y, held != null, cam_pitch.rotation.x)

	# Empurrar objetos com o corpo.
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb and not rb.freeze and rb != held:
			rb.apply_impulse(-c.get_normal() * 1.5, c.get_position() - rb.global_position)

	if global_position.y < -60.0:
		global_position = spawn_point
		velocity = Vector3.ZERO
		flash("Você caiu do mundo!")

	cooldown = maxf(0.0, cooldown - delta)
	if held:
		_update_held(delta)
	else:
		mana = minf(MAX_MANA, mana + MANA_REGEN * delta)
	message_time = maxf(0.0, message_time - delta)


## O mago vira para onde anda; ao lançar magia ou em 1ª pessoa, vira para a mira.
func _update_facing(delta: float, move_dir: Vector3) -> void:
	_face_aim_time = maxf(0.0, _face_aim_time - delta)
	var target_yaw := model.rotation.y
	if not third_person:
		# em 1ª pessoa o corpo acompanha a câmera na hora (sem "torcer" o pescoço)
		model.rotation.y = cam_yaw.rotation.y
		return
	if _face_aim_time > 0.0 or held:
		target_yaw = cam_yaw.rotation.y
	elif move_dir.length() > 0.1:
		target_yaw = atan2(-move_dir.x, -move_dir.z)
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))


func _update_camera(delta: float, sprinting: bool) -> void:
	var k := 1.0 - exp(-10.0 * delta)
	var eye := global_position + Vector3.UP * EYE_HEIGHT
	if third_person:
		# segue com um leve atraso na vertical: pulos e degraus ficam suaves
		var p := cam_yaw.global_position
		p.x = eye.x
		p.z = eye.z
		p.y = lerpf(p.y, eye.y, 1.0 - exp(-12.0 * delta))
		cam_yaw.global_position = p
		spring.spring_length = lerpf(spring.spring_length, tp_distance, k)
		spring.position.x = lerpf(spring.position.x, 0.6 * shoulder, k)
		# câmera encostada no mago (parede atrás): esconde a cabeça para não tapar a visão
		var close := cam_tp.global_position.distance_to(eye) < 0.9
		_set_head_visible_tp(not close)
	else:
		cam_yaw.global_position = eye
		# balanço leve ao andar
		var hv := Vector2(velocity.x, velocity.z).length()
		if is_on_floor() and hv > 0.5:
			_bob_phase += delta * hv * 1.6
		var amp := clampf(hv / 10.0, 0.0, 1.0) * 0.035
		cam_fp.position = Vector3(cos(_bob_phase * 0.5) * amp * 0.6, 0.08 + absf(sin(_bob_phase)) * amp, -0.13)

	var fov := 72.0 if third_person else 80.0
	if sprinting:
		fov += 7.0
	if _dash_time > 0.0:
		fov += 15.0
	camera.fov = lerpf(camera.fov, fov, k * 0.6)


func _set_view(tp: bool) -> void:
	third_person = tp
	camera = cam_tp if tp else cam_fp
	camera.current = true
	cam_yaw.global_position = global_position + Vector3.UP * EYE_HEIGHT


func _zoom(amount: float) -> void:
	if not third_person:
		if amount > 0.0:
			tp_distance = TP_MIN
			_set_view(true)
		return
	tp_distance += amount
	if tp_distance < TP_MIN:
		_set_view(false)
		flash("Câmera: 1ª pessoa")
		return
	tp_distance = clampf(tp_distance, TP_MIN, TP_MAX)


var _head_meshes: Array[MeshInstance3D] = []


## Partes da cabeça (rosto, barba, chapéu) ficam numa camada que a câmera de 1ª pessoa
## não desenha, mas a sombra continua aparecendo no chão.
func _hide_head_from_fp() -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name).to_lower()
		for part in ["head", "hat", "beard", "eye", "iris"]:
			if nm.begins_with(part):
				mi.layers = 1 << (HEAD_LAYER - 1)
				_head_meshes.append(mi)
				break
		# mão/cajado do corpo também somem em 1ª pessoa (lá aparece o viewmodel)
		if String(mi.name) in WizardModel.VIEW_PARTS:
			mi.layers = 1 << (HEAD_LAYER - 1)


func _set_head_visible_tp(v: bool) -> void:
	for mi in _head_meshes:
		mi.visible = v


## Esquiva mágica: um impulso rápido na direção do movimento (ou para frente).
func _dash() -> void:
	if _dash_cd > 0.0 or mana < 10.0:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var d := cam_yaw.global_transform.basis * Vector3(input.x, 0, input.y)
	if d.length() < 0.1:
		d = -model.global_transform.basis.z
	d.y = 0.0
	d = d.normalized()
	mana -= 10.0
	_dash_cd = 0.7
	_dash_time = 0.18
	velocity.x = d.x * DASH_SPEED
	velocity.z = d.z * DASH_SPEED
	velocity.y = maxf(velocity.y, 1.5)
	model.rotation.y = atan2(-d.x, -d.z)
	model.play_dash()
	if viewmodel:
		viewmodel.play_dash()
	Fx.burst(get_parent(), global_position + Vector3.UP, Color(0.75, 0.6, 1.0, 0.7), 30, 4.0, 0.4, 0.4)


func knockback(v: Vector3) -> void:
	velocity += v


# ---------- Mira e magias ----------

func aim_dir() -> Vector3:
	return -camera.global_transform.basis.z


func aim(max_dist: float = 200.0) -> Dictionary:
	var from := camera.global_position
	var to := from + aim_dir() * max_dist
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var ex: Array[RID] = [get_rid()]
	if held:
		ex.append(held.get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		return hit
	return {"position": to, "normal": Vector3.UP, "collider": null}


func hand_position() -> Vector3:
	# a magia sai do cristal do cajado que está na tela
	var m := model if third_person else viewmodel
	return m.orb_global_position() + aim_dir() * 0.3


func _cast() -> void:
	if cooldown > 0.0:
		return
	if mix.is_empty():
		flash("Escolha um elemento: 1 Fogo, 2 Gelo, 3 Vento")
		return
	var c := Spells.cost(mix)
	if mana < c:
		flash("Sem mana!")
		return
	mana -= c
	cooldown = 0.3
	# vira o mago para a mira na hora, assim a magia sai do cajado na direção certa
	_face_aim_time = 0.8
	model.rotation.y = cam_yaw.rotation.y
	model.play_cast()
	if viewmodel:
		viewmodel.play_cast()
	Spells.cast(self, mix, hand_position(), aim(), aim_dir())


# ---------- Telecinese ----------

func _grab() -> void:
	var hit := aim(TK_RANGE)
	var rb: RigidBody3D = hit.collider as RigidBody3D
	if rb == null:
		flash("Nada para pegar")
		return
	if rb.freeze:
		flash("Está congelado!")
		return
	held = rb
	hold_dist = clampf(camera.global_position.distance_to(rb.global_position), 2.5, 10.0)


func _release() -> void:
	held = null


func _update_held(delta: float) -> void:
	if not is_instance_valid(held) or held.freeze:
		held = null
		return
	mana -= 5.0 * delta * clampf(held.mass / 20.0, 0.5, 4.0)
	if mana <= 0.0:
		mana = 0.0
		flash("Sem mana para segurar!")
		held = null
		return
	var target := camera.global_position + aim_dir() * hold_dist
	held.linear_velocity = (target - held.global_position) * 10.0
	held.angular_velocity *= 0.9


func _throw_held() -> void:
	if mana < 8.0:
		flash("Sem mana!")
		return
	mana -= 8.0
	var speed := 30.0 / sqrt(maxf(held.mass / 15.0, 1.0))
	held.linear_velocity = aim_dir() * speed
	held = null
	_face_aim_time = 0.6
	model.play_cast()
	if viewmodel:
		viewmodel.play_cast()
