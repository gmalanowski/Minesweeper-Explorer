extends RefCounted
class_name DifficultyPresets
## Difficulty tiers (board size, mines, hints) aligned with the design document table.

enum BoardTier { EASY, MEDIUM, HARD, EXPERT }


static func tier_for_building_index(building_index: int) -> BoardTier:
	## Hub buildings 0..3 map to Easy / Medium / Hard / Expert.
	match clampi(building_index, 0, 3):
		0:
			return BoardTier.EASY
		1:
			return BoardTier.MEDIUM
		2:
			return BoardTier.HARD
		_:
			return BoardTier.EXPERT


static func get_preset(t: BoardTier) -> Dictionary:
	match t:
		BoardTier.EASY:
			return {"id": "Easy", "w": 8, "h": 8, "mines": 10, "hints": 3}
		BoardTier.MEDIUM:
			return {"id": "Medium", "w": 12, "h": 12, "mines": 20, "hints": 2}
		BoardTier.HARD:
			return {"id": "Hard", "w": 16, "h": 16, "mines": 40, "hints": 1}
		BoardTier.EXPERT:
			return {"id": "Expert", "w": 20, "h": 20, "mines": 60, "hints": 0}
		_:
			return {"id": "Easy", "w": 8, "h": 8, "mines": 10, "hints": 3}
