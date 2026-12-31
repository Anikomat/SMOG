extends RefCounted
## Numeric kernels are optional. The script version is also the reference
## used by parity tests, editor-only projects and other CPU architectures.
static var enabled:=_available()

static func _available() -> bool:
	if OS.has_feature("double") or "--script-only" in OS.get_cmdline_user_args(): return false
	if not ClassDB.class_exists(&"SmogKernel"): return false
	# Editors may still have an earlier extension loaded during a rebuild.
	for method:StringName in [&"plan_routes",&"ranked_sight",&"volley_aim",&"hex_corridor",&"trim_corridor",
			&"friendly_spacing",&"hull_pairs",&"hull_clearance",&"driving_bodies",&"fog_rows"]:
		if not ClassDB.class_has_method(&"SmogKernel",method): return false
	return true

static var parallel:=OS.get_processor_count()>=4 and "--sim-serial" not in OS.get_cmdline_user_args()

# Prefix offsets followed by the original rows. Each list remains ordered.
static func rows(lists:Array) -> PackedInt32Array:
	var result:=PackedInt32Array()
	result.resize(lists.size()+1)
	for i in lists.size():
		result[i]=result.size()
		for item:int in lists[i]: result.append(item)
	result[lists.size()]=result.size()
	return result

# The full graph can exceed 100,000 hexes. Only materialize the changed
# connection lists here. Keep patch order private to the graph update.
static func patch_links(previous:PackedInt32Array,lists:Array,patch:PackedInt32Array) -> PackedInt32Array:
	if previous.is_empty(): return rows(lists)
	if patch.is_empty(): return previous
	var indices:=patch.duplicate()
	indices.sort()
	var changed:=[]
	for i in indices: changed.append(lists[i])
	return ClassDB.class_call_static(&"SmogKernel",&"patch_links",previous,indices,rows(changed))
