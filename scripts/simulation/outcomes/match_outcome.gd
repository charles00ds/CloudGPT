extends RefCounted
## Resolve both sides of this skirmish once, after a full tick of combat.

enum State { ACTIVE, VICTORY, DEFEAT, DRAW }

const OBJECTIVES: Array[StringName] = [&"command_center", &"barracks", &"factory"]


static func evaluate(structures: Dictionary, player_id: int, opponent_id: int) -> State:
	var player_alive := false
	var opponent_alive := false
	for structure in structures.values():
		if structure.ready and structure.kind in OBJECTIVES:
			player_alive = player_alive or structure.player_id == player_id
			opponent_alive = opponent_alive or structure.player_id == opponent_id
	if not player_alive and not opponent_alive:
		return State.DRAW
	if not player_alive:
		return State.DEFEAT
	if not opponent_alive:
		return State.VICTORY
	return State.ACTIVE
