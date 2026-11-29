extends SceneTree
func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	for pair in [["title", "res://scenes/title.tscn"], ["routes", "res://scenes/route_select.tscn"], ["options", "res://scenes/options.tscn"]]:
		var sc = (load(pair[1]) as PackedScene).instantiate()
		root.add_child(sc)
		for i in 4:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, pair[0]])
		sc.queue_free()
		await process_frame
	quit()
