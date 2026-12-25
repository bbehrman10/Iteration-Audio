"""Embed the two recorded surfaces in the binary. No file access in the audio callback."""
from pathlib import Path
import sys
import wave
with Path(sys.argv[2]).open("w") as out:
    out.write('#include "Model.h"\nnamespace fd {\n')
    definitions = []
    for name in ["Hiss", "Dust"]:
        with wave.open(str(Path(sys.argv[1]) / (name + ".wav")), "rb") as wav:
            assert (wav.getframerate(), wav.getnchannels(), wav.getsampwidth()) == (32000, 2, 2)
            pcm = wav.readframes(wav.getnframes())
            definitions.append("{%s,%d}" % (name, wav.getnframes()))
        out.write('static const unsigned char %s[] =\n' % name)
        escaped = ['\\x%02x' % b for b in range(256)]
        for i in range(0, len(pcm), 1024):
            out.write('"' + ''.join(escaped[x] for x in pcm[i:i+1024]) + '"\n')
        out.write(';\n')
    out.write('const Surface textures[2]{' + ','.join(definitions) + '};\n}\n')
