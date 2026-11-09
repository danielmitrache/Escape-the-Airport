"""New procedural UI texture assets; illustration is supplied separately by imagegen."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import math, random

OUT = Path(__file__).parent / 'shop-art'
OUT.mkdir(exist_ok=True)
rng = random.Random(42)

# Transparent diagonal bands: tiled inside the button, never rotated GUI frames.
im = Image.new('RGBA', (256,256))
d = ImageDraw.Draw(im)
for x in range(-512,512,110):
    d.polygon([(x,0),(x+38,0),(x+166,256),(x+128,256)], fill=(255,255,255,150))
    d.polygon([(x+48,0),(x+57,0),(x+185,256),(x+176,256)], fill=(255,255,255,62))
im.save(OUT/'diagonal.png')

# Transparent radial rays, fading toward the edge; intended for spinning behind merchandise.
im = Image.new('RGBA',(512,512))
d = ImageDraw.Draw(im)
for i in range(18):
    a=i*math.tau/18
    d.polygon([(256,256),(256+400*math.cos(a),256+400*math.sin(a)),
               (256+400*math.cos(a+.12),256+400*math.sin(a+.12))], fill=(255,255,255,170))
alpha=im.getchannel('A')
mask=Image.new('L',im.size)
pix=mask.load()
for y in range(512):
    for x in range(512):
        radius=math.hypot(x-256,y-256)/256
        pix[x,y]=int(255*max(0,1-radius)**.7)
from PIL import ImageChops
im.putalpha(ImageChops.multiply(alpha,mask))
im.save(OUT/'rays.png')

# Frosted charcoal glass, gray/olive bokeh reminiscent of a blurred game behind smoked glass.
im=Image.new('RGB',(1024,768),(48,51,49))
layer=Image.new('RGBA',im.size)
d=ImageDraw.Draw(layer)
for _ in range(36):
    x,y=rng.randrange(-100,1124),rng.randrange(-100,868)
    radius=rng.randrange(35,160)
    color=rng.choice([(80,108,67,85),(148,129,77,70),(90,112,125,85),(160,160,163,38)])
    d.ellipse((x-radius,y-radius,x+radius,y+radius), fill=color)
layer=layer.filter(ImageFilter.GaussianBlur(45))
im=Image.alpha_composite(im.convert('RGBA'),layer)
noise=Image.new('RGBA',im.size)
pixels=noise.load()
for y in range(im.height):
    for x in range(im.width):
        n=rng.randrange(170,256)
        pixels[x,y]=(n,n,n,rng.randrange(0,10))
im=Image.alpha_composite(im,noise)
im.save(OUT/'glass.png')

# Tiny sparkling stars tile; the same subtle grain can tint each saturated panel.
im=Image.new('RGBA',(256,256))
d=ImageDraw.Draw(im)
for x,y,r in [(30,38,13),(173,111,16),(80,204,9),(236,222,11)]:
    d.polygon([(x,y-r),(x+3,y-3),(x+r,y),(x+3,y+3),(x,y+r),(x-3,y+3),(x-r,y),(x-3,y-3)],fill=(255,255,255,100))
im.save(OUT/'sparkles.png')
print('Wrote diagonal, rays, glass, sparkles')
