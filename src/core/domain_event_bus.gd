class_name DomainEventBus
extends RefCounted

var _queue: Array = []
var _sequence: int = 0


func publish(type: String, payload: Dictionary = {}) -> Dictionary:
	_sequence += 1
	var event: Dictionary = {
		"sequence": _sequence,
		"type": type,
		"payload": payload.duplicate(true),
	}
	_queue.append(event)
	return event


func drain() -> Array:
	var events: Array = _queue.duplicate(true)
	_queue.clear()
	return events


func peek() -> Array:
	return _queue.duplicate(true)


func clear() -> void:
	_queue.clear()


func get_sequence() -> int:
	return _sequence


func load_sequence(value: int) -> void:
	_sequence = maxi(0, value)
	_queue.clear()

