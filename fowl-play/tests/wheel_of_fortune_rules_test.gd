## Deterministic checks for Wheel of Fortune segment odds and payout math.
extends SceneTree

const Rules = preload("res://casino/tables/wheel_of_fortune/wheel_of_fortune_rules.gd")
var _failed: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(Rules.SEGMENT_COUNT == 32, "wheel has thirty-two equal-probability segments")
	_check(Rules.MULTIPLIERS.size() == Rules.SEGMENT_COUNT, "every segment has one multiplier")
	var distribution: Dictionary = {}
	for multiplier: float in Rules.MULTIPLIERS:
		distribution[multiplier] = int(distribution.get(multiplier, 0)) + 1
	_check(int(distribution.get(20.0, 0)) == 1, "one 20x jackpot occupies a single segment")
	_check(int(distribution.get(5.0, 0)) == 2 and int(distribution.get(3.0, 0)) == 2, "5x and 3x prize frequencies match the wheel")
	_check(int(distribution.get(2.0, 0)) == 4 and int(distribution.get(1.5, 0)) == 5, "2x and 1.5x prize frequencies match the wheel")
	_check(int(distribution.get(1.0, 0)) == 2 and int(distribution.get(0.8, 0)) == 8, "1x and 0.8x frequencies match the wheel")
	_check(int(distribution.get(0.5, 0)) == 5 and int(distribution.get(0.25, 0)) == 3, "consolation-return frequencies match the wheel")
	_check(int(distribution.get(0.0, 0)) == 0, "the wheel has no zero-return wedges")
	_check(is_equal_approx(Rules.theoretical_return_rate(), 1.9734375), "published segment distribution has a 197.34375% gross return rate")
	_check(is_equal_approx(Rules.theoretical_house_edge(), -0.9734375), "player-friendly distribution has a negative house edge")
	_check(Rules.calculate_gross_return(100, 0.25) == 25, "0.25x returns one quarter of the stake")
	_check(Rules.calculate_gross_return(101, 0.5) == 50, "0.5x returns half the stake, rounded down")
	_check(Rules.calculate_gross_return(100, 0.8) == 80, "0.8x returns eighty percent of the stake")
	_check(Rules.calculate_gross_return(100, 1.0) == 100, "1x returns the original stake")
	_check(Rules.calculate_gross_return(100, 1.5) == 150, "1.5x returns one and a half times the stake")
	_check(Rules.calculate_gross_return(100, 20.0) == 2000, "20x jackpot returns twenty times the stake")
	_check(Rules.format_multiplier(0.25) == "0.25X" and Rules.format_multiplier(0.8) == "0.8X", "fractional multipliers retain exact decimal labels")
	_check(Rules.calculate_gross_return(0, 5.0) == 0, "zero stake cannot produce a payout")
	_check(not Rules.is_valid_segment(-1) and not Rules.is_valid_segment(32), "out-of-range wheel segments are rejected")
	_check(Rules.format_multiplier(1.5) == "1.5X" and Rules.format_multiplier(20.0) == "20X", "multiplier labels are formatted consistently")

	var wagers: Array[Dictionary] = [
		{"wager_id": "locked_a", "stake": 100, "status": "locked"},
		{"wager_id": "locked_b", "stake": 250, "status": "locked"},
		{"wager_id": "reserved_c", "stake": 500, "status": "reserved"},
	]
	var payouts: Dictionary = Rules.calculate_round_payouts(wagers, 30)
	_check(payouts.size() == 2 and int(payouts.get("locked_a", -1)) == 2000 and int(payouts.get("locked_b", -1)) == 5000, "one authoritative 20x jackpot pays every locked wager")
	_check(not payouts.has("reserved_c"), "unlocked wagers are never included in settlement")
	_check(Rules.calculate_round_payouts(wagers, 32).is_empty(), "invalid result indices cannot settle wagers")

	for segment_index: int in range(Rules.SEGMENT_COUNT):
		var final_angle: float = Rules.calculate_final_angle(0.0, segment_index, 8)
		var landed_angle: float = fposmod(PI * 0.5 + float(segment_index) * Rules.SEGMENT_ANGLE + final_angle, TAU)
		var angular_error: float = absf(wrapf(landed_angle - PI * 0.5, -PI, PI))
		_check(angular_error < 0.0001, "segment %d centers beneath the fixed pointer after the spin" % segment_index)
		var offset_start: float = 1.234
		var offset_final: float = Rules.calculate_final_angle(offset_start, segment_index, 10)
		var offset_landed: float = fposmod(PI * 0.5 + float(segment_index) * Rules.SEGMENT_ANGLE + offset_final, TAU)
		_check(absf(wrapf(offset_landed - PI * 0.5, -PI, PI)) < 0.0001, "segment %d remains pointer-aligned after a previous spin offset" % segment_index)

	if _failed:
		push_error("WHEEL OF FORTUNE RULES FAIL")
		quit(1)
		return
	print("WHEEL OF FORTUNE RULES PASS: 32 segments, no zero returns, player-friendly odds, payouts, and pointer alignment")
	quit(0)

func _check(condition: bool, description: String) -> void:
	if not condition:
		_failed = true
		push_error("Wheel of Fortune rules check failed: %s" % description)
