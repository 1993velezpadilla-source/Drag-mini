extends SceneTree

const Dungeon = preload("res://dungeon_view.gd")

func _initialize() -> void:
	var view := Dungeon.new()
	var casts := 0
	var failures := 0
	for id in Dungeon.CombatVFX3D.MOVE_STYLE:
		if view.tile_cast_kind(id).is_empty(): continue
		for aim in Dungeon.Rules.DIR8:
			for distance in [1, 3]:
				var endpoint: Vector2i = aim * distance
				view.set_combat_facing(aim)
				view.begin_player_cast_pose({"fx": id, "from": Vector2i.ZERO, "to": endpoint, "path": [aim, endpoint]})
				var route: Array = view.player_tile_cast.points
				var leg := view.tile_cast_sample(route, view.tile_cast_kind(id), 0.9, view.player_cast_impact)
				var home := view.tile_cast_sample(route, view.tile_cast_kind(id), 1.0, view.player_cast_impact)
				view.finish_tile_cast()
				if view.facing != aim or Vector3(leg.motion).dot(Vector3(aim.x, 0, aim.y).normalized()) < 0.99 or not leg.returning or not Vector3(home.position).is_equal_approx(route[0]):
					failures += 1
				casts += 1
	view.free()
	print("KINDRIA_TILE_CAST_FACING casts=", casts, " failures=", failures)
	quit(0 if failures == 0 and casts > 0 else 1)
