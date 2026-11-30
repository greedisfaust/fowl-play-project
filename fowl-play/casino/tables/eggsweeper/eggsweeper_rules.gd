## Deterministic shared-board rules for Eggsweeper.
class_name EggsweeperRules
extends RefCounted

const GRID_COLUMNS: int = 6
const GRID_ROWS: int = 5
const TILE_COUNT: int = GRID_COLUMNS * GRID_ROWS
const GOLDEN_EGG_COUNT: int = 12
const BOMB_COUNT: int = TILE_COUNT - GOLDEN_EGG_COUNT
const HOUSE_RETURN: float = 0.96
const MAX_GROSS_MULTIPLIER: float = 500.0

## Returns a 30-entry bool array. true means golden egg; false means bomb.
static func generate_board(rng: RandomNumberGenerator) -> Array[bool]:
	if rng == null:
		return []
	var indices: Array[int] = []
	for index: int in range(TILE_COUNT):
		indices.append(index)
	for index: int in range(TILE_COUNT - 1, 0, -1):
		var swap_index: int = rng.randi_range(0, index)
		var temporary: int = indices[index]
		indices[index] = indices[swap_index]
		indices[swap_index] = temporary
	var board: Array[bool] = []
	board.resize(TILE_COUNT)
	board.fill(false)
	for index: int in range(GOLDEN_EGG_COUNT):
		board[indices[index]] = true
	return board

## Survival probability after k successful picks without replacement.
static func survival_probability(golden_eggs_found: int) -> float:
	if golden_eggs_found < 0 or golden_eggs_found > GOLDEN_EGG_COUNT:
		return 0.0
	var probability: float = 1.0
	for index: int in range(golden_eggs_found):
		probability *= float(GOLDEN_EGG_COUNT - index) / float(TILE_COUNT - index)
	return probability

## Gross return includes the original stake. The configurable return factor
## applies a 4% house edge; a ceiling protects the shared wallet from outlier payouts.
static func multiplier_for_eggs(golden_eggs_found: int) -> float:
	if golden_eggs_found <= 0 or golden_eggs_found > GOLDEN_EGG_COUNT:
		return 0.0
	var probability: float = survival_probability(golden_eggs_found)
	if probability <= 0.0:
		return 0.0
	return minf(MAX_GROSS_MULTIPLIER, floorf((HOUSE_RETURN / probability) * 100.0) / 100.0)

static func calculate_gross_return(stake: int, golden_eggs_found: int) -> int:
	if stake <= 0:
		return 0
	return int(floor(float(stake) * multiplier_for_eggs(golden_eggs_found)))

static func is_valid_tile(index: int) -> bool:
	return index >= 0 and index < TILE_COUNT
