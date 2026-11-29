extends SceneTree
## Tira capturas de teste da fase. Uso: godot --path . -s tools/screenshot.gd -- <pasta>
func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node2D = (load("res://scenes/main3d.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var k = main.kayak
	# coloca um de cada obstáculo à frente, em posições conhecidas
	var kinds := [[0, -70.0, 18.0, Vector2(0, 2)], [0, -85.0, -28.0, Vector2(2, 0)], [1, -90.0, -60.0, Vector2(0, 8)], [2, -140.0, 20.0, Vector2(-14, 0)], [3, -110.0, -20.0, Vector2(20, -30)], [1, -200.0, 50.0, Vector2(0, 10)], [2, -170.0, -50.0, Vector2(0, 30)]]
	var kf: Vector2 = Vector2(sin(k.heading), -cos(k.heading))
	var kr: Vector2 = Vector2(cos(k.heading), sin(k.heading))
	main.birds[0].pos = k.position + kf * 180.0 - kr * 45.0
	main.birds[0].alt = 62.0
	main.birds[0].vel = Vector2(24.0, 0.0)
	main.birds[0].kind = 0
	main.birds[1].pos = k.position + kf * 240.0 + kr * 55.0
	main.birds[1].alt = 78.0
	main.birds[1].vel = Vector2(-22.0, 0.0)
	main.birds[1].kind = 2
	var i := 0
	for kd in kinds:
		var o = main._make(kd[0], 100.0)
		o.pos = k.position + kf * (-kd[1]) + kr * kd[2]
		o.vel = kr * kd[3].x - kf * kd[3].y
		main.obstacles[i] = o
		i += 1
	k.speed = 55.0
	for t in 30:
		await process_frame
	main._on_stroke(-1)
	k.paddle_anim = -1.0
	for t in 8:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out + "/shot1.png")
	main.capsize_total = 5.0
	main.capsize_time = 3.5
	for t in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out + "/shot_capsize.png")
	quit()
