extends SceneTree
const B=preload("res://sim/battle.gd")
func _init():
	var b=B.new()
	var data=[]
	for i in 25:
		for era in 3:
			var u=b.data.units[B.Eras.sku(i,era)] if i<21 else B.Catalog.jet(i-21,era)
			data.append([u.name,u.role,u.price,u.get("note","")])
	print("CATALOG ",JSON.stringify(data))
	quit()
