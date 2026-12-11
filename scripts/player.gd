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

var cam_yaw: Node3D
var cam_pitch: Node3D
var spring: SpringArm3D
var camera: Camera3D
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
	cam_yaw.position.y = 1.6
	add_child(cam_yaw)
	cam_pitch = Node3D.new()
	cam_yaw.add_child(cam_pitch)
	spring = SpringArm3D.new()
	spring.spring_length = 4.0
	spring.margin = 0.2
	spring.position.x = 0.7
	spring.add_excluded_object(get_rid())
	cam_pitch.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 75.0
	camera.current = true
	spring.add_child(camera)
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
				hold_dist = clampf(hold_dist + 0.5, 2.0, 15.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				hold_dist = clampf(hold_dist - 0.5, 2.0, 15.0)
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
		third_person = not third_person
		model.visible = third_person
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
		return
	var c: Color = Spells.ELEMENTS[mix[0]].color
	if mix.size() > 1:
		c = c.lerp(Spells.ELEMENTS[mix[1]].color, 0.5)
	model.set_orb_color(c)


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
	_was_on_floor = is_on_floor()

	_update_facing(delta, dir)
	_update_camera(delta, sprinting)
	var hv := Vector2(velocity.x, velocity.z).length()
	model.animate(delta, hv, is_on_floor(), velocity.y, held != null, cam_pitch.rotation.x)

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
	if _face_aim_time > 0.0 or held or not third_person:
		target_yaw = cam_yaw.rotation.y
	elif move_dir.length() > 0.1:
		target_yaw = atan2(-move_dir.x, -move_dir.z)
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))


func _update_camera(delta: float, sprinting: bool) -> void:
	var k := 1.0 - exp(-10.0 * delta)
	spring.spring_length = lerpf(spring.spring_length, 4.0 if third_person else 0.0, k)
	spring.position.x = lerpf(spring.position.x, 0.7 if third_person else 0.0, k)
	var fov := 75.0
	if sprinting:
		fov = 82.0
	if _dash_time > 0.0:
		fov = 90.0
	camera.fov = lerpf(camera.fov, fov, k * 0.6)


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
	if third_person:
		return model.orb_global_position() + aim_dir() * 0.3
	var right := camera.global_transform.basis.x
	return camera.global_position + aim_dir() * 0.9 + right * 0.35 - Vector3.UP * 0.25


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
