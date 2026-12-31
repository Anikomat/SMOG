extends RefCounted
## Numeric kernels are optional. The script version is also the reference
## used by parity tests, editor-only projects and other CPU architectures.
static var enabled:=ClassDB.class_exists(&"SmogKernel") and ClassDB.class_has_method(&"SmogKernel",&"restore_gaps") and not OS.has_feature("double") and "--script-only" not in OS.get_cmdline_user_args()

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
