extends Node
## Autoload "Game": inventory and the small HUD (collected count, pickup prompt, pickup message).

signal collected(item_id: String, count: int)
signal died

var max_hp := 100.0
var hp := 100.0
var _hp_bar: ProgressBar
var _clock: Label
var _boss_bar: ProgressBar
var _boss_name: Label

var inventory := {}            # item_id -> count
var _hud: CanvasLayer
var _count: Label
var _prompt: Label
var _toast: Label
var _prompt_owner: Object
var _toast_t := 0.0

func _ready() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	_count = _label(Vector2(28, 24), 22)
	_prompt = _label(Vector2(0, 0), 26)
	_prompt.size = Vector2(400, 40)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast = _label(Vector2(28, 60), 20)
	_clock = _label(Vector2(0, 24), 22)
	_hp_bar = _bar(Vector2(28, 96), Vector2(260, 14), Color(0.75, 0.12, 0.1))
	_boss_bar = _bar(Vector2(0, 0), Vector2(520, 16), Color(0.25, 0.85, 0.7))
	_boss_bar.visible = false
	_boss_name = _label(Vector2(0, 0), 22)
	_boss_name.visible = false
	_refresh()

func _bar(pos: Vector2, size: Vector2, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.position = pos
	b.size = size
	b.show_percentage = false
	b.max_value = 100.0
	b.value = 100.0
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(3)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(3)
	bg.border_color = Color(0.85, 0.7, 0.4, 0.8)
	bg.set_border_width_all(1)
	b.add_theme_stylebox_override("fill", fg)
	b.add_theme_stylebox_override("background", bg)
	_hud.add_child(b)
	return b

## Veer takes damage; at 0 he falls and `died` fires (the village respawns him).
func damage(amount: float) -> void:
	if hp <= 0.0:
		return
	hp = maxf(0.0, hp - amount)
	_hp_bar.value = hp / max_hp * 100.0
	if hp <= 0.0:
		died.emit()

func heal_full() -> void:
	hp = max_hp
	_hp_bar.value = 100.0

func boss(title: String, frac: float, show: bool) -> void:
	_boss_bar.visible = show
	_boss_name.visible = show
	_boss_name.text = title
	_boss_bar.value = frac * 100.0

func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	_hud.add_child(l)
	return l

func toast(text: String, secs := 1.8) -> void:
	_toast.text = text
	_toast_t = secs

func collect(id: String, nice_name: String) -> void:
	inventory[id] = inventory.get(id, 0) + 1
	_toast.text = "Collected: " + nice_name
	_toast_t = 2.5
	_refresh()
	collected.emit(id, inventory[id])

func total() -> int:
	var n := 0
	for k in inventory:
		n += inventory[k]
	return n

func show_prompt(text: String, who: Object) -> void:
	if text == "" and who != _prompt_owner:
		return
	_prompt_owner = who if text != "" else null
	_prompt.text = text

func _refresh() -> void:
	_count.text = "Relics: %d" % total()

func _process(dt: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	_prompt.position = Vector2(vp.x * 0.5 - 200.0, vp.y - 140.0)
	_boss_bar.position = Vector2(vp.x * 0.5 - 260.0, 46.0)
	_boss_name.position = Vector2(vp.x * 0.5 - 260.0, 16.0)
	var dc := get_tree().current_scene.get_node_or_null("DayCycle") if get_tree().current_scene else null
	if dc:
		_clock.text = dc.clock_text()
		_clock.position = Vector2(vp.x - 100.0, 24.0)
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clamp(_toast_t, 0.0, 1.0)
		if _toast_t <= 0.0:
			_toast.text = ""
