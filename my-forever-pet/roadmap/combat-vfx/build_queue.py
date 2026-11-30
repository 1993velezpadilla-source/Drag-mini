"""Export the complete real move catalog as a VFX work queue, never gameplay data."""
from pathlib import Path
from collections import Counter
import json
root = Path(__file__).resolve().parents[2]
lines = (root / 'godot-arcade/dungeon_rules.gd').read_text().splitlines()
moves = {}
for name in ('MOVE_LIBRARY', 'DEV_NATIVE_MOVES'):
    prefix = f'const {name}='
    rows = json.loads(next(line[len(prefix):] for line in lines if line.startswith(prefix)))
    if moves.keys() & rows.keys():
        raise ValueError('duplicate runtime move ID')
    moves.update(rows)
if len(moves) != 589:
    raise ValueError(f'catalog changed: {len(moves)}; review the migration scope')
recipes = json.loads((root / 'godot-arcade/combat_vfx_recipes.gd').read_text().split('const MOVES: Dictionary = ', 1)[1])
if recipes.keys() != moves.keys():
    raise ValueError('visual recipes must cover the exact runtime catalog')
for key, move in moves.items():
    if recipes[key]['family'] != move['type'] or recipes[key]['name'] != move['name']:
        raise ValueError('visual recipe drift: ' + key)
revision = int((root / 'godot-arcade/combat_vfx_3d.gd').read_text().split('const VISUAL_REVISION: int = ', 1)[1].splitlines()[0])
direction_path = Path(__file__).with_name('aaa-art-direction.json')
direction = json.loads(direction_path.read_text()) if direction_path.exists() else {'moves': {}}
authored = direction['moves']
if not set(authored).issubset(moves):
    raise ValueError('AAA direction contains unknown move IDs')
def art_status(key):
    if key in authored:
        return authored[key]
    return dict(original_implementation_preserved=True, foundation_upgraded=False,
                individual_redesign_implemented=False, runtime_integrated=True,
                technical_validation='prior_revision_only', visual_evidence=[],
                artistic_review='pending', artistically_approved=False,
                performance_validation='physical_android_pending',
                sound_identity='individual_review_pending')
queue = {
    'phase': 'Kindria Combat VFX Remaster',
    'total_moves': len(moves),
    'art_approved_moves': 0,
    'current_visual_revision': revision,
    'aaa_individual_iterations': len(authored),
    'aaa_artistically_approved': sum(bool(m.get('artistically_approved', False)) for m in authored.values()),
    'approved_reference_revision': 2,
    'approved_reference_moves': 6,
    'implemented_revision_pending_art_review': len(recipes),
    'reference_choreographies': sum(r['reference'] for r in recipes.values()),
    'additional_hero_choreographies': sum(bool(r['hero']) for r in recipes.values()),
    'semantic_recipe_choreographies': sum(not r['reference'] and not r['hero'] for r in recipes.values()),
    'queued_moves': len(moves)-len(recipes),
    'family_counts': dict(sorted(Counter(m['type'] for m in moves.values()).items())),
    'meaning': 'All IDs route to real-time 3D geometry: six reference choreographies, twelve additional hero effects and move-specific semantic recipes. Implementation and geometry tests are not artistic acceptance or physical Android certification.',
    'moves': [dict(id=key, name=m['name'], family=m['type'], category=m['category'], pattern=m['pattern'],
                   source_mode=m.get('mode'), design=recipes[key]['design'], form=recipes[key]['form'],
                   status='revision_'+str(int(authored[key].get('visual_revision',6)) if key in authored else 5)+'_implemented_review_pending',
                   aaa=art_status(key))
              for key,m in sorted(moves.items(), key=lambda pair:(pair[1]['type'],pair[1]['name'],pair[0]))]
}
output = Path(__file__).with_name('catalog.json')
output.write_text(json.dumps(queue,ensure_ascii=False,indent=2)+'\n')
print(f'KINDRIA_VFX_QUEUE total={len(moves)} implemented={len(recipes)} queued={len(moves)-len(recipes)} approved_reference=6 current_revision={revision} art_approved=0')
