# AUTO-GENERATED from res://framework/debug/overlay/debug_commands.csv. Do not edit.
# 重新生成：godot --headless --script res://framework/debug/overlay/_internal/cmd_codegen.gd
class_name DebugCmds extends RefCounted

const SPAWN := &"debug.cmd.spawn"
const FPS_CAP := &"debug.cmd.fps_cap"
const GOD := &"debug.cmd.god"
const TEST1 := &"debug.cmd.test1"
const PERF_ON := &"debug.cmd.perf_on"
const PERF_OFF := &"debug.cmd.perf_off"
const PERF_LAYER := &"debug.cmd.perf_layer"
const PERF_PERIOD := &"debug.cmd.perf_period"
const PERF_RESET := &"debug.cmd.perf_reset"

const META := {
	&"spawn": {
		"event": &"debug.cmd.spawn",
		"args": [
			{"name": "type", "type": TYPE_STRING, "required": true},
			{"name": "count", "type": TYPE_INT, "required": false},
		],
		"help": "生成实体",
	},
	&"fps_cap": {
		"event": &"debug.cmd.fps_cap",
		"args": [
			{"name": "value", "type": TYPE_INT, "required": true},
		],
		"help": "锁帧率",
	},
	&"god": {
		"event": &"debug.cmd.god",
		"args": [
			{"name": "enable", "type": TYPE_BOOL, "required": false},
		],
		"help": "无敌切换",
	},
	&"test1": {
		"event": &"debug.cmd.test1",
		"args": [
		],
		"help": "占位测试指令",
	},
	&"perf_on": {
		"event": &"debug.cmd.perf_on",
		"args": [
		],
		"help": "打开 perf profile",
	},
	&"perf_off": {
		"event": &"debug.cmd.perf_off",
		"args": [
		],
		"help": "关闭 perf 并清状态",
	},
	&"perf_layer": {
		"event": &"debug.cmd.perf_layer",
		"args": [
			{"name": "on", "type": TYPE_BOOL, "required": true},
		],
		"help": "Layer 自动采开关",
	},
	&"perf_period": {
		"event": &"debug.cmd.perf_period",
		"args": [
			{"name": "p", "type": TYPE_STRING, "required": true},
		],
		"help": "周期切换 frame/1s/5s/30s/60s",
	},
	&"perf_reset": {
		"event": &"debug.cmd.perf_reset",
		"args": [
		],
		"help": "清桶不关",
	},
}
