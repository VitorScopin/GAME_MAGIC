class_name Hud
extends CanvasLayer
## Interface: mira, mistura de elementos, mana, mensagens e ajuda (F1).

var player: Player
var _mix_label: RichTextLabel
var _mana: ProgressBar
var _msg: Label
var _help: Label
var _crosshair: Label

const HELP := """WASD mover · Shift correr · Espaço pular (2x no ar = pulo duplo) · E esquiva
Mouse mirar · Clique esquerdo lançar magia
1 Fogo · 2 Gelo · 3 Vento (misture até 2) · Q limpar
Botão direito segurado: telecinese (roda do mouse = distância do objeto,
  clique esquerdo enquanto segura = arremessar)
V troca 1ª/3ª pessoa · Roda do mouse = zoom (perto demais vira 1ª pessoa) · C troca o ombro
T avança 1 hora · Esc soltar o mouse · F1 esconder ajuda

Combinações:
Fogo+Fogo Meteoro · Gelo+Gelo Pilar de Gelo · Vento+Vento Tornado
Fogo+Gelo Vapor · Fogo+Vento Tempestade de Fogo · Gelo+Vento Nevasca
Dica: Rajada mirando para baixo = super pulo"""


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_crosshair = Label.new()
	_crosshair.text = "+"
	_crosshair.add_theme_font_size_override("font_size", 28)
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crosshair.position -= Vector2(10, 20)
	root.add_child(_crosshair)

	_help = Label.new()
	_help.text = HELP
	_help.position = Vector2(16, 12)
	_help.add_theme_font_size_override("font_size", 14)
	_help.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	root.add_child(_help)

	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.position = Vector2(-200, -110)
	bottom.custom_minimum_size = Vector2(400, 90)
	bottom.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bottom)

	_msg = Label.new()
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.add_theme_color_override("font_color", Color(1, 0.9, 0.5))
	_msg.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	bottom.add_child(_msg)

	_mix_label = RichTextLabel.new()
	_mix_label.bbcode_enabled = true
	_mix_label.fit_content = true
	_mix_label.scroll_active = false
	_mix_label.custom_minimum_size = Vector2(400, 30)
	_mix_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_mix_label)

	_mana = ProgressBar.new()
	_mana.max_value = Player.MAX_MANA
	_mana.custom_minimum_size = Vector2(400, 18)
	_mana.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.45, 1.0)
	_mana.add_theme_stylebox_override("fill", fill)
	bottom.add_child(_mana)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_help.visible = not _help.visible


func _process(_delta: float) -> void:
	if player == null:
		return
	_mana.value = player.mana
	var parts: Array[String] = []
	for e in player.mix:
		var info: Dictionary = Spells.ELEMENTS[e]
		parts.append("[color=#%s]%s[/color]" % [(info.color as Color).to_html(false), info.name])
	var mix_text := " + ".join(parts) if not parts.is_empty() else "(nenhum)"
	var extra := "   [color=#c8a0ff]Telecinese ativa[/color]" if player.held else ""
	_mix_label.text = "[center]%s  →  [b]%s[/b] (%d mana)%s[/center]" % [
		mix_text, Spells.spell_name(player.mix), int(Spells.cost(player.mix)), extra]
	_msg.text = player.message if player.message_time > 0.0 else ""
