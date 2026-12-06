extends RefCounted
## Replays server positions slightly in the past, so movement stays smooth.

## The server stops sending while nothing changes. After a longer gap than this,
## the old position is held until just before the new one.
const MAX_GAP := 0.25
const HOLD_STEP := 0.13
const MAX_SAMPLES := 30

var _delay: float
var _samples: Array[Dictionary] = []
var _clock := 0.0


func _init(delay: float) -> void:
	_delay = delay


## `info` travels with the position, for example the facing at that moment.
func push(at: Vector2, info: Dictionary) -> void:
	if not _samples.is_empty() and _clock - float(_samples.back()["time"]) > MAX_GAP:
		var held: Dictionary = _samples.back().duplicate()
		held["time"] = _clock - HOLD_STEP
		_samples.append(held)
	_samples.append({"time": _clock, "at": at, "info": info})
	while _samples.size() > MAX_SAMPLES:
		_samples.pop_front()


## Jumps there without gliding.
func reset(at: Vector2, info: Dictionary) -> void:
	_samples.clear()
	push(at, info)


## Returns {"at": Vector2, "info": Dictionary}, or {} before the first sample.
func advance(delta: float) -> Dictionary:
	_clock += delta
	if _samples.is_empty():
		return {}
	var render_time := _clock - _delay
	while _samples.size() > 1 and float(_samples[1]["time"]) <= render_time:
		_samples.pop_front()
	var from := _samples[0]
	var at: Vector2 = from["at"]
	if _samples.size() > 1:
		var to := _samples[1]
		var span := maxf(0.001, float(to["time"]) - float(from["time"]))
		at = at.lerp(to["at"], clampf((render_time - float(from["time"])) / span, 0.0, 1.0))
	return {"at": at, "info": from["info"]}
