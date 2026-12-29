extends SceneTree

# Exercise the same event ledger used by both training arenas without requiring
# a graphics context, training process, model checkpoint or command-line flags.
const Ledger=preload("res://tests/role_ledger.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _init():
	var ledger:=Ledger.new()
	var units:=[]
	for k in Ledger.WEIGHTS.size():
		units.append({"team":0,"id":k,"model":{"k":k,"hp":100.,"seats":4},"people":{"alive":3},"hp":75.})
		ledger.roles[k]=k
	var tank={"team":1,"id":100,"model":{"k":2}}
	var infantry={"team":1,"id":101,"model":{"k":0}}
	ledger.contact(units[3],tank,1)
	ledger.damage(tank,units[2],25.,0,2)
	ledger.damage(tank,units[2],25.,0,3)
	check(ledger.assisted==1 and is_equal_approx(ledger.get_row(units[3])[4],1.2),"credit the observer only once per contact")
	check(ledger.get_row(units[2])[2]==2. and ledger.get_row(units[2])[3]==2.,"armour damage credited to the firing unit")
	ledger.contact(units[3],infantry,1)
	ledger.damage(infantry,units[4],25.,0,17)
	check(ledger.assisted==1 and ledger.shell_damage==25. and ledger.get_row(units[4])[3]==0.,"expired track and unarmoured target")
	ledger.damage(units[0],tank,25.,4,17)
	ledger.fire(units[1],12.)
	ledger.service(units[5],15.,6.)
	ledger.service(tank,15.,6.)
	check(ledger.delivered==15. and ledger.repaired==6. and not ledger.events.has(100),"do not count enemy service")
	var b={"owner":[0],"HOLD":0}
	# Events from units no longer in the group must still contribute this tick.
	var g={"units":[],"mode":1,"lost_value":0.,"spent":0.}
	ledger.measure(b,g)
	check(ledger.events.is_empty() and ledger.steps==[1,1,1,1,1,1],"one contribution per role")
	check(ledger.totals[0]<0 and ledger.totals[1]<0,"casualties and ammunition are costs")
	check(ledger.totals[2]>0 and ledger.totals[3]>0 and ledger.totals[4]>0 and ledger.totals[5]>0,"combat, spotting, fire support and service earn credit")
	check(Ledger.WEIGHTS[3][4]>Ledger.WEIGHTS[0][4] and Ledger.WEIGHTS[4][8]>Ledger.WEIGHTS[2][8],"specialist weights differ")
	g.lost_value=10.
	g.spent=5.
	ledger.measure(b,g)
	check(ledger.shared[1]<0 and ledger.steps==[1,1,1,1,1,1],"charge losses once without replaying individual events")
	var rows:=ledger.returns_for([[0,-1,0,0,0,0],[0,3,0,0,0,0],[2,3,0,0,0,0]])
	check(rows.size()==2 and is_equal_approx(rows[0][4],.08+.93*(.08-.18-.05)),"discount group returns and skip future samples")
	check(rows.size()==2 and is_equal_approx(rows[1][4],ledger.totals[3]+.32*rows[0][4]),"share group credit with the observer")
	var friendly:=Ledger.new()
	friendly.damage(units[0],units[2],25.,units[0].people.alive+1,77)
	check(friendly.get_row(units[2])[2]==0. and friendly.get_row(units[2])[9]>=9.,"friendly kill penalizes the attacker")
	friendly.measure(b,g)
	friendly.measure(b,g)
	check(friendly.totals[2]<=-9. and friendly.shared[0]<-3. and is_equal_approx(friendly.shared[1],.08),"one penalty even after shooter was removed")
	print("REWARD checks ",checks," failures ",failures)
	quit(int(failures>0))