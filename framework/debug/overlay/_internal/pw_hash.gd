# 密码哈希工具：SHA256(salt + password) → 16 进制字符串。
#
# 安全模型说明（重要）：
#   - 这里的盐 (`_SALT`) 与 `_STORED_HASH_HEX` 都是源码常量。客户端二进制总能被反编译，
#     所以这套机制**不是密码学保护**，只是“增加分析成本 + 防误开”。
#   - 真正的安全靠 DebugGate 的错误锁（3 次错锁 5 分钟）+ KiteLog 警告。
#
# 部署时务必修改：
#   1) 把 `_SALT` 改成自己工程独有的字符串（可拼接 + 异或加大反编译可读性）
#   2) 离线计算 `compute_hash("你的密码")` 的 hex 字符串，填到 `_STORED_HASH_HEX`
#   3) 把 `_DEFAULT_PLAINTEXT_FALLBACK` 设回空串关闭明文 fallback
#
# 缺省状态（_STORED_HASH_HEX 为空时）：自动 fallback 到与 `_DEFAULT_PLAINTEXT_FALLBACK`
# 直接对比，方便首次集成阶段验证流程。生产部署必须替换。
extends RefCounted

# --- 可配置常量（请按部署改写） ---

# 盐字符串。建议每个工程/版本互不相同。
const _SALT := "kite.debug.salt.v20260507"

# 已存储的密码哈希（hex，小写，64 位）。
# 空串 = fallback 到明文比对（仅开发期）。
const _STORED_HASH_HEX := ""

# 仅在 _STORED_HASH_HEX 为空时启用的明文 fallback。
const _DEFAULT_PLAINTEXT_FALLBACK := "kite"

# --- 公共 API ---

# 计算 SHA256(salt + input) 的 hex 字符串（小写、长度 64）。
# 静态方法：调用方无须实例化。
static func compute_hash(input: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((_SALT + input).to_utf8_buffer())
	return ctx.finish().hex_encode()

# 校验输入密码是否匹配已存储 hash。
# - _STORED_HASH_HEX 非空：比对 hash
# - _STORED_HASH_HEX 为空：明文比对 _DEFAULT_PLAINTEXT_FALLBACK
static func verify(input: String) -> bool:
	if _STORED_HASH_HEX.is_empty():
		return input == _DEFAULT_PLAINTEXT_FALLBACK
	return compute_hash(input) == _STORED_HASH_HEX
