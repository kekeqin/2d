extends RefCounted


const CLOSED_ROOM := "closed_room"
const TRACES := "traces"
const ANOMALY := "anomaly"

var collected := {
	"closed_room": false,
	"traces": false,
	"anomaly": false
}


func collect(evidence_id: String) -> void:
	if collected.has(evidence_id):
		collected[evidence_id] = true


func has(evidence_id: String) -> bool:
	return bool(collected.get(evidence_id, false))


func has_cell_evidence() -> bool:
	return has(CLOSED_ROOM) and has(TRACES)
