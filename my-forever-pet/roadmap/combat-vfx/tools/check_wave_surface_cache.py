"""Historical A04 cache regression: compare both published R6 sources."""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[4]
PROJECT = ROOT / 'my-forever-pet/godot-arcade'
BASELINE = '54020274511982ecdc38290b54e4190a7679cf48'
OPTIMIZED = 'ea53d2f602dbdb275e1f6a39dd8e3b3d3b02b820'
SOURCE = 'my-forever-pet/godot-arcade/combat_vfx_phenomena.gd'
reference = subprocess.check_output(['git', 'show', f'{BASELINE}:{SOURCE}'], cwd=ROOT)
optimized = subprocess.check_output(['git', 'show', f'{OPTIMIZED}:{SOURCE}'], cwd=ROOT)
paths = []
try:
    with tempfile.NamedTemporaryFile(dir=PROJECT, prefix='_wave_reference_', suffix='.gd', delete=False) as f:
        f.write(reference)
        baseline_path = Path(f.name)
        paths.append(baseline_path)
    with tempfile.NamedTemporaryFile(dir=PROJECT, prefix='_wave_cached_', suffix='.gd', delete=False) as f:
        f.write(optimized)
        optimized_path = Path(f.name)
        paths.append(optimized_path)
    script = '''extends SceneTree
const VFX = preload("res://combat_vfx_3d.gd")
const Legacy = preload("res://BASELINE_FILE")
const CachedLegacy = preload("res://OPTIMIZED_FILE")
func _initialize() -> void: call_deferred("audit")
func fingerprint(renderer) -> String:
	var mesh: ArrayMesh = renderer.render_meshes["water"]
	if mesh.get_surface_count()==0: return "empty"
	var arrays: Array = mesh.surface_get_arrays(0)
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	for index in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
		hash_context.update(arrays[index].to_byte_array())
	return hash_context.finish().hex_encode()
func audit() -> void:
	var cached=VFX.new();var reference=VFX.new()
	root.add_child(cached);root.add_child(reference)
	reference.phenomena_renderer=Legacy.new()
	cached.phenomena_renderer=CachedLegacy.new()
	await process_frame
	var failures: int=0
	var checks: int=0
	for direction in [Vector3(0,0,-1),Vector3(1,0,-1),Vector3.RIGHT,Vector3(1,0,1),Vector3.BACK,Vector3(-1,0,1),Vector3.LEFT,Vector3(-1,0,-1)]:
		for phase in [0.05,0.2,0.4,0.54,0.55,0.60,0.85,0.99]:
			for hit in [false,true]:
				var target: Vector3=direction*1.4+Vector3.UP*0.58
				var cast: Dictionary={"id":"eos_219","age":phase*0.6,"duration":0.6,"profile":{"impact":0.55},"points":[Vector3.UP*0.58,target],"confirmed_targets":[target] if hit else []}
				cached.render_casts([cast]);reference.render_casts([cast])
				checks+=1
				if fingerprint(cached)!=fingerprint(reference): failures+=1
	print("KINDRIA_WAVE_CACHE_EQUIVALENCE checks=",checks," attributes=5 baseline=BASELINE_SHA failures=",failures)
	cached.queue_free();reference.queue_free()
	quit(0 if failures==0 else 1)
'''.replace('OPTIMIZED_FILE', optimized_path.name).replace('BASELINE_FILE', baseline_path.name).replace('BASELINE_SHA', BASELINE)
    with tempfile.NamedTemporaryFile(dir=PROJECT, prefix='_wave_comparison_', suffix='.gd', delete=False) as f:
        f.write(script.encode())
        script_path = Path(f.name)
        paths.append(script_path)
    result = subprocess.run([os.environ.get('GODOT', 'godot'), '--headless', '--path', str(PROJECT),
                             '--script', 'res://' + script_path.name], cwd=ROOT)
    raise SystemExit(result.returncode)
finally:
    for path in paths:
        path.unlink(missing_ok=True)
