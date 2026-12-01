class_name FixedSimulationClock
extends RefCounted

var seconds_per_tick: float = 1.25
var accumulator: float = 0.0
var tick_index: int = 0


func _init(tick_seconds: float = 1.25) -> void:
	seconds_per_tick = maxf(0.01, tick_seconds)


func advance(delta: float, speed: int) -> int:
	if speed <= 0:
		return 0
	accumulator += delta * float(speed)
	var ticks: int = int(floor(accumulator / seconds_per_tick))
	if ticks > 0:
		accumulator -= float(ticks) * seconds_per_tick
		tick_index += ticks
	return ticks


func reset(new_tick_index: int = 0) -> void:
	accumulator = 0.0
	tick_index = new_tick_index


func to_data() -> Dictionary:
	return {"seconds_per_tick": seconds_per_tick, "tick_index": tick_index}


func load_data(data: Dictionary) -> void:
	seconds_per_tick = maxf(0.01, float(data.get("seconds_per_tick", 1.25)))
	tick_index = int(data.get("tick_index", 0))
	accumulator = 0.0

