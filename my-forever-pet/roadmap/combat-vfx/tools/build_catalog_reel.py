"""Build the labeled two-still, dry-Foley review of every move, with elemental chapters."""
import argparse
import json
import subprocess
import sys
import tempfile
import wave
from array import array
from itertools import groupby
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

RATE = 22050
SAMPLES_PER_CARD = RATE * 3 // 2
FAMILIES = {
    'fire': 'Fuego', 'water': 'Agua', 'grass': 'Planta', 'electric': 'Eléctrico',
    'ice': 'Hielo', 'fighting': 'Lucha', 'poison': 'Veneno', 'ground': 'Tierra',
    'flying': 'Volador', 'psychic': 'Psíquico', 'bug': 'Bicho', 'rock': 'Roca',
    'ghost': 'Fantasma', 'dragon': 'Dragón', 'dark': 'Siniestro', 'steel': 'Acero',
    'fairy': 'Hada', 'normal': 'Normal',
}


def card(captures, move, ordinal, destination, title, label):
    image = Image.new('RGB', (1080, 414), '#101b27')
    draw = ImageDraw.Draw(image)
    draw.text((16, 17), move['name'], font=title, fill='white')
    detail = f"{FAMILIES[move['family']]}   ·   {ordinal}/589"
    draw.text((1064, 23), detail, anchor='ra', font=label, fill='#ebcd88')
    for column, phase in enumerate(('cast', 'contact')):
        with Image.open(captures / f"{move['id']}-{phase}.jpg") as shot:
            if shot.size != (540, 300):
                raise ValueError(f"Unexpected capture dimensions for {move['id']}")
            image.paste(shot, (540 * column, 65))
    draw.line((540, 65, 540, 365), fill='#ebcd88')
    draw.text((16, 377), 'Lanzamiento', font=label, fill='white')
    result = 'Efecto' if move['category'] == 'status' else 'Impacto'
    draw.text((556, 377), result, font=label, fill='white')
    image.save(destination, quality=93)


def mix_cue(samples, path, start, gain):
    with wave.open(str(path), 'rb') as wav:
        if (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) != (1, 2, RATE):
            raise ValueError(f'Unexpected PCM format in {path}')
        cue = array('h', wav.readframes(wav.getnframes()))
    if sys.byteorder != 'little':
        cue.byteswap()
    for index, value in enumerate(cue[:len(samples)-start]):
        samples[start+index] = max(-32767, min(32767, samples[start+index] + round(value*gain)))


def build(captures, audio, output):
    metadata = json.loads((captures/'capture.json').read_text())
    moves = sorted(metadata['moves'], key=lambda m: (list(FAMILIES).index(m['family']), m['name'], m['id']))
    if not metadata['gallery_crops'] or len({m['id'] for m in moves}) != 589 or len(moves) != 589:
        raise ValueError('Expected exactly two original review stills for each of 589 moves')
    if {m['family'] for m in moves} != FAMILIES.keys():
        raise ValueError('Missing elemental family')
    title = ImageFont.truetype('DejaVuSans-Bold.ttf', 32)
    label = ImageFont.truetype('DejaVuSans.ttf', 20)
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        with wave.open(str(work/'foley.wav'), 'wb') as stem:
            stem.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
            for index, move in enumerate(moves):
                card(captures, move, index+1, work/f'{index:04}.jpg', title, label)
                samples = array('h', [0]) * SAMPLES_PER_CARD
                mix_cue(samples, audio/f"{move['id']}-launch.wav", 0, 0.70)
                if move['id'] != 'eos_254':
                    phase = 'status' if move['category']=='status' else 'impact'
                    mix_cue(samples, audio/f"{move['id']}-{phase}.wav", RATE//2, 0.82)
                if sys.byteorder != 'little':
                    samples.byteswap()
                stem.writeframesraw(samples.tobytes())
        chapters = [';FFMETADATA1', 'title=Kindria · Catálogo de movimientos']
        first = 0
        for family, group in groupby(moves, key=lambda m: m['family']):
            end = first + sum(1 for _ in group)
            chapters.extend(['[CHAPTER]', 'TIMEBASE=1/1000', f'START={1500*first}',
                             f'END={1500*end}', f'title={FAMILIES[family]}'])
            first = end
        (work/'chapters.txt').write_text('\n'.join(chapters)+'\n')
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-framerate', '2/3', '-i',
                        str(work/'%04d.jpg'), '-i', str(work/'foley.wav'), '-i', str(work/'chapters.txt'),
                        '-map', '0:v', '-map', '1:a', '-map_metadata', '2', '-map_chapters', '2',
                        '-r', '6', '-c:v', 'libx264', '-threads', '3', '-preset', 'veryfast', '-crf', '19',
                        '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '80k', '-movflags', '+faststart',
                        str(output)], check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ('captures','audio','output'):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    build(args.captures,args.audio,args.output)
