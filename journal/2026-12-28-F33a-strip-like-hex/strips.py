# strips.py OUT DIR START COUNT [DIR START COUNT ...]: frames of recordings from START ms on, one column for each group
import sys, os
from PIL import Image, ImageDraw
out, a = sys.argv[1], sys.argv[2:]
groups = []
for i in range(0, len(a), 3):
    d, start, n = a[i], int(a[i+1]), int(a[i+2])
    f = sorted(os.listdir(d)); t0 = int(f[0][:-4])
    pick = [x for x in f if int(x[:-4]) - t0 >= start][:n]
    ims = []
    for x in pick:
        im = Image.open(f'{d}/{x}').convert('RGB')
        im = im.crop((0, int(im.height*.785), im.width, int(im.height*.85)))
        ImageDraw.Draw(im).text((6, 2), f'{int(x[:-4])-t0-start} ms', fill=(255, 160, 60))
        ims.append(im)
    groups.append(ims)
w, h = groups[0][0].size
rows = max(map(len, groups))
sheet = Image.new('RGB', (len(groups)*(w+10), rows*(h+6)), (120, 144, 200))
for c, g in enumerate(groups):
    for r, im in enumerate(g): sheet.paste(im, (c*(w+10), r*(h+6)))
sheet.save(out)
