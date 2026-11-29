extends RefCounted
## Advances only when the regular match model reports the objective's action.

const Command := preload("res://scripts/commands/match_command.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Structure := preload("res://scripts/construction/match_structure.gd")

signal changed(step: Step)
signal complete

enum Step { SELECT, MOVE, BUILD, HARVEST, TRAIN, COMBAT, COMPLETE }

const PLAYER := 1
const MOVE_MARK := Vector2i(-25, 1)
const BUILD_MARK := Vector2i(-31, 1)
const FLUX_MARK := Vector2i(-28, -5)
const TARGET_MARK := Vector2i(-20, 1)
const TARGET_ID := 9000
const LESSONS := [
	["Select a squad", "Click the highlighted rifle squad. Drag a box to select several units."],
	["Move your squad", "Right-click the Move marker or another open cell. Wait for the squad to move."],
	["Build a barracks", "Choose Barracks on the right, then place it on clear ground. The marker shows an open footprint."],
	["Harvest Flux", "Select the harvester near the refinery and right-click the marked Flux deposit. Wait for a delivery."],
	["Train a squad", "Open the Train tab and choose Rifle squad. Wait for it to leave the barracks."],
	["Defeat the patrol", "Select your rifle squads and use Attack-move, then click the patrol marker. You can also right-click the revealed patrol."],
]

var step := Step.SELECT
var _moving_units: Array[int] = []


func selected(units: Array[int]) -> void:
	if step == Step.SELECT and not units.is_empty():
		_advance()


func command_resolved(command: Command, accepted: bool) -> void:
	if step == Step.MOVE and accepted and command.player_id == PLAYER and command.kind == Command.Kind.MOVE:
		_moving_units.assign(command.units)


func unit_stepped(id: int) -> void:
	if step == Step.MOVE and id in _moving_units:
		_advance()


func structure_completed(structure: Structure) -> void:
	if step == Step.BUILD and structure.player_id == PLAYER and structure.kind == &"barracks":
		_advance()


func cargo_delivered(owner: int) -> void:
	if step == Step.HARVEST and owner == PLAYER:
		_advance()


func unit_added(unit: Unit) -> void:
	if step == Step.TRAIN and unit.player_id == PLAYER and unit.kind == &"rifle":
		_advance()


func unit_destroyed(unit: Unit) -> void:
	if step == Step.COMBAT and unit.id == TARGET_ID:
		_advance()
		complete.emit()


func _advance() -> void:
	step = (int(step) + 1) as Step
	changed.emit(step)
