#!/usr/bin/env python3
"""Makes the mipmapped chenar crown textures from the owner's assets/props/chenar_front.png (left as it is):
  chenar_near.png (same size) for the near cards and chenar_far.png (256 px) for the far cards.
The leaf colour is bled into the clear pixels first, so mip levels do not turn pale or dark at the edges.
Needs pillow and numpy. Run from the repository root."""
from PIL import Image
import numpy as np
im = Image.open('assets/props/chenar_front.png').convert('RGBA')
a = np.array(im).astype(np.float32)
op = a[..., 3] > 128
a[~op, 0:3] = a[op][:, :3].mean(0)
bled = Image.fromarray(a.astype(np.uint8), 'RGBA')
bled.save('assets/props/chenar_near.png', optimize=True)
w = 256
h = round(im.size[1] * w / im.size[0])
bled.resize((w, h), Image.LANCZOS).save('assets/props/chenar_far.png', optimize=True)
