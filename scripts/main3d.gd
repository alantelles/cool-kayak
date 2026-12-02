extends Node2D
## Viagem de uma praia a outra, em pseudo-3D (Mode 7).
## Mundo 2D: kayak.position; heading 0 = norte (-Y). Praia de partida ao sul, destino ao norte.
const W := 256.0
const H := 224.0
const HORIZON := 84.0
const CAM_H := 22.0
const FOCAL := 100.0
const CAM_BACK := 22.0

const METERS_PER_UNIT := 0.1          # 1 unidade do jogo = 7,5 cm... ver HUD: 80 u/s ≈ 6 m/s
const WORLD_W := 68000.0                # largura total do mapa da baía (6,8 km)
const WORLD_H := 46000.0                # altura total do mapa da baía (4,6 km)
const WORLD_MARGIN := 120.0             # margem antes do mar bravo nas bordas do mundo

const CAPSIZE_DURATION := 5.0           # tempo para o caiaque se ajeitar após virar (barco)
const JETSKI_CAPSIZE_DURATION := 3.0    # idem, para jet-ski
const SPAWN_MIN := 350.0
const SPAWN_MAX := 650.0
const DESPAWN := 750.0

enum Kind { SWIMMER, KAYAK, BOAT, JETSKI, UMBRELLA, ROCK, SIGN, CHRIST, TANKER, MARINE, MANSION, SEAWEED, FISH_KAYAK }

# Sprites gerados por tools/bake_sprites.gd (modelos Alstra Infinite)
const SPRITE_ANGLES := 16
const SWIMMER_ANGLES := 8
const PADDLER_CELL := 32.0
const SPRITE_CELL := 64.0
const SPRITE_ANCHOR_Y := 42.3 / 64.0   # onde fica a linha d'água dentro da célula
const UNITS_PER_PIXEL := 0.55          # tamanho no mundo de cada pixel do sprite
const PLAYER_CELL := 96.0
const PLAYER_ANCHOR_Y := 58.9 / 96.0
const SPRITES := {
	Kind.SWIMMER: ["Swimmer_0", "Swimmer_1", "Swimmer_2", "Swimmer_3"],
	Kind.KAYAK: ["KayakV1", "KayakV2", "Wood_BoatV1", "Wood_BoatV2"],
	Kind.BOAT: ["Speed_Boat", "Fisher_Boat", "Scout_Boat"],
	Kind.JETSKI: ["JetskiV1"],
}


@onready var kayak: Node2D = $Kayak
@onready var hud: Label = $HUD/Label

var tex := {}          # nome -> Texture2D (sprites)
var map_tex: Texture2D
var land_tex: Texture2D
var land_img: Image
var sea_layer: CanvasLayer
var sea_mat: ShaderMaterial
var obstacles: Array[Dictionary] = []
var wakes: Array[Dictionary] = []
var birds: Array[Dictionary] = []
var splashes: Array[Dictionary] = []
var _player_wake_t := 0.0
var elapsed := 0.0
var bumps := 0
var msg := ""
var msg_time := 0.0
var shake := 0.0
var arrived := false
var arrived_time := 0.0
var trip_time := 0.0          # cronômetro da viagem (para ao chegar)
var capsize_time := 0.0
var capsize_total := CAPSIZE_DURATION   # duração da virada atual (para a animação)
var cam_pos := Vector2.ZERO
var cam_heading := 0.0
var start_pos := Vector2.ZERO
var goal_pos := Vector2.ZERO
var goal_dir := Vector2.UP
var route_name := ""
var world_w := WORLD_W
var world_h := WORLD_H
var meters_per_unit := METERS_PER_UNIT
var cam_fwd := Vector2.UP
var cam_right := Vector2.RIGHT
var _cooldown := 0.0
var train := {active = false, pos = Vector2.ZERO, dir = Vector2.RIGHT, timer = 3.5, speed = 135.0, cars = 4, life = 0.0}

static func _hash(n: float) -> float:
	return fposmod(sin(n * 127.1) * 43758.5453, 1.0)

func _ready() -> void:
	MusicPlayer.play_ride()
	var route := GameData.current_route()
	route_name = route.name
	var wscale := 0.5 if GameData.fast_distance else 1.0
	world_w = WORLD_W * wscale
	world_h = WORLD_H * wscale
	meters_per_unit = METERS_PER_UNIT / wscale
	var world_sz := Vector2(world_w, world_h)
	start_pos = route.from * world_sz
	goal_pos = route.to * world_sz
	goal_dir = (goal_pos - start_pos).normalized()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # pixel art nítido
	_load_sprites()
	start_pos = _push_to_water(start_pos, 0.28)
	goal_pos = _push_to_water(goal_pos, 0.28)
	goal_dir = (goal_pos - start_pos).normalized()
	kayak.show_shape = false
	hud.add_theme_font_size_override("font_size", 8)
	hud.add_theme_constant_override("outline_size", 3)
	hud.add_theme_color_override("font_outline_color", Color(0, 0.1, 0.2, 0.9))
	kayak.limit_heading = false
	kayak.position = start_pos
	kayak.heading = atan2(goal_dir.x, -goal_dir.y)
	cam_heading = kayak.heading
	randomize()
	_build_sea()
	$Input.stroke.connect(_on_stroke)
	for i in 22:
		obstacles.append(_make(-1, randf_range(130.0, SPAWN_MAX)))
	# Banhistas, guarda-sóis e placas de nome em cada ponto de partida/chegada
	var beaches := [
		{uv = Vector2(0.060, 0.135), name = "Muriqui", sw = 36, um = 20},
		{uv = Vector2(0.725, 0.155), name = "Itacuruçá", sw = 36, um = 20},
		{uv = Vector2(0.830, 0.305), name = "Ponta Leste", sw = 10, um = 6},
		{uv = Vector2(0.665, 0.465), name = "Ilha Jardim", sw = 22, um = 14},
		{uv = Vector2(0.835, 0.635), name = "Praia Grande", sw = 22, um = 14},
		{uv = Vector2(0.545, 0.615), name = "Sul da Ilha", sw = 6, um = 4},
	]
	var dest_uv: Vector2 = route.to
	for b in beaches:
		var center: Vector2 = b.uv * world_sz
		var is_dest: bool = b.uv.distance_to(dest_uv) < 0.02
		var sign_pos := goal_pos if is_dest else _find_shore_spot(center, 180.0, 0.48, 0.72, true)
		var so := _blank(Kind.SIGN, sign_pos)
		so.radius = 0.0
		so.keep = true
		so.label = b.name
		so.is_dest = is_dest
		obstacles.append(so)
		for i in b.sw:
			var pos := _find_shore_spot(center, 1050.0, 0.16, 0.47, false)
			var o := _blank(Kind.SWIMMER, pos)
			o.vel = Vector2.from_angle(randf() * TAU) * randf_range(1.0, 4.0)
			o.keep = true
			o.home = center
			obstacles.append(o)
		for i in b.um:
			var pos := _find_shore_spot(center, 1050.0, 0.54, 0.85, true)
			var o := _blank(Kind.UMBRELLA, pos)
			o.radius = 0.0
			o.keep = true
			o.home = center
			obstacles.append(o)
	# Pedras espalhadas pela baía
	var christ_pos := Vector2(0.35, 0.23) * world_sz
	var tanker_pos := Vector2(0.17, 0.57) * world_sz
	var mansion_pos := Vector2(0.282, 0.852) * world_sz
	for i in 45:
		var rpos := Vector2(randf_range(600.0, world_w - 600.0), randf_range(600.0, world_h - 600.0))
		if _land_at(rpos) > 0.42 or rpos.distance_to(start_pos) < 300.0 or rpos.distance_to(goal_pos) < 400.0:
			continue
		if rpos.distance_to(christ_pos) < 120.0 or rpos.distance_to(tanker_pos) < 220.0:
			continue
		var o := _blank(Kind.ROCK, rpos)
		o.radius = randf_range(10.0, 18.0)
		o.keep = true
		obstacles.append(o)
	# Caiaques parados pescando espalhados pela baía
	for i in 40:
		var fpos := Vector2(randf_range(600.0, world_w - 600.0), randf_range(600.0, world_h - 600.0))
		if _land_at(fpos) > 0.40 or fpos.distance_to(start_pos) < 260.0 or fpos.distance_to(goal_pos) < 350.0:
			continue
		if fpos.distance_to(christ_pos) < 120.0 or fpos.distance_to(tanker_pos) < 220.0:
			continue
		var fo := _blank(Kind.FISH_KAYAK, fpos)
		fo.radius = 8.0
		fo.keep = true
		obstacles.append(fo)
	# Easter eggs (não aparecem no minimapa)
	_spawn_easter_eggs(world_sz, christ_pos, tanker_pos, mansion_pos)
	for i in 8:
		birds.append(_make_bird(randf_range(160.0, 580.0)))

func _spawn_easter_eggs(world_sz: Vector2, christ_pos: Vector2, tanker_pos: Vector2, mansion_pos: Vector2) -> void:
	# 1. Cristo Redentor sobre rocha na água
	var cr := _blank(Kind.CHRIST, _push_to_water(christ_pos, 0.30))
	cr.radius = 34.0
	cr.keep = true
	obstacles.append(cr)

	# 2. Navio petroleiro/cargueiro grande ancorado
	var tk := _blank(Kind.TANKER, _push_to_water(tanker_pos, 0.25))
	tk.radius = 28.0
	tk.keep = true
	tk.angle = -0.35
	obstacles.append(tk)

	# 3. Animais marinhos nadando na região sul-sudeste (área 3)
	for i in 20:
		var mt := i % 10
		var m_uv := Vector2(randf_range(0.57, 0.67), randf_range(0.70, 0.92))
		var m_pos := _push_to_water(m_uv * world_sz, 0.25)
		var ma := _blank(Kind.MARINE, m_pos)
		ma.keep = true
		ma.home = m_pos
		ma.animal = mt
		var spd := 20.0 if mt in [3, 5, 7] else 12.0
		ma.vel = Vector2.from_angle(randf() * TAU) * randf_range(spd * 0.7, spd * 1.25)
		ma.radius = 10.0 if mt in [3, 5, 7, 9] else 8.0
		obstacles.append(ma)

	# 4. Mansão na ilha secreta (com palmeiras ao redor)
	var mn := _blank(Kind.MANSION, mansion_pos)
	mn.radius = 0.0
	mn.keep = true
	mn.palms = [
		Vector2(-115.0, -35.0), Vector2(-90.0, 55.0), Vector2(115.0, -25.0),
		Vector2(95.0, 60.0), Vector2(-45.0, 95.0), Vector2(50.0, 90.0),
		Vector2(145.0, 25.0), Vector2(-140.0, 20.0),
	]
	obstacles.append(mn)

func _load_sprites() -> void:
	for kind in SPRITES:
		var angles := SWIMMER_ANGLES if kind == Kind.SWIMMER else SPRITE_ANGLES
		for name in SPRITES[kind]:
			for a in angles:
				var key := "%s_%02d" % [name, a]
				tex[key] = load("res://sprites/%s.png" % key)
	for yi in 5:
		for pi in 5:
			var key := "Player_y%d_p%d" % [yi, pi]
			tex[key] = load("res://sprites/%s.png" % key)
	for i in 3:
		var key := "Paddler_%d" % i
		tex[key] = load("res://sprites/%s.png" % key)
	for r in 4:
		for a in SWIMMER_ANGLES:
			var key := "Rider_%d_%02d" % [r, a]
			tex[key] = load("res://sprites/%s.png" % key)
	for b in 4:
		for f in 4:
			var key := "Bird_%d_%d" % [b, f]
			tex[key] = load("res://sprites/%s.png" % key)
	tex["Cristo_Redentor"] = load("res://sprites/Cristo_Redentor.png")
	for m in 10:
		for f in 2:
			var key := "Marine_%d_%d" % [m, f]
			tex[key] = load("res://sprites/%s.png" % key)
	for sw in 3:
		var key := "Seaweed_%d" % sw
		tex[key] = load("res://sprites/%s.png" % key)
	tex["Fishing_Rod"] = load("res://sprites/Fishing_Rod.png")
	map_tex = load("res://sprites/bay_map.png")
	land_tex = load("res://sprites/bay_land.png")
	land_img = land_tex.get_image()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://scenes/route_select.tscn")

func _on_stroke(side: int) -> void:
	if arrived and elapsed - arrived_time > 1.5:
		get_tree().reload_current_scene()
		return
	if not arrived and capsize_time <= 0.0 and kayak.stun <= 0.0:
		var fwd := Vector2(sin(kayak.heading), -cos(kayak.heading))
		var right := Vector2(cos(kayak.heading), sin(kayak.heading))
		var blade: Vector2 = kayak.position + right * (side * 4.5) + fwd * 0.5
		splashes.append({pos = blade, vel = -fwd * 10.0 + right * (side * 3.0), life = 0.5, max_life = 0.5, radius = 1.6})

func _build_sea() -> void:
	sea_layer = CanvasLayer.new()
	sea_layer.layer = -1
	add_child(sea_layer)
	var rect := ColorRect.new()
	rect.size = Vector2(W, H)
	sea_mat = ShaderMaterial.new()
	sea_mat.shader = load("res://shaders/sea.gdshader")
	sea_mat.set_shader_parameter("world_size", Vector2(world_w, world_h))
	sea_mat.set_shader_parameter("land_map", land_tex)
	rect.material = sea_mat
	sea_layer.add_child(rect)

func _make_bird(dist: float) -> Dictionary:
	var pos := kayak.position + Vector2.from_angle(randf() * TAU) * dist
	var vel := Vector2.from_angle(randf() * TAU) * randf_range(18.0, 34.0)
	return {pos = pos, vel = vel, alt = randf_range(48.0, 105.0), kind = randi() % 4, phase = randf() * TAU}

func _blank(kind: int, pos: Vector2) -> Dictionary:
	var sp_kind := Kind.KAYAK if kind == Kind.FISH_KAYAK else kind
	var sp: String = SPRITES[sp_kind].pick_random() if SPRITES.has(sp_kind) else ""
	var rd := "Rider_%d" % (randi() % 4) if (kind == Kind.KAYAK or kind == Kind.FISH_KAYAK or kind == Kind.JETSKI) else ""
	return {pos = pos, vel = Vector2.ZERO, kind = kind, radius = 6.0, wake = 0.0, wake_t = randf() * 0.1, phase = randf() * TAU, keep = false, sprite = sp, rider = rd, facing = randi() % 16}

func _pick_kind_for(pos: Vector2) -> int:
	var lv := _land_at(pos)
	var r := randf()
	if lv > 0.12:
		# Perto da costa: mais algas, caiaques e raros barcos/jet-skis
		if r < 0.34: return Kind.SEAWEED
		elif r < 0.78: return Kind.KAYAK
		elif r < 0.86: return Kind.FISH_KAYAK
		elif r < 0.94: return Kind.JETSKI
		else: return Kind.BOAT
	else:
		# Mar aberto (longe da costa): mais barcos e jet-skis, poucas algas, alguns caiaques pescando
		if r < 0.06: return Kind.SEAWEED
		elif r < 0.14: return Kind.FISH_KAYAK
		elif r < 0.48: return Kind.BOAT
		elif r < 0.84: return Kind.JETSKI
		else: return Kind.KAYAK

func _make(kind: int, dist: float) -> Dictionary:
	var pos := kayak.position + Vector2.from_angle(randf() * TAU) * dist
	pos.x = clampf(pos.x, WORLD_MARGIN + 40.0, world_w - WORLD_MARGIN - 40.0)
	pos.y = clampf(pos.y, WORLD_MARGIN + 40.0, world_h - WORLD_MARGIN - 40.0)
	if _land_at(pos) > 0.44:
		pos = _push_to_water(pos)
	if kind < 0:
		kind = _pick_kind_for(pos)
	var o := _blank(kind, pos)
	var to_player := (kayak.position - pos).normalized().rotated(randf_range(-0.7, 0.7))
	match kind:
		Kind.SWIMMER:
			o.vel = Vector2.from_angle(randf() * TAU) * randf_range(1.0, 4.0)
		Kind.KAYAK:
			o.radius = 8.0
			o.vel = Vector2.from_angle(randf() * TAU) * randf_range(10.0, 22.0)
		Kind.FISH_KAYAK:
			o.radius = 8.0
			o.vel = Vector2.ZERO
		Kind.SEAWEED:
			o.radius = 9.0
			o.vel = Vector2.ZERO
			o.variant = randi() % 3
			o.tangle_cd = 0.0
		Kind.BOAT:
			o.radius = 14.0
			o.wake = 55.0
			o.vel = to_player * randf_range(28.0, 45.0)
		Kind.JETSKI:
			o.radius = 9.0
			o.wake = 40.0
			o.vel = to_player * randf_range(75.0, 105.0)
	if SPRITES.has(kind):
		o.sprite = SPRITES[kind].pick_random()
	return o

func _physics_process(dt: float) -> void:
	elapsed += dt
	if not arrived:
		trip_time += dt
	if capsize_time > 0.0:
		capsize_time -= dt
		kayak.stun = maxf(kayak.stun, capsize_time)
		kayak.speed = 0.0
		kayak.turn_vel = 0.0
	_cooldown -= dt
	msg_time -= dt
	shake = maxf(shake - dt * 2.0, 0.0)
	var kp: Vector2 = kayak.position
	# Limites do mundo inteiro: se passar da borda do mapa, mar bravo vira o caiaque
	var out_x := kp.x < WORLD_MARGIN or kp.x > world_w - WORLD_MARGIN
	var out_y := kp.y < WORLD_MARGIN or kp.y > world_h - WORLD_MARGIN
	if not arrived and (out_x or out_y):
		kayak.position.x = clampf(kp.x, WORLD_MARGIN + 24.0, world_w - WORLD_MARGIN - 24.0)
		kayak.position.y = clampf(kp.y, WORLD_MARGIN + 24.0, world_h - WORLD_MARGIN - 24.0)
		var to_center := (Vector2(world_w, world_h) * 0.5 - kayak.position).normalized()
		kayak.heading = atan2(to_center.x, -to_center.y)
		if capsize_time <= 0.0:
			_capsize(CAPSIZE_DURATION)
			msg = "Mar muito bravo! Limite do mundo."
	else:
		var edge_d := minf(minf(kp.x, world_w - kp.x), minf(kp.y, world_h - kp.y))
		if not arrived and edge_d < WORLD_MARGIN + 300.0 and msg_time <= 0.0:
			msg = "Mar bravo à frente! Limite do mundo."
			msg_time = 0.5
	# Praias e ilhas reais do mapa são terra firme: ao encostar, o caiaque desliza pela areia
	if _land_at(kayak.position) > 0.50:
		kayak.position = _push_to_water(kayak.position, 0.50)
		kayak.speed *= 0.45
	if not arrived and kp.distance_to(goal_pos) < 65.0:
		arrived = true
		arrived_time = elapsed
	if arrived:
		kayak.stun = 1.0
	kp = kayak.position
	# Atualiza rastros existentes, interferência no caiaque e rastro do jogador
	var alive_wakes: Array[Dictionary] = []
	for w in wakes:
		w.life -= dt
		if w.life <= 0.0:
			continue
		alive_wakes.append(w)
		if w.power > 0.0 and not arrived and capsize_time <= 0.0:
			var wd: Vector2 = kp - w.pos
			var age: float = 1.0 - w.life / w.max_life
			var hw: float = w.base_w + w.spread * age + 4.0
			if wd.length() < hw:
				var f: float = (1.0 - wd.length() / hw) * (1.0 - age * 0.5) * w.power
				var push: Vector2 = w.lat * signf(wd.dot(w.lat) + 0.01)
				kayak.drift += push * 45.0 * f * dt
				kayak.speed = maxf(kayak.speed - 14.0 * f * dt, 0.0)
				kayak.turn_vel += sin(elapsed * 9.0 + w.pos.x) * 0.7 * f * dt
	wakes = alive_wakes
	var alive_splashes: Array[Dictionary] = []
	for sp in splashes:
		sp.life -= dt
		if sp.life > 0.0:
			sp.pos += sp.vel * dt
			alive_splashes.append(sp)
	splashes = alive_splashes
	if kayak.speed > 4.0 and capsize_time <= 0.0:
		_player_wake_t -= dt
		if _player_wake_t <= 0.0:
			_player_wake_t = 0.08
			var pf := Vector2(sin(kayak.heading), -cos(kayak.heading))
			wakes.append({pos = kp - pf * 4.5, lat = Vector2(-pf.y, pf.x), base_w = 3.0, spread = 10.0, life = 1.4, max_life = 1.4, power = 0.0})
	for i in obstacles.size():
		var o := obstacles[i]
		if o.keep and o.pos.distance_squared_to(kp) > 640000.0:
			continue
		o.pos += o.vel * dt
		if o.kind == Kind.SEAWEED and o.has("tangle_cd"):
			o.tangle_cd = maxf(o.tangle_cd - dt, 0.0)
		var delta: Vector2 = kp - o.pos
		var dist := delta.length()
		if o.kind == Kind.UMBRELLA or o.kind == Kind.SIGN or o.kind == Kind.MANSION:
			continue
		if o.kind == Kind.ROCK or o.kind == Kind.CHRIST or o.kind == Kind.TANKER:
			pass
		elif o.kind == Kind.SEAWEED or o.kind == Kind.FISH_KAYAK:
			if not o.keep and dist > DESPAWN:
				obstacles[i] = _make(-1, randf_range(SPAWN_MIN, SPAWN_MAX))
				continue
		elif o.kind == Kind.MARINE:
			o.vel = o.vel.rotated(sin(elapsed * 0.55 + o.phase) * 0.45 * dt)
			var anchor: Vector2 = o.get("home", o.pos)
			if o.pos.distance_to(anchor) > 420.0:
				o.vel = (anchor - o.pos).normalized() * o.vel.length()
			elif _land_at(o.pos) > 0.35:
				o.pos = _push_to_water(o.pos, 0.30)
				o.vel = -o.vel
		elif o.keep:
			var anchor: Vector2 = o.get("home", goal_pos)
			if o.pos.distance_to(anchor) > 950.0:
				o.vel = (anchor - o.pos).normalized() * o.vel.length()
			elif _land_at(o.pos) > 0.48:
				o.pos = _push_to_water(o.pos, 0.44)
				o.vel = -o.vel
		elif dist > DESPAWN:
			obstacles[i] = _make(-1, randf_range(SPAWN_MIN, SPAWN_MAX))
			continue
		if not o.keep and _land_at(o.pos) > 0.46:
			o.pos = _push_to_water(o.pos, 0.44)
			o.vel = -o.vel
		# Colisão alongada para o navio gigante (cápsula ao longo do casco)
		if o.kind == Kind.TANKER:
			var sdir := Vector2(cos(o.angle), sin(o.angle))
			var sa: Vector2 = o.pos - sdir * 112.0
			var sb: Vector2 = o.pos + sdir * 112.0
			var cp := Geometry2D.get_closest_point_to_segment(kp, sa, sb)
			var cd := kp.distance_to(cp)
			if not arrived and _cooldown <= 0.0 and cd < 31.0 and cd > 0.01:
				var push_d := (kp - cp).normalized()
				kayak.position += push_d * (34.0 - cd)
				kayak.drift += push_d * 40.0
				bumps += 1
				shake = 0.75
				kayak.bump(0.8)
				_cooldown = 0.8
				msg = "Navio gigante!"
				msg_time = 1.5
			continue
		# Rastro na água atrás dos veículos em movimento
		if (o.kind == Kind.KAYAK or o.kind == Kind.BOAT or o.kind == Kind.JETSKI) and o.vel.length() > 4.0 and dist < 700.0:
			o.wake_t -= dt
			if o.wake_t <= 0.0:
				o.wake_t = 0.05 if o.kind == Kind.JETSKI else (0.07 if o.kind == Kind.BOAT else 0.11)
				var od: Vector2 = o.vel.normalized()
				var bw := 4.5 if o.kind == Kind.KAYAK else (8.0 if o.kind == Kind.JETSKI else 11.5)
				var sp_w := 13.0 if o.kind == Kind.KAYAK else (26.0 if o.kind == Kind.JETSKI else 36.0)
				var ml := 1.5 if o.kind == Kind.KAYAK else (2.3 if o.kind == Kind.JETSKI else 2.8)
				var pw := 0.25 if o.kind == Kind.KAYAK else (0.7 if o.kind == Kind.JETSKI else 1.0)
				wakes.append({pos = o.pos - od * (o.radius * 0.9), lat = Vector2(-od.y, od.x), base_w = bw, spread = sp_w, life = ml, max_life = ml, power = pw})
		# Marola: barcos e jet-skis empurram e balançam o caiaque
		if o.wake > 0.0 and dist < o.wake and dist > 0.01:
			var f: float = 1.0 - dist / o.wake
			kayak.drift += (kp - o.pos).normalized() * 70.0 * f * dt
			kayak.speed = maxf(kayak.speed - 15.0 * f * dt, 0.0)
			shake = maxf(shake, 0.4 * f)
		# Batida
		if not arrived and o.kind == Kind.SEAWEED and o.get("tangle_cd", 0.0) <= 0.0 and dist < o.radius + 5.0:
			o.tangle_cd = 3.5
			kayak.tangle_time = 4.0
			kayak.speed *= 0.65
			shake = maxf(shake, 0.2)
			msg = "Algas no remo!"
			msg_time = 2.0
			splashes.append({pos = o.pos, vel = Vector2.ZERO, life = 0.45, max_life = 0.45, radius = 6.0})
			continue
		if not arrived and _cooldown <= 0.0 and o.kind != Kind.SEAWEED and dist < o.radius + 5.0 and dist > 0.01:
			var dir: Vector2 = delta.normalized()
			if o.kind == Kind.MARINE:
				kayak.position += dir * (o.radius + 7.0 - dist)
				kayak.drift += dir * 18.0
				_cooldown = 0.9
				var mnames := ["Polvo!", "Enguia!", "Lula!", "Tubarão!", "Água-viva!", "Peixe-rato!", "Peixe!", "Peixe-remo!", "Náutilo!", "Celacanto!"]
				msg = mnames[int(o.get("animal", 0)) % mnames.size()]
				msg_time = 1.4
				continue
			var heavy := 1.0 if (o.kind == Kind.BOAT or o.kind == Kind.JETSKI or o.kind == Kind.ROCK or o.kind == Kind.CHRIST) else 0.5
			kayak.position += dir * (o.radius + 8.0 - dist)
			kayak.drift += dir * 45.0 * heavy
			bumps += 1
			shake = 1.0
			if o.kind == Kind.BOAT:
				_capsize(CAPSIZE_DURATION)
			elif o.kind == Kind.JETSKI:
				_capsize(JETSKI_CAPSIZE_DURATION)
			else:
				kayak.bump(0.9)
				_cooldown = 0.8
				if o.kind == Kind.CHRIST:
					msg = "Cristo Redentor!"
				elif o.kind == Kind.ROCK:
					msg = "Pedra!"
				elif o.kind == Kind.FISH_KAYAK:
					msg = "Caiaque pescando!"
				else:
					msg = ["Opa!", "Cuidado!", "Ploft!"].pick_random()
				msg_time = 1.2
	for i in birds.size():
		var b := birds[i]
		b.pos += b.vel * dt
		if b.pos.distance_to(kp) > 720.0:
			birds[i] = _make_bird(randf_range(380.0, 620.0))
	# Choques entre obstáculos (incluindo batidas de embarcações nas pedras, caiaques parados e navio)
	var tanker: Dictionary = {}
	for o in obstacles:
		if o.kind == Kind.TANKER:
			tanker = o
			break
	if not tanker.is_empty() and tanker.pos.distance_squared_to(kp) < 900000.0:
		var sdir := Vector2(cos(tanker.angle), sin(tanker.angle))
		var sa: Vector2 = tanker.pos - sdir * 112.0
		var sb: Vector2 = tanker.pos + sdir * 112.0
		for b in obstacles:
			if b.kind in [Kind.UMBRELLA, Kind.SIGN, Kind.MANSION, Kind.TANKER, Kind.MARINE, Kind.ROCK, Kind.CHRIST, Kind.SEAWEED, Kind.FISH_KAYAK]:
				continue
			var cp := Geometry2D.get_closest_point_to_segment(b.pos, sa, sb)
			var diff: Vector2 = b.pos - cp
			var d := diff.length()
			var min_d: float = 26.0 + b.radius
			if d < min_d and d > 0.01:
				var n := diff / d
				b.pos += n * (min_d - d)
				var rvb: float = b.vel.dot(n)
				if rvb < 0.0:
					b.vel -= n * (1.7 * rvb)
				if (b.pos - kp).length() < 650.0:
					splashes.append({pos = cp + n * 26.0, vel = Vector2.ZERO, life = 0.45, max_life = 0.45, radius = 6.0})
	for i in obstacles.size():
		var a := obstacles[i]
		if a.kind in [Kind.UMBRELLA, Kind.SIGN, Kind.MANSION, Kind.TANKER, Kind.MARINE, Kind.SEAWEED] or a.pos.distance_squared_to(kp) > 562500.0:
			continue
		var a_static: bool = (a.kind == Kind.ROCK or a.kind == Kind.CHRIST or a.kind == Kind.FISH_KAYAK)
		for j in range(i + 1, obstacles.size()):
			var b := obstacles[j]
			var b_static: bool = (b.kind == Kind.ROCK or b.kind == Kind.CHRIST or b.kind == Kind.FISH_KAYAK)
			if b.kind in [Kind.UMBRELLA, Kind.SIGN, Kind.MANSION, Kind.TANKER, Kind.MARINE, Kind.SEAWEED] or (a_static and b_static) or b.pos.distance_squared_to(kp) > 562500.0:
				continue
			var diff: Vector2 = b.pos - a.pos
			var d := diff.length()
			var min_d: float = a.radius + b.radius
			if d < min_d and d > 0.01:
				var n := diff / d
				if a_static:
					b.pos += n * (min_d - d)
					var rvb: float = b.vel.dot(n)
					if rvb < 0.0:
						b.vel -= n * (1.7 * rvb)
				elif b_static:
					a.pos -= n * (min_d - d)
					var rva: float = a.vel.dot(n)
					if rva > 0.0:
						a.vel -= n * (1.7 * rva)
				else:
					var ma := _mass(a.kind)
					var mb := _mass(b.kind)
					var inv := 1.0 / (ma + mb)
					a.pos -= n * (min_d - d) * (mb * inv)
					b.pos += n * (min_d - d) * (ma * inv)
					var rv: float = (b.vel - a.vel).dot(n)
					if rv < 0.0:
						var imp := -1.5 * rv * inv
						a.vel -= n * (imp * mb)
						b.vel += n * (imp * ma)
				if (a.pos - kp).length() < 650.0:
					splashes.append({pos = (a.pos + b.pos) * 0.5, vel = Vector2.ZERO, life = 0.45, max_life = 0.45, radius = 6.0})
	_update_train(dt)
	# Câmera externa suave: acompanha o rumo sem balançar o horizonte a cada remada
	cam_heading = lerp_angle(cam_heading, kayak.heading, minf(1.0, dt * 2.5))
	cam_fwd = Vector2(sin(cam_heading), -cos(cam_heading))
	cam_right = Vector2(cos(cam_heading), sin(cam_heading))
	cam_pos = kayak.position - cam_fwd * CAM_BACK
	sea_mat.set_shader_parameter("cam_pos", cam_pos)
	sea_mat.set_shader_parameter("cam_heading", cam_heading)
	sea_mat.set_shader_parameter("time", elapsed)
	var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 2.0
	sea_layer.offset = off
	position = off
	var remaining := maxf(kayak.position.distance_to(goal_pos) - 40.0, 0.0) * meters_per_unit
	var text := "Faltam %s   Batidas %d" % [_fmt_m(remaining), bumps]
	if msg_time > 0.0 and not arrived:
		text += "\n" + msg
	hud.text = text
	queue_redraw()

func _capsize(duration: float) -> void:
	capsize_total = duration
	capsize_time = duration
	kayak.speed = 0.0
	kayak.stun = duration
	_cooldown = duration + 0.8
	msg = "Virou! Calma, já já se ajeita..."
	msg_time = duration

func _find_shore_spot(center: Vector2, spread: float, min_l: float, max_l: float, is_sand: bool) -> Vector2:
	for _t in 30:
		var cand := center + Vector2(randf_range(-spread, spread), randf_range(-spread * 0.7, spread * 0.7))
		cand.x = clampf(cand.x, WORLD_MARGIN, world_w - WORLD_MARGIN)
		cand.y = clampf(cand.y, WORLD_MARGIN, world_h - WORLD_MARGIN)
		var lv := _land_at(cand)
		if lv >= min_l and lv <= max_l:
			return cand
	return center if is_sand else _push_to_water(center, 0.35)

func _land_at(pos: Vector2) -> float:
	if land_img == null:
		return 0.0
	var ix := clampi(int(pos.x / world_w * land_img.get_width()), 0, land_img.get_width() - 1)
	var iy := clampi(int(pos.y / world_h * land_img.get_height()), 0, land_img.get_height() - 1)
	return land_img.get_pixel(ix, iy).r

## Empurra um ponto em terra para a água mais próxima usando o gradiente da máscara.
func _push_to_water(pos: Vector2, thresh := 0.44) -> Vector2:
	var p := pos
	for step in 12:
		if _land_at(p) <= thresh:
			return p
		var gx := _land_at(p + Vector2(180.0, 0.0)) - _land_at(p - Vector2(180.0, 0.0))
		var gy := _land_at(p + Vector2(0.0, 180.0)) - _land_at(p - Vector2(0.0, 180.0))
		var grad := Vector2(gx, gy)
		if grad.length() < 0.001:
			p += (Vector2(world_w, world_h) * 0.5 - p).normalized() * 180.0
		else:
			p -= grad.normalized() * 140.0
	return p

func _land_grad(pos: Vector2) -> Vector2:
	var gx := _land_at(pos + Vector2(160.0, 0.0)) - _land_at(pos - Vector2(160.0, 0.0))
	var gy := _land_at(pos + Vector2(0.0, 160.0)) - _land_at(pos - Vector2(0.0, 160.0))
	return Vector2(gx, gy)

func _update_train(dt: float) -> void:
	if not train.active:
		train.timer -= dt
		if train.timer > 0.0:
			return
		# Procura um trecho de areia (0.54..0.65) próximo ao jogador/câmera
		var found := Vector2.ZERO
		var ok := false
		for _t in 36:
			var ang := cam_heading + randf_range(-1.6, 1.6)
			var dist := randf_range(260.0, 1150.0)
			var cand := kayak.position + Vector2(sin(ang), -cos(ang)) * dist
			cand.x = clampf(cand.x, WORLD_MARGIN, world_w - WORLD_MARGIN)
			cand.y = clampf(cand.y, WORLD_MARGIN, world_h - WORLD_MARGIN)
			var lv := _land_at(cand)
			if lv >= 0.54 and lv <= 0.65:
				found = cand
				ok = true
				break
		if not ok:
			train.timer = 2.0
			return
		var g := _land_grad(found)
		if g.length() < 0.001:
			train.timer = 2.0
			return
		var tang := Vector2(-g.y, g.x).normalized() * (1.0 if randf() < 0.5 else -1.0)
		var spawn_pos := found - tang * 520.0
		# Ajusta ponto inicial para ficar na areia se possível
		for _s in 6:
			var sg := _land_grad(spawn_pos)
			if sg.length() > 0.001:
				spawn_pos -= sg.normalized() * ((_land_at(spawn_pos) - 0.58) * 350.0)
		train.pos = spawn_pos
		train.dir = tang
		train.active = true
		train.life = 0.0
		return
	train.life += dt
	train.pos += train.dir * train.speed * dt
	var grad := _land_grad(train.pos)
	if grad.length() > 0.001:
		var gn := grad.normalized()
		var lv := _land_at(train.pos)
		train.pos -= gn * (lv - 0.58) * 180.0 * dt
		var tang := Vector2(-gn.y, gn.x)
		if tang.dot(train.dir) < 0.0:
			tang = -tang
		train.dir = train.dir.lerp(tang, minf(1.0, dt * 4.0)).normalized()
	if train.life > 14.0 or (train.life > 4.0 and train.pos.distance_to(kayak.position) > 1500.0) or _land_at(train.pos) < 0.42:
		train.active = false
		train.timer = randf_range(6.0, 10.0)

func _mass(kind: int) -> float:
	match kind:
		Kind.SWIMMER: return 1.0
		Kind.KAYAK: return 2.0
		Kind.JETSKI: return 3.0
		Kind.BOAT: return 6.0
	return 1.0

func _fmt_m(m: float) -> String:
	return "%.1f km" % (m / 1000.0) if m >= 1000.0 else "%d m" % roundi(m)

func _project(p: Vector2, min_dz := 8.0) -> Vector3:
	var rel := p - cam_pos
	var dz := rel.dot(cam_fwd)
	if dz < min_dz:
		return Vector3(0, 0, -1)
	var s := FOCAL / dz
	return Vector3(W * 0.5 + rel.dot(cam_right) * s, HORIZON + CAM_H * s, s)

func _proj_h(world_pt: Vector2, h: float) -> Vector2:
	var rel := world_pt - cam_pos
	var dz := maxf(rel.dot(cam_fwd), 6.0)
	var s := FOCAL / dz
	return Vector2(W * 0.5 + rel.dot(cam_right) * s, HORIZON + (CAM_H - h) * s)

func _draw() -> void:
	_draw_far_coast(true)
	_draw_far_coast(false)
	_draw_birds()
	var underwater: Array[Dictionary] = []
	var items: Array[Dictionary] = []
	for o in obstacles:
		var p := _project(o.pos)
		var max_d := 700.0
		if o.kind == Kind.SIGN or o.kind == Kind.CHRIST or o.kind == Kind.MANSION:
			max_d = 2600.0
		elif o.kind == Kind.TANKER:
			max_d = 2800.0
		elif o.kind == Kind.MARINE:
			max_d = 950.0
		if p.z > 0.0 and (o.pos - cam_pos).length() < max_d:
			if o.kind == Kind.MARINE:
				underwater.append({o = o, p = p})
			else:
				items.append({o = o, p = p})
	underwater.sort_custom(func(a, b): return a.p.z < b.p.z)
	for u in underwater:
		_draw_marine(u.o, u.p)
	_draw_wakes()
	_draw_splashes()
	if train.active:
		var tp := _project(train.pos)
		if tp.z > 0.0 and (train.pos - cam_pos).length() < 2600.0:
			items.append({o = {kind = -1, is_train = true}, p = tp})
	items.sort_custom(func(a, b): return a.p.z < b.p.z)
	for it in items:
		_draw_obstacle(it.o, it.p)
	_draw_kayak()
	_draw_compass(goal_pos)
	_draw_minimap()
	if arrived:
		_draw_result()

func _draw_birds() -> void:
	for b in birds:
		var rel: Vector2 = b.pos - cam_pos
		var dz := rel.dot(cam_fwd)
		if dz < 35.0 or dz > 680.0:
			continue
		var s := FOCAL / dz
		var alt: float = b.alt + sin(elapsed * 1.8 + b.phase) * 3.0
		var sx := W * 0.5 + rel.dot(cam_right) * s
		var sy := HORIZON + (CAM_H - alt) * s
		if sx < -20.0 or sx > W + 20.0 or sy < 4.0 or sy > HORIZON:
			continue
		var size := clampf(16.0 * 0.75 * s, 5.0, 18.0)
		var f := int(floor(elapsed * 7.0 + b.phase)) % 4
		var t: Texture2D = tex["Bird_%d_%d" % [b.kind, f]]
		var going_right: bool = b.vel.dot(cam_right) > 0.0
		var rect := Rect2(sx + size * 0.5, sy - size * 0.5, -size, size) if going_right else Rect2(sx - size * 0.5, sy - size * 0.5, size, size)
		draw_texture_rect(t, rect, false)

func _draw_splashes() -> void:
	for sp in splashes:
		var p := _project(sp.pos, 15.0)
		if p.z <= 0.0:
			continue
		var age: float = 1.0 - sp.life / sp.max_life
		var alpha := (1.0 - age) * 0.85
		var rad: float = (sp.radius + 3.2 * age) * p.z
		draw_set_transform(Vector2(p.x, p.y), 0.0, Vector2(1.0, 0.35))
		draw_arc(Vector2.ZERO, rad, 0.0, TAU, 16, Color(0.92, 0.98, 1.0, alpha), clampf(0.5 * p.z, 1.0, 2.0))
		draw_set_transform(Vector2.ZERO)
		for k in 3:
			var ang: float = k * 2.1 + sp.pos.x
			var d_pos := Vector2(p.x + cos(ang) * rad * 0.65, p.y + sin(ang) * rad * 0.25 - 1.8 * p.z * sin(age * PI))
			draw_rect(Rect2(d_pos, Vector2.ONE * clampf(0.55 * p.z, 1.0, 3.0)), Color(1, 1, 1, alpha))

func _draw_wakes() -> void:
	for w in wakes:
		var p := _project(w.pos, 15.0)
		if p.z <= 0.0:
			continue
		var age: float = 1.0 - w.life / w.max_life
		var alpha := (1.0 - age) * 0.9
		var half_span: float = w.base_w + w.spread * age
		var pl := _project(w.pos - w.lat * half_span, 15.0)
		var pr := _project(w.pos + w.lat * half_span, 15.0)
		var col := Color(0.92, 0.98, 1.0, alpha)
		var dot := clampf(4.2 * p.z * (1.0 - age * 0.3), 1.5, 7.0)
		if pl.z > 0.0:
			draw_rect(Rect2(pl.x - dot * 0.5, pl.y - dot * 0.35, dot, maxf(1.2, dot * 0.65)), col)
		if pr.z > 0.0:
			draw_rect(Rect2(pr.x - dot * 0.5, pr.y - dot * 0.35, dot, maxf(1.2, dot * 0.65)), col)
		if age < 0.6 and pl.z > 0.0 and pr.z > 0.0:
			draw_line(Vector2(pl.x, pl.y), Vector2(pr.x, pr.y), Color(0.82, 0.95, 1.0, alpha * 0.55), maxf(1.0, 2.0 * p.z))

## Montanhas e morros distantes por ângulo real da câmera (sem esticar nem cortar ao virar).
func _draw_far_coast(north: bool) -> void:
	if not north:
		return   # uma única passada desenha o horizonte 360° contínuo
	var dist_g := maxf(kayak.position.distance_to(goal_pos), 180.0)
	var zoom := clampf(1100.0 / dist_g, 0.75, 1.9)
	var ridge_pts := PackedVector2Array()
	var hill_pts := PackedVector2Array()
	for x in range(0, int(W) + 1, 4):
		var sx := minf(float(x), W)
		var ang := cam_heading + atan2(sx - W * 0.5, FOCAL)
		var h_ridge := (10.0 + 5.0 * sin(ang * 4.0) + 3.0 * sin(ang * 9.0 + 1.1) + 1.5 * cos(ang * 17.0)) * zoom
		var h_hill := maxf(1.5, (4.0 + 2.5 * sin(ang * 6.0 + 0.7) + 1.5 * cos(ang * 13.0)) * zoom)
		ridge_pts.append(Vector2(sx, HORIZON - h_ridge))
		hill_pts.append(Vector2(sx, HORIZON - h_hill))
	var poly := PackedVector2Array([Vector2(0.0, HORIZON + 1.0)])
	poly.append_array(ridge_pts)
	poly.append(Vector2(W, HORIZON + 1.0))
	draw_colored_polygon(poly, Color("8dbbc4"))
	var poly2 := PackedVector2Array([Vector2(0.0, HORIZON + 1.0)])
	poly2.append_array(hill_pts)
	poly2.append(Vector2(W, HORIZON + 1.0))
	draw_colored_polygon(poly2, Color("4e8e62"))

func _draw_obstacle(o: Dictionary, p: Vector3) -> void:
	if o.get("is_train", false):
		_draw_train()
		return
	var r: float = o.radius * p.z
	if int(o.kind) == Kind.SEAWEED:
		var sway := sin(elapsed * 2.1 + o.phase) * 1.4 * p.z
		var sz := 30.0 * p.z
		var t: Texture2D = tex["Seaweed_%d" % (int(o.get("variant", 0)) % 3)]
		draw_texture_rect(t, Rect2(p.x - sz * 0.5 + sway, p.y - sz * 0.74, sz, sz), false)
		return
	if int(o.kind) == Kind.ROCK:
		var rw: float = o.radius * p.z
		var rh: float = rw * 0.65
		draw_rect(Rect2(p.x - rw * 1.15, p.y - maxf(1.0, rh * 0.12), rw * 2.3, maxf(1.0, rh * 0.22)), Color(0.88, 0.96, 1.0, 0.65))
		draw_colored_polygon(PackedVector2Array([Vector2(p.x - rw, p.y), Vector2(p.x - rw * 0.55, p.y - rh), Vector2(p.x + rw * 0.2, p.y - rh * 1.15), Vector2(p.x + rw * 0.8, p.y - rh * 0.55), Vector2(p.x + rw, p.y)]), Color("5a646e"))
		draw_colored_polygon(PackedVector2Array([Vector2(p.x - rw * 0.5, p.y - rh * 0.95), Vector2(p.x + rw * 0.15, p.y - rh * 1.1), Vector2(p.x + rw * 0.45, p.y - rh * 0.5), Vector2(p.x - rw * 0.1, p.y - rh * 0.4)]), Color("7d8892"))
		return
	if int(o.kind) == Kind.SIGN:
		var sc := p.z
		var pw := maxf(2.0, 6.0 * sc)
		var bw := 130.0 * sc
		var bh := 46.0 * sc
		var post_h := 70.0 * sc
		var top_y := p.y - post_h - bh
		var bg := Color("ffd166") if o.get("is_dest", false) else Color("f6e7c1")
		draw_rect(Rect2(p.x - bw * 0.32, top_y + bh, pw, post_h), Color("5c3d1e"))
		draw_rect(Rect2(p.x + bw * 0.32 - pw, top_y + bh, pw, post_h), Color("5c3d1e"))
		draw_rect(Rect2(p.x - bw * 0.5 - 1.5, top_y - 1.5, bw + 3.0, bh + 3.0), Color("2b1d12"))
		draw_rect(Rect2(p.x - bw * 0.5, top_y, bw, bh), bg)
		if sc > 0.14:
			draw_set_transform(Vector2(p.x, top_y), 0.0, Vector2(sc * 1.6, sc * 1.6))
			draw_string(ThemeDB.fallback_font, Vector2(-40.0, 18.5), o.get("label", ""), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 10, Color("2b1d12"))
			draw_set_transform(Vector2.ZERO)
		return
	if int(o.kind) == Kind.UMBRELLA:
		var u := 12.0 * p.z
		var col := Color("e63946") if int(o.phase * 10.0) % 2 == 0 else Color("ffd166")
		draw_rect(Rect2(p.x - u * 0.06, p.y - u * 1.5, maxf(1.0, u * 0.12), u * 1.5), Color("5c3d1e"))
		draw_colored_polygon(PackedVector2Array([Vector2(p.x - u, p.y - u * 1.5), Vector2(p.x - u * 0.5, p.y - u * 2.1), Vector2(p.x + u * 0.5, p.y - u * 2.1), Vector2(p.x + u, p.y - u * 1.5)]), col)
		return
	if int(o.kind) == Kind.CHRIST:
		_draw_christ(o, p)
		return
	if int(o.kind) == Kind.TANKER:
		_draw_tanker(o, p)
		return
	if int(o.kind) == Kind.MARINE:
		_draw_marine(o, p)
		return
	if int(o.kind) == Kind.MANSION:
		_draw_mansion(o, p)
		return
	var bob := sin(elapsed * 1.2 + o.phase) * r * 0.08
	var side := absf(o.vel.dot(cam_right)) / maxf(o.vel.length(), 0.01)
	var wf := lerpf(0.55, 1.3, side)
	var base := Vector2(p.x, p.y + bob)
	draw_rect(Rect2(base.x - r * wf, base.y - r * 0.08, r * wf * 2.0, maxf(1.0, r * 0.2)), Color(0.0, 0.2, 0.4, 0.4))
	if o.sprite != "":
		_draw_sprite_obstacle(o, p, base)
		if int(o.kind) == Kind.FISH_KAYAK:
			var sc := p.z
			var rod_sz := 32.0 * UNITS_PER_PIXEL * sc * 1.35
			var rt: Texture2D = tex["Fishing_Rod"]
			var flip: bool = int(o.facing) >= 8
			var bob_rod := sin(elapsed * 2.5 + o.phase) * 0.8 * sc
			var rx := base.x + (1.0 * sc if not flip else -1.0 * sc)
			var ry := base.y - rod_sz * 0.86 + bob_rod
			var rect := Rect2(rx, ry, -rod_sz, rod_sz) if flip else Rect2(rx, ry, rod_sz, rod_sz)
			draw_texture_rect(rt, rect, false)
		return
	match int(o.kind):
		Kind.SWIMMER:
			draw_rect(Rect2(base.x - r * 0.9, base.y - r * 0.15, r * 1.8, r * 0.25), Color("8ecae6"))
			draw_circle(base + Vector2(0, -r * 0.45), r * 0.45, Color("f4a6a6"))
			draw_rect(Rect2(base.x - r * 0.45, base.y - r * 0.9, r * 0.9, r * 0.35), Color("e63946"))
		Kind.KAYAK:
			draw_rect(Rect2(base.x - r * wf * 0.9, base.y - r * 0.4, r * wf * 1.8, r * 0.4), Color("90be6d"))
			draw_circle(base + Vector2(0, -r * 0.8), r * 0.35, Color("ffd6a5"))
			draw_rect(Rect2(base.x - r * 0.3, base.y - r * 0.55, r * 0.6, r * 0.5), Color("f9c74f"))
		Kind.BOAT:
			draw_rect(Rect2(base.x - r * wf, base.y - r * 0.7, r * wf * 2.0, r * 0.7), Color.WHITE)
			draw_rect(Rect2(base.x - r * wf, base.y - r * 0.3, r * wf * 2.0, r * 0.12), Color("e63946"))
			draw_rect(Rect2(base.x - r * 0.45, base.y - r * 1.3, r * 0.9, r * 0.6), Color("457b9d"))
		Kind.JETSKI:
			draw_rect(Rect2(base.x - r * wf * 0.9, base.y - r * 0.5, r * wf * 1.8, r * 0.5), Color("f9844a"))
			draw_rect(Rect2(base.x - r * 0.15, base.y - r * 0.95, r * 0.3, r * 0.45), Color("333333"))
			draw_circle(base + Vector2(0, -r * 1.1), r * 0.3, Color("ffd6a5"))
	if o.wake > 0.0 and o.vel.length() > 1.0:
		draw_rect(Rect2(base.x - r * wf * 1.4, base.y + r * 0.05, r * wf * 2.8, maxf(1.0, r * 0.12)), Color(1, 1, 1, 0.55))

## Escolhe o quadro (0..15) conforme a direção em que o barco anda em relação à câmera.
func _sprite_frame(o: Dictionary, angles_override := 0) -> int:
	var angles := angles_override if angles_override > 0 else (SWIMMER_ANGLES if o.kind == Kind.SWIMMER else SPRITE_ANGLES)
	var v: Vector2 = o.vel
	if v.length() < 0.5:
		return o.facing % angles
	var vf := v.dot(cam_fwd)       # >0 afastando
	var vr := v.dot(cam_right)     # >0 indo para a direita da tela
	return posmod(roundi(atan2(vr, -vf) / (TAU / angles)), angles)

func _draw_sprite_obstacle(o: Dictionary, p: Vector3, base: Vector2) -> void:
	var size := SPRITE_CELL * UNITS_PER_PIXEL * p.z
	var t: Texture2D = tex["%s_%02d" % [o.sprite, _sprite_frame(o)]]
	var r: float = o.radius * p.z

	draw_texture_rect(t, Rect2(base.x - size * 0.5, base.y - size * SPRITE_ANCHOR_Y, size, size), false)
	if o.rider != "":
		var rs := size * (0.72 if o.kind == Kind.JETSKI else 0.65)
		var lift := size * (0.08 if o.kind == Kind.JETSKI else 0.04)
		var rt: Texture2D = tex["%s_%02d" % [o.rider, _sprite_frame(o, SWIMMER_ANGLES)]]
		draw_texture_rect(rt, Rect2(base.x - rs * 0.5, base.y - lift - rs * SPRITE_ANCHOR_Y, rs, rs), false)

func _draw_train() -> void:
	var fwd: Vector2 = train.dir
	var right := Vector2(-fwd.y, fwd.x)
	var total := int(train.cars) + 1
	var spacing := 40.0
	var hw := 8.5
	var hl := 16.5
	# Ordena vagões do mais distante para o mais próximo da câmera
	var order: Array[Dictionary] = []
	for i in total:
		var cpos: Vector2 = train.pos - fwd * (i * spacing)
		var cp := _project(cpos)
		if cp.z > 0.0:
			order.append({i = i, pos = cpos, p = cp})
	order.sort_custom(func(a, b): return a.p.z < b.p.z)
	for it in order:
		var idx: int = it.i
		var pos: Vector2 = it.pos
		var sc: float = it.p.z
		var is_loco := (idx == 0)
		var h := 18.0 if is_loco else 15.0
		# Trilhos / dormentes sob o vagão
		draw_line(_proj_h(pos - fwd * (hl + 4.0), 0.0), _proj_h(pos + fwd * (hl + 4.0), 0.0), Color("3d2f24"), maxf(1.0, 3.0 * sc))
		var fl := pos + fwd * hl - right * hw
		var fr := pos + fwd * hl + right * hw
		var bl := pos - fwd * hl - right * hw
		var br := pos - fwd * hl + right * hw
		var to_cam := cam_pos - pos
		var side_r := to_cam.dot(right) >= 0.0
		var sa := br if side_r else bl
		var sb := fr if side_r else fl
		var body_col := Color("222831") if is_loco else (Color("c0392b") if idx % 2 == 1 else Color("2980b9"))
		var roof_col := Color("393e46") if is_loco else Color("eceff1")
		var stripe_col := Color("ffd166") if is_loco else Color("f4f1de")
		# Lateral visível
		draw_colored_polygon(PackedVector2Array([
			_proj_h(sa, 2.0), _proj_h(sb, 2.0), _proj_h(sb, h), _proj_h(sa, h),
		]), body_col)
		# Faixa lateral
		draw_colored_polygon(PackedVector2Array([
			_proj_h(sa, 6.5), _proj_h(sb, 6.5), _proj_h(sb, 9.0), _proj_h(sa, 9.0),
		]), stripe_col)
		# Frente ou traseira visível
		var see_front := to_cam.dot(fwd) > 0.0
		var ea := fl if see_front else bl
		var eb := fr if see_front else br
		draw_colored_polygon(PackedVector2Array([
			_proj_h(ea, 2.0), _proj_h(eb, 2.0), _proj_h(eb, h), _proj_h(ea, h),
		]), body_col.darkened(0.18))
		# Teto
		draw_colored_polygon(PackedVector2Array([
			_proj_h(fl, h), _proj_h(fr, h), _proj_h(br, h), _proj_h(bl, h),
		]), roof_col)
		# Janelas nos vagões de passageiros
		if not is_loco:
			for w in 3:
				var t0 := -0.65 + w * 0.55
				var t1 := t0 + 0.35
				var wa := pos + fwd * (hl * t0) + (right if side_r else -right) * (hw + 0.2)
				var wb := pos + fwd * (hl * t1) + (right if side_r else -right) * (hw + 0.2)
				draw_colored_polygon(PackedVector2Array([
					_proj_h(wa, 9.5), _proj_h(wb, 9.5), _proj_h(wb, 13.0), _proj_h(wa, 13.0),
				]), Color("8ecae6"))
		else:
			# Chaminé e fumaça da locomotiva
			var stack_pos := pos + fwd * (hl * 0.55)
			draw_line(_proj_h(stack_pos, h), _proj_h(stack_pos, h + 6.0), Color("1e232a"), maxf(1.5, 4.0 * sc))
			for k in 3:
				var ft := fposmod(elapsed * 0.9 + k * 0.33, 1.0)
				var sp := _proj_h(stack_pos - fwd * (ft * 22.0), h + 7.0 + ft * 14.0)
				draw_circle(sp, maxf(1.0, (2.5 + ft * 4.0) * sc), Color(0.92, 0.94, 0.96, 0.55 * (1.0 - ft)))
			if see_front:
				draw_circle(_proj_h(pos + fwd * (hl + 0.5), 7.5), maxf(1.2, 2.5 * sc), Color("ffd166"))

func _draw_lighthouse(p: Vector3) -> void:
	var s := p.z
	var w := 16.0 * s
	var h := 170.0 * s
	for i in 5:
		var c := Color.WHITE if i % 2 == 0 else Color("e63946")
		draw_rect(Rect2(p.x - w * 0.5, p.y - h * (i + 1) / 5.0, w, h / 5.0 + 1.0), c)
	draw_rect(Rect2(p.x - w * 0.7, p.y - h - 10.0 * s, w * 1.4, 10.0 * s), Color("ffd166"))

## Easter Egg 1: Cristo Redentor em pixel art sobre rocha arredondada na água.
func _draw_christ(_o: Dictionary, p: Vector3) -> void:
	var s := p.z
	draw_set_transform(Vector2(p.x, p.y), 0.0, Vector2(1.0, 0.32))
	draw_arc(Vector2.ZERO, 34.0 * s, 0.0, TAU, 20, Color(0.92, 0.98, 1.0, 0.7), maxf(1.0, 2.2 * s))
	draw_set_transform(Vector2.ZERO)
	var t: Texture2D = tex["Cristo_Redentor"]
	var w := 112.0 * s
	var h := 156.8 * s
	var anchor_y := 107.0 / 112.0
	draw_texture_rect(t, Rect2(p.x - w * 0.5, p.y - h * anchor_y, w, h), false)

## Easter Egg 2: Navio petroleiro/cargueiro grande em projeção 3D.
func _draw_tanker(o: Dictionary, p: Vector3) -> void:
	var ang: float = o.get("angle", -0.35)
	var fwd := Vector2(cos(ang), sin(ang))
	var right := Vector2(-fwd.y, fwd.x)
	var pos: Vector2 = o.pos
	var hl := 125.0
	var hw := 24.0
	var bob := sin(elapsed * 0.7 + o.phase) * 1.2
	var hh := 19.0 + bob
	var lh := 6.0 + bob

	# Pontos 3D do casco (proa levemente afilada)
	var w_bow_l := pos + fwd * hl - right * (hw * 0.45)
	var w_bow_r := pos + fwd * hl + right * (hw * 0.45)
	var w_mid_fl := pos + fwd * (hl * 0.65) - right * hw
	var w_mid_fr := pos + fwd * (hl * 0.65) + right * hw
	var w_st_l := pos - fwd * hl - right * (hw * 0.92)
	var w_st_r := pos - fwd * hl + right * (hw * 0.92)

	# Espuma na linha d'água e pequena marola na popa
	var foam_poly := PackedVector2Array([
		_proj_h(w_bow_l - right * 2.5, 0.0), _proj_h(w_mid_fl - right * 3.0, 0.0),
		_proj_h(w_st_l - right * 3.0, 0.0), _proj_h(pos - fwd * (hl + 14.0), 0.0),
		_proj_h(w_st_r + right * 3.0, 0.0), _proj_h(w_mid_fr + right * 3.0, 0.0),
		_proj_h(w_bow_r + right * 2.5, 0.0),
	])
	draw_colored_polygon(foam_poly, Color(0.88, 0.96, 1.0, 0.55))

	# Qual lado e qual extremidade estão voltados para a câmera
	var to_cam := cam_pos - pos
	var side_r := to_cam.dot(right) >= 0.0
	var see_stern := to_cam.dot(fwd) <= 0.0

	# Lado visível do casco (linha d'água avermelhada + costado escuro)
	var s_a := w_st_r if side_r else w_st_l
	var s_b := w_mid_fr if side_r else w_mid_fl
	var s_c := w_bow_r if side_r else w_bow_l
	draw_colored_polygon(PackedVector2Array([
		_proj_h(s_a, 0.0), _proj_h(s_b, 0.0), _proj_h(s_c, 0.0),
		_proj_h(s_c, lh), _proj_h(s_b, lh), _proj_h(s_a, lh),
	]), Color("8c4b43"))
	draw_colored_polygon(PackedVector2Array([
		_proj_h(s_a, lh), _proj_h(s_b, lh), _proj_h(s_c, lh),
		_proj_h(s_c, hh), _proj_h(s_b, hh), _proj_h(s_a, hh),
	]), Color("1e232a"))

	# Proa ou popa visível
	if see_stern:
		draw_colored_polygon(PackedVector2Array([
			_proj_h(w_st_l, 0.0), _proj_h(w_st_r, 0.0),
			_proj_h(w_st_r, lh), _proj_h(w_st_l, lh),
		]), Color("7a3f38"))
		draw_colored_polygon(PackedVector2Array([
			_proj_h(w_st_l, lh), _proj_h(w_st_r, lh),
			_proj_h(w_st_r, hh), _proj_h(w_st_l, hh),
		]), Color("14181e"))
	else:
		draw_colored_polygon(PackedVector2Array([
			_proj_h(w_bow_l, 0.0), _proj_h(w_bow_r, 0.0),
			_proj_h(w_bow_r, lh), _proj_h(w_bow_l, lh),
		]), Color("7a3f38"))
		draw_colored_polygon(PackedVector2Array([
			_proj_h(w_bow_l, lh), _proj_h(w_bow_r, lh),
			_proj_h(w_bow_r, hh), _proj_h(w_bow_l, hh),
		]), Color("252c35"))

	# Convés vermelho-óxido
	draw_colored_polygon(PackedVector2Array([
		_proj_h(w_st_l, hh), _proj_h(w_mid_fl, hh), _proj_h(w_bow_l, hh),
		_proj_h(w_bow_r, hh), _proj_h(w_mid_fr, hh), _proj_h(w_st_r, hh),
	]), Color("7d2929"))

	# Tubulação central e dois pórticos brancos no convés
	draw_line(_proj_h(pos - fwd * 55.0, hh + 1.5), _proj_h(pos + fwd * 95.0, hh + 1.5), Color("cfd5dc"), maxf(1.0, 2.2 * p.z))
	for gx: float in [18.0, 62.0]:
		var gp: Vector2 = pos + fwd * gx
		var gl := _proj_h(gp - right * (hw * 0.7), hh)
		var gr := _proj_h(gp + right * (hw * 0.7), hh)
		var gtl := _proj_h(gp - right * (hw * 0.7), hh + 10.0)
		var gtr := _proj_h(gp + right * (hw * 0.7), hh + 10.0)
		var lw := maxf(1.0, 2.0 * p.z)
		draw_line(gl, gtl, Color("e6eaef"), lw)
		draw_line(gr, gtr, Color("e6eaef"), lw)
		draw_line(gtl, gtr, Color("e6eaef"), lw)

	# Superestrutura branca na popa (ponte de comando)
	var sup_c := pos - fwd * (hl * 0.68)
	var sup_hl := 22.0
	var sup_hw := hw * 0.78
	var sup_top := hh + 28.0
	var sb_l := sup_c - fwd * sup_hl - right * sup_hw
	var sb_r := sup_c - fwd * sup_hl + right * sup_hw
	var sf_l := sup_c + fwd * sup_hl - right * sup_hw
	var sf_r := sup_c + fwd * sup_hl + right * sup_hw
	# Parede lateral da superestrutura
	var ss_a := sb_r if side_r else sb_l
	var ss_b := sf_r if side_r else sf_l
	draw_colored_polygon(PackedVector2Array([
		_proj_h(ss_a, hh), _proj_h(ss_b, hh),
		_proj_h(ss_b, sup_top), _proj_h(ss_a, sup_top),
	]), Color("d6dde4"))
	# Parede frontal/traseira da superestrutura
	var se_a := sb_l if see_stern else sf_l
	var se_b := sb_r if see_stern else sf_r
	draw_colored_polygon(PackedVector2Array([
		_proj_h(se_a, hh), _proj_h(se_b, hh),
		_proj_h(se_b, sup_top), _proj_h(se_a, sup_top),
	]), Color("f4f6f8"))
	# Teto da ponte
	draw_colored_polygon(PackedVector2Array([
		_proj_h(sb_l, sup_top), _proj_h(sf_l, sup_top),
		_proj_h(sf_r, sup_top), _proj_h(sb_r, sup_top),
	]), Color("e2e7ec"))
	# Janelas da ponte de comando e bote salva-vidas laranja
	var win_l := _proj_h(se_a, sup_top - 4.0)
	var win_r := _proj_h(se_b, sup_top - 4.0)
	draw_line(win_l, win_r, Color("1d2b3a"), maxf(1.2, 2.5 * p.z))
	var boat_pt := _proj_h(sup_c + right * (sup_hw * (1.0 if side_r else -1.0)), hh + 10.0)
	draw_circle(boat_pt, maxf(1.2, 3.2 * p.z), Color("f76c2a"))

	# Chaminé amarela com topo escuro e mastro de radar
	var fun_c := sup_c - fwd * 12.0
	var fun_b := _proj_h(fun_c, sup_top)
	var fun_t := _proj_h(fun_c, sup_top + 16.0)
	var fw := maxf(2.0, 9.0 * p.z)
	draw_line(fun_b, fun_t, Color("f4b41a"), fw)
	draw_line(_proj_h(fun_c, sup_top + 12.0), fun_t, Color("222831"), fw)
	var mast_c := sup_c + fwd * 8.0
	draw_line(_proj_h(mast_c, sup_top), _proj_h(mast_c, sup_top + 22.0), Color("cfd5dc"), maxf(1.0, 1.5 * p.z))
	draw_line(_proj_h(mast_c - right * 8.0, sup_top + 15.0), _proj_h(mast_c + right * 8.0, sup_top + 15.0), Color("cfd5dc"), maxf(1.0, 1.2 * p.z))
	# Fumaça leve saindo da chaminé
	for k in 3:
		var ft := fposmod(elapsed * 0.45 + k * 0.33, 1.0)
		var sp := _proj_h(fun_c - fwd * (ft * 24.0), sup_top + 18.0 + ft * 18.0)
		draw_circle(sp, maxf(1.0, (3.0 + ft * 5.0) * p.z), Color(0.9, 0.92, 0.95, 0.45 * (1.0 - ft)))

## Easter Egg 3: Animais marinhos em pixel art nadando abaixo da superfície do mar.
func _draw_marine(o: Dictionary, p: Vector3) -> void:
	var s := p.z
	var mt := clampi(int(o.get("animal", 0)), 0, 9)
	var f := int(floor(elapsed * 4.5 + o.phase)) % 2
	var t: Texture2D = tex["Marine_%d_%d" % [mt, f]]
	var depth_wave := 0.5 + 0.5 * sin(elapsed * 1.6 + o.phase)
	var w := 36.0 * s
	var h := 20.0 * s   # achatado em perspectiva sobre o plano da água
	var going_r: bool = o.vel.dot(cam_right) >= 0.0
	var top_y := p.y - h * 0.25 + depth_wave * 2.5 * s
	var tint := Color(0.28, 0.72, 0.86, lerpf(0.42, 0.68, depth_wave))
	var rect := Rect2(p.x + w * 0.5, top_y, -w, h) if going_r else Rect2(p.x - w * 0.5, top_y, w, h)
	draw_texture_rect(t, rect, false, tint)
	# Reflexos e ondinhas da superfície da água passando por cima do animal
	var wave_x := sin(elapsed * 2.4 + o.phase) * 3.0 * s
	draw_line(Vector2(p.x - w * 0.38 + wave_x, p.y - 1.0 * s), Vector2(p.x + w * 0.22 + wave_x, p.y - 1.0 * s), Color(0.78, 0.95, 1.0, 0.35), maxf(1.0, 1.2 * s))
	draw_set_transform(Vector2(p.x, p.y + 1.5 * s), 0.0, Vector2(1.0, 0.32))
	draw_arc(Vector2.ZERO, (9.0 + depth_wave * 3.0) * s, 0.2, PI - 0.2, 10, Color(0.85, 0.96, 1.0, 0.32), maxf(1.0, 1.1 * s))
	draw_set_transform(Vector2.ZERO)

## Easter Egg 4: Mansão na ilha secreta com palmeiras ao redor.
func _draw_mansion(o: Dictionary, p: Vector3) -> void:
	for off in o.get("palms", []):
		var pp := _project(o.pos + off, 10.0)
		if pp.z > 0.0:
			_draw_palm(pp)
	var s := p.z
	var bx := p.x
	var by := p.y
	# Terraço de pedra na base
	draw_rect(Rect2(bx - 64.0 * s, by - 6.0 * s, 128.0 * s, 6.0 * s), Color("c4baa8"))
	# Alas laterais (esquerda e direita)
	draw_rect(Rect2(bx - 58.0 * s, by - 32.0 * s, 34.0 * s, 26.0 * s), Color("f2e8d5"))
	draw_rect(Rect2(bx + 24.0 * s, by - 32.0 * s, 34.0 * s, 26.0 * s), Color("dfd2bc"))
	# Telhados terracota das alas
	draw_colored_polygon(PackedVector2Array([
		Vector2(bx - 62.0 * s, by - 32.0 * s),
		Vector2(bx - 46.0 * s, by - 45.0 * s),
		Vector2(bx - 22.0 * s, by - 45.0 * s),
		Vector2(bx - 20.0 * s, by - 32.0 * s),
	]), Color("c44d34"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(bx + 20.0 * s, by - 32.0 * s),
		Vector2(bx + 22.0 * s, by - 45.0 * s),
		Vector2(bx + 46.0 * s, by - 45.0 * s),
		Vector2(bx + 62.0 * s, by - 32.0 * s),
	]), Color("a83d27"))
	# Corpo central de 2 andares
	draw_rect(Rect2(bx - 28.0 * s, by - 52.0 * s, 56.0 * s, 46.0 * s), Color("f6eedc"))
	draw_rect(Rect2(bx + 12.0 * s, by - 52.0 * s, 16.0 * s, 46.0 * s), Color("e0d4be"))
	# Telhado central
	draw_colored_polygon(PackedVector2Array([
		Vector2(bx - 33.0 * s, by - 52.0 * s),
		Vector2(bx - 16.0 * s, by - 68.0 * s),
		Vector2(bx + 16.0 * s, by - 68.0 * s),
		Vector2(bx + 33.0 * s, by - 52.0 * s),
	]), Color("c44d34"))
	draw_line(Vector2(bx - 16.0 * s, by - 68.0 * s), Vector2(bx + 16.0 * s, by - 68.0 * s), Color("8c2d19"), maxf(1.0, 2.0 * s))
	# Colunas do pórtico e porta principal
	for cx in [-18.0, -7.0, 7.0, 18.0]:
		draw_rect(Rect2(bx + (cx - 1.5) * s, by - 34.0 * s, maxf(1.0, 3.0 * s), 28.0 * s), Color("ffffff"))
	draw_rect(Rect2(bx - 5.0 * s, by - 22.0 * s, 10.0 * s, 16.0 * s), Color("5c3d1e"))
	# Janelas iluminadas
	if s > 0.12:
		for wx in [-46.0, -34.0, 34.0, 46.0]:
			draw_rect(Rect2(bx + (wx - 3.0) * s, by - 24.0 * s, 6.0 * s, 9.0 * s), Color("ffd87a"))
		for wx in [-18.0, 0.0, 18.0]:
			draw_rect(Rect2(bx + (wx - 3.5) * s, by - 46.0 * s, 7.0 * s, 9.0 * s), Color("ffd87a"))

func _draw_palm(p: Vector3) -> void:
	var s := p.z
	var bx := p.x
	var by := p.y
	var top := Vector2(bx + 4.0 * s, by - 42.0 * s)
	draw_line(Vector2(bx, by), top, Color("7c5634"), maxf(1.2, 3.5 * s))
	for a in [-2.6, -1.9, -1.2, -0.5, 0.2]:
		var tip := top + Vector2(cos(a) * 18.0 * s, sin(a) * 11.0 * s + 4.0 * s)
		draw_line(top, tip, Color("3c8c40"), maxf(1.2, 2.6 * s))

func _player_tex() -> Texture2D:
	var yaw_diff := angle_difference(cam_heading, kayak.heading)
	var yi := clampi(2 - roundi((kayak.turn_vel * 0.6 + yaw_diff * 2.5) / 0.9 * 2.0), 0, 4)   # girando para a direita inclina o casco
	var pi := clampi(roundi(kayak.paddle_anim * 2.0) + 2, 0, 4)
	return tex["Player_y%d_p%d" % [yi, pi]]

func _draw_kayak() -> void:
	var bob := sin(elapsed * 1.4) * 0.8
	var px := W * 0.5
	var py := H - 34.0 + bob
	if capsize_time > 0.0:
		_draw_capsized(px, py, capsize_total - capsize_time)
		return
	draw_texture_rect(_player_tex(), Rect2(px - PLAYER_CELL * 0.5, py - PLAYER_CELL * PLAYER_ANCHOR_Y, PLAYER_CELL, PLAYER_CELL), false)
	var pi := 1 + clampi(roundi(kayak.turn_vel / 0.45), -1, 1)
	var lean: float = kayak.paddle_anim * 1.5
	draw_texture_rect(tex["Paddler_%d" % pi], Rect2(px - PADDLER_CELL * 0.5 + lean, py - 31.9, PADDLER_CELL, PADDLER_CELL), false)
	if kayak.tangle_time > 0.0:
		var sw := sin(elapsed * 8.0) * 1.5
		draw_rect(Rect2(px - 10.0 + lean, py - 8.0, 5.0, 3.0), Color("388048"))
		draw_rect(Rect2(px + 6.0 + lean, py - 7.0 + sw * 0.4, 5.0, 3.0), Color("62ae60"))
		draw_line(Vector2(px - 8.0 + lean, py - 5.0), Vector2(px - 11.0 + sw, py + 1.0), Color("205234"), 1.5)
		draw_line(Vector2(px + 8.0 + lean, py - 5.0), Vector2(px + 11.0 - sw, py + 1.0), Color("205234"), 1.5)

## Caiaque virando: rola até ficar de cabeça para baixo, espera e volta.
func _draw_capsized(px: float, py: float, t: float) -> void:
	var roll := PI * (smoothstep(0.0, 0.6, t) - smoothstep(capsize_total - 0.9, capsize_total, t))
	var c := cos(roll)
	var ws := maxf(absf(c), 0.18)
	var tint := Color.WHITE if c > 0.0 else Color(0.65, 0.5, 0.4)
	if t < 1.6:
		draw_arc(Vector2(px, py + 4), 12.0 + 24.0 * t, 0.0, TAU, 24, Color(1, 1, 1, 0.5 * (1.0 - t / 1.6)), 1.0)
	var half := PLAYER_CELL * 0.5
	var top := py - PLAYER_CELL * PLAYER_ANCHOR_Y + 5.0 * sin(roll)
	draw_texture_rect(tex["Player_y2_p2"], Rect2(px - half * ws, top, PLAYER_CELL * ws, PLAYER_CELL), false, tint)
	if c > 0.15:
		draw_texture_rect(tex["Paddler_1"], Rect2(px - PADDLER_CELL * 0.5 * ws, py - 31.9 + 5.0 * sin(roll), PADDLER_CELL * ws, PADDLER_CELL), false, tint)
	if t > 0.4 and t < capsize_total - 0.6:
		for i in 3:
			var by := py - 10.0 - fposmod(elapsed * 10.0 + i * 7.0, 14.0)
			draw_circle(Vector2(px - 6.0 + i * 6.0, by), 1.2, Color(1, 1, 1, 0.7))

func _draw_compass(target: Vector2) -> void:
	var rel: Vector2 = target - kayak.position
	var bearing := atan2(rel.dot(cam_right), rel.dot(cam_fwd))
	var cw := 152.0
	var cx := 18.0 + cw * 0.5
	draw_rect(Rect2(18, 24, cw, 3), Color(1, 1, 1, 0.5))
	draw_rect(Rect2(cx - 1, 21, 2, 9), Color(1, 1, 1, 0.8))
	var mx := cx + clampf(bearing / (PI * 0.5), -1.0, 1.0) * (cw * 0.5 - 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(mx - 4, 20), Vector2(mx + 4, 20), Vector2(mx, 29)]), Color("ffd166"))

func _draw_minimap() -> void:
	var mw := 56.0
	var mh := 38.0
	var mx := W - mw - 4.0
	var my := 4.0
	draw_rect(Rect2(mx - 1.0, my - 1.0, mw + 2.0, mh + 2.0), Color(0.05, 0.12, 0.22, 0.9))
	draw_texture_rect(map_tex, Rect2(mx, my, mw, mh), false)
	var r := GameData.current_route()
	var a: Vector2 = Vector2(mx, my) + r.from * Vector2(mw, mh)
	var b: Vector2 = Vector2(mx, my) + r.to * Vector2(mw, mh)
	draw_line(a, b, Color(1.0, 0.9, 0.4, 0.85), 1.0)
	draw_circle(b, 1.8, Color(1.0, 0.3, 0.25))
	var p_uv := Vector2(kayak.position.x / world_w, kayak.position.y / world_h)
	p_uv = Vector2(clampf(p_uv.x, 0.04, 0.96), clampf(p_uv.y, 0.05, 0.95))
	var pp := Vector2(mx, my) + p_uv * Vector2(mw, mh)
	var blink := Color("ffd166") if int(elapsed * 4.0) % 2 == 0 else Color.WHITE
	draw_circle(pp, 2.0, Color(0.05, 0.1, 0.2))
	draw_circle(pp, 1.4, blink)
	# Setinha de direção no canto superior direito (logo abaixo do minimapa)
	var ac := Vector2(mx + mw - 9.0, my + mh + 10.0)
	draw_circle(ac, 8.0, Color(0.05, 0.12, 0.22, 0.75))
	draw_arc(ac, 8.0, 0.0, TAU, 16, Color(1, 1, 1, 0.45), 1.0)
	var kf := Vector2(sin(kayak.heading), -cos(kayak.heading))
	var kr := Vector2(cos(kayak.heading), sin(kayak.heading))
	draw_colored_polygon(PackedVector2Array([ac + kf * 5.5, ac - kf * 3.5 - kr * 3.0, ac - kf * 1.5, ac - kf * 3.5 + kr * 3.0]), Color("ffd166"))

func _draw_result() -> void:
	draw_rect(Rect2(48, 64, W - 96, 76), Color(0, 0.1, 0.2, 0.75))
	var font := ThemeDB.fallback_font
	var t := "Chegou à praia!"
	draw_string(font, Vector2(0, 80), t, HORIZONTAL_ALIGNMENT_CENTER, W, 11, Color("ffd166"))
	var tm := "Tempo: %d:%02d" % [floori(trip_time / 60.0), int(trip_time) % 60]
	draw_string(font, Vector2(0, 100), tm, HORIZONTAL_ALIGNMENT_CENTER, W, 8)
	draw_string(font, Vector2(0, 112), "Batidas: %d" % bumps, HORIZONTAL_ALIGNMENT_CENTER, W, 8)
	if elapsed - arrived_time > 1.5:
		draw_string(font, Vector2(0, 150), "Barcos: Alstra Infinite", HORIZONTAL_ALIGNMENT_CENTER, W, 6, Color(1, 1, 1, 0.5))
		draw_string(font, Vector2(0, 130), "Z/X: de novo   ESC: mapa", HORIZONTAL_ALIGNMENT_CENTER, W, 8, Color(1, 1, 1, 0.8))
