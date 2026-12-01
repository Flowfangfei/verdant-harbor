class_name CommandHistory
extends RefCounted

const MAX_HISTORY := 64

var _undo_stack: Array = []
var _redo_stack: Array = []


func record(command: Dictionary, before_state: Dictionary, after_state: Dictionary) -> void:
	_undo_stack.append({
		"command": command.duplicate(true),
		"before": before_state.duplicate(true),
		"after": after_state.duplicate(true),
	})
	if _undo_stack.size() > MAX_HISTORY:
		_undo_stack.pop_front()
	_redo_stack.clear()


func undo() -> Dictionary:
	if _undo_stack.is_empty():
		return {"ok": false, "message": "没有可撤销的建设操作"}
	var entry: Dictionary = _undo_stack.pop_back()
	_redo_stack.append(entry)
	return {"ok": true, "state": entry["before"], "command": entry["command"]}


func redo() -> Dictionary:
	if _redo_stack.is_empty():
		return {"ok": false, "message": "没有可重做的建设操作"}
	var entry: Dictionary = _redo_stack.pop_back()
	_undo_stack.append(entry)
	return {"ok": true, "state": entry["after"], "command": entry["command"]}


func clear() -> void:
	_undo_stack.clear()
	_redo_stack.clear()


func summary() -> Dictionary:
	return {"undo_count": _undo_stack.size(), "redo_count": _redo_stack.size()}

