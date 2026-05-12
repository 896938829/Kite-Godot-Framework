extends "res://demo/common/sub_demo_base.gd"

const _FsmEnemyLayer := preload("res://demo/layers/fsm_enemy_layer.gd")

@onready var _sprite: Sprite2D = $World/Sprite
@onready var _stack_label: Label = $Layout/StackLabel

func _build_demo() -> void:
	demo_root_layer = _FsmEnemyLayer.new(root, _sprite, _stack_label)

func _on_btn_idle_pressed() -> void:    if demo_root_layer != null: demo_root_layer.go(&"idle")
func _on_btn_chase_pressed() -> void:   if demo_root_layer != null: demo_root_layer.go(&"chase")
func _on_btn_attack_pressed() -> void:  if demo_root_layer != null: demo_root_layer.go(&"attack")
func _on_btn_push_pause_pressed() -> void: if demo_root_layer != null: demo_root_layer.push(&"pause_menu")
func _on_btn_push_hud_pressed() -> void:   if demo_root_layer != null: demo_root_layer.push(&"hud_overlay")
func _on_btn_pop_pressed() -> void:        if demo_root_layer != null: demo_root_layer.pop()
