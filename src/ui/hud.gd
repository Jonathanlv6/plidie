class_name Hud
extends Control
## The strip above the board: the level, the bar, and the balls left. Nothing else.

const HIGH := 112.0

var level := 1
var goal := 1
var shown := 0.0     ## What the bar shows. Runs up to `coins`.
var coins := 0
var waiting := 0
var total := 6
var point_at_bar := false
var _balls: Array[BallView] = []
var _time := 0.0

func _init() -> void:
	name = "Hud"
	custom_minimum_size.y = HIGH
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(skin: Dictionary, balls: int) -> void:
	total = balls
	for i in total:
		var v := Skins.view(skin, 19.0)
		add_child(v)
		_balls.append(v)

func show_game(game: GameState, now := false) -> void:
	if now or level != game.level + 1:
		shown = game.bar
	level = game.level + 1
	goal = game.goal()
	coins = game.bar
	waiting = game.balls_waiting()

func bar_rect() -> Rect2:
	return Rect2(360, 24, size.x - 360 - 500, 66)

func _process(dt: float) -> void:
	_time += dt
	shown = move_toward(shown, coins, dt * maxf(12.0, absf(coins - shown) * 4.0))
	for i in _balls.size():
		_balls[i].position = Vector2(size.x - 455 + i * 56, 57)
		_balls[i].visible = i < waiting
	queue_redraw()

func _draw() -> void:
	var f := UiKit.font()
	draw_string(f, Vector2(48, 75), "Level %d" % level, HORIZONTAL_ALIGNMENT_LEFT, -1, 58, Color.WHITE)
	var r := bar_rect()
	if point_at_bar:
		draw_style_box(UiKit.box(UiKit.YELLOW, UiKit.YELLOW, 0, 0, 44), r.grow(8.0 + 5.0 * sin(_time * 6.0)))
	draw_style_box(UiKit.box(Color("0c1c42"), Color.WHITE, 5, 0, 33), r)
	var part := clampf(shown / goal, 0.0, 1.0)
	if part > 0.0:
		var inner := r.grow(-8)
		inner.size.x = maxf(inner.size.y, inner.size.x * part)
		draw_style_box(UiKit.box(UiKit.GREEN if part >= 1.0 else Color("ffb300"), Color.WHITE, 0, 0, 25), inner)
	UiKit.draw_centred(self, "%d of %d coins" % [mini(roundi(shown), goal), goal], r.get_center(), 42, Color.WHITE, UiKit.INK, 12)
	for i in total:
		var at := Vector2(size.x - 455 + i * 56, 57)
		if i >= waiting:
			draw_arc(at, 18, 0, TAU, 32, Color(1, 1, 1, 0.35), 4.0, true)
