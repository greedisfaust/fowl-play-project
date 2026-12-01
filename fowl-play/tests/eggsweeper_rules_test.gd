extends SceneTree

const Rules = preload("res://casino/tables/eggsweeper/eggsweeper_rules.gd")
var _failed: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4182026
	var board: Array[bool] = Rules.generate_board(rng)
	_check(board.size() == 30, "Board contains exactly 30 tiles")
	_check(Rules.generate_board(null).is_empty(), "A missing random generator cannot create a partial board")
	var eggs: int = 0
	for tile: bool in board:
		if tile:
			eggs += 1
	_check(eggs == 12, "Board contains exactly 12 golden eggs")
	_check(board.size() - eggs == 18, "Board contains exactly 18 bombs")
	var second_rng := RandomNumberGenerator.new()
	second_rng.seed = 4182026
	_check(board == Rules.generate_board(second_rng), "A seeded host board is reproducible")
	_check(Rules.survival_probability(0) == 1.0, "No picks has 100 percent survival")
	_check(is_equal_approx(Rules.survival_probability(1), 0.4), "First pick survival chance is 12 in 30")
	_check(Rules.survival_probability(12) > 0.0, "Finding all twelve eggs has a nonzero probability")
	var previous: float = 0.0
	var reached_cap: bool = false
	for count: int in range(1, 13):
		var multiplier: float = Rules.multiplier_for_eggs(count)
		_check(multiplier >= previous, "Multiplier never decreases after egg %d" % count)
		if reached_cap:
			_check(is_equal_approx(multiplier, previous), "Multiplier remains at its safety cap after egg %d" % count)
		else:
			_check(multiplier > previous, "Multiplier rises before reaching its safety cap after egg %d" % count)
			if multiplier >= Rules.MAX_GROSS_MULTIPLIER:
				reached_cap = true
		previous = multiplier
	_check(reached_cap, "Multiplier reaches the configured 500x safety cap")
	_check(Rules.calculate_gross_return(100, 1) == 240, "First safe pick returns 2.40x gross")
	_check(Rules.calculate_gross_return(100, 0) == 0, "A bomb returns zero")
	_check(Rules.multiplier_for_eggs(0) == 0.0 and Rules.multiplier_for_eggs(13) == 0.0, "Invalid egg counts cannot produce a multiplier")
	_check(Rules.calculate_gross_return(100, 12) == 50000, "The maximum gross return is capped at 500x")
	_check(Rules.survival_probability(13) == 0.0, "Picking beyond the twelve-egg board is impossible")
	_check(Rules.calculate_gross_return(0, 5) == 0, "Zero stake cannot produce a payout")
	_check(not Rules.is_valid_tile(-1) and not Rules.is_valid_tile(30), "Out-of-range tiles are rejected")
	_check(Rules.is_valid_tile(0) and Rules.is_valid_tile(29), "First and last tile indices are valid")
	if _failed:
		quit(1)
		return
	print("EGGSWEEPER RULES PASS")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error("EGGSWEEPER RULES FAIL: " + message)
