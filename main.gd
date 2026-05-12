extends Node

const LayerRootScript := preload("res://framework/core/layer_root.gd")

var root: RefCounted

func _ready() -> void:
	KiteLog.info(&"main", "boot")
	root = LayerRootScript.new(self)
	_bootstrap()

func _bootstrap() -> void:
	pass

func _exit_tree() -> void:
	if root != null:
		root.remove()
		root = null
	KiteLog.info(&"main", "shutdown")
