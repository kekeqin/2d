"""Rebuild the bundled CJK font and original synthesized UI sounds.

Run with fonttools installed. The original Noto font is retained under OFL.
"""
from pathlib import Path
import math
import struct
import wave
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.tools/python'))
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools import subset

def prepare_font():
    text = ''.join(p.read_text(encoding='utf-8') for p in (ROOT / 'main').glob('*') if p.suffix in {'.lua', '.gui_script'})
    chars = ''.join(sorted(set(text) | set(chr(i) for i in range(32, 127))))
    font = instantiateVariableFont(TTFont(ROOT / 'assets/fonts/NotoSansSC.ttf'), {'wght': 400}, inplace=True)
    missing = set(chars) - set(map(chr, font.getBestCmap())) - {'\n', '\t', '\r'}
    if missing:
        raise ValueError(f'Font missing characters: {missing}')
    options = subset.Options()
    options.name_IDs = ['*']
    subsetter = subset.Subsetter(options=options)
    subsetter.populate(text=chars)
    subsetter.subset(font)
    # Rename the modified subset to avoid reserved font names.
    for record in font['name'].names:
        if record.nameID in {1, 3, 4, 6, 16}:
            record.string = ('SliceDemoCJK' if record.nameID == 6 else 'Slice Demo CJK').encode(record.getEncoding())
    font.save(ROOT / 'assets/fonts/SliceDemoCJK.ttf')
    (ROOT / 'assets/fonts/main.font').write_text('''font: "/assets/fonts/SliceDemoCJK.ttf"
material: "/builtins/fonts/font-df.material"
size: 32
output_format: TYPE_DISTANCE_FIELD
all_chars: true
cache_width: 1024
cache_height: 1024
''', encoding='utf-8')
    print(f'Font generated: {len(chars)} characters')

def prepare_sounds():
    folder = ROOT / 'assets/audio'
    folder.mkdir(exist_ok=True)
    sounds = {'measure': (660, 990), 'interact': (440,), 'evidence': (523, 659, 784),
              'door': (220, 330), 'slice': (330, 660, 990), 'warning': (196, 185, 174)}
    for name, notes in sounds.items():
        samples = bytearray()
        rate, duration = 44100, 0.11
        for freq in notes:
            for i in range(int(rate * duration)):
                t = i / rate
                envelope = min(1, t / 0.008) * max(0, 1 - t / duration) ** 2
                value = 0.24 * envelope * (math.sin(math.tau * freq * t) + 0.15 * math.sin(math.tau * freq * 2 * t))
                samples.extend(struct.pack('<h', int(value * 32767)))
        with wave.open(str(folder / f'{name}.wav'), 'wb') as output:
            output.setparams((1, 2, rate, 0, 'NONE', 'not compressed'))
            output.writeframes(samples)
        (folder / f'{name}.sound').write_text(f'sound: "/assets/audio/{name}.wav"\nlooping: 0\ngain: 0.6\n', encoding='utf-8')
    print(f'Generated {len(sounds)} original sounds')

if __name__ == '__main__':
    prepare_font()
    prepare_sounds()
