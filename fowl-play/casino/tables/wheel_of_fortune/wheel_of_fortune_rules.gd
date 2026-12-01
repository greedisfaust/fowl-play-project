## Wheel of Fortune odds and gross-return payout rules.
## The host chooses the result; clients only receive the selected segment and animation target.
class_name WheelOfFortuneRules
extends RefCounted

const SEGMENT_COUNT: int = 32
const SEGMENT_ANGLE: float = TAU / float(SEGMENT_COUNT)
## Player-friendly 32-segment distribution:
## 20x x1, 5x x2, 3x x2, 2x x4, 1.5x x5, 1x x2,
## 0.8x x8, 0.5x x5, and 0.25x x3. No zero-return wedges.
## Theoretical gross RTP is 197.34375%; this intentionally favors players.
const MULTIPLIERS: Array[float] = [
	1.5, 0.8, 2.0, 0.5, 1.5, 0.25, 2.0, 0.8,
	3.0, 0.5, 1.5, 0.8, 5.0, 0.25, 2.0, 0.8,
	1.0, 0.5, 1.5, 0.8, 3.0, 0.25, 2.0, 0.5,
	5.0, 0.8, 1.5, 0.8, 1.0, 0.5, 20.0, 0.8,
]

static func get_multiplier(segment_index: int) -> float:
	if segment_index < 0 or segment_index >= SEGMENT_COUNT:
		return 0.0
	return MULTIPLIERS[segment_index]

static func format_multiplier(multiplier: float) -> String:
	if is_equal_approx(multiplier, roundf(multiplier)):
		return "%dX" % roundi(multiplier)
	var formatted: String = "%.2f" % multiplier
	if formatted.ends_with("0"):
		formatted = formatted.trim_suffix("0")
	if formatted.ends_with("."):
		formatted = formatted.trim_suffix(".")
	return formatted + "X"

## Gross return includes the original stake. Values below 1x return only part
## of the stake; 1x breaks even; larger multipliers return a profit.
static func calculate_gross_return(stake: int, multiplier: float) -> int:
	if stake <= 0 or multiplier < 0.0:
		return 0
	return maxi(0, floori(float(stake) * multiplier))

static func calculate_round_payouts(wagers: Array[Dictionary], segment_index: int) -> Dictionary:
	if segment_index < 0 or segment_index >= SEGMENT_COUNT:
		return {}
	var payouts: Dictionary = {}
	var multiplier: float = MULTIPLIERS[segment_index]
	for wager: Dictionary in wagers:
		if str(wager.get("status", "")) != "locked":
			continue
		var wager_id: String = str(wager.get("wager_id", ""))
		var stake: int = int(wager.get("stake", 0))
		if wager_id.is_empty() or payouts.has(wager_id) or stake <= 0:
			return {}
		payouts[wager_id] = calculate_gross_return(stake, multiplier)
	return payouts

## The segment indexed at the top pointer has local center PI/2. Return a
## forward-only target angle with enough complete turns to create a long spin.
static func calculate_final_angle(start_angle: float, segment_index: int, full_turns: int = 9) -> float:
	if segment_index < 0 or segment_index >= SEGMENT_COUNT:
		return start_angle
	var segment_center: float = PI * 0.5 + float(segment_index) * SEGMENT_ANGLE
	var remaining: float = fposmod(PI * 0.5 - segment_center - start_angle, TAU)
	return start_angle + TAU * maxi(full_turns, 1) + remaining

static func theoretical_return_rate() -> float:
	var total: float = 0.0
	for multiplier: float in MULTIPLIERS:
		total += multiplier
	return total / float(SEGMENT_COUNT)

static func theoretical_house_edge() -> float:
	return 1.0 - theoretical_return_rate()

static func is_valid_segment(segment_index: int) -> bool:
	return segment_index >= 0 and segment_index < SEGMENT_COUNT
