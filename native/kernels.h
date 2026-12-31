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
bool main_body(const Arg *, Result *);
bool retry_exits(const Arg *, Result *);
bool fog_rows(const Arg *, Result *);
bool fog_sources(const Arg *, Result *);
bool fog_owners(const Arg *, Result *);
bool fog_image(const Arg *, Result *);
bool cover_choice(const Arg *,Result *);
int cover_obstruction(const Arg *,const int32_t *,Point,Point,double,double,int64_t);
bool relay_watch(const Arg *,Result *);
bool lane_choice(const Arg *,Result *);
bool tactical_policy(const Arg *,Result *);
bool observe(const Arg *, Result *);
bool plan_routes(const Arg *, Result *);
double drive_sine(double);
Point drive_axis(double);
double drive_angle(Point);
bool drive_step(const Arg *, Result *);
bool hex_corridor(const Arg *, Result *);
bool trim_corridor(const Arg *, Result *);
bool ground_segment(const Arg *, Result *);
bool body_heights(const Arg *, Result *);
bool freight_cost(const Arg *, Result *);
bool shot_solution(const Arg *, Result *);
bool solve_shot(const Arg *, double out[5]);
bool plate_impact(const Arg *, Result *);
bool blast_field(const Arg *, Result *);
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
bool acquire(const Arg *, Result *);
bool squad_orders(const Arg *, Result *);
bool volley_lines(const Arg *, Result *, bool);
bool select_orders(const Arg *, const double *, const int32_t *, double *);
