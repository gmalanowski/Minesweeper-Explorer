extends RefCounted
class_name Scoring
## Reference scoring constants (not wired into gameplay yet). Intended for future balance passes.


static func points_reveal_empty_adjacent_zero() -> int:
	## Prototype scoring rule: safe reveal (no adjacent mines) — 5 pts.
	return 5


static func points_reveal_numbered_cell() -> int:
	## Prototype scoring rule: reveal a numbered cell — 10 pts.
	return 10


static func points_correct_flag_on_mine() -> int:
	## Prototype scoring rule: correct flag on a mine — 10 pts.
	return 10


static func points_board_cleared() -> int:
	## Prototype scoring rule: board cleared — 50 pts.
	return 50


static func points_building_flawless() -> int:
	## Prototype scoring rule: flawless building clear — 100 pts.
	return 100


static func speed_bonus_for_board(elapsed_sec: float) -> int:
	## Prototype scoring rule: small time bonus (bounded).
	if elapsed_sec <= 0.0:
		return 0
	var bonus: int = int(clampf(120.0 - elapsed_sec, 0.0, 60.0))
	return bonus


static func streak_bonus_no_life_lost_buildings_cleared(count: int) -> int:
	## Prototype scoring rule: streak bonus stub (multiple buildings without losing a life).
	if count <= 1:
		return 0
	return (count - 1) * 15
