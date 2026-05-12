# 策划数据表 (datatable)

CSV → 强类型 Row 类（codegen 生成）→ 运行时通过 `DataTableManager` 查询/热重载。

## CSV 约定

```
id,name,hp,tags
int,String,int,Array[StringName]
# 注释行（# 起首整行跳过）
1,木剑,10,weapon|common
2,铁剑,25,weapon|rare
```

- **第 1 行**：列名（StringName）
- **第 2 行**：类型注解
- **第 3 行起**：数据；空值 → 类型默认值
- 多分量值用 `|` 分隔（避免与 CSV `,` 冲突）

支持类型：`int / float / String / StringName / bool / Vector2 / Vector3 / Color / Array[<T>]`

| 类型 | 字面量 | 默认值 |
|---|---|---|
| int | `42` | 0 |
| float | `3.14` | 0.0 |
| String | `木剑` | `""` |
| StringName | `weapon` | `&""` |
| bool | `true / false / 1 / 0 / yes / no` | false |
| Vector2 | `1.0\|2.0` | `Vector2.ZERO` |
| Vector3 | `1.0\|2.0\|3.0` | `Vector3.ZERO` |
| Color | `#ff8000` 或 `r\|g\|b` 或 `r\|g\|b\|a` | `Color.BLACK` |
| Array[T] | `weapon\|common`（按 `\|` 分割，每元素再按 T 解析） | `[]` |

## 清单：`datatables.json`

```json
{
  "tables": [
    { "id": "equipment", "csv": "res://data/equipment.csv", "key": "id", "row_class": "EquipmentRow" }
  ],
  "gen_dir": "res://generated/datatable"
}
```

## 工作流

1. 改 CSV / 加新表（在 manifest 加一项）
2. 跑 codegen：
   ```
   godot --headless --script res://framework/datatable/codegen.gd
   ```
3. `generated/datatable/*.gd` 与 `_bootstrap.gd` 入 git
4. 业务侧：
   ```gdscript
   var t = DataTableManager.get_table(&"equipment")
   var row: EquipmentRow = t.row(1)
   print(row.name, row.hp, row.tags)
   ```
5. 热重载：
   ```gdscript
   DataTableManager.reload(&"equipment")
   # 业务方在 table_reloaded 信号回调里重取 row(id) 拿最新引用
   ```

## 重要

- 既有 Row 实例不会原地变更 — 收到 `table_reloaded` 后必须重新 `row(id)` 取
- 主键重复：push_warning + 后值覆盖
- 文件缺失/列数不齐/类型不可转：push_error + 跳过该行/表保持 empty，不崩
