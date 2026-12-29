"""Decode the user's standalone random skirmish terrain data for the Godot map baker."""
from pathlib import Path
import base64, configparser, json, struct, sys
sys.path.insert(0, str(Path(__file__).with_name("map_lib")))
import lzokay

def unpack(section):
    data=base64.b64decode("".join(section[k] for k in sorted(section,key=int)))
    out=bytearray()
    pos=0
    while pos<len(data):
        size,raw=struct.unpack_from("<HH",data,pos)
        pos+=4
        if not size or not 0<raw<=8192 or pos+size>len(data):
            raise ValueError("Bad map chunk")
        out.extend(lzokay.decompress(bytes(data[pos:pos+size]),raw))
        pos+=size
    return out

def read_map(path):
    m=configparser.ConfigParser(interpolation=None,strict=False)
    m.read(path,encoding="latin-1")
    world=unpack(m["IsoMapPack5"])
    cells=list(struct.iter_unpack("<HHIBBB",world[:len(world)//11*11]))
    if len(cells)!=32604 or len(world)%11 not in (0,4):
        raise ValueError("Unexpected layout for the winter scenario")
    coords=lambda x,y: (x-y+120,(x+y-134)/2)
    def unpack_pos(s):
        v=int(s)
        return coords(v%1000,v//1000)
    data=dict(tiles=[[x,y,*coords(x,y),tile,sub,h] for x,y,tile,sub,h,_ in cells],
        trees=[unpack_pos(k) for k,t in m['Terrain'].items() if t.startswith("TREE")],
        towns=[coords(*map(int,s.split(",")[3:5])) for s in m["Structures"].values()],
        starts=[unpack_pos(m['Waypoints'][str(i)]) for i in range(8)])
    Path(__file__).with_name('snow_data.json').write_text(json.dumps(data,separators=(',',':')))
    print(len(cells),"cells,",len(data["towns"]),"structures,",len(data["starts"]),"starts")

if __name__=="__main__":
    read_map(Path(sys.argv[1]))
