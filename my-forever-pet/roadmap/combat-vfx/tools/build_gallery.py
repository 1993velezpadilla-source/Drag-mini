"""Arrange actual Godot crops into an indexed review; never synthesize VFX imagery."""
import argparse
import hashlib
import html
import json
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import zipfile

ROOT = Path(__file__).resolve().parents[3]
SOURCES = ["combat_vfx_accents.gd", "combat_vfx_score.gd", "combat_vfx_phenomena.gd", "combat_vfx_sculpted.gd", "combat_fire_audio.gd", "combat_vfx_3d.gd", "combat_vfx_catalog.gd", "combat_vfx_recipes.gd",
           "combat_vfx_surface.gdshader", "combat_vfx_fire.gdshader", "combat_vfx_water.gdshader",
           "combat_vfx_electric.gdshader", "combat_vfx_psychic.gdshader", "dungeon_view.gd", "capture_combat_vfx.gd"]

def font(size):
    for path in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf"):
        if Path(path).exists(): return ImageFont.truetype(path, size)
    return ImageFont.load_default()

def build(capture, output):
    data = json.loads((capture / "capture.json").read_text())
    assert data['gallery_crops'] and not data['physical_android']
    moves = sorted(data['moves'], key=lambda m:(m['family'],m['name'],m['id']))
    assert len({m['id'] for m in moves}) == len(moves)
    output.mkdir(parents=True, exist_ok=True)
    raw_captures = []
    for move in moves:
        for phase in ('cast', 'contact'):
            filename = f'{move["id"]}-{phase}.jpg'
            source = capture / filename
            if not source.is_file():
                raise FileNotFoundError(f'missing original Godot capture: {source}')
            raw_captures.append({
                'move_id': move['id'], 'name': move['name'], 'family': move['family'],
                'phase': phase, 'archive_path': filename,
                'size_bytes': source.stat().st_size,
                'sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
            })
    if len(raw_captures) != 2 * len(moves):
        raise ValueError('expected one cast and one contact capture per move')
    archive_name = 'kindria-vfx-589-original-captures.zip'
    archive = output / archive_name
    with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=1) as bundle:
        for item in raw_captures:
            bundle.write(capture / item['archive_path'], arcname=item['archive_path'])
    sheets = []
    for page, offset in enumerate(range(0, len(moves), 24), 1):
        group = moves[offset:offset+24]
        image = Image.new('RGB', (1080, 88 + ((len(group)+1)//2)*198), '#101a29')
        draw = ImageDraw.Draw(image)
        draw.text((16, 10), f'KINDRIA / COMBAT VFX / REVISION {data["visual_revision"]} / {page:02}', font=font(22), fill='#e4d4b2')
        draw.text((16, 42), f"Godot {data['engine'].split('-')[0]} - staged engine renders - CAST / CONTACT - no physical Android test", font=font(15), fill='#afc2cd')
        for i, move in enumerate(group):
            x=(i%2)*540; y=88+(i//2)*198
            label=f'{move["name"]} / {move["family"]} / {move["id"]}'
            draw.text((x+7,y), label[:64], font=font(15), fill='#ffffff')
            for column,phase in enumerate(('cast','contact')):
                source=capture / (move['id']+'-'+phase+'.jpg')
                with Image.open(source) as shot:
                    assert shot.size==(540,300), source
                    image.paste(shot.resize((270,150),Image.Resampling.LANCZOS),(x+column*270,y+24))
            draw.line((x+270,y+24,x+270,y+174),fill='#b6a07b')
            draw.text((x+7,y+177), move['design'].replace('_',' ')[:70], font=font(12), fill='#a8bac7')
        name=f'gallery-{page:02}.jpg'
        image.save(output/name, quality=92, optimize=True)
        sheets.append({'file':name,'moves':[m['id'] for m in group], 'sha256':hashlib.sha256((output/name).read_bytes()).hexdigest()})
    family_counts = {}
    for move in moves:
        family_counts[move['family']] = family_counts.get(move['family'], 0) + 1
    proof_video = output / 'kindria-18-families-proof.mp4'
    profile_export = Path(__file__).resolve().parents[1] / 'resolved-runtime-profiles.json'
    manifest={'visual_revision':data['visual_revision'],'moves':len(moves),'families':len(family_counts),
              'family_counts':dict(sorted(family_counts.items())),
              'actual_engine_frames':sum(m['frames'] for m in moves),'source_commit':os.environ.get('GITHUB_SHA'),
              'original_capture_count':len(raw_captures),
              'original_captures_archive':{
                  'file':archive_name,'size_bytes':archive.stat().st_size,
                  'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),
                  'entries':raw_captures,
              },
              'family_video':{
                  'file':proof_video.name,'size_bytes':proof_video.stat().st_size,
                  'sha256':hashlib.sha256(proof_video.read_bytes()).hexdigest(),
                  'moves':18,'families':18,'kind':'labeled representative family showcase',
              } if proof_video.is_file() else None,
              'resolved_profile_export':{
                  'file':'../resolved-runtime-profiles.json',
                  'size_bytes':profile_export.stat().st_size,
                  'sha256':hashlib.sha256(profile_export.read_bytes()).hexdigest(),
              } if profile_export.is_file() else None,
              'staged':True,'physical_android':False,'authored_biome_meshes':data['authored_biome_meshes'],
              'source_sha256':{name:hashlib.sha256((ROOT/'godot-arcade'/name).read_bytes()).hexdigest() for name in SOURCES},'sheets':sheets}
    (output/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    (output/'capture.json').write_text(json.dumps(data,indent=2)+'\n')
    cards=''.join(f'<figure><a href="{s["file"]}"><img loading="lazy" src="{s["file"]}" alt="VFX sheet {i+1}"></a><figcaption>{html.escape(", ".join(s["moves"]))}</figcaption></figure>' for i,s in enumerate(sheets))
    video = '<p><a href="kindria-18-families-proof.mp4">Watch the labeled 18-family showcase</a> (18 representative moves).</p>' if proof_video.is_file() else ''
    intro = (f'<h1>Kindria Combat VFX Remaster</h1><p>{len(moves)} moves across '
             f'{manifest["families"]} families. All {len(raw_captures)} original Godot captures '
             f'(cast and contact) are available in the <a href="{archive_name}">downloadable ZIP</a>. '
             'The contact sheets below group each move by family. Cast is left; contact is right. '
             'Renders use staged combat results and do not establish artistic approval or physical Android performance.</p>')
    (output/'index.html').write_text(
        '<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<title>Kindria VFX catalog</title><style>body{background:#101a29;color:#e7dcc7;font:16px system-ui;margin:20px auto;max-width:1100px}'
        'img{max-width:100%;height:auto}figure{margin:30px 0}figcaption{font-size:12px;color:#b9c8d1}a{color:#e7dcc7}</style>'
        +intro+video+cards+'</html>')
    print(f'KINDRIA_VFX_GALLERY moves={len(moves)} frames={manifest["actual_engine_frames"]} '
          f'captures={len(raw_captures)} sheets={len(sheets)} archive_bytes={archive.stat().st_size}')

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('capture',type=Path);parser.add_argument('output',type=Path)
    args=parser.parse_args();build(args.capture,args.output)
