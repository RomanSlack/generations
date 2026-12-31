# SVG -> signed distance map (16 bit packed in R,G) for shaders: bake_logo.py in.svg out.png
import sys, re, numpy as np, shapely
from svgelements import Path
from PIL import Image
N, HALF = 512, 0.75  # texture covers -0.75..0.75, mark is 1 unit wide
d = re.search(r'<path d="([^"]+)"', open(sys.argv[1]).read()).group(1)
shape = shapely.Polygon()
for sub in Path(d).as_subpaths():
    pts = []
    for seg in Path(sub):
        if type(seg).__name__ in ("Line", "Close"): pts.append(seg.end)
        elif type(seg).__name__ != "Move": pts += [seg.point(t) for t in np.linspace(0, 1, 12)[1:]]
        else: pts.append(seg.end)
    pts = [((p.x - 12) / 24, (12 - p.y) / 24) for p in pts if p is not None]
    shape = shape.symmetric_difference(shapely.Polygon(pts).buffer(0))
c = ((np.arange(N) + 0.5) / N * 2 - 1) * HALF
x, y = np.meshgrid(c, -c); P = shapely.points(x, y); shapely.prepare(shape)
s = shapely.distance(P, shape.boundary) * np.where(shapely.contains(shape, P), -1, 1)
v = np.round(np.clip(s + 0.5, 0, 1) * 65535).astype(np.uint16)
Image.fromarray(np.dstack([v >> 8, v & 255, np.zeros_like(v)]).astype(np.uint8)).save(sys.argv[2])
print("bounds", [round(b, 3) for b in shape.bounds], "area", round(shape.area, 3))
