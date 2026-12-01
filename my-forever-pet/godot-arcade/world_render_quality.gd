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
