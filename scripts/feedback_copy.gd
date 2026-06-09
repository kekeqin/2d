extends RefCounted


const TASK_MISSING_TITLE := "任务缺失"
const TASK_MISSING_BODY := "先在测量台接取调查任务。"

const GATE_DENIED_TITLE := "门禁拒绝"
const GATE_DENIED_BODY := "守卫尚未确认你的测量许可。"
const GATE_PASSED_TITLE := "门禁通过"
const GATE_PASSED_BODY := "身份: 正方形测量员\n权限: 临时调查许可\n通行状态: 已开放"

const PRISON_BLOCKED_TITLE := "无法进入"
const PRISON_BLOCKED_BODY := "需要先与守卫完成身份检查。"

const CLOSED_ROOM_EVIDENCE_TITLE := "证据记录"
const CLOSED_ROOM_EVIDENCE_BODY := "已记录: 囚室墙体二维闭合。\n结论: 没有常规出口。"

const TRACE_TITLE := "角度痕迹"
const TRACE_BODY := "已记录一处三角形移动痕迹。\n继续寻找最后中断的位置。"
const ANOMALY_TRACE_TITLE := "异常痕迹"
const ANOMALY_TRACE_BODY := "已记录: 三角形痕迹突然中断。\n结论: 消失点不符合二维移动规律。"

const EVIDENCE_MISSING_TITLE := "证据不足"
const EVIDENCE_MISSING_BODY := "需要先记录墙体闭合证据和中断痕迹。"

const HIDDEN_EVIDENCE_BLOCKED_TITLE := "无法接近"
const HIDDEN_EVIDENCE_BLOCKED_BODY := "证据位于墙体另一侧。\n观察切面扩大时的临时通道。"
const HIDDEN_EVIDENCE_TITLE := "异常切面记录"
const HIDDEN_EVIDENCE_BODY := "已收集: 点-圆-消失的周期记录。\n结论: 有物体从上方穿过平面。"

const FINAL_INCOMPLETE_TITLE := "现场未完成"
const FINAL_INCOMPLETE_BODY := "需要先穿过临时通道并收集异常切面证据。"
