extends Node
## Autoload "Game": inventory and the small HUD (collected count, pickup prompt, pickup message).

signal collected(item_id: String, count: int)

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
	_refresh()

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
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clamp(_toast_t, 0.0, 1.0)
		if _toast_t <= 0.0:
			_toast.text = ""
