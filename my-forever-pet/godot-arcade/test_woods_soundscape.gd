extends SceneTree
# Run: godot --headless --path my-forever-pet/godot-arcade --script res://test_woods_soundscape.gd
const Soundscape=preload("res://woods_soundscape.gd")
class TestDungeon extends Node:
	var world:Node3D
	var pet:Node3D
	var woods_atmosphere_bounds:Array[AABB]=[]
	var cascade_sounds:Array[AudioStreamPlayer3D]=[]

var failures:Array[String]=[]
var checks:int=0

func _initialize()->void:
	call_deferred("verify")

func check(value:bool,message:String)->void:
	checks+=1
	if not value:failures.append(message)

func verify()->void:
	var scene:=TestDungeon.new()
	root.add_child(scene)
	scene.world=Node3D.new()
	scene.add_child(scene.world)
	scene.pet=Node3D.new()
	scene.world.add_child(scene.pet)
	scene.woods_atmosphere_bounds=[
		AABB(Vector3(-.5,0,-.5),Vector3.ONE),
		AABB(Vector3(3,1,0),Vector3.ONE),
		AABB(Vector3(-6,0,1),Vector3.ONE),
		AABB(Vector3(12,0,0),Vector3.ONE),
		AABB(Vector3(20,0,0),Vector3.ONE)]
	var near:=Soundscape.nearby_anchors(scene.woods_atmosphere_bounds,Vector3.ZERO)
	check(near.size()==2,"only authored nearby anchors")
	for point in near:
		var d:=Vector2(point.x,point.z).length_squared()
		check(d>=4.0 and d<=81.0,"anchor radius")
	var far:=Soundscape.distant_anchors(scene.woods_atmosphere_bounds,Vector3.ZERO)
	check(far.size()==1,"distant authored anchor only")
	check(Soundscape.depth_profile(14.0).x<Soundscape.depth_profile(3.0).x,"distant audio quieter")
	check(Soundscape.depth_profile(14.0).y<Soundscape.depth_profile(3.0).y,"distant audio darker")
	var previous:=Soundscape.depth_profile(0.0)
	for i in range(1,181):
		var profile:=Soundscape.depth_profile(float(i)/10.0)
		check(profile.x<=previous.x+.00001 and profile.y<=previous.y+.001,"monotonic distance response")
		previous=profile
	for hour in range(1441):
		var h:float=float(hour)/60.0
		var mix:Vector3=Soundscape.mix_for_hour(h)
		check(mix.is_finite() and mix.x>=0.0 and mix.y>=0.0 and mix.z>=0.0,"valid hourly gain")
	check(Soundscape.mix_for_hour(0.0).is_equal_approx(Soundscape.mix_for_hour(24.0)),"midnight continuity")
	check(Soundscape.mix_for_hour(12.0).y>Soundscape.mix_for_hour(12.0).z,"daytime birds")
	check(Soundscape.mix_for_hour(0.0).z>Soundscape.mix_for_hour(0.0).y,"nighttime insects")
	check(Soundscape.cascade_mix(true)<Soundscape.cascade_mix(false),"combat cascade duck")
	for kind in range(4):
		var clip:=Soundscape.make_clip(kind)
		var pcm:PackedByteArray=clip.data
		check(clip.mix_rate==Soundscape.RATE,"correct PCM sample rate")
		check(pcm.size()>0 and pcm.size()%2==0,"valid PCM")
		var peak:int=0
		for index in range(0,pcm.size(),2):
			peak=maxi(peak,absi(pcm.decode_s16(index)))
		check(peak>0 and peak<=roundi(.85*32767.0),"non-silent bounded PCM")
		if kind==0:
			check(clip.loop_mode==AudioStreamWAV.LOOP_FORWARD and clip.loop_end==pcm.size()/2,"wind loop bounds")
			check(absi(pcm.decode_s16(0)-pcm.decode_s16(pcm.size()-2))<8192,"wind seam bound")
		else:
			check(clip.loop_mode==AudioStreamWAV.LOOP_DISABLED,"one-shot not looped")
			check(absi(pcm.decode_s16(0))<128 and absi(pcm.decode_s16(pcm.size()-2))<128,"one-shot fade endpoints")
	var cascade:=AudioStreamPlayer3D.new()
	scene.world.add_child(cascade)
	cascade.stream=Soundscape.make_clip(0)
	scene.cascade_sounds.append(cascade)
	cascade.play()
	var audio:=Soundscape.new()
	scene.add_child(audio)
	audio.setup(42,12.0)
	check(audio.wind is AudioStreamPlayer,"wind bed stays non-spatial")
	check(audio.birds is AudioStreamPlayer3D and audio.crickets is AudioStreamPlayer3D and audio.leaves is AudioStreamPlayer3D,"three spatial voices")
	check(audio.spatial_root.get_parent()==scene.world,"correct 3D world")
	check(audio.position_event(audio.birds,1),"authored bird position")
	check(audio.birds.global_position.y>=.15,"bird elevation")
	check(audio.position_event(audio.crickets,2),"authored cricket position")
	check(audio.crickets.global_position.y<=.65,"ground insect elevation")
	scene.pet.position=Vector3(100,0,100)
	check(not audio.position_event(audio.leaves,3),"do not invent remote emitters")
	scene.pet.position=Vector3.ZERO
	for i in range(32):audio.advance(.25,true)
	check(cascade.volume_db<-26.0,"cascade volume ducks")
	for i in range(32):audio.advance(.25,false)
	check(cascade.volume_db>-24.0,"cascade recovers after combat")
	audio.set_active(false)
	check(not cascade.playing and cascade.has_meta("woods_suspended_phase"),"cascade suspension stops source")
	var new_cascade:=AudioStreamPlayer3D.new()
	scene.world.add_child(new_cascade)
	new_cascade.stream=Soundscape.make_clip(0)
	scene.cascade_sounds.append(new_cascade)
	new_cascade.play()
	audio.set_active(false)
	check(not new_cascade.playing and new_cascade.has_meta("woods_suspended_phase"),"new floor source suspended")
	check(not audio.running and not audio.wind.playing,"bed suspension")
	audio.set_active(true)
	check(cascade.playing and audio.running and not cascade.has_meta("woods_suspended_phase"),"resume audio")
	check(new_cascade.playing and not new_cascade.has_meta("woods_suspended_phase"),"new floor source resumes")
	var spatial:=audio.spatial_root
	audio.free()
	await process_frame
	check(not is_instance_valid(spatial),"spatial emitters freed")
	scene.free()
	print("KINDRIA_A44_5_SOUND checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)
