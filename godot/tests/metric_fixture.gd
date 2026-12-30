extends SceneTree
# Build a repeatable stress fixture, never registered in the player's map menu.
# Keep the density, per-metre texture resolution and number of objectives fixed.
const Maps=preload("res://sim/map_catalog.gd")
const N:=5
const EDGE:=800

func _init():
	var src:=Maps.folder("freight")
	var folder:=ProjectSettings.globalize_path("res://../work/metric/100km")
	var lod:=folder+"/lod"
	var pages:=lod+"/surface3d"
	DirAccess.make_dir_recursive_absolute(pages)
	var raw:=Maps.read_json(src+"/map.json")
	raw.extent=EDGE*N
	for key in ["grid","elevation"]:
		var layer:Array=[]
		for y in 100*N:
			var row:Array=raw[key].slice((y%100)*100,(y%100+1)*100)
			for x in N: layer.append_array(row)
		raw[key]=layer
	for key in ["bases","points"]:
		for p in raw[key]:
			p[0]+=EDGE*(clampi(floori(p[0]*N/EDGE),0,N-1))
			p[1]+=EDGE*(clampi(floori(p[1]*N/EDGE),0,N-1))
	for team in 2:
		for i in 3:
			raw.entries[team][i][0]=team*raw.extent
			raw.entries[team][i][1]+=EDGE*i*2
	raw.landscape.extent=raw.extent
	for k in raw.scenery: raw.scenery[k]*=N*N
	for i in raw.landscape.counts.size(): raw.landscape.counts[i]*=N*N
	for key in ["objects","street"]:
		var items:Array=raw.landscape[key]
		var output:=[]
		for y in N:
			for x in N:
				for original in items:
					var item:Array=original.duplicate()
					item[0]+=x*EDGE
					item[1]+=y*EDGE
					output.append(item)
		raw.landscape[key]=output
	var issue:=Maps.validate(raw)
	if issue!="":
		printerr(issue)
		quit(1)
		return
	FileAccess.open(folder+"/map.json",FileAccess.WRITE).store_string(JSON.stringify(raw))
	print("METRIC fixture ",raw.extent," objects ",raw.landscape.objects.size())
	var source:=src+"/lod/"
	for path in ["top.png","height.png","illumination.png","horizon.png","surface3d/region.png"]:
		var tile:=Image.load_from_file(source+path)
		var step:=tile.get_width()
		if step==EDGE+1: step-=1
		var side:=step*N+tile.get_width()-step
		var layer:=Image.create(side,side,false,tile.get_format())
		for y in N:
			for x in N: layer.blit_rect(tile,Rect2i(Vector2i.ZERO,tile.get_size()),Vector2i(x,y)*step)
		if layer.save_png(lod+"/"+path)!=OK:
			quit(1)
			return
	var layout:=Maps.read_json(source+"surface3d/layout.json")
	var width:=int(layout.count)
	layout.extent=raw.extent
	layout.count=width*N
	FileAccess.open(pages+"/layout.json",FileAccess.WRITE).store_string(JSON.stringify(layout))
	FileAccess.open(lod+"/levels.json",FileAccess.WRITE).store_string(JSON.stringify(layout))
	for y in int(layout.count):
		for x in int(layout.count):
			var dest:=pages+"/page_%d_%d.png"%[x,y]
			if not FileAccess.file_exists(dest) and DirAccess.copy_absolute(source+"surface3d/page_%d_%d.png"%[x%width,y%width],dest)!=OK:
				quit(1)
				return
	print("METRIC fixture OK ",folder)
	quit()
