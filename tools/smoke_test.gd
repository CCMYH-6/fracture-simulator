extends SceneTree
## Headless/xvfb smoke test: load game, auto-start a run, simulate, screenshot, report.
func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var game = scene.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game._start_run()
	print("SMOKE started scene=", game.scene_idx, " parts=", game.parts.size())
	for i in range(60 * 14):
		await physics_frame
		if i == 60 * 6:
			var img := root.get_texture().get_image()
			img.save_png("res://build/smoke_mid.png")
			print("SMOKE mid speed_kmh=", game.max_speed_kmh, " integrity=", game._integrity())
	var img2 := root.get_texture().get_image()
	img2.save_png("res://build/smoke_end.png")
	print("SMOKE end state=", game.state, " max_speed_kmh=", game.max_speed_kmh,
		" integrity=", game._integrity(), " score=", game.score)
	var hurt := 0
	for r in game.REGIONS:
		hurt += int(game.region_hurt[r])
	print("SMOKE bones_hurt=", hurt, " of 206")
	quit(0)
