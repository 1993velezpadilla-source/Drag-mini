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
	var empty_zone:=Soundscape.zone_sample(Vector3.ZERO,[],[])
	check(empty_zone==Vector2.ZERO,"open dry clearing")
	var canopy:Array=[Vector3(0,2,0),Vector3(1,3,0),Vector3(-1,2,0),Vector3(0,2,1),Vector3(0,2,-1)]
	var dense:=Soundscape.zone_sample(Vector3.ZERO,canopy,[])
	check(dense.x>.95 and dense.y==0.0,"dense dry canopy")
	var wet:=Soundscape.zone_sample(Vector3.ZERO,[],[Vector3(0,.3,0)])
	check(wet==Vector2(0,1),"open waterside")
	var mixed:=Soundscape.zone_sample(Vector3.ZERO,canopy,[Vector3(0,.3,0)])
	check(mixed.x>.95 and mixed.y==1.0,"wet canopy overlap")
	check(Soundscape.zone_sample(Vector3(30,0,30),canopy,[Vector3.ZERO])==Vector2.ZERO,"remote habitats do not leak")
	var open_gain:=Soundscape.zone_gains(empty_zone)
	var forest_gain:=Soundscape.zone_gains(dense)
	var wet_gain:=Soundscape.zone_gains(wet)
	check(open_gain.x>forest_gain.x,"exposed wind stronger")
	check(forest_gain.y>open_gain.y and forest_gain.w>open_gain.w,"canopy wildlife and leaves stronger")
	check(wet_gain.z>open_gain.z,"waterside insects stronger")
	var previous_zone:=mixed
	for i in range(1,201):
		var sample:=Soundscape.zone_sample(Vector3(float(i)*.1,0,0),canopy,[Vector3.ZERO])
		check(sample.x<=previous_zone.x+.001 and sample.y<=previous_zone.y+.001,"smooth departure from habitat")
		check(sample.distance_to(previous_zone)<.1,"no hard acoustic zone boundary")
		previous_zone=sample
	for x in range(11):
		for y in range(11):
			var gain:=Soundscape.zone_gains(Vector2(x,y)/10.0)
			check(gain.is_finite() and gain.x>=.719 and gain.x<=1.181 and gain.y>=.839 and gain.y<=1.131 and gain.z>=.879 and gain.z<=1.161 and gain.w>=.579 and gain.w<=1.251,"habitat gain bounded")
	var clear_reflection:=Soundscape.reflection_profile(Vector2.ZERO)
	var dense_reflection:=Soundscape.reflection_profile(Vector2(1,0))
	var wet_reflection:=Soundscape.reflection_profile(Vector2(1,1))
	check(clear_reflection.z<dense_reflection.z and dense_reflection.z<wet_reflection.z,"outdoor reflection density")
	check(Soundscape.reflection_profile(Vector2.ONE,true).z<wet_reflection.z,"combat reflection duck")
	for x in range(11):
		for y in range(11):
			var zone:=Vector2(x,y)/10.0
			for combat in [false,true]:
				var reflect:=Soundscape.reflection_profile(zone,combat)
				check(reflect.is_finite() and reflect.x>=.179 and reflect.x<=.501 and reflect.y>=.539 and reflect.y<=.851 and reflect.z>=0.0 and reflect.z<=.106 and reflect.w>=12.0 and reflect.w<=38.0,"bounded outdoor reverb")
	var noon_shadow:=Soundscape.Clock.woods_shadow_profile(12.0)
	var night_shadow:=Soundscape.Clock.woods_shadow_profile(0.0)
	check(noon_shadow.x>night_shadow.x and noon_shadow.w>night_shadow.w,"day and night shadow contrast")
	check(night_shadow.is_equal_approx(Soundscape.Clock.woods_shadow_profile(24.0)),"shadow midnight continuity")
	var previous_shadow:=night_shadow
	for minute in range(1441):
		var shadow:=Soundscape.Clock.woods_shadow_profile(float(minute)/60.0)
		check(shadow.is_finite() and shadow.x>=.45 and shadow.x<=.89 and shadow.y>=.044 and shadow.y<=.081 and shadow.z>=.279 and shadow.z<=.461 and shadow.w>=.47 and shadow.w<=1.001,"shadow profile bounds")
		check(shadow.distance_to(previous_shadow)<.04,"smooth local hour shadows")
		previous_shadow=shadow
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
	var original_bus_count:=AudioServer.get_bus_count()
	var master_effect_count:=AudioServer.get_bus_effect_count(0)
	var audio:=Soundscape.new()
	scene.add_child(audio)
	audio.setup(42,12.0)
	var nature_bus:=audio.nature_bus
	var nature_index:=AudioServer.get_bus_index(nature_bus)
	check(nature_index>0 and AudioServer.get_bus_count()==original_bus_count+1,"isolated nature bus")
	check(AudioServer.get_bus_effect_count(0)==master_effect_count,"Master DSP unchanged")
	check(audio.birds.bus==nature_bus and audio.crickets.bus==nature_bus and audio.leaves.bus==nature_bus and audio.wind.bus!=nature_bus,"isolated wildlife routing")
	check(AudioServer.get_bus_effect_count(nature_index)==1 and AudioServer.get_bus_effect(nature_index,0) is AudioEffectReverb,"actual reverb effect")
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
	check(cascade.bus==nature_bus,"cascade reflection routing")
	check(cascade.volume_db<-26.0,"cascade volume ducks")
	for i in range(32):audio.advance(.25,false)
	check(cascade.volume_db>-24.0,"cascade recovers after combat")
	audio.set_active(false)
	check(AudioServer.is_bus_mute(nature_index),"reflection tail muted when suspended")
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
	check(not AudioServer.is_bus_mute(nature_index),"reflection resumes")
	check(cascade.playing and audio.running and not cascade.has_meta("woods_suspended_phase"),"resume audio")
	check(new_cascade.playing and not new_cascade.has_meta("woods_suspended_phase"),"new floor source resumes")
	var spatial:=audio.spatial_root
	audio.free()
	await process_frame
	check(AudioServer.get_bus_count()==original_bus_count and AudioServer.get_bus_index(nature_bus)==-1,"nature bus released")
	check(AudioServer.get_bus_effect_count(0)==master_effect_count,"Master DSP still unchanged")
	check(not is_instance_valid(spatial),"spatial emitters freed")
	scene.free()
	print("KINDRIA_A44_5_SOUND checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)
