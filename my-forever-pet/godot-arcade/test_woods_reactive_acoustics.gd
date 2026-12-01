extends SceneTree
# godot --headless --path my-forever-pet/godot-arcade --script res://test_woods_reactive_acoustics.gd
const Audio=preload("res://woods_soundscape.gd")
var checks:int=0
var failures:Array[String]=[]

func check(value:bool,message:String)->void:
	checks+=1
	if not value:failures.append(message)

func _initialize()->void:
	var image:=Image.create(4,3,false,Image.FORMAT_RG8)
	image.fill(Color.BLACK)
	image.set_pixel(0,0,Color(1,0,0))
	image.set_pixel(2,1,Color(.8,.9,0))
	var scope:Dictionary={"rect":Vector4(-2,-3,8,6),"clock":Vector4(0,0,0,1),"response":Vector4(.85,-1,.7,.4)}
	var early:=Vector3(-1,0,-2)
	var late:=Vector3(3,0,0)
	var excluded:=Vector3(1,0,-2)
	var outside:=Vector3(6,0,0)
	for frame in range(101):
		scope.clock=Vector4(float(frame)/100.0,0,0,1)
		var a:=Audio.scope_reaction(early,scope,image)
		var b:=Audio.scope_reaction(late,scope,image)
		check(Audio.scope_reaction(excluded,scope,image)==Vector3.ZERO,"unaffected cell silent")
		check(Audio.scope_reaction(outside,scope,image)==Vector3.ZERO,"outside scope silent")
		check(a.is_finite() and b.is_finite(),"finite response")
		if frame<=59:check(b==Vector3.ZERO,"no reaction before wave arrival")
		if frame>=22:check(a.x>.8 and a.y>.95,"early cell reaches full response")
		if frame>=83:check(b.x>.6 and b.y>.75,"delayed cell reacts")
	scope.clock=Vector4(1,0,0,0)
	check(Audio.scope_reaction(early,scope,image)==Vector3.ZERO,"inactive scope")
	check(Audio.scope_reaction(early,{},null)==Vector3.ZERO,"missing scope")
	scope.clock=Vector4(1,0,0,1)
	var site:Dictionary={"at":early,"heat":1.4,"response":Vector4(.68,-.7,1.2,.4)}
	var merged:=Audio.environmental_reaction(early,scope,image,[site,site])
	check(merged.is_equal_approx(Vector3.ONE),"overlap clamps without summing")
	check(Audio.environmental_reaction(early,scope,image,[site])==merged,"duplicate local site does not amplify")
	check(Audio.environmental_reaction(Vector3(20,0,20),{},null,[site])==Vector3.ZERO,"remote site does not react")
	check(Audio.environmental_reaction(early,{},null,[site]).is_equal_approx(Vector3(1,.7,1)),"confirmed local response")
	var neutral:=Audio.cascade_acoustic_target(Vector3.ZERO)
	check(neutral.is_equal_approx(Vector3(1,3900,1)),"neutral waterfall")
	check(Audio.cascade_acoustic_target(Vector3(1,0,0)).y>neutral.y,"heat brightens waterfall")
	check(Audio.cascade_acoustic_target(Vector3(0,0,1)).x>neutral.x,"water increases intensity")
	for x in range(11):
		for y in range(11):
			for z in range(11):
				var target:=Audio.cascade_acoustic_target(Vector3(x,y,z)/10.0)
				check(target.x>=1.0 and target.x<=1.321,"bounded amplitude")
				check(target.y>=3900.0 and target.y<=7100.0,"bounded cutoff")
				check(target.z>=.974 and target.z<=1.046,"bounded pitch")
	print("KINDRIA_A44_7_REACTIVE_ACOUSTICS checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)
