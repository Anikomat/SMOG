extends RefCounted
## Common ink, paper, map printing and display colours at both UI scales.
const FACE:Font=preload("res://assets/briefing.fnt")
const INK=Color("252820")
const RULE=Color("7e7960")
const BLUE=Color("194563")
const RED=Color("9e291e")
const WHITE=Color("d9ece4")
const AMBER=Color("ffbf56")
const MUTED=Color("8fafb8")
const GREEN=Color("90eeba")
const PAPER=Color("e7d7ab")
const SCREEN=Color("102133")
const PANEL=Color("193248")
const EDGE=Color("486477")
const BLUE_LIGHT=Color("86d9ef")
const WARNING=Color("ff8371")
const SELECT=Color("f0c578")
const HOVER=Color("cbb07a")
const SHADE=Color("53452f")
const CLOTH=Color("55583c")

# Reprint the actual terrain in a short offset-ink palette. Retain the
# original scale and positions, including for maps with no river.
static func lithograph(img:Image,side:=432):
	img.resize(side,side,Image.INTERPOLATE_NEAREST)
	for y in side:
		for x in side:
			var src:=img.get_pixel(x,y)
			var r:=src.r8
			var g:=src.g8
			var b:=src.b8
			var tint:Color
			if b>r+39 and b>=g:
				tint=Color("548792") if b<123 else Color("81a6a5")
			elif g>b+14 and g>r+7:
				tint=Color("829367") if g<84 else (Color("a1ac7a") if g<121 else Color("c8c799"))
			elif b>170 and b>r:
				tint=Color("ddd6b7") if r>160 else Color("c1c8ad")
			elif r>g+13:
				tint=Color("b89770") if r>107 else Color("876d53")
			else:
				tint=Color("645d4e") if g<80 else (Color("a39172") if g<96 else Color("d9c79e"))
			img.set_pixel(x,y,tint)
