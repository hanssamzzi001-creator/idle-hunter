extends Node
## Autoload "Ads": rewarded-ad entry point.
## TODO(release): replace the stub with the AdMob plugin for Godot.
## The rest of the game only calls show_rewarded(), so the swap stays local.

signal rewarded_finished(success: bool)


func is_available() -> bool:
	return true


## Shows a rewarded ad and calls on_done(success) when it closes.
func show_rewarded(on_done: Callable) -> void:
	await get_tree().create_timer(0.3).timeout
	rewarded_finished.emit(true)
	on_done.call(true)
