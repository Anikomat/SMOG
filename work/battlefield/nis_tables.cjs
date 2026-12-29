// Build just the 64 SDR phases used by the CanvasItem NVScaler port.
// Inputs from https://github.com/NVIDIAGameWorks/NVIDIAImageScaling/tree/main/NIS
const path=require("path"),fs=require("fs"),crypto=require('crypto');
const dst=path.join(__dirname,"../../godot/view/nis");
const config=fs.readFileSync(path.join(__dirname,"NIS_Config.h"),"utf8");
const shader=fs.readFileSync(path.join(__dirname,"NIS_Scaler.h"),"utf8");
const table=name=>config.split("constexpr float "+name+"[")[1].split("};")[0].split("\n").slice(1).map(row=>row.match(/-?\d*\.\d+f/g)?.map(s=>parseFloat(s))).filter(Boolean);
const base=table("coef_scale"),edge=table("coef_usm");
if(base.length!==64 || edge.length!==64 || [...base,...edge].some(a=>a.length!==8 || a[6]||a[7]))throw Error("unexpected NVScaler layout");
fs.mkdirSync(dst,{recursive:true});
const license=shader.split(/\r?\n/).slice(0,20).map(line=>line.replace(/^\/\/ ?/,"")).join("\n");
const digest=text=>crypto.createHash("sha256").update(text).digest("hex");
fs.writeFileSync(path.join(dst,"LICENSE.txt"),license+"\n\nNVIDIA Image Scaling SDK 1.0.3\nhttps://github.com/NVIDIAGameWorks/NVIDIAImageScaling/tree/main/NIS\nNIS_Config.h SHA256 "+digest(config)+"\nNIS_Scaler.h SHA256 "+digest(shader)+"\nAdapted for Godot 4 CanvasItem (SDR).\n");
const body=base.map((a,i)=>"\t\t"+a.slice(0,6).flatMap((x,j)=>[x,edge[i][j]]).join(", ")+",").join("\n");
const gd=`extends RefCounted
# NVIDIA Image Scaling SDK 1.0.3, 64 phases, 6 coefficients per phase (scale, USM).
# Copyright (c) 2022 NVIDIA CORPORATION & AFFILIATES. MIT. See LICENSE.txt.
# Generated with work/battlefield/nis_tables.cjs.
static func create() -> ImageTexture:
\tvar values:=PackedFloat32Array([
${body}
\t])
\treturn ImageTexture.create_from_image(Image.create_from_data(6,64,false,Image.FORMAT_RGF,values.to_byte_array()))
`;
fs.writeFileSync(path.join(dst,"coefficients.gd"),gd);
