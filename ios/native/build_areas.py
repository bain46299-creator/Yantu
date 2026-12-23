"""Optional. Rebuild the included local selection masks from the Natural Earth 5.1.1 archive.
Source https://naturalearth.s3.amazonaws.com/10m_cultural/ne_10m_admin_0_countries.zip
Usage: python3 build_areas.py ne_10m_admin_0_countries.zip
Requires pyshp and shapely. These data are never rendered on the map.
"""
import hashlib
from pathlib import Path
import sys
import shapefile
from shapely.geometry import shape

def generate(path):
    data = Path(path)
    if hashlib.sha256(data.read_bytes()).hexdigest() != 'ce1ac7036499a0edd641fbc093cd209a98f96a49d2eca8480aaacad35138a7f6':
        raise ValueError('Expected the Natural Earth 5.1.1 1:10m admin-0 countries archive.')
    source = shapefile.Reader(str(data))
    text = ['// Natural Earth 1:10m v5.1.1, public domain. Service selection only.']
    for code, name in [('CHN', 'China'), ('KOR', 'Korea')]:
        record = next(entry for entry in source.iterShapeRecords() if entry.record['ADM0_A3']==code)
        area = shape(record.shape.__geo_interface__)
        text.append('static const YTVertex YT' + name + 'Edges[] = {')
        lines = []
        for polygon in area.geoms:
            for ring in [polygon.exterior, *polygon.interiors]:
                vertices = [(round(lon*1000000), round(lat*1000000)) for lon,lat in ring.coords[:-1]]
                if len(vertices)>2:
                    lines.extend(vertices+[(0,0)])
        for i in range(0,len(lines),6):
            text.append(''.join('{%d,%d},'%vertex for vertex in lines[i:i+6]))
        text.append('};')
    Path(__file__).with_name('ServiceAreas.inc').write_text('\n'.join(text)+'\n')

if __name__ == '__main__':
    generate(sys.argv[1])
