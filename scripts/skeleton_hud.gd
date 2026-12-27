extends Control
## X-ray skeleton diagram. severity: region_id -> 0..3 (none/cracked/broken/shattered)
var severity: Dictionary = {}
var integrity: float = 100.0

const BONES := {
	"skull": [[0.50,0.06,0.50,0.13]],
	"neck": [[0.50,0.13,0.50,0.17]],
	"l_collarbone": [[0.50,0.18,0.36,0.20]],
	"r_collarbone": [[0.50,0.18,0.64,0.20]],
	"ribs": [[0.38,0.22,0.62,0.22],[0.37,0.27,0.63,0.27],[0.38,0.32,0.62,0.32],[0.40,0.37,0.60,0.37]],
	"spine": [[0.50,0.17,0.50,0.46]],
	"pelvis": [[0.40,0.47,0.60,0.47],[0.40,0.47,0.44,0.53],[0.60,0.47,0.56,0.53]],
	"l_upper_arm": [[0.36,0.20,0.28,0.34]],
	"l_forearm": [[0.28,0.34,0.23,0.48]],
	"l_hand": [[0.23,0.48,0.21,0.55]],
	"r_upper_arm": [[0.64,0.20,0.72,0.34]],
	"r_forearm": [[0.72,0.34,0.77,0.48]],
	"r_hand": [[0.77,0.48,0.79,0.55]],
	"l_thigh": [[0.44,0.53,0.42,0.71]],
	"l_shin": [[0.42,0.71,0.42,0.90]],
	"l_foot": [[0.42,0.90,0.37,0.95]],
	"r_thigh": [[0.56,0.53,0.58,0.71]],
	"r_shin": [[0.58,0.71,0.58,0.90]],
	"r_foot": [[0.58,0.90,0.63,0.95]],
}

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func set_severity(s: Dictionary, integ: float) -> void:
	severity = s.duplicate()
	integrity = integ
	queue_redraw()

func _col(level: int) -> Color:
	match level:
		1: return Color(1.0, 0.85, 0.25)
		2: return Color(1.0, 0.5, 0.12)
		3: return Color(1.0, 0.16, 0.12)
	return Color(0.82, 0.9, 0.95, 0.92)

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.02, 0.05, 0.08, 0.72))
	draw_rect(r, Color(0.45, 0.75, 0.9, 0.55), false, 1.5)
	# scanlines
	var y := 4.0
	while y < size.y:
		draw_line(Vector2(2, y), Vector2(size.x - 2, y), Color(0.5, 0.8, 1.0, 0.05), 1.0)
		y += 5.0
	var font := get_theme_default_font()
	draw_string(font, Vector2(8, 16), "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.85, 0.95))
	draw_string(font, Vector2(size.x - 16, 16), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.85, 0.95))
	# skull circle
	var head_c := Vector2(size.x * 0.5, size.y * 0.095)
	draw_arc(head_c, size.x * 0.085, 0, TAU, 40, _col(int(severity.get("skull", 0))), 3.0)
	draw_circle(head_c + Vector2(-size.x * 0.03, 0), 2.4, _col(int(severity.get("skull", 0))))
	draw_circle(head_c + Vector2(size.x * 0.03, 0), 2.4, _col(int(severity.get("skull", 0))))
	for region in BONES:
		var level := int(severity.get(region, 0))
		var c := _col(level)
		for seg in BONES[region]:
			var a := Vector2(size.x * seg[0], size.y * seg[1])
			var b := Vector2(size.x * seg[2], size.y * seg[3])
			draw_line(a, b, c, 3.2 if level > 0 else 2.4, true)
			draw_circle(a, 2.6, c)
			draw_circle(b, 2.6, c)
			if level >= 2:  # fracture crack marks
				var mid := (a + b) * 0.5
				draw_line(mid + Vector2(-6, -4), mid + Vector2(6, 4), Color(1, 1, 1), 1.6)
				draw_line(mid + Vector2(-6, 4), mid + Vector2(6, -4), Color(1, 1, 1), 1.6)
	var label := "%d%%" % int(round(integrity))
	draw_string(font, Vector2(0, size.y - 6), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15,
		Color(0.55, 1.0, 0.65) if integrity > 70 else (Color(1, 0.8, 0.3) if integrity > 40 else Color(1, 0.35, 0.3)))
