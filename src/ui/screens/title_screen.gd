class_name TitleScreen
extends Screen
## Play, Balls, Settings, Quit, beside a board that plays by itself.

var _stage := BoardStage.new()
var _rng := RandomNumberGenerator.new()

func build() -> void:
	name = "title"
	first_focus = "Play"
	_stage.set_meta("silent", true) # The audio manager leaves this one alone.
	add_child(_stage)
	_stage.drop_finished.connect(func(_r: Dictionary) -> void:
		create_tween().tween_callback(_demo).set_delay(0.9))
	resized.connect(_fit)
	_fit()
	_demo()
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.38, 0.62])
	g.gradient.colors = PackedColorArray([UiKit.NIGHT, UiKit.NIGHT, Color(UiKit.NIGHT, 0.0)])
	shade.texture = g
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UiKit.full(shade))
	var col := UiKit.column(26)
	col.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 130
	col.offset_right = 690
	add_child(col)
	var logo := UiKit.title("PliDie", 190, UiKit.YELLOW)
	col.add_child(logo)
	col.add_child(UiKit.big(UiKit.button("Play", app.play, "Play")))
	for b: Array in [["Balls", app.go.bind("balls")], ["Settings", app.open_settings], ["Quit", app.quit_game]]:
		col.add_child(UiKit.button(b[0], b[1], b[0]))

func _fit() -> void:
	var b := GameData.board()
	_stage.scale = Vector2.ONE * size.y * 1.02 / (b.height * BoardStage.PX)
	_stage.position = Vector2(size.x - b.width * BoardStage.PX * _stage.scale.x * 0.80, -size.y * 0.01)

func _demo() -> void:
	_stage.prepare({"level": 3, "seed": _rng.randi(), "skin": app.session.skin})
	_stage.set_x(_rng.randf_range(9.0, 24.0))
	var t := create_tween()
	t.tween_callback(func() -> void: _stage.launch()).set_delay(0.8)
