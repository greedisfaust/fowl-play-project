## Deterministic European Roulette coverage, validation, and payout checks.
extends SceneTree

const Rules = preload("res://casino/tables/roulette/roulette_rules.gd")
var _failed: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(Rules.POCKET_COUNT == 37, "European wheel has 37 pockets")
	_check(Rules.is_valid_number(0) and Rules.is_valid_number(36), "zero and 36 are valid")
	_check(not Rules.is_valid_number(-1) and not Rules.is_valid_number(37), "numbers outside 0-36 are rejected")
	_check(str(Rules.pocket_color(0)) == "green", "zero is green")
	_check(str(Rules.pocket_color(1)) == "red", "1 is red")
	_check(str(Rules.pocket_color(2)) == "black", "2 is black")
	_check(str(Rules.pocket_color(37)) == "invalid", "invalid pocket has no color")
	_check(Rules.RED_NUMBERS.size() == 18, "European wheel has 18 red pockets")
	_check(Rules.BLACK_NUMBERS.size() == 18, "European wheel has 18 black pockets")

	var seen_numbers: Dictionary = {}
	for number: int in Rules.RED_NUMBERS:
		_check(Rules.is_valid_number(number) and number > 0, "red number %d is valid" % number)
		_check(not seen_numbers.has(number), "red number %d is unique" % number)
		seen_numbers[number] = true
		_check(Rules.pocket_color(number) == &"red", "red number %d resolves red" % number)
	for number: int in Rules.BLACK_NUMBERS:
		_check(Rules.is_valid_number(number) and number > 0, "black number %d is valid" % number)
		_check(not seen_numbers.has(number), "black number %d is unique" % number)
		seen_numbers[number] = true
		_check(Rules.pocket_color(number) == &"black", "black number %d resolves black" % number)
	_check(seen_numbers.size() == 36, "red and black sets cover all non-zero pockets")

	_check(Rules.numbers_for_bet(&"straight", 17) == [17], "straight bet covers one selected number")
	_check(Rules.numbers_for_bet(&"split", [17, 20]) == [17, 20], "vertical split is valid")
	_check(Rules.numbers_for_bet(&"split", [17, 18]) == [17, 18], "horizontal split is valid")
	_check(Rules.numbers_for_bet(&"split", [0, 3]) == [0, 3], "zero-to-three split is valid")
	_check(Rules.numbers_for_bet(&"split", [18, 19]).is_empty(), "split cannot cross a row boundary")
	_check(Rules.numbers_for_bet(&"split", [0, 4]).is_empty(), "zero split is limited to 0-1, 0-2, or 0-3")
	_check(Rules.numbers_for_bet(&"street", 16) == [16, 17, 18], "street covers a row of three")
	_check(Rules.numbers_for_bet(&"street", 17).is_empty(), "street must begin at the first number in a row")
	_check(Rules.numbers_for_bet(&"trio", [0, 1, 2]) == [0, 1, 2], "zero-one-two trio is valid")
	_check(Rules.numbers_for_bet(&"trio", [0, 2, 3]) == [0, 2, 3], "zero-two-three trio is valid")
	_check(Rules.numbers_for_bet(&"trio", [0, 1, 3]).is_empty(), "unsupported zero trio is rejected")
	_check(Rules.numbers_for_bet(&"corner", 17) == [17, 18, 20, 21], "corner covers a 2-by-2 block")
	_check(Rules.numbers_for_bet(&"corner", 18).is_empty(), "corner cannot cross the right edge")
	_check(Rules.numbers_for_bet(&"first_four") == [0, 1, 2, 3], "first-four bet includes zero through three")
	_check(Rules.numbers_for_bet(&"six_line", 16) == [16, 17, 18, 19, 20, 21], "six-line covers two adjacent streets")
	_check(Rules.numbers_for_bet(&"six_line", 34).is_empty(), "six-line cannot begin on the last row")
	_check(Rules.numbers_for_bet(&"dozen", 1) == _range(1, 12), "first dozen covers 1-12")
	_check(Rules.numbers_for_bet(&"dozen", 3) == _range(25, 12), "third dozen covers 25-36")
	_check(Rules.numbers_for_bet(&"column", 2) == [2, 5, 8, 11, 14, 17, 20, 23, 26, 29, 32, 35], "second column is correct")
	_check(Rules.numbers_for_bet(&"red").size() == 18, "red outside bet covers 18 numbers")
	_check(Rules.numbers_for_bet(&"black").size() == 18, "black outside bet covers 18 numbers")
	_check(Rules.numbers_for_bet(&"odd").size() == 18, "odd outside bet covers 18 numbers")
	_check(Rules.numbers_for_bet(&"even").size() == 18, "even outside bet covers 18 numbers")
	_check(Rules.numbers_for_bet(&"low") == _range(1, 18), "low bet covers 1-18")
	_check(Rules.numbers_for_bet(&"high") == _range(19, 18), "high bet covers 19-36")
	_check(not Rules.is_valid_bet(&"unknown", 1), "unknown bet types are rejected")
	_check(not Rules.is_valid_bet(&"straight", 37), "invalid straight number is rejected")
	_check(not Rules.is_valid_bet(&"dozen", 4), "invalid dozen is rejected")
	_check(not Rules.is_valid_bet(&"column", 0), "invalid column is rejected")
	var expected_spots: Array[String] = Rules.expected_bet_placement_keys()
	_check(expected_spots.size() == 157, "complete European betting board contains 157 standard positions")
	var unique_spots: Dictionary = {}
	for spot_key: String in expected_spots:
		unique_spots[spot_key] = true
	_check(unique_spots.size() == 157, "complete betting board has no duplicate placements")
	_check(Rules.bet_placement_key(&"split", [20, 17]) == Rules.bet_placement_key(&"split", [17, 20]), "split placement keys are order-independent")

	_check(Rules.calculate_gross_return(100, &"straight", 17, 17) == 3600, "straight win returns 36x gross")
	_check(Rules.calculate_gross_return(100, &"straight", 17, 18) == 0, "straight loss returns zero")
	_check(Rules.calculate_gross_return(100, &"split", [17, 20], 20) == 1800, "split win returns 18x gross")
	_check(Rules.calculate_gross_return(100, &"street", 16, 18) == 1200, "street win returns 12x gross")
	_check(Rules.calculate_gross_return(100, &"trio", [0, 1, 2], 0) == 1200, "zero trio win returns 12x gross")
	_check(Rules.calculate_gross_return(100, &"corner", 17, 21) == 900, "corner win returns 9x gross")
	_check(Rules.calculate_gross_return(100, &"first_four", null, 0) == 900, "first-four win returns 9x gross")
	_check(Rules.calculate_gross_return(100, &"six_line", 16, 21) == 600, "six-line win returns 6x gross")
	_check(Rules.calculate_gross_return(100, &"dozen", 2, 24) == 300, "dozen win returns 3x gross")
	_check(Rules.calculate_gross_return(100, &"column", 3, 36) == 300, "column win returns 3x gross")
	_check(Rules.calculate_gross_return(100, &"red", null, 17) == 200, "red win returns 2x gross")
	_check(Rules.calculate_gross_return(100, &"black", null, 0) == 0, "zero loses black")
	_check(Rules.calculate_gross_return(100, &"even", null, 0) == 0, "zero loses even")
	_check(Rules.calculate_gross_return(100, &"low", null, 18) == 200, "low win returns 2x gross")
	_check(Rules.calculate_gross_return(0, &"red", null, 17) == 0, "zero stake cannot pay")
	_check(Rules.calculate_gross_return(100, &"red", null, 37) == 0, "invalid result cannot pay")
	var maximum_stake_cases: Dictionary = {
		&"straight": [1, 1],
		&"split": [[1, 2], 1],
		&"street": [1, 1],
		&"trio": [[0, 1, 2], 1],
		&"corner": [1, 1],
		&"first_four": [null, 1],
		&"six_line": [1, 1],
		&"dozen": [1, 1],
		&"column": [1, 1],
		&"red": [null, 1],
		&"black": [null, 2],
		&"odd": [null, 1],
		&"even": [null, 2],
		&"low": [null, 1],
		&"high": [null, 19],
	}
	for bet_type: StringName in Rules.BET_GROSS_MULTIPLIERS.keys():
		var test_case: Array = maximum_stake_cases[bet_type]
		var selection: Variant = test_case[0]
		var winning_number: int = int(test_case[1])
		var multiplier: int = int(Rules.BET_GROSS_MULTIPLIERS[bet_type])
		var safe_stake: int = Rules.maximum_safe_stake(bet_type)
		_check(safe_stake == Rules.MAX_INT64 / multiplier, "%s uses exact integer stake division" % String(bet_type))
		_check(
			Rules.calculate_gross_return(safe_stake, bet_type, selection, winning_number) == safe_stake * multiplier,
			"%s maximum safe stake settles without overflow" % String(bet_type)
		)
		_check(
			Rules.calculate_gross_return(safe_stake + 1, bet_type, selection, winning_number) == -1,
			"%s stake above the safe maximum is rejected" % String(bet_type)
		)

	var wagers: Array[Dictionary] = [
		{"wager_id": "W1", "stake": 100, "status": "locked", "payload": {"bet_type": "straight", "selection": 17}},
		{"wager_id": "W2", "stake": 50, "status": "locked", "payload": {"bet_type": "red"}},
		{"wager_id": "W3", "stake": 75, "status": "locked", "payload": {"bet_type": "black"}},
		{"wager_id": "W4", "stake": 200, "status": "locked", "payload": {"bet_type": "dozen", "selection": 2}},
		{"wager_id": "W5", "stake": 999, "status": "reserved", "payload": {"bet_type": "straight", "selection": 17}},
	]
	var payouts: Dictionary = Rules.calculate_round_payouts(wagers, 17)
	_check(payouts.size() == 4, "only locked wagers are settled")
	_check(int(payouts.get("W1", -1)) == 3600, "straight wager receives its own 36x gross return")
	_check(int(payouts.get("W2", -1)) == 100, "red wager wins independently on 17")
	_check(int(payouts.get("W3", -1)) == 0, "black wager loses on 17")
	_check(int(payouts.get("W4", -1)) == 600, "second dozen wager wins on 17")
	_check(Rules.calculate_round_payouts(wagers, 37).is_empty(), "invalid result cannot produce payouts")

	var malformed_wagers: Array[Dictionary] = [
		{"wager_id": "BAD", "stake": 100, "status": "locked", "payload": {"bet_type": "split", "selection": [1, 3]}},
	]
	_check(Rules.calculate_round_payouts(malformed_wagers, 1).is_empty(), "malformed locked bet rejects entire settlement")
	var duplicate_wagers: Array[Dictionary] = [
		{"wager_id": "DUP", "stake": 100, "status": "locked", "payload": {"bet_type": "red"}},
		{"wager_id": "DUP", "stake": 100, "status": "locked", "payload": {"bet_type": "black"}},
	]
	_check(Rules.calculate_round_payouts(duplicate_wagers, 1).is_empty(), "duplicate wager IDs reject settlement")
	var safe_straight_stake: int = Rules.maximum_safe_stake(&"straight")
	var overflowing_wagers: Array[Dictionary] = [
		{"wager_id": "OVERFLOW", "stake": safe_straight_stake + 1, "status": "locked", "payload": {"bet_type": "straight", "selection": 17}},
	]
	_check(Rules.calculate_round_payouts(overflowing_wagers, 17).is_empty(), "overflowing gross return rejects the entire round settlement")

	if _failed:
		push_error("ROULETTE RULES FAIL")
		quit(1)
		return
	print("ROULETTE RULES PASS")
	quit(0)


func _range(start: int, count: int) -> Array[int]:
	var result: Array[int] = []
	for offset: int in range(count):
		result.append(start + offset)
	return result


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failed = true
		push_error("Roulette rules check failed: %s" % description)
