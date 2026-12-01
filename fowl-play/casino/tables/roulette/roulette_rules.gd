## European Roulette rules and deterministic wager settlement.
## Selection values:
## - straight/street/corner/six_line: integer number or starting number.
## - split/trio: Array[int] of covered numbers.
## - dozen/column: integer 1..3.
## - outside bets and first_four: selection is ignored.
class_name RouletteRules
extends RefCounted

const POCKET_COUNT: int = 37
const MIN_NUMBER: int = 0
const MAX_NUMBER: int = 36
const MAX_INT64: int = 9223372036854775807

const RED_NUMBERS: Array[int] = [
	1, 3, 5, 7, 9, 12, 14, 16, 18,
	19, 21, 23, 25, 27, 30, 32, 34, 36,
]
const BLACK_NUMBERS: Array[int] = [
	2, 4, 6, 8, 10, 11, 13, 15, 17,
	20, 22, 24, 26, 28, 29, 31, 33, 35,
]

const BET_GROSS_MULTIPLIERS: Dictionary = {
	&"straight": 36,
	&"split": 18,
	&"street": 12,
	&"trio": 12,
	&"corner": 9,
	&"first_four": 9,
	&"six_line": 6,
	&"dozen": 3,
	&"column": 3,
	&"red": 2,
	&"black": 2,
	&"odd": 2,
	&"even": 2,
	&"low": 2,
	&"high": 2,
}


static func is_valid_number(number: int) -> bool:
	return number >= MIN_NUMBER and number <= MAX_NUMBER


static func pocket_color(number: int) -> StringName:
	if not is_valid_number(number):
		return &"invalid"
	if number == 0:
		return &"green"
	if RED_NUMBERS.has(number):
		return &"red"
	return &"black"


static func numbers_for_bet(bet_type: StringName, selection: Variant = null) -> Array[int]:
	match bet_type:
		&"straight":
			if not (selection is int) or not is_valid_number(int(selection)):
				return []
			return [int(selection)]
		&"split":
			var split_numbers: Array[int] = _selection_as_numbers(selection)
			if not _is_valid_split(split_numbers):
				return []
			return split_numbers
		&"street":
			if not (selection is int):
				return []
			var street_start: int = int(selection)
			if street_start < 1 or street_start > 34 or posmod(street_start - 1, 3) != 0:
				return []
			return [street_start, street_start + 1, street_start + 2]
		&"trio":
			var trio_numbers: Array[int] = _selection_as_numbers(selection)
			if not _is_valid_trio(trio_numbers):
				return []
			return trio_numbers
		&"corner":
			if not (selection is int):
				return []
			var corner_start: int = int(selection)
			if corner_start < 1 or corner_start > 32 or posmod(corner_start - 1, 3) > 1:
				return []
			return [corner_start, corner_start + 1, corner_start + 3, corner_start + 4]
		&"first_four":
			return [0, 1, 2, 3]
		&"six_line":
			if not (selection is int):
				return []
			var line_start: int = int(selection)
			if line_start < 1 or line_start > 31 or posmod(line_start - 1, 3) != 0:
				return []
			return [
				line_start, line_start + 1, line_start + 2,
				line_start + 3, line_start + 4, line_start + 5,
			]
		&"dozen":
			if not (selection is int) or int(selection) < 1 or int(selection) > 3:
				return []
			var dozen_start: int = (int(selection) - 1) * 12 + 1
			return _range_numbers(dozen_start, 12)
		&"column":
			if not (selection is int) or int(selection) < 1 or int(selection) > 3:
				return []
			var column_numbers: Array[int] = []
			for row_index: int in range(12):
				column_numbers.append(int(selection) + row_index * 3)
			return column_numbers
		&"red":
			return RED_NUMBERS.duplicate()
		&"black":
			return BLACK_NUMBERS.duplicate()
		&"odd":
			return _step_numbers(1, 35, 2)
		&"even":
			return _step_numbers(2, 36, 2)
		&"low":
			return _range_numbers(1, 18)
		&"high":
			return _range_numbers(19, 18)
		_:
			return []


static func is_valid_bet(bet_type: StringName, selection: Variant = null) -> bool:
	if not BET_GROSS_MULTIPLIERS.has(bet_type):
		return false
	return not numbers_for_bet(bet_type, selection).is_empty()


## Stable canonical key used to validate that the authored board exposes every standard placement.
static func bet_placement_key(bet_type: StringName, selection: Variant = null) -> String:
	var selection_key: String = ""
	if selection is Array:
		var values: Array[int] = _selection_as_numbers(selection)
		values.sort()
		for number: int in values:
			if not selection_key.is_empty():
				selection_key += ","
			selection_key += str(number)
	elif selection is int:
		selection_key = str(int(selection))
	return "%s:%s" % [String(bet_type), selection_key]


static func expected_bet_placement_keys() -> Array[String]:
	var expected: Array[String] = []
	for pocket_number: int in range(POCKET_COUNT):
		expected.append(bet_placement_key(&"straight", pocket_number))
	for horizontal_row_index: int in range(12):
		var horizontal_row_start: int = 1 + horizontal_row_index * 3
		expected.append(bet_placement_key(&"split", [horizontal_row_start, horizontal_row_start + 1]))
		expected.append(bet_placement_key(&"split", [horizontal_row_start + 1, horizontal_row_start + 2]))
	for vertical_row_index: int in range(11):
		for split_column_index: int in range(3):
			var vertical_number: int = 1 + vertical_row_index * 3 + split_column_index
			expected.append(bet_placement_key(&"split", [vertical_number, vertical_number + 3]))
	for zero_number: int in [1, 2, 3]:
		expected.append(bet_placement_key(&"split", [0, zero_number]))
	for street_start: int in range(1, 35, 3):
		expected.append(bet_placement_key(&"street", street_start))
	expected.append(bet_placement_key(&"trio", [0, 1, 2]))
	expected.append(bet_placement_key(&"trio", [0, 2, 3]))
	for corner_row_index: int in range(11):
		for corner_column_index: int in range(2):
			var corner_start: int = 1 + corner_row_index * 3 + corner_column_index
			expected.append(bet_placement_key(&"corner", corner_start))
	expected.append(bet_placement_key(&"first_four"))
	for line_start: int in range(1, 32, 3):
		expected.append(bet_placement_key(&"six_line", line_start))
	for dozen_number: int in range(1, 4):
		expected.append(bet_placement_key(&"dozen", dozen_number))
		expected.append(bet_placement_key(&"column", dozen_number))
	for outside_type: StringName in [&"red", &"black", &"odd", &"even", &"low", &"high"]:
		expected.append(bet_placement_key(outside_type))
	return expected



## Physical board deliberately exposes only straight numbers, dozens and outside bets.
## The complete rules engine still supports the full standard European betting catalogue.
static func expected_table_bet_placement_keys() -> Array[String]:
	var expected: Array[String] = []
	for pocket_number: int in range(POCKET_COUNT):
		expected.append(bet_placement_key(&"straight", pocket_number))
	for dozen_number: int in range(1, 4):
		expected.append(bet_placement_key(&"dozen", dozen_number))
	for outside_type: StringName in [&"red", &"black", &"odd", &"even", &"low", &"high"]:
		expected.append(bet_placement_key(outside_type))
	return expected


## Maximum stake whose winning gross return fits in the signed 64-bit wallet.
static func maximum_safe_stake(bet_type: StringName) -> int:
	if not BET_GROSS_MULTIPLIERS.has(bet_type):
		return 0
	var multiplier: int = int(BET_GROSS_MULTIPLIERS[bet_type])
	# Both operands are ints, so GDScript performs exact integer division here.
	return MAX_INT64 / multiplier


## Gross return includes the original stake, matching CasinoWallet.settle_round().
## Returns -1 when a winning payout would overflow the wallet integer range.
static func calculate_gross_return(
	stake: int,
	bet_type: StringName,
	selection: Variant,
	winning_number: int
) -> int:
	if stake <= 0 or not is_valid_number(winning_number):
		return 0
	if not BET_GROSS_MULTIPLIERS.has(bet_type) or stake > maximum_safe_stake(bet_type):
		return -1
	var covered_numbers: Array[int] = numbers_for_bet(bet_type, selection)
	if covered_numbers.is_empty() or not covered_numbers.has(winning_number):
		return 0
	return stake * int(BET_GROSS_MULTIPLIERS[bet_type])


## Returns one gross-return entry for every locked wager. Reserved wagers are ignored.
## Any malformed locked wager invalidates the whole settlement to prevent partial payouts.
static func calculate_round_payouts(
	wagers: Array[Dictionary],
	winning_number: int
) -> Dictionary:
	if not is_valid_number(winning_number):
		return {}
	var payouts: Dictionary = {}
	for wager: Dictionary in wagers:
		if str(wager.get("status", "")) != "locked":
			continue
		var wager_id: String = str(wager.get("wager_id", ""))
		var stake: int = int(wager.get("stake", 0))
		var payload_value: Variant = wager.get("payload", {})
		if not (payload_value is Dictionary):
			return {}
		var payload: Dictionary = payload_value
		var bet_type: StringName = StringName(str(payload.get("bet_type", "")))
		var selection: Variant = payload.get("selection", null)
		if wager_id.is_empty() or payouts.has(wager_id) or stake <= 0 or not is_valid_bet(bet_type, selection):
			return {}
		var gross_return: int = calculate_gross_return(stake, bet_type, selection, winning_number)
		if gross_return < 0:
			return {}
		payouts[wager_id] = gross_return
	return payouts


static func _selection_as_numbers(selection: Variant) -> Array[int]:
	if not (selection is Array):
		return []
	var result: Array[int] = []
	for value: Variant in selection:
		if not (value is int):
			return []
		result.append(int(value))
	return result


static func _is_valid_split(numbers: Array[int]) -> bool:
	if numbers.size() != 2 or numbers[0] == numbers[1]:
		return false
	var first: int = numbers[0]
	var second: int = numbers[1]
	if not is_valid_number(first) or not is_valid_number(second):
		return false
	if first == 0 or second == 0:
		var other_number: int = second if first == 0 else first
		return other_number >= 1 and other_number <= 3
	var low: int = mini(first, second)
	var high: int = maxi(first, second)
	var horizontal: bool = high == low + 1 and posmod(low - 1, 3) != 2
	var vertical: bool = high == low + 3
	return horizontal or vertical


static func _is_valid_trio(numbers: Array[int]) -> bool:
	if numbers.size() != 3:
		return false
	var sorted_numbers: Array[int] = numbers.duplicate()
	sorted_numbers.sort()
	return sorted_numbers == [0, 1, 2] or sorted_numbers == [0, 2, 3]


static func _range_numbers(start: int, count: int) -> Array[int]:
	var result: Array[int] = []
	for offset: int in range(count):
		result.append(start + offset)
	return result


static func _step_numbers(start: int, end: int, step: int) -> Array[int]:
	var result: Array[int] = []
	for number: int in range(start, end + 1, step):
		result.append(number)
	return result
