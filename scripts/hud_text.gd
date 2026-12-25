class_name HudText
extends Control
## B1: the small HUD numbers (race timer, top-bar coins, level and reputation, game clock) drawn by one
## control: every outline first, then every fill. A Label with an outline draws its outline glyphs and its
## fill glyphs from two different glyph textures, so five such labels in a row cost up to ten canvas draw
## calls (the texture changes between every pair); here they cost two. The Labels stay in the tree as the
## data and layout (the game and the smoke keep writing their text and visibility), but their
## visibility_layer is outside the viewport's canvas_cull_mask, so the renderer skips them.

const HIDDEN_LAYER := 1 << 19
const SIZE := 20
const OUTLINE := 6
const OUTLINE_COL := Color(0, 0, 0, 0.8)

var labels: Array[Label] = []
var font: Font
var _sig := ""
var drawn := 0   # texts drawn last time (smoke)

func setup(f: Font, ls: Array[Label]) -> void:
	font = f
	labels = ls
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l in labels:
		l.visibility_layer = HIDDEN_LAYER

func _ready() -> void:
	get_viewport().canvas_cull_mask &= ~HIDDEN_LAYER

## Called by TouchUI every frame; redraws only when a text, its place or its visibility changed.
func refresh() -> void:
	var s := ""
	for l in labels:
		if l.is_visible_in_tree() and l.text != "":
			s += "%s|%s|%s;" % [l.text, l.global_position, l.size]
	if s != _sig:
		_sig = s
		queue_redraw()

func _items() -> Array:
	var out := []
	var asc := font.get_ascent(SIZE)
	var h := asc + font.get_descent(SIZE)
	for l in labels:
		if not (l.is_visible_in_tree() and l.text != ""):
			continue
		var r := l.get_global_rect()
		var y := r.position.y + asc
		if l.vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
			y = r.position.y + (r.size.y - h) * 0.5 + asc
		var p := Vector2(r.position.x, y) - global_position
		out.append([p, l.text, l.horizontal_alignment, maxf(r.size.x, 1.0)])
	return out

func _draw() -> void:
	if font == null:
		return
	var items := _items()
	for it in items:
		draw_string_outline(font, it[0], it[1], it[2], it[3], SIZE, OUTLINE, OUTLINE_COL)
	for it in items:
		draw_string(font, it[0], it[1], it[2], it[3], SIZE, Color(1, 1, 1))
	drawn = items.size()
