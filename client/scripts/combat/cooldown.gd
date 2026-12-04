extends RefCounted

var duration: float
var remaining := 0.0


func _init(seconds: float) -> void:
	duration = seconds


func tick(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)


## Starts the cooldown and returns true, or returns false if still cooling down.
func try_use() -> bool:
	if remaining > 0.0:
		return false
	remaining = duration
	return true


func delay(seconds: float) -> void:
	remaining = maxf(remaining, seconds)
