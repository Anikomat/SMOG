// Independent of the engine. All buffer pointers are borrowed for one call.
#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

typedef struct { float x, y; } Point;
typedef struct { float x, y, z, w; } Plane;
typedef struct {
    union {
        int64_t i;
        double f;
        Point p;
        uint8_t b;
        const uint8_t *bytes;
        const int32_t *ids;
        const double *real;
        const float *single;
        const Point *points;
        const Plane *planes;
    };
    size_t len;
} Arg;

typedef struct {
    Arg value;
    void *owned; // malloc'ed packed result only
} Result;

bool vision(const Arg *, Result *);
bool observe(const Arg *, Result *);
bool plan_routes(const Arg *, Result *);
bool hex_corridor(const Arg *, Result *);
bool trim_corridor(const Arg *, Result *);
bool ground_segment(const Arg *, Result *);
bool body_heights(const Arg *, Result *);
bool traffic_index(const Arg *, Result *);
bool friendly_spacing(const Arg *, Result *);
bool hull_clearance(const Arg *, Result *);
bool hull_pairs(const Arg *, Result *);
bool driving_bodies(const Arg *, Result *);
bool forward_bodies(const Arg *, Result *);
bool intercept(const Arg *, Result *);
bool safety(const Arg *, Result *);
int blocker(const Arg *,Point,Point,double,double,int64_t,int64_t,double,double);
bool members(const Arg *, Result *);
bool ranked_sight(const Arg *, Result *);
bool volley_aim(const Arg *, Result *);
bool passable(const Arg *, Result *);
bool formation(const Arg *, Result *);
bool sight(const Arg *, Result *);
bool terrain_hit(const Arg *, Result *);
bool foliage_clear(const Arg *, Result *);
bool air_clear(const Arg *, Result *);
bool structure_hit(const Arg *, Result *);
bool restore_gaps(const Arg *, Result *);
bool patch_links(const Arg *, Result *);
bool reach(const Arg *, Result *);
bool pockets(const Arg *, Result *);
bool network(const Arg *, Result *);
bool threats(const Arg *, Result *);
bool rank_contacts(const Arg *, Result *);
