extends RefCounted
## Numeric kernels are optional. The script version is also the reference
## used by parity tests, editor-only projects and other CPU architectures.
static var enabled:=ClassDB.class_exists(&"SmogKernel") and ClassDB.class_has_method(&"SmogKernel",&"oriented_hit") and not OS.has_feature("double") and "--script-only" not in OS.get_cmdline_user_args()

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
