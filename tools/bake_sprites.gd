extends SceneTree
## Gera sprites 2D a partir dos modelos 3D de _assets_src (pacote Alstra Infinite).
## Uso: godot --path . --resolution 200x200 -s tools/bake_sprites.gd -- <world|player> <pasta_saida_absoluta>
## world : cada barco/caiaque em 16 direções (frame 0 = proa virada para a câmera, aumenta para a direita)
## player: caiaque visto de trás, com remo, em 5 giros x 5 poses de remada
const WORLD_MODELS := ["KayakV1", "KayakV2", "JetskiV1", "Fisher_Boat", "Scout_Boat", "Speed_Boat", "Wood_BoatV1", "Wood_BoatV2"]
const ANGLES := 16
const OUTLINE := Color(0.08, 0.10, 0.20, 1.0)

var vp: SubViewport
var cam: Camera3D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0]
	var out_dir: String = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	if mode == "world":
		await _bake_world(out_dir)
	else:
		await _bake_player(out_dir)
	quit()

func _setup(cell: int, ortho: float, pitch: float, ycen: float) -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(cell, cell)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	vp.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ortho
	cam.near = 0.1
	cam.far = 100.0
	vp.add_child(cam)
	var target := Vector3(0, ycen, 0)
	cam.look_at_from_position(target + Vector3(0, sin(pitch), cos(pitch)) * 30.0, target)

func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	_clean(img).save_png(path)

## Remove bordas suaves (alpha binário) e adiciona contorno escuro de 1 px.
func _clean(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			c.a = 1.0 if c.a > 0.5 else 0.0
			img.set_pixel(x, y, c)
	var out := img.duplicate() as Image
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and img.get_pixel(q.x, q.y).a > 0.0:
					out.set_pixel(x, y, OUTLINE)
					break
	return out

func _bake_world(out_dir: String) -> void:
	const CELL := 64
	const ORTHO := 9.14
	_setup(CELL, ORTHO, deg_to_rad(12.0), 1.5)
	for name in WORLD_MODELS:
		var scene: PackedScene = load("res://_assets_src/%s.fbx" % name)
		var pivot := Node3D.new()
		vp.add_child(pivot)
		var model: Node3D = scene.instantiate()
		pivot.add_child(model)
		await process_frame
		var aabb := _aabb(model)
		# centraliza em x/z e coloca a linha d'água um pouco acima do fundo do casco
		model.position = Vector3(-(aabb.position.x + aabb.size.x * 0.5), -(aabb.position.y + 0.15 * aabb.size.y), -(aabb.position.z + aabb.size.z * 0.5))
		for a in ANGLES:
			pivot.rotation.y = TAU * a / ANGLES
			await _capture("%s/%s_%02d.png" % [out_dir, name, a])
		print(name, " ok")
		pivot.queue_free()

func _bake_player(out_dir: String) -> void:
	const CELL := 96
	const ORTHO := 6.1
	_setup(CELL, ORTHO, deg_to_rad(30.0), 0.8)
	var pivot := Node3D.new()
	vp.add_child(pivot)
	var kayak: Node3D = (load("res://_assets_src/KayakV1.fbx") as PackedScene).instantiate()
	pivot.add_child(kayak)
	var paddle_pivot := Node3D.new()
	pivot.add_child(paddle_pivot)
	var paddle: Node3D = (load("res://_assets_src/Paddle.fbx") as PackedScene).instantiate()
	paddle_pivot.add_child(paddle)
	await process_frame
	var kb := _aabb(kayak)
	kayak.position = Vector3(-(kb.position.x + kb.size.x * 0.5), -(kb.position.y + 0.15 * kb.size.y), -(kb.position.z + kb.size.z * 0.5))
	var pb := _aabb(paddle)
	paddle.position = -(pb.position + pb.size * 0.5)
	paddle.rotation.y = PI * 0.5      # remo atravessado (eixo longo no eixo x)
	paddle_pivot.position = Vector3(0, kb.size.y * 0.85 - 0.15 * kb.size.y + 0.2, 0.0)
	for yi in 5:
		pivot.rotation.y = PI + deg_to_rad((yi - 2) * 10.0)    # visto de trás (popa)
		for pi in 5:
			paddle_pivot.rotation.z = deg_to_rad((pi - 2) * 14.0)
			await _capture("%s/Player_y%d_p%d.png" % [out_dir, yi, pi])
	print("player ok")

func _aabb(n: Node) -> AABB:
	var result := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		if first:
			result = b
			first = false
		else:
			result = result.merge(b)
	return result
