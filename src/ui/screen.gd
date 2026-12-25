class_name Screen
extends Control
## Base for the title, the balls and the game. Subclasses fill `build`.

var app: App
var first_focus := ""  ## Name of the button that gets the focus first.

func setup(owner_app: App) -> Screen:
	app = owner_app
	UiKit.full(self)
	build()
	return self

func build() -> void:
	pass

## Back, on a screen that has somewhere to go back to.
func back() -> void:
	pass

## Another device is in use, so a message may name the wrong button.
func device_changed() -> void:
	pass
