# KiteState：状态机里的单个状态。RefCounted；钩子默认空实现。
# 设计：纯逻辑容器，不知道 FSM/Layer 存在，靠 _fsm 弱引用拿宿主。
# transparent_update：true 时即使在栈顶，下层活跃集仍向下扩展（叠加态语义）。
class_name KiteState extends RefCounted

# 透传 update：栈顶为 true 则下层继续 _on_update（默认 false = 独占）
var transparent_update: bool = false

# 反引宿主 FSM 的弱引用；FSM.add_state 时设置
var _fsm: WeakRef = null

# 取宿主 FSM；可能已被回收返回 null
func get_fsm() -> RefCounted:
	if _fsm == null:
		return null
	return _fsm.get_ref()

# --- 生命周期钩子：子类按需 override ---

# 进入此状态：prev=null 表示首次 start；args 由 push/start/change 传入
func _on_enter(_prev: KiteState, _args: Array) -> void: pass

# 离开此状态：next 是下一活跃栈顶；clear_stack 时为 null
func _on_exit(_next: KiteState) -> void: pass

# 每帧 tick；仅当处于活跃集中（栈顶或上方为 transparent）时被调
func _on_update(_delta: float) -> void: pass

# 被压下：新状态压入后导致本状态离开活跃集
func _on_pause(_covered_by: KiteState) -> void: pass

# 重新暴露：上方非透传状态弹出后本状态重新进入活跃集
func _on_resume(_uncovered_from: KiteState) -> void: pass
