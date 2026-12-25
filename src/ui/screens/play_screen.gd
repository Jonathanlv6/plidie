class_name PlayScreen
extends Screen
## The board and the strip above it. Shows what the game's phase asks for.

const PRIZE_COLORS := {"gold": Color("ffb300"), "pink": Color("ff5cac"), "bucket": Color("35c463"), "push": Color("ff8a3c")}

var game: GameState
var board := BoardView.new()
var hud := Hud.new()
var tip := ""

var _panel := Control.new()    ## Buttons and big words over the board.
var _party := Party.new()
var _bubble := PanelContainer.new()
var _bubble_text: Label
var _arrows: Array[Button] = []
var _burned := false           ## The last ball fell into the fire.
var _new_skins: Array[String] = []

func build() -> void:
	name = "play"
	game = app.session.game
	var high := Hud.HIGH
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.offset_top = high
	add_child(board)
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hud.offset_bottom = high
	add_child(hud)
	hud.setup(Skins.by_id(app.session.skin), int(GameData.rules().balls))
	var stop := UiKit.button("II", app.open_pause, "Pause", "ui_confirm")
	stop.focus_mode = Control.FOCUS_NONE
	stop.add_theme_font_size_override("font_size", 34)
	stop.custom_minimum_size = Vector2.ZERO
	stop.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	stop.offset_left = -112
	stop.offset_right = -28
	stop.offset_top = 14
	stop.offset_bottom = 98
	for state in ["normal", "hover", "pressed"]:
		var face: StyleBoxFlat = stop.get_theme_stylebox(state)
		face.content_margin_left = 8
		face.content_margin_right = 8
		face.content_margin_top = 4
		face.content_margin_bottom = 10
	add_child(stop)
	for dir: int in [-1, 1]:
		_add_arrow(dir)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.offset_top = high
	add_child(_panel)
	var bubble := UiKit.box(UiKit.YELLOW, UiKit.INK, 5, 14, 24)
	bubble.content_margin_left = 26
	bubble.content_margin_right = 26
	_bubble.add_theme_stylebox_override("panel", bubble)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_text = UiKit.label("", 36)
	_bubble.add_child(_bubble_text)
	_bubble.hide()
	add_child(_bubble)
	add_child(_party)
	_party.arrived.connect(func() -> void: hud.show_game(game))
	board.dropped.connect(_drop)
	board.pushed.connect(_push)
	board.placed.connect(_place)
	board.stage.drop_finished.connect(_landed)
	board.stage.shake_scale = 1.0 if app.settings.screen_shake else 0.0
	hud.show_game(game, true)
	_show_phase()

## The two arrows beside the board: they show that pushes are left, and can be clicked.
func _add_arrow(dir: int) -> void:
	var b := UiKit.button("", func() -> void: _push(dir), "PushLeft" if dir < 0 else "PushRight", "ui_move")
	UiKit.paint(b, "Button", UiKit.ORANGE, Color("a8480a"))
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(Control.PRESET_CENTER_LEFT if dir < 0 else Control.PRESET_CENTER_RIGHT)
	b.offset_left = 14 if dir < 0 else -128
	b.offset_right = 128 if dir < 0 else -14
	b.offset_top = -40
	b.offset_bottom = 170
	b.draw.connect(func() -> void:
		var c := b.size / 2.0 - Vector2(0, 26)
		b.draw_colored_polygon(PackedVector2Array([c + Vector2(dir * 32, 0), c + Vector2(-dir * 22, -38), c + Vector2(-dir * 22, 38)]), Color.WHITE)
		var left := board.stage.sim.pushes_left
		for i in left:
			b.draw_circle(c + Vector2((i - (left - 1) / 2.0) * minf(26.0, 100.0 / left), 66), 9, Color.WHITE, true, -1.0, true))
	_arrows.append(b)
	add_child(b)

func _process(_dt: float) -> void:
	var stage := board.stage
	var falling := stage.mode == BoardStage.Mode.RUNNING
	for b in _arrows:
		b.visible = falling and stage.sim.pushes_left > 0
		b.queue_redraw()
	# Halfway through the first fall, time nearly stops until the player has pushed once.
	if falling and tip == "" and "push" not in app.session.seen and stage.sim.tick > 75 and stage.sim.ball.y < 13.0:
		_show_tip("push")
	stage.teach_slow = falling and tip == "push"
	if _bubble.visible:
		_seat_bubble()

# --- Phases ------------------------------------------------------------------

func _show_phase() -> void:
	for c in _panel.get_children():
		_panel.remove_child(c)
		c.queue_free()
	hud.show_game(game)
	board.placing = false
	_show_tip("")
	Sfx.tense(game.doubling)
	match game.phase:
		GameState.AIM:
			var cfg := game.drop_config()
			cfg.skin = app.session.skin
			board.stage.prepare(cfg)
			if game.balls == int(GameData.rules().balls) and not game.doubling:
				_banner("Level %d" % (game.level + 1))
			_show_tip(Tips.for_aim(game, app.session.seen, _burned))
		GameState.CHOOSE:
			_still_board()
			_show_choice()
		GameState.CLEARED:
			_still_board()
			_show_cleared()
		GameState.PRIZE:
			_still_board()
			_show_prizes()
		GameState.PLACE:
			board.stage.show_board(game.drop_config())
			board.start_placing(game.free_pegs())
			_show_placing()
		GameState.OUT:
			_still_board()
			_message("Out of balls!", "You got %d of %d coins." % [game.bar, game.goal()], "Try again", func() -> void:
				if game.retry():
					_burned = false
					_next())
		GameState.WON:
			_still_board()
			_party.confetti()
			var card := _message("You won!", "You finished all %d levels!" % GameData.levels().size(), "Play again", app.new_game)
			card.add_child(UiKit.button("Title screen", app.go.bind("title"), "Title", "ui_back"))
	app.focus_in(_panel)

## After opening a saved game there may be no board yet.
func _still_board() -> void:
	if board.stage.mode == BoardStage.Mode.EMPTY:
		board.stage.show_board(game.drop_config())

func _next() -> void:
	app.session.save()
	_show_phase()

func _after(seconds: float, action: Callable) -> void:
	create_tween().tween_callback(action).set_delay(seconds)

# --- Playing -------------------------------------------------------------------

func _drop() -> void:
	if board.stage.mode != BoardStage.Mode.AIMING or not game.launch():
		return
	_done_with_tip()
	hud.show_game(game)
	board.stage.launch()

func _push(dir: int) -> void:
	if board.stage.push(dir):
		if "push" not in app.session.seen:
			app.session.mark_seen("push")
		_show_tip("")

func _landed(result: Dictionary) -> void:
	var kept_before := game.bar
	var ball := Vector2(board.stage.sim.ball.x, board.stage.sim.ball.y)
	game.land(result.outcome, result.coins)
	_burned = result.outcome == "fire"
	_show_tip("")
	if game.phase == GameState.CLEARED:
		_new_skins = app.session.level_done()
	app.session.save()
	if _burned and result.coins > 0:
		board.stage.fx.pop(ball.x, ball.y - 1.0, "-%d" % result.coins, Color("ff6a3c"), Color("5a0f00"), 72)
	if game.bar > kept_before:
		_bank(game.bar - kept_before, ball)
		_after(1.3 if game.phase != GameState.CLEARED else 1.0, _show_phase)
	else:
		_after(0.9, _show_phase)

func _bank(coins: int, from: Vector2) -> void:
	Sfx.bank(coins)
	var bar := hud.bar_rect()
	_party.fly(board.position + board.point(from), hud.position + Vector2(bar.position.x + bar.size.x * 0.5, bar.get_center().y), coins)

func _show_choice() -> void:
	_show_tip("choose" if "choose" not in app.session.seen else "")
	var hand := game.hand
	var col := _centre(30)
	col.add_child(UiKit.title("%d coins!" % hand, 96, UiKit.YELLOW))
	var h := UiKit.row(50)
	col.add_child(h)
	var keep := UiKit.big(UiKit.button("Keep %d" % hand, func() -> void:
		if game.keep():
			_done_with_tip()
			app.session.save()
			_panel.get_child(0).hide()
			_bank(hand, Vector2(board.stage.sim.bucket_x, GameData.board().bucket_y))
			_after(1.2, _after_keep), "Keep"))
	var twice := UiKit.big(UiKit.button("Double it %d" % (hand * 2), func() -> void:
		if game.double_it():
			_done_with_tip()
			_next(), "Double"), UiKit.ORANGE, Color("a8480a"))
	for b: Button in [keep, twice]:
		b.custom_minimum_size = Vector2(470, 150)
		b.add_theme_font_size_override("font_size", 58)
		h.add_child(b)

func _after_keep() -> void:
	_show_phase()

func _show_cleared() -> void:
	Sfx.play("floor_cleared" if not game.last_level() else "run_won")
	_party.confetti()
	var col := _centre(26)
	col.add_child(UiKit.title("Level %d done!" % (game.level + 1), 130, UiKit.YELLOW))
	if not _new_skins.is_empty():
		var s := Skins.by_id(_new_skins[0])
		col.add_child(UiKit.picture(Skins.view(s, 85.0), Vector2(220, 190)))
		col.add_child(UiKit.title("New ball: %s!" % s.name, 58))
		_new_skins = []
	var c := CenterContainer.new()
	col.add_child(c)
	c.add_child(UiKit.big(UiKit.button("Next" if game.last_level() else "Pick a prize", func() -> void:
		if game.go_on():
			_next(), "Next")))

func _show_prizes() -> void:
	var col := _centre(44)
	col.add_child(UiKit.title("Pick a prize", 100))
	var h := UiKit.row(44)
	col.add_child(h)
	for id in game.offers:
		var b := UiKit.button("", func() -> void:
			if game.pick(id):
				_burned = false
				_next(), "Prize_" + id, "ui_buy")
		UiKit.paint(b, "Button", UiKit.PAPER, PRIZE_COLORS[id], UiKit.INK)
		b.custom_minimum_size = Vector2(430, 430)
		var inside := UiKit.column(10)
		inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(UiKit.full(inside))
		inside.add_child(_prize_picture(id))
		inside.add_child(UiKit.label(GameData.rules().prizes[id].text, 42))
		h.add_child(b)

func _prize_picture(id: String) -> Control:
	var n := Node2D.new()
	match id:
		"gold", "pink":
			var many: int = int(GameData.rules().prizes[id].count)
			var spots := [Vector2(-72, 42), Vector2(72, 42), Vector2(0, -62)] if many == 3 else [Vector2(-78, 0), Vector2(78, 0)]
			for at: Vector2 in spots:
				var p := PegView.create(GameData.rules().prizes[id].place, 92.0)
				p.position = at
				n.add_child(p)
		"bucket":
			for front: bool in [false, true]:
				var b := BucketView.create(66.0, front)
				b.set_width(4.0)
				b.position.y = -40
				n.add_child(b)
		"push":
			n.draw.connect(func() -> void:
				for side: float in [-1.0, 1.0]:
					var a := PackedVector2Array([Vector2(side * 150, 0), Vector2(side * 88, -52), Vector2(side * 88, 52)])
					n.draw_colored_polygon(a, UiKit.ORANGE)
					a.append(a[0])
					n.draw_polyline(a, Color("a8480a"), 6.0, true))
			n.add_child(Skins.view(Skins.by_id(app.session.skin), 62.0))
	return UiKit.picture(n, Vector2(360, 280))

func _show_placing() -> void:
	var gold := game.place_type == "big_gold"
	var n := game.place_left
	var text := "Tap %d peg%s to turn %s %s." % [n, "" if n == 1 else "s", "it" if n == 1 else "them", "gold" if gold else "pink"]
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	c.offset_top = 34
	_panel.add_child(c)
	c.add_child(UiKit.title(text, 66, UiKit.YELLOW if gold else Color("ff9ccf")))

func _place(id: String) -> void:
	if not game.place(id):
		return
	Sfx.play("ui_buy")
	board.stage.show_board(game.drop_config())
	board.stage.art.pegs[id].hit()
	board.stage.fx.burst(board._where(id).x, board._where(id).y, Vector2.UP, Color("ffd21f"), 18, 9.0)
	app.session.save()
	if game.phase == GameState.PLACE:
		for c in _panel.get_children():
			c.queue_free()
		board.start_placing(game.free_pegs())
		_show_placing()
	else:
		board.placing = false
		_after(0.7, _show_phase)

# --- Big words -------------------------------------------------------------------

func _centre(gap: int) -> VBoxContainer:
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.1, 0.25, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_child(UiKit.full(shade))
	var c := UiKit.full(CenterContainer.new())
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(c)
	var col := UiKit.column(gap)
	c.add_child(col)
	return col

func _message(title: String, text: String, yes: String, action: Callable) -> VBoxContainer:
	if game.phase == GameState.OUT:
		Sfx.play("run_lost")
	var col := _centre(0)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PAPER, UiKit.INK, 6, 54, 36))
	col.add_child(p)
	var inside := UiKit.column(30)
	inside.custom_minimum_size.x = 760
	p.add_child(inside)
	inside.add_child(UiKit.label(title, 92))
	inside.add_child(UiKit.label(text, 50, UiKit.SOFT))
	inside.add_child(UiKit.big(UiKit.button(yes, action, "Yes")))
	return inside

## Words that show for a moment and are never in the way of a click.
func _banner(text: String) -> void:
	var l := UiKit.title(text, 170, UiKit.YELLOW)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(UiKit.full(l))
	var t := l.create_tween()
	t.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.9)
	t.tween_callback(l.queue_free)

# --- Tips --------------------------------------------------------------------------

func _show_tip(id: String) -> void:
	tip = id
	_bubble.visible = id != ""
	var at: String = Tips.TEXT[id][1] if id != "" else ""
	board.mark = at if at != "bar" else ""
	hud.point_at_bar = at == "bar"
	device_changed()

## The player acted, so the tip has been read.
func _done_with_tip() -> void:
	if tip != "" and tip != "push":
		app.session.mark_seen(tip)
	_show_tip("")

func device_changed() -> void:
	if tip != "":
		_bubble_text.text = Tips.text(tip, app.using_pad)
		_seat_bubble()

## Beside the ball, on the side with more room, above the first row of pegs.
func _seat_bubble() -> void:
	_bubble.reset_size()
	var mid := size.x / 2.0
	if tip == "choose":
		_bubble.position = Vector2(mid - _bubble.size.x / 2.0, size.y * 0.78)
		return
	var x := board.position.x + board.point(Vector2(board.stage.x, 0)).x
	var edge := board.position.x + board.point(Vector2.ZERO).x
	var y := board.position.y + board.point(Vector2(0, 0.85)).y
	if tip == "push":
		var ball := board.stage.sim.ball
		x = board.position.x + board.point(Vector2(ball.x, 0)).x
		y = board.position.y + board.point(Vector2(0, ball.y - 0.9)).y
	var gap := 2.1 * BoardStage.PX * board.stage.scale.x
	_bubble.position = Vector2(x + gap if x < mid else x - gap - _bubble.size.x, y)
	_bubble.position.x = clampf(_bubble.position.x, edge, size.x - edge - _bubble.size.x)
