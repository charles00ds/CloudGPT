extends RefCounted

const MERIDIAN := &"meridian"
const FORGE := &"forge"
const NAMES := {MERIDIAN: "Meridian Coalition", FORGE: "Forge Directorate"}
const COLORS := {MERIDIAN: Color("#58d7e4"), FORGE: Color("#e7a56c")}


static func opponent(faction: StringName) -> StringName:
	return MERIDIAN if faction == FORGE else FORGE
