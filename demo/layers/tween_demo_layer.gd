extends "res://framework/core/layer.gd"

const _KiteEasing := preload("res://framework/tween/easing.gd")
const _KiteTween := preload("res://framework/tween/tween.gd")

var _sprite: Node2D = null
var _current_ease: int = _KiteEasing.Ease.QUAD_OUT
var _current_base: int = _KiteTween.TimeBase.UPDATE
var _loop_on: bool = false
var _yoyo_on: bool = false
var _last: RefCounted = null

func _init(p_parent: RefCounted, sprite: Node2D) -> void:
	super._init(p_parent)
	node.name = "TweenDemoLayer"
	_sprite = sprite

func set_ease(e: int) -> void: _current_ease = e
func set_base(b: int) -> void: _current_base = b
func set_loop(b: bool) -> void: _loop_on = b
func set_yoyo(b: bool) -> void: _yoyo_on = b

func play_sequence() -> void:
	if _sprite == null or not is_instance_valid(_sprite):
		return
	if _last != null and _last.is_alive():
		_last.cancel()
	var seq: RefCounted = tween()\
		.to_vec2(_sprite.set_position, Vector2(40, 200), Vector2(640, 200), 1.0, _current_ease)\
		.delay(0.2)\
		.to_color(_sprite.set_modulate, Color.WHITE, Color.RED, 0.5)\
		.then(func(): KiteLog.info(&"demo_tween", "sequence done"))\
		.base(_current_base)
	if _loop_on:
		seq = seq.loop(-1)
		if _yoyo_on:
			seq = seq.yoyo()
	seq.play()
	_last = seq

func cancel_last() -> void:
	if _last != null:
		_last.cancel()
		_last = null
