// Godot 4.5.x, single precision, 64-bit. No scene objects, persistent pointers
// into GDScript memory, or callbacks to gameplay code from the kernels.
#include "gdextension_interface.h"
#include "kernels.h"
#include <stdlib.h>
#include <string.h>

static int registered;

#define V(t) GDEXTENSION_VARIANT_TYPE_##t
#define IV(t) GDExtensionInterface##t
enum { BOOL=V(BOOL), INT=V(INT), FLOAT=V(FLOAT), VEC=V(VECTOR2),
       BYTES=V(PACKED_BYTE_ARRAY), IDS=V(PACKED_INT32_ARRAY),
       SINGLE=V(PACKED_FLOAT32_ARRAY), POINTS=V(PACKED_VECTOR2_ARRAY),
       REAL=V(PACKED_FLOAT64_ARRAY), PLANES=V(PACKED_VECTOR4_ARRAY), MAX_ARGS=36 };
typedef struct {
    const char *name;
    bool (*fn)(const Arg *, Result *);
    unsigned ret, count;
    unsigned args[MAX_ARGS];
} Method;

static Method methods[] = {
    {"vision",vision,BYTES,5,{IDS,INT,INT,FLOAT,FLOAT}},
    {"main_body",main_body,IDS,5,{POINTS,BYTES,VEC,FLOAT,FLOAT}},
    {"retry_exits",retry_exits,IDS,4,{IDS,IDS,BYTES,IDS}},
    {"network",network,SINGLE,7,{SINGLE,SINGLE,SINGLE,SINGLE,SINGLE,SINGLE,SINGLE}},
    {"fog_rows",fog_rows,BYTES,23,{REAL,FLOAT,FLOAT,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES,INT,INT,INT,FLOAT,FLOAT,IDS}},
    {"fog_sources",fog_sources,IDS,10,{REAL,REAL,INT,FLOAT,BYTES,BYTES,BYTES,BYTES,BYTES,BYTES}},
    {"fog_owners",fog_owners,IDS,25,{REAL,FLOAT,FLOAT,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES,INT,INT,INT,FLOAT,FLOAT,IDS,IDS,IDS}},
    {"fog_image",fog_image,BYTES,1,{IDS}},
    {"cover_choice",cover_choice,VEC,20,{VEC,VEC,POINTS,REAL,BYTES,SINGLE,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"relay_watch",relay_watch,INT,24,{VEC,VEC,POINTS,SINGLE,IDS,IDS,POINTS,SINGLE,IDS,REAL,SINGLE,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"lane_choice",lane_choice,INT,29,{VEC,VEC,POINTS,REAL,SINGLE,FLOAT,BYTES,SINGLE,FLOAT,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES,REAL,SINGLE,POINTS,VEC,BYTES,VEC,SINGLE}},
    {"tactical_policy",tactical_policy,IDS,9,{SINGLE,SINGLE,SINGLE,SINGLE,SINGLE,SINGLE,SINGLE,INT,INT}},
    {"observe",observe,INT,18,{VEC,FLOAT,INT,REAL,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"body_heights",body_heights,SINGLE,7,{POINTS,INT,INT,FLOAT,PLANES,BOOL,IDS}},
    {"freight_cost",freight_cost,REAL,13,{VEC,POINTS,POINTS,INT,FLOAT,BYTES,SINGLE,INT,VEC,BYTES,REAL,REAL,FLOAT}},
    {"shot_solution",shot_solution,REAL,27,{VEC,VEC,VEC,VEC,POINTS,POINTS,FLOAT,FLOAT,FLOAT,BOOL,BOOL,BOOL,
        FLOAT,FLOAT,FLOAT,INT,FLOAT,BYTES,SINGLE,BYTES,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT}},
    {"plate_impact",plate_impact,REAL,18,{VEC,VEC,VEC,SINGLE,BOOL,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,INT,BYTES,SINGLE,FLOAT}},
    {"blast_field",blast_field,REAL,6,{VEC,FLOAT,FLOAT,POINTS,IDS,INT}},
    {"traffic_index",traffic_index,IDS,6,{POINTS,SINGLE,INT,INT,FLOAT,FLOAT}},
    {"friendly_spacing",friendly_spacing,POINTS,15,{POINTS,POINTS,POINTS,BYTES,REAL,INT,FLOAT,BOOL,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"hull_clearance",hull_clearance,SINGLE,7,{IDS,POINTS,IDS,IDS,INT,FLOAT,FLOAT}},
    {"hull_pairs",hull_pairs,IDS,6,{IDS,POINTS,POINTS,IDS,INT,FLOAT}},
    {"driving_bodies",driving_bodies,IDS,13,{VEC,VEC,FLOAT,FLOAT,INT,IDS,POINTS,IDS,IDS,POINTS,SINGLE,FLOAT,FLOAT}},
    {"forward_bodies",forward_bodies,IDS,8,{VEC,VEC,FLOAT,FLOAT,INT,IDS,POINTS,IDS}},
    {"intercept",intercept,VEC,14,{VEC,VEC,FLOAT,FLOAT,INT,INT,INT,FLOAT,IDS,POINTS,SINGLE,SINGLE,IDS,IDS}},
    {"safety",safety,INT,14,{VEC,VEC,FLOAT,FLOAT,INT,INT,FLOAT,FLOAT,IDS,POINTS,SINGLE,SINGLE,IDS,IDS}},
    {"volley_aim",volley_aim,IDS,28,{REAL,REAL,IDS,POINTS,SINGLE,POINTS,SINGLE,IDS,SINGLE,IDS,POINTS,SINGLE,SINGLE,IDS,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"ranked_sight",ranked_sight,IDS,24,{REAL,REAL,IDS,POINTS,SINGLE,IDS,POINTS,SINGLE,SINGLE,IDS,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"members",members,IDS,23,{VEC,POINTS,SINGLE,REAL,IDS,POINTS,SINGLE,SINGLE,IDS,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"plan_routes",plan_routes,INT,22,{VEC,VEC,POINTS,REAL,SINGLE,FLOAT,BYTES,SINGLE,FLOAT,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"drive_leg",drive_step,REAL,28,{VEC,VEC,BOOL,FLOAT,INT,FLOAT,BOOL,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES,
        VEC,VEC,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,FLOAT,BOOL,INT,FLOAT}},
    {"hex_corridor",hex_corridor,POINTS,5,{POINTS,SINGLE,IDS,INT,INT}},
    {"trim_corridor",trim_corridor,POINTS,10,{VEC,VEC,POINTS,BOOL,FLOAT,INT,FLOAT,BOOL,BYTES,BYTES}},
    {"ground_segment",ground_segment,BOOL,8,{VEC,VEC,BOOL,INT,FLOAT,BOOL,BYTES,BYTES}},
    {"passable",passable,BOOL,14,{VEC,VEC,BOOL,FLOAT,INT,FLOAT,BOOL,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"formation",formation,POINTS,24,{VEC,VEC,INT,FLOAT,FLOAT,FLOAT,REAL,POINTS,POINTS,BYTES,SINGLE,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"sight",sight,BOOL,20,{VEC,VEC,FLOAT,FLOAT,INT,INT,BOOL,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"threats",threats,REAL,3,{REAL,REAL,REAL}},
    {"rank_contacts",rank_contacts,REAL,3,{REAL,REAL,REAL}},
    {"squad_orders",squad_orders,REAL,36,{REAL,REAL,REAL,IDS,POINTS,SINGLE,POINTS,SINGLE,IDS,SINGLE,IDS,POINTS,SINGLE,SINGLE,IDS,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES,POINTS,POINTS,POINTS,REAL,SINGLE,FLOAT,REAL}},
    {"acquire",acquire,REAL,29,{REAL,REAL,REAL,IDS,POINTS,SINGLE,POINTS,SINGLE,IDS,SINGLE,IDS,POINTS,SINGLE,SINGLE,IDS,IDS,
        INT,FLOAT,BOOL,PLANES,IDS,BYTES,BYTES,BYTES,INT,FLOAT,IDS,REAL,BYTES}},
    {"terrain_hit",terrain_hit,FLOAT,9,{VEC,VEC,FLOAT,FLOAT,FLOAT,FLOAT,INT,FLOAT,PLANES}},
    {"foliage_clear",foliage_clear,BOOL,10,{VEC,VEC,INT,INT,FLOAT,BOOL,BYTES,BYTES,BYTES,BOOL}},
    {"air_clear",air_clear,BOOL,12,{VEC,VEC,FLOAT,FLOAT,INT,INT,FLOAT,INT,IDS,BYTES,BYTES,BYTES}},
    {"oriented_hit",structure_hit,VEC,13,{VEC,VEC,FLOAT,FLOAT,FLOAT,INT,INT,FLOAT,INT,FLOAT,IDS,REAL,BYTES}},
    {"restore_gaps",restore_gaps,IDS,6,{BYTES,IDS,BYTES,BYTES,IDS,BYTES}},
    {"patch_links",patch_links,IDS,3,{IDS,IDS,IDS}},
    {"reach",reach,BYTES,4,{BYTES,IDS,IDS,INT}},
    {"pockets",pockets,BYTES,4,{BYTES,IDS,BYTES,IDS}},
};

// Builtin value sizes from --dump-extension-api, build_configuration float_64.
typedef uint64_t Name;
typedef struct { uint64_t storage[2]; } Packed;
_Static_assert(sizeof(void *) == 8, "64-bit Godot required");
static void *library;
static Name cls, parent;
static IV(ClassdbRegisterExtensionClass5) add_class;
static IV(ClassdbRegisterExtensionClassMethod) add_method;
static IV(ClassdbUnregisterExtensionClass) remove_class;
static IV(StringNameNewWithLatin1Chars) make_name;
static IV(VariantGetType) type_of;
static IV(VariantGetPtrConstructor) constructor;
static IV(VariantGetPtrDestructor) destructor;
static IV(VariantGetPtrBuiltinMethod) builtin;
static IV(VariantGetPtrUtilityFunction) utility;
static GDExtensionPtrUtilityFunction sine;
static GDExtensionPtrBuiltInMethod axis_from_angle, vector_angle;

// Godot and the extension may link different math libraries. Use Godot's
// scalar and Vector2 arithmetic for exact synchronous chassis state.
double drive_sine(double x) {
    double y;
    const void *args[]={&x};
    sine(&y,args,1);
    return y;
}
Point drive_axis(double x) {
    Point p;
    const void *args[]={&x};
    axis_from_angle(NULL,args,&p,1);
    return p;
}
double drive_angle(Point p) {
    double x;
    vector_angle(&p,NULL,&x,0);
    return x;
}
static IV(PackedByteArrayOperatorIndexConst) bytes;
static IV(PackedInt32ArrayOperatorIndexConst) ids;
static IV(PackedInt32ArrayOperatorIndex) out_ids;
static IV(PackedFloat64ArrayOperatorIndexConst) real;
static IV(PackedFloat32ArrayOperatorIndexConst) single;
static IV(PackedFloat32ArrayOperatorIndex) out_single;
static IV(PackedVector2ArrayOperatorIndexConst) points;
static IV(PackedVector2ArrayOperatorIndex) out_points;
static IV(PackedVector4ArrayOperatorIndexConst) planes;
static IV(PackedByteArrayOperatorIndex) out_bytes;
static IV(PackedFloat64ArrayOperatorIndex) out_real;
static GDExtensionVariantGetInternalPtrFunc borrow[V(VARIANT_MAX)];
static GDExtensionTypeFromVariantConstructorFunc from_variant[V(VARIANT_MAX)];
static GDExtensionVariantFromTypeConstructorFunc to_variant[V(VARIANT_MAX)];
static GDExtensionPtrBuiltInMethod length[V(VARIANT_MAX)], resize[V(VARIANT_MAX)];
static GDExtensionPtrDestructor destroy[V(VARIANT_MAX)];

static void call(void *ud, void *instance, const GDExtensionConstVariantPtr *argv,
                 GDExtensionInt argc, void *ret, GDExtensionCallError *error) {
    (void)instance;
    const Method *m=ud;
    error->error=GDEXTENSION_CALL_OK;
    if (argc!=m->count) {
        error->error=argc<m->count?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
        error->expected=m->count;
        return;
    }
    Arg a[MAX_ARGS];
    for (int i=0;i<argc;i++) {
        unsigned t=m->args[i];
        if ((unsigned)type_of(argv[i])!=t) {
            error->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
            error->argument=i;
            error->expected=t;
            return;
        }
        if (t<BYTES) {
            from_variant[t](&a[i],(void *)argv[i]);
        } else {
            // The checked argument owns its packed array until call() returns.
            // Use only the const index functions. No kernel changes an input,
            // retains this pointer, calls gameplay code or publishes it.
            const void *p=borrow[t]((void *)argv[i]);
            int64_t n=0;
            length[t]((void *)p,NULL,&n,0);
            a[i].len=(size_t)n;
            if (t==BYTES) a[i].bytes=n?bytes(p,0):NULL;
            if (t==IDS) a[i].ids=n?ids(p,0):NULL;
            if (t==REAL) a[i].real=n?real(p,0):NULL;
            if (t==SINGLE) a[i].single=n?single(p,0):NULL;
            if (t==POINTS) a[i].points=n?points(p,0):NULL;
            if (t==PLANES) a[i].planes=n?planes(p,0):NULL;
        }
    }
    Result result={0};
    if (!m->fn(a,&result)) {
        error->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
        error->argument=0;
        error->expected=m->args[0];
    } else if (m->ret<BYTES) {
        to_variant[m->ret](ret,&result.value);
    } else {
        unsigned t=m->ret;
        Packed p;
        constructor(t,0)(&p,NULL);
        int64_t n=(int64_t)result.value.len, status=0;
        const void *args[]={&n};
        resize[t](&p,args,&status,1);
        if (n && !status) {
            if (t==BYTES) memcpy(out_bytes(&p,0),result.owned,(size_t)n);
            if (t==IDS) memcpy(out_ids(&p,0),result.owned,(size_t)n*sizeof(int32_t));
            if (t==SINGLE) memcpy(out_single(&p,0),result.owned,(size_t)n*sizeof(float));
            if (t==POINTS) memcpy(out_points(&p,0),result.owned,(size_t)n*sizeof(Point));
            if (t==REAL) memcpy(out_real(&p,0),result.owned,(size_t)n*sizeof(double));
        }
        to_variant[t](ret,&p);
        destroy[t](&p);
    }
    free(result.owned);

}

static void initialize(void *ctx, GDExtensionInitializationLevel level) {
    (void)ctx;
    if (level!=GDEXTENSION_INITIALIZATION_SCENE || registered) return;
    make_name(&cls,"SmogKernel",0);
    make_name(&parent,"RefCounted",0);
    Name size_name,resize_name;
    make_name(&size_name,"size",0);
    make_name(&resize_name,"resize",0);
    unsigned arrays[]={BYTES,IDS,REAL,PLANES,SINGLE,POINTS};
    for (unsigned i=0;i<sizeof(arrays)/sizeof(*arrays);i++) {
        unsigned t=arrays[i];
        length[t]=builtin(t,&size_name,3173160232LL);
        resize[t]=builtin(t,&resize_name,848867239);
        destroy[t]=destructor(t);
    }
    destructor(V(STRING_NAME))(&size_name);
    destructor(V(STRING_NAME))(&resize_name);
    if (utility) {
        Name primitive;
        make_name(&primitive,"sin",0);
        sine=utility(&primitive,2140049587);
        destructor(V(STRING_NAME))(&primitive);
        make_name(&primitive,"from_angle",0);
        axis_from_angle=builtin(V(VECTOR2),&primitive,889263119);
        destructor(V(STRING_NAME))(&primitive);
        make_name(&primitive,"angle",0);
        vector_angle=builtin(V(VECTOR2),&primitive,466405837);
        destructor(V(STRING_NAME))(&primitive);
    }
    // Internal namespace for class_call_static. There is no constructor,
    // editable instance or inspector-facing type.
    GDExtensionClassCreationInfo5 info={.is_abstract=1,.is_exposed=0};
    add_class(library,&cls,&parent,&info);
    registered=1;
    for (size_t j=0;j<sizeof(methods)/sizeof(*methods);j++) {
        Method *m=methods+j;
        if (m->fn==drive_step && (!sine || !axis_from_angle || !vector_angle)) continue;
        Name name, blank=0;
        make_name(&name,m->name,0);
        GDExtensionPropertyInfo result={.type=m->ret,.name=&blank,.class_name=&blank,.hint_string=&blank,.usage=6};
        GDExtensionClassMethodInfo mi={
            .name=&name,.call_func=call,.method_userdata=m,
            .has_return_value=1,.return_value_info=&result,
            .method_flags=GDEXTENSION_METHOD_FLAG_STATIC|GDEXTENSION_METHOD_FLAG_VARARG|GDEXTENSION_METHOD_FLAG_NORMAL
        };
        add_method(library,&cls,&mi);
        destructor(V(STRING_NAME))(&name);
    }
}
static void terminate(void *ctx,GDExtensionInitializationLevel level) {
    (void)ctx;
    if (level!=GDEXTENSION_INITIALIZATION_SCENE || !registered) return;
    registered=0;
    remove_class(library,&cls);
    destructor(V(STRING_NAME))(&cls);
    destructor(V(STRING_NAME))(&parent);
}

#ifdef _WIN32
__declspec(dllexport)
#else
__attribute__((visibility("default")))
#endif
GDExtensionBool smog_init(GDExtensionInterfaceGetProcAddress get, GDExtensionClassLibraryPtr lib, GDExtensionInitialization *init) {
    library=lib;
    // Godot returns an unprototyped pointer. Use C's generic void(void)
    // function pointer as the intermediate type before restoring the ABI.
    typedef void (*GenericProc)(void);
#define GET(var, type, name) do { var=(IV(type))(GenericProc)get(#name); if (!var) return 0; } while(0)
    GET(add_class,ClassdbRegisterExtensionClass5,classdb_register_extension_class5);
    GET(add_method,ClassdbRegisterExtensionClassMethod,classdb_register_extension_class_method);
    GET(remove_class,ClassdbUnregisterExtensionClass,classdb_unregister_extension_class);
    GET(make_name,StringNameNewWithLatin1Chars,string_name_new_with_latin1_chars);
    GET(type_of,VariantGetType,variant_get_type);
    GET(constructor,VariantGetPtrConstructor,variant_get_ptr_constructor);
    GET(destructor,VariantGetPtrDestructor,variant_get_ptr_destructor);
    GET(builtin,VariantGetPtrBuiltinMethod,variant_get_ptr_builtin_method);
    utility=(IV(VariantGetPtrUtilityFunction))(GenericProc)get("variant_get_ptr_utility_function");
    GET(bytes,PackedByteArrayOperatorIndexConst,packed_byte_array_operator_index_const);
    GET(out_ids,PackedInt32ArrayOperatorIndex,packed_int32_array_operator_index);
    GET(ids,PackedInt32ArrayOperatorIndexConst,packed_int32_array_operator_index_const);
    GET(real,PackedFloat64ArrayOperatorIndexConst,packed_float64_array_operator_index_const);
    GET(points,PackedVector2ArrayOperatorIndexConst,packed_vector2_array_operator_index_const);
    GET(out_points,PackedVector2ArrayOperatorIndex,packed_vector2_array_operator_index);
    GET(out_single,PackedFloat32ArrayOperatorIndex,packed_float32_array_operator_index);
    GET(single,PackedFloat32ArrayOperatorIndexConst,packed_float32_array_operator_index_const);
    GET(planes,PackedVector4ArrayOperatorIndexConst,packed_vector4_array_operator_index_const);
    GET(out_bytes,PackedByteArrayOperatorIndex,packed_byte_array_operator_index);
    GET(out_real,PackedFloat64ArrayOperatorIndex,packed_float64_array_operator_index);
    IV(GetVariantGetInternalPtrFunc) internal;
    GET(internal,GetVariantGetInternalPtrFunc,variant_get_ptr_internal_getter);
    IV(GetVariantToTypeConstructor) to;
    IV(GetVariantFromTypeConstructor) from;
    GET(to,GetVariantToTypeConstructor,get_variant_to_type_constructor);
    GET(from,GetVariantFromTypeConstructor,get_variant_from_type_constructor);
    unsigned used[]={VEC,BOOL,INT,FLOAT,BYTES,IDS,REAL,PLANES,SINGLE,POINTS};
    for (unsigned i=0;i<sizeof(used)/sizeof(*used);i++) {
        if (used[i]>=BYTES) {
            borrow[used[i]]=internal(used[i]);
            if (!borrow[used[i]]) return 0;
        } else from_variant[used[i]]=to(used[i]);
        to_variant[used[i]]=from(used[i]);
    }
    init->initialize=initialize;
    init->deinitialize=terminate;
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;
    return 1;
}
