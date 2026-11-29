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
authored = dict(zip(('eos_053','eos_308','eos_129','eos_182','eos_028','eos_234'),
                    ('furnace_breath','pressure_crown','sky_splinter','briar_lash','quarry_comet','thought_prism')))
queue = {
    'phase': 'Kindria Combat VFX Remaster',
    'total_moves': len(moves),
    'art_approved_moves': 0,
    'current_visual_revision': 3,
    'approved_reference_revision': 2,
    'approved_reference_moves': 6,
    'implemented_revision_pending_art_review': len(authored),
    'queued_moves': len(moves)-len(authored),
    'family_counts': dict(sorted(Counter(m['type'] for m in moves.values()).items())),
    'meaning': 'A queue entry is not an implemented VFX. Every remaining move needs its own authored choreography and visual review.',
    'moves': [dict(id=key, name=m['name'], family=m['type'], category=m['category'], pattern=m['pattern'],
                   source_mode=m.get('mode'), design=authored.get(key),
                   status='revision_3_implemented_review_pending' if key in authored else 'queued')
              for key,m in sorted(moves.items(), key=lambda pair:(pair[1]['type'],pair[1]['name'],pair[0]))]
}
output = Path(__file__).with_name('catalog.json')
output.write_text(json.dumps(queue,ensure_ascii=False,indent=2)+'\n')
print(f'KINDRIA_VFX_QUEUE total={len(moves)} authored_revision={len(authored)} queued={len(moves)-len(authored)} approved_reference=6 current_revision=3 art_approved=0')
