#!/usr/bin/env bash
# Reproduce the exact licensed mobile candidate set in a fresh checkout.
set -euo pipefail
game="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
dest="$game/assets/a35_candidates"
test ! -e "$dest"
python3 "$game/import_whisperwood_cc0.py" --output "$work/source"
python3 "$game/import_whisperwood_polyhaven.py" "$work/ground-source"
python3 "$game/select_whisperwood_understory.py" "$work/source" "$work/plant-source"
for kind in tree ground plant rock; do
  case "$kind" in
    tree) input="$work/source"; script=prepare_whisperwood_trees.py ;;
    ground) input="$work/ground-source"; script=prepare_whisperwood_trees.py ;;
    plant) input="$work/plant-source"; script=prepare_whisperwood_trees.py ;;
    rock) input="$work/ground-source"; script=split_whisperwood_rocks.py ;;
  esac
  blender -b -t 4 --python-exit-code 1 -P "$game/$script" -- "$input" "$work/$kind-raw"
  /usr/bin/python3 "$game/optimize_whisperwood_glb.py" "$work/$kind-raw" "$work/$kind-mobile"
done
python3 - "$work" "$dest" <<'PY'
import pathlib,json,hashlib,shutil,sys,os
work,dest=map(pathlib.Path,sys.argv[1:])
groups={
 'tree':['commontree'+str(i) for i in range(1,6)]+['pine1','pine5'],
 'ground':['root_cluster_01','tree_stump_02'],
 'plant':['under_fern1','under_shrub1']+['under_flower'+str(i) for i in range(1,6)]+['under_fungus'+str(i) for i in range(1,3)]+['under_grass'+str(i) for i in range(1,5)],
 'rock':['mossrock'+str(i) for i in range(1,7)]
}
dest.mkdir()
rows=[]
for group,ids in groups.items():
    folder=work/(group+'-mobile')
    manifest=json.loads((folder/'trees.json').read_text())
    by_id={r['id']:r for r in manifest['candidates']}
    assert manifest['provenance']['license']=='CC0-1.0'
    for key in ids:
        r=by_id[key]
        p=folder/r['file']
        assert hashlib.sha256(p.read_bytes()).hexdigest()==r['sha256']
        shutil.copyfile(p,dest/p.name)
        rows.append({'group':group,'author':manifest['provenance']['author'],'license':'CC0-1.0','id':key,'file':p.name,'bytes':r['bytes'],'sha256':r['sha256'],'triangles':r['triangles_mobile']})
assert len(rows)==28 and len({r['id'] for r in rows})==28
size=sum(r['bytes'] for r in rows)
assert size<=22*1024*1024,size
report={'source_commit':os.environ.get('GITHUB_SHA',''),'candidate_only':True,'physical_android_tested':False,'total_glb_bytes':size,'models':rows}
(dest/'manifest.json').write_text(json.dumps(report,indent=2)+'\n')
print('KINDRIA_A35_MOBILE_ASSETS_PASS models=28 bytes='+str(size))
PY
