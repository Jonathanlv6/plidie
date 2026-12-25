class_name BallsScreen
extends Screen
## Pick a look for the ball. Every ball plays the same.

func build() -> void:
	name = "balls"
	first_focus = app.session.skin
	var col := UiKit.column(34)
	add_child(UiKit.full(col))
	col.add_child(UiKit.title("Pick a ball"))
	var middle := CenterContainer.new()
	col.add_child(middle)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 34)
	middle.add_child(grid)
	var open := app.session.open_skins()
	for s: Dictionary in Skins.all():
		grid.add_child(_card(s, s.id in open))
	var foot := CenterContainer.new()
	col.add_child(foot)
	var b := UiKit.button("Back", back, "Back", "ui_back")
	b.custom_minimum_size.x = 340
	foot.add_child(b)

func _card(s: Dictionary, open: bool) -> Button:
	var chosen: bool = s.id == app.session.skin
	var b := UiKit.button("", func() -> void:
		if open:
			app.session.skin = s.id
			app.session.save()
			app.go("balls")
		else:
			app.toast(Skins.how(s) + " to open this ball."), s.id, "ui_confirm" if open else "ui_error")
	UiKit.paint(b, "Button", UiKit.YELLOW if chosen else UiKit.PAPER if open else Color("8fa3cc"), UiKit.YELLOW_DARK if chosen else Color("a9b7d0") if open else Color("6377a3"), UiKit.INK)
	b.custom_minimum_size = Vector2(350, 330)
	var col := UiKit.column(8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(UiKit.full(col))
	if open:
		col.add_child(UiKit.picture(Skins.view(s, 80.0), Vector2(200, 190)))
	else:
		var lock := Sprite2D.new()
		lock.texture = load("res://art/board/lock.png")
		lock.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		lock.scale = Vector2.ONE * 1.15
		col.add_child(UiKit.picture(lock, Vector2(200, 190)))
	col.add_child(UiKit.label(s.name if open else Skins.how(s), 38 if open else 32))
	return b

func back() -> void:
	app.go("title")
