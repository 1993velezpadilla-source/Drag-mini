extends RefCounted
# A44.16: 2K/4K long-edge render targets, retaining playable field aspect.
static func target_size(logical:Vector2,native_scale:float,mode:int)->Vector2i:
	var safe:=logical.max(Vector2.ONE)
	var longest:float=maxf(safe.x,safe.y)
	var edge:float=clampf(longest*maxf(native_scale,1.0),2.0,3840.0)
	if mode==1:edge=2560.0
	elif mode==2:edge=3840.0
	var result:=safe*(edge/longest)
	return Vector2i(maxi(2,roundi(result.x)),maxi(2,roundi(result.y)))

# Shared by touch ray picking and projected aim markers.
static func field_to_render(point:Vector2,field:Vector2,target:Vector2i)->Vector2:
	return point*Vector2(target)/field.max(Vector2.ONE)

static func render_to_field(point:Vector2,field:Vector2,target:Vector2i)->Vector2:
	return point*field/Vector2(target).max(Vector2.ONE)

# Right-aligned portrait menu with a bounded scrolling body. The surrounding
# tactical field, fixed header and move dock never change size.
static func portrait_settings_rect(screen:Vector2)->Rect2:
	var safe:=screen.max(Vector2(16.0,16.0))
	var width:float=minf(290.0,safe.x-16.0)
	var top:float=minf(74.0,safe.y*.18)
	var height:float=minf(510.0,safe.y-top-8.0)
	return Rect2(Vector2(safe.x-width-8.0,top),Vector2(width,height))
