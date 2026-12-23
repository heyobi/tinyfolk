# Shrinks the portraits drawn by the app (screenshots.yml with bake_run=true) into Tinyfolk/Portraits.
# Usage: python scripts/bake-portraits.py <downloaded artifact folder>
# Run it again whenever a character, an accessory or a stage picture changes.
import glob, os, sys
from PIL import Image
out = os.path.join(os.path.dirname(__file__), '..', 'Tinyfolk', 'Portraits')
os.makedirs(out, exist_ok=True)
n = size = 0
for f in sorted(glob.glob(os.path.join(sys.argv[1], '**', '[cs]-*-*.png'), recursive=True) + glob.glob(os.path.join(sys.argv[1], '**', 's-*.png'), recursive=True)):
    im = Image.open(f).convert('RGBA')
    p = os.path.join(out, os.path.basename(f))
    im.quantize(colors=255, method=Image.Quantize.FASTOCTREE).save(p, optimize=True)
    n += 1; size += os.path.getsize(p)
print(n, 'pictures,', size // 1024, 'KB')
