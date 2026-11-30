extends RefCounted
# Cosmetic response scheduler for confirmed combat outcomes. It never writes to dungeon rules.
const MAX_ACTIVE_WAVES: int = 32
const MAX_TILES_PER_WAVE: int = 24
const LIFETIME: float = 0.48
const TILE_SIZE: float = 1.4
const FAMILIES: Array[String] = [
	"fire", "water", "electric", "grass", "rock", "psychic", "ice", "ground",
	"poison", "flying", "normal", "fighting", "bug", "ghost", "dragon", "dark",
	"steel", "fairy"
]
var _events: Array[Dictionary] = []
var dropped_waves: int = 0
var _sequence: int = 0

func clear() -> void:
	_events.clear()
	dropped_waves = 0
	_sequence = 0

func is_empty() -> bool:
	return _events.is_empty()

func active_events() -> Array[Dictionary]:
	return _events

func advance(delta: float) -> void:
	var step: float = maxf(0.0, delta)
	var alive: Array[Dictionary] = []
	for event in _events:
		event["age"] = float(event.get("age", 0.0)) + step
		if float(event.get("age", 0.0)) < float(event.get("duration", LIFETIME)):
			alive.append(event)
	_events = alive

func queue_wave(move_id: String, family: String, biome: int, results: Dictionary) -> bool:
	if move_id.is_empty() or not family in FAMILIES:
		return false
	var centers: Array[Vector3] = []
	for tile in results:
		var row: Variant = results[tile]
		if not row is Dictionary:
			continue
		var confirmed: int = int(row.get("damage", 0)) + int(row.get("effects", 0)) + int(row.get("heal", 0))
		if confirmed <= 0:
			continue
		var cell: Vector2i = tile
		centers.append(Vector3(float(cell.x) * TILE_SIZE, 0.025, float(cell.y) * TILE_SIZE))
		if centers.size() >= MAX_TILES_PER_WAVE:
			break
	if centers.is_empty():
		return false
	_sequence += 1
	if _events.size() >= MAX_ACTIVE_WAVES:
		_events.pop_front()
		dropped_waves += 1
	var seed_value: int = int(posmod(hash(move_id) + _sequence * 73 + biome * 19, 2147483647))
	_events.append({
		"move_id": move_id,
		"family": family,
		"biome": posmod(biome, 3),
		"centers": centers,
		"age": 0.0,
		"duration": LIFETIME,
		"seed": seed_value
	})
	return true
