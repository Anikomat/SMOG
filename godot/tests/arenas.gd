extends RefCounted

static func arena(seed_id:int,layout:int)->Dictionary:
	var rand:=RandomNumberGenerator.new()
	rand.seed=seed_id
	var grid:=PackedByteArray()
	var h:=PackedInt32Array()
	grid.resize(48*48)
	h.resize(grid.size())
	for j in (15 if layout==0 else 54):
		var x:=rand.randi_range(7,38)
		var y:=rand.randi_range(1,44)
		var kind:=rand.randi_range(2,3)
		for dx in 3:
			for dy in 2: grid[x+dx+(y+dy)*48]=kind
	if layout in [1,4]:
		for y in 48: grid[y*48+24]=6 if y in [7,8,9,23,24,25,38,39,40] else 5
	if layout in [2,3,5]:
		for x in range(14,34):
			for y in range(11,17):
				var row:=y if layout==2 else 47-y
				grid[x+row*48]=4 if x%4==0 else 2
	if layout>=6:
		# A bottleneck on the direct path, open terrain on one side.
		for x in range(9,39):
			for y in range(7,16):
				var row:=y if layout==6 else 47-y
				grid[x+row*48]=4 if x%3==0 else 3
	var points:=[]
	for y in [64,192,320]:
		points.append([rand.randi_range(174,190),y+rand.randi_range(-10,10),-1])
	points.append([106,256 if seed_id%2 else 128,0])
	points.append([278,128 if seed_id%2 else 256,1])
	return {"extent":384,"grid":grid,"elevation":h,"entries":[[[0,64],[0,192],[0,320]],[[384,64],[384,192],[384,320]]],"points":points}

