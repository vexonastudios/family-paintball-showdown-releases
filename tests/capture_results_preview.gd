extends SceneTree
## Visual QA helper for the professional match-end presentation.


func _initialize() -> void:
	call_deferred(&"_capture")


func _capture() -> void:
	var packed_hud := load("res://scenes/ui/network_hud.tscn") as PackedScene
	if packed_hud == null:
		quit(1)
		return
	var hud := packed_hud.instantiate() as NetworkHUD
	root.add_child(hud)
	await process_frame
	var local_id := 1
	hud.update_roster(
		{local_id: {"name": "Dad", "team": "Red", "ready": true}},
		{local_id: {"tags": 8, "hits": 11, "shots": 24, "times_tagged": 3, "score": 8}},
		{"server_name": "Friday Color Control", "max_players": 10, "match_settings": {"mode": "color_control"}}
	)
	hud.show_match_results({
		"title": "Match Over",
		"winner": "Red Team wins the match!",
		"final_scores": {"Red Team": 120, "Blue Team": 104},
		"awards": {
			"most_accurate": "Dad\n46% accuracy",
			"most_tags": "Riley\n11 tags",
			"best_teamwork": "Red Team\nEvery player contributed",
		},
	}, true)
	for frame in 8:
		await process_frame
	var image := root.get_texture().get_image()
	var output_path := OS.get_user_data_dir().path_join("results-preview.png")
	var result := image.save_png(output_path)
	print("Results preview saved to: ", output_path)
	quit(0 if result == OK else 1)
