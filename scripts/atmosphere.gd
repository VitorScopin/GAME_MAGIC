class_name Atmosphere
extends Node3D
## Clima e ambiente: ciclo de dia e noite, vento (que move grama, árvores e água),
## partículas no ar (pólen de dia, vaga-lumes à noite) e sons sintetizados
## (vento, passarinhos de dia, grilos à noite). Tecla T avança 1 hora.

const DAY_LENGTH := 900.0     # segundos reais para um dia inteiro (15 min)

var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var time_of_day := 9.5        # horas (0-24)
var wind := 1.0

var _pollen: CPUParticles3D
var _fireflies: CPUParticles3D
var _audio: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _rate := 22050.0
var _brown := 0.0
var _gust_t := 0.0
var _chirp_t := 0.0
var _chirp_left := 0.0
var _chirp_freq := 3000.0
var _phase := 0.0
var _cricket_t := 0.0


func _ready() -> void:
	_make_particles()
	_make_audio()
	_apply_time()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("advance_time"):
		time_of_day = fmod(time_of_day + 1.0, 24.0)
		var p := get_tree().get_first_node_in_group("player")
		if p and p.has_method("flash"):
			p.flash("Hora: %02d:00" % int(time_of_day))


func _process(delta: float) -> void:
	time_of_day = fmod(time_of_day + delta * 24.0 / DAY_LENGTH, 24.0)
	_apply_time()
	# rajadas de vento lentas
	_gust_t += delta
	wind = 0.7 + 0.5 * (sin(_gust_t * 0.13) * 0.5 + 0.5) + 0.35 * maxf(0.0, sin(_gust_t * 0.41) * sin(_gust_t * 0.07))
	RenderingServer.global_shader_parameter_set("wind_strength", wind)
	var cam := get_viewport().get_camera_3d()
	if cam:
		_pollen.global_position = cam.global_position
		_fireflies.global_position = cam.global_position
	_fill_audio()


func daylight() -> float:
	# 0 de noite, 1 de dia, com nascer e pôr do sol suaves
	return clampf(sin((time_of_day - 6.0) / 12.0 * PI) * 1.6, 0.0, 1.0)


func _apply_time() -> void:
	var day := daylight()
	var sun_angle := (time_of_day - 6.0) / 12.0 * PI   # 0 nascer, PI pôr
	sun.rotation = Vector3(-sin(sun_angle) * 1.2 - 0.05, deg_to_rad(-35.0) + sun_angle * 0.4, 0)
	sun.light_energy = 1.35 * day
	sun.visible = day > 0.01
	var golden := 1.0 - clampf(sin(sun_angle) * 2.5, 0.0, 1.0)  # pôr/nascer do sol
	sun.light_color = Color(1.0, 0.97, 0.9).lerp(Color(1.0, 0.6, 0.35), golden * day)
	moon.light_energy = 0.18 * (1.0 - day)
	moon.visible = day < 0.99

	var night_top := Color(0.01, 0.015, 0.05)
	var night_hor := Color(0.03, 0.04, 0.08)
	var day_top := Color(0.22, 0.42, 0.78)
	var day_hor := Color(0.66, 0.74, 0.86)
	var sunset_hor := Color(0.95, 0.55, 0.32)
	var hor := night_hor.lerp(day_hor, day).lerp(sunset_hor, golden * day * 0.8)
	sky_mat.sky_top_color = night_top.lerp(day_top, day)
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor.darkened(0.2)
	sky_mat.ground_bottom_color = Color(0.1, 0.1, 0.1).lerp(Color(0.3, 0.3, 0.28), day)
	sky_mat.sun_angle_max = 30.0
	env.fog_light_color = hor.darkened(0.1)
	env.ambient_light_energy = lerpf(0.25, 1.0, day)
	env.volumetric_fog_albedo = hor
	if _fireflies:
		_fireflies.emitting = day < 0.25
		_pollen.emitting = day > 0.4


func _make_particles() -> void:
	_pollen = CPUParticles3D.new()
	_pollen.amount = 160
	_pollen.lifetime = 8.0
	_pollen.local_coords = false
	_pollen.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_pollen.emission_box_extents = Vector3(18, 5, 18)
	_pollen.gravity = Vector3(0.25, -0.05, 0.15)
	_pollen.initial_velocity_min = 0.0
	_pollen.initial_velocity_max = 0.3
	_pollen.spread = 180.0
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	q.material = Fx.particle_material()
	_pollen.mesh = q
	_pollen.color_ramp = _fade(Color(1.0, 0.97, 0.8, 0.7))
	add_child(_pollen)

	_fireflies = CPUParticles3D.new()
	_fireflies.amount = 70
	_fireflies.lifetime = 6.0
	_fireflies.local_coords = false
	_fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fireflies.emission_box_extents = Vector3(20, 2, 20)
	_fireflies.gravity = Vector3.ZERO
	_fireflies.initial_velocity_min = 0.2
	_fireflies.initial_velocity_max = 0.6
	_fireflies.spread = 180.0
	_fireflies.tangential_accel_min = -0.5
	_fireflies.tangential_accel_max = 0.5
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.09, 0.09)
	q2.material = Fx.particle_material()
	_fireflies.mesh = q2
	_fireflies.color_ramp = _fade(Color(0.75, 1.0, 0.35, 1.0))
	_fireflies.emitting = false
	add_child(_fireflies)


func _fade(c: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(c.r, c.g, c.b, 0.0))
	g.set_color(1, Color(c.r, c.g, c.b, 0.0))
	g.add_point(0.3, c)
	g.add_point(0.7, c)
	return g


# ---------- Som sintetizado ----------

func _make_audio() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = _rate
	gen.buffer_length = 0.3
	_audio = AudioStreamPlayer.new()
	_audio.stream = gen
	_audio.volume_db = -14.0
	add_child(_audio)
	_audio.play()
	_playback = _audio.get_stream_playback()


func _fill_audio() -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	var day := daylight()
	var dt := 1.0 / _rate
	for i in frames:
		# vento: ruído marrom com volume seguindo as rajadas
		_brown = clampf(_brown + (randf() * 2.0 - 1.0) * 0.02, -1.0, 1.0) * 0.998
		var s := _brown * (0.25 + wind * 0.35)
		# passarinhos de dia: assobios curtos que descem de tom
		_chirp_t -= dt
		if _chirp_left > 0.0:
			_chirp_left -= dt
			_chirp_freq *= 0.99985
			_phase += TAU * _chirp_freq * dt
			s += sin(_phase) * 0.08 * sin(_chirp_left / 0.12 * PI) * day
		elif _chirp_t <= 0.0 and day > 0.3:
			_chirp_t = randf_range(0.15, 4.0)
			_chirp_left = 0.12
			_chirp_freq = randf_range(2500.0, 4200.0)
		# grilos à noite: pulsos agudos
		if day < 0.3:
			_cricket_t += dt
			var pulse := 1.0 if fmod(_cricket_t, 0.9) < 0.25 and fmod(_cricket_t * 30.0, 1.0) < 0.5 else 0.0
			s += sin(_cricket_t * TAU * 4800.0) * 0.025 * pulse * (1.0 - day / 0.3)
		_playback.push_frame(Vector2(s, s))
