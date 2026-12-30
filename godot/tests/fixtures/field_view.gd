extends "res://view/main.gd"
# Test-only arrangements. The application never imports this subclass.
enum Layout { EMPTY, SERVICE, CONTACT, BRIDGE, TURRET, POSITION }
var layout:=Layout.EMPTY
var sample:=0
var baseline:=false
var position_case:Dictionary={}

func _init(which:=Layout.EMPTY,index:=0,compare:=false):
	super()
	layout=which
	sample=index
	baseline=compare

func prepare_field():
	super.prepare_field()
	var b:=session._battle
	match layout:
		Layout.SERVICE:
			const Unit=preload("res://tests/fixtures/rotation.gd")
			Unit.setup(b)
			field.center=field.project(Unit.CENTER)
			field.scale_factor=6.4
			show_service=true
		Layout.CONTACT:
			const Unit=preload("res://tests/fixtures/approach.gd")
			Unit.setup(b)
			field.center=field.project(Unit.CENTER)
			field.scale_factor=5.15
		Layout.BRIDGE:
			const Unit=preload("res://tests/fixtures/battlefield.gd")
			Unit.setup(b)
			field.center=field.project(Unit.FOCUS)
			field.scale_factor=Unit.ZOOM
		Layout.TURRET:
			const Unit=preload("res://tests/fixtures/traverse.gd")
			Unit.setup(b)
			field.center=field.project(Unit.CENTER)
			field.scale_factor=Unit.ZOOM
		Layout.POSITION:
			const Unit=preload("res://tests/fixtures/position.gd")
			var preset:Dictionary=Unit.CASES[sample] if position_case.is_empty() else position_case
			field.center=field.project(Unit.stage_case(b,preset,baseline))
			field.scale_factor=preset.zoom
		_: return
	live=not show_service
	field.reframe()
