extends SceneTree
# Export the real, resolved catalog for the visual recipe compiler. Read-only.
const Dungeon = preload("res://dungeon_view.gd")
const Rules = preload("res://dungeon_rules.gd")
var output: String = "user://combat-vfx-profiles.json"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	call_deferred("export_profiles")

func export_profiles() -> void:
	var view= Dungeon.new()
	var ids: Array=Rules.MOVE_LIBRARY.keys()+Rules.DEV_NATIVE_MOVES.keys()
	ids.sort()
	var rows: Array=[]
	for id in ids:
		rows.append({"id":id,"record":Rules.dev_move_record(id),"profile":view.combat_profile(id),"style":view.combat_style(id)})
	var file=FileAccess.open(output,FileAccess.WRITE)
	if file==null:
		view.free();push_error("Cannot write visual profile export: "+output);quit(2);return
	file.store_string(JSON.stringify(rows,"\t"));file.close()
	view.free()
	print("KINDRIA_VFX_PROFILE_EXPORT moves=",rows.size())
	quit(0 if rows.size()==589 else 1)
