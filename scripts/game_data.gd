class_name GameData
extends Object
## Dados compartilhados do mundo (Baía de Itacuruçá) e das 6 rotas do mapa.

const ROUTES := [
	{
		"id": 1,
		"name": "1. Itacuruçá -> Ponta Leste",
		"distance_m": 1200.0,
		"from": Vector2(0.725, 0.155),
		"to": Vector2(0.830, 0.305),
	},
	{
		"id": 2,
		"name": "2. Ponta Leste -> Ilha Jardim",
		"distance_m": 2000.0,
		"from": Vector2(0.830, 0.305),
		"to": Vector2(0.665, 0.465),
	},
	{
		"id": 3,
		"name": "3. Ilha Jardim -> Praia Grande",
		"distance_m": 2200.0,
		"from": Vector2(0.665, 0.465),
		"to": Vector2(0.835, 0.635),
	},
	{
		"id": 4,
		"name": "4. Praia Grande -> Sul da Ilha",
		"distance_m": 2400.0,
		"from": Vector2(0.835, 0.635),
		"to": Vector2(0.545, 0.615),
	},
	{
		"id": 5,
		"name": "5. Sul da Ilha -> Muriqui",
		"distance_m": 4500.0,
		"from": Vector2(0.545, 0.615),
		"to": Vector2(0.060, 0.135),
	},
	{
		"id": 6,
		"name": "6. Muriqui -> Itacuruçá",
		"distance_m": 4000.0,
		"from": Vector2(0.060, 0.135),
		"to": Vector2(0.725, 0.155),
	},
]

static var selected_index := 0
static var fast_distance := false   # false = 1x (normal), true = 2x (contagem rápida)

static func current_route() -> Dictionary:
	return ROUTES[clampi(selected_index, 0, ROUTES.size() - 1)]
