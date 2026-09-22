extends Node
# 纪元系统 v2（雨汐 2026-09-22）
#
# v1 只"测量"；v2 开始"判定"。
# 判定用的是**强度水平**，不是变化率 —— 因为统计发现变化率 90% 的时间都是 0，
# 没法区分状态。而强度天然分层：
#
#   强度 < 0.5   → 长夜（乱纪元）  太阳都远，冷
#   强度 > 3.0   → 烈日（乱纪元）  太阳凑近，爆亮
#   0.5 ~ 3.0    → 恒纪元          正常，可以活动
#
#   变化率 > 0.10 → 轨道剧变预警（约占 1% 时间，天然稀有事件）
#
# 阈值来源：tools/era_stats.gd 跑 16 组候选池（13748 个采样点）的实测分布：
#   强度   最小 0.13 ｜ P10 0.65 ｜ 中位 1.35 ｜ P90 3.16 ｜ 最大 15.66
#   变化率 中位 0.001 ｜ P90 0.010 ｜ P99 0.111 ｜ 最大 0.618
#   → 按上面分档：约 8% 长夜 / 82% 恒纪元 / 10% 烈日
#
# 数据来源：DataBridge.star_positions（model 层每帧写入），不依赖任何场景节点。
# 用法：项目设置 → 自动加载 → 名字 Era、路径 res://script/era.gd

const REF_DIST: float = 140.0      # 参考距离（≈ 行星初始轨道半径），把强度归一化到 ~1
const SMOOTH: float = 0.05         # 变化率平滑系数

# ---- 判定阈值（调难度就改这三个数）----
const TH_NIGHT: float = 0.5        # 低于它 = 长夜
const TH_SCORCH: float = 3.0       # 高于它 = 烈日
const TH_ALERT: float = 0.10       # 变化率高于它 = 剧变预警

# ---- 测量值（HUD 直接读）----
var intensity: float = 0.0
var change_rate: float = 0.0
var nearest_star: String = ""
var nearest_dist: float = 0.0

# ---- 判定结果（HUD 直接读）----
var era: String = "恒纪元"
var era_is_calm: bool = true       # true = 恒纪元，false = 乱纪元
var era_elapsed: float = 0.0       # 当前纪元已持续（现实秒）
var alert: bool = false            # 轨道剧变预警

var _last: float = 0.0
var _inited: bool = false


func _process(delta: float) -> void:
	var p = DataBridge.star_positions.get("planet")
	if p == null:
		return

	var sum := 0.0
	var best := 1.0e18
	var best_name := ""
	for k in ["A", "B", "C"]:
		var s = DataBridge.star_positions.get(k)
		if s == null:
			continue
		var d: float = Vector3(s).distance_to(Vector3(p))
		if d < 1.0:
			d = 1.0
		sum += (REF_DIST * REF_DIST) / (d * d)
		if d < best:
			best = d
			best_name = k

	intensity = sum
	nearest_star = best_name
	nearest_dist = best

	# 变化率：差分 + 指数平滑
	var raw: float = absf(intensity - _last) / maxf(delta, 0.0001)
	change_rate = lerpf(change_rate, raw, SMOOTH)
	_last = intensity

	# ---- 判定 ----
	var new_era := "恒纪元"
	var calm := true
	if intensity < TH_NIGHT:
		new_era = "长夜"
		calm = false
	elif intensity > TH_SCORCH:
		new_era = "烈日"
		calm = false

	if not _inited or new_era != era:
		if _inited:      # 首次进入不打印
			print("[纪元] %s → %s（强度 %.2f，最近 %s 距 %.0f）" % [era, new_era, intensity, best_name, best])
		_inited = true
		era = new_era
		era_elapsed = 0.0
	else:
		era_elapsed += delta
	era_is_calm = calm

	alert = change_rate > TH_ALERT
