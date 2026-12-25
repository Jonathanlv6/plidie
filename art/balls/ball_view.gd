class_name BallView
extends Node2D
## Draws one ball and rolls it. Place it at the ball's position and call roll_by() each frame.
##   var v := BallView.create("brass", "case_hardened", 661, 0.02, 16.0)

const SHADER := preload("res://art/balls/ball.gdshader")
const QUAD := 1.08

var radius := 16.0 ## In this node's own units.
var orientation := Quaternion.IDENTITY
var mat := ShaderMaterial.new()

static func create(material_id: String, finish: String, pattern_seed: int, wear: float, radius_px: float) -> BallView:
	var v := BallView.new()
	v.radius = radius_px
	v.mat.shader = SHADER
	v.mat.set_shader_parameter("quad_scale", QUAD)
	BallFinishes.apply(v.mat, material_id, finish, pattern_seed, wear)
	# A fixed showcase pose per seed, so the same ball always starts the same way up.
	v.orientation = Quaternion(Vector3(0.3, 1.0, 0.1).normalized(), pattern_seed * 0.7)
	var shadow := Sprite2D.new() # Soft contact shadow, away from the lamp
	shadow.texture = _shadow()
	shadow.scale = Vector2.ONE * radius_px * 2.7 / 64.0
	shadow.position = Vector2(0.22, 0.34) * radius_px
	v.add_child(shadow)
	var quad := Polygon2D.new()
	var s := radius_px * QUAD
	quad.polygon = PackedVector2Array([Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)])
	quad.uv = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	quad.texture = _white()
	quad.material = v.mat
	v.add_child(quad)
	v._push()
	return v

static var _shadow_tex: GradientTexture2D
static func _shadow() -> GradientTexture2D:
	if _shadow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
		g.colors = PackedColorArray([Color(0.02, 0.024, 0.03, 0.75), Color(0.02, 0.024, 0.03, 0.55), Color(0.02, 0.024, 0.03, 0.0)])
		_shadow_tex = GradientTexture2D.new()
		_shadow_tex.gradient = g
		_shadow_tex.fill = GradientTexture2D.FILL_RADIAL
		_shadow_tex.fill_from = Vector2(0.5, 0.5)
		_shadow_tex.fill_to = Vector2(1.0, 0.5)
	return _shadow_tex

static var _tex: ImageTexture
static func _white() -> ImageTexture: # A 1 x 1 texture, so the 0..1 UVs reach the shader unchanged
	if _tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_tex = ImageTexture.create_from_image(img)
	return _tex

## moved: change in position since the last frame, same units as radius. spin: change in angle, radians, clockwise.
func roll_by(moved: Vector2, spin := 0.0) -> void:
	var d := moved.length()
	if d > 0.0001:
		# Moving right on screen turns the front face right; the shader's Y axis points up.
		orientation = Quaternion(Vector3(moved.y, moved.x, 0.0) / d, d / radius) * orientation
	if spin != 0.0:
		orientation = Quaternion(Vector3(0, 0, 1), -spin) * orientation
	orientation = orientation.normalized()
	_push()

func set_flash(v: float) -> void:
	mat.set_shader_parameter("flash", v)

func set_heat(v: float) -> void:
	mat.set_shader_parameter("heat", v)

func _push() -> void:
	mat.set_shader_parameter("roll", Vector4(orientation.x, orientation.y, orientation.z, orientation.w))
