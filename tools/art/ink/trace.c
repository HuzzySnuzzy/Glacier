// tools/art/ink/trace.c: what a comic panel is drawn from. Traces a scene of
// boxes (the map's own parts) and posed figures (rounded shapes blended into
// each other, their cloth creased) for every pixel, and writes what the ink
// is worked out from (ink.py): distance, normal, which thing, which stuff,
// how lit, how lit from behind.
//
//   cc -O3 -march=native -fopenmp trace.c -o trace -lm ; trace < scene > floats
//
// The scene, a line each:
//   view W H  px py pz  tx ty tz  fov  roll
//   sun x y z            (toward it)      or   lamp x y z   (a point)
//   box  id mat  cx cy cz  hx hy hz  r00..r22  slope(0/1)
//   fig  id                               then its shapes:
//   cone mat k crease  ax ay az  bx by bz  ra rb
//   ball mat k crease  cx cy cz  rx ry rz  r00..r22
//   slab mat k round   cx cy cz  hx hy hz  r00..r22
//   tail mat k rag     ax ay az  bx by bz  ra rb    (cloth hanging from a to b)
//   cut  mat k         cx cy cz  rx ry rz  r00..r22      (hollowed out)
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, z; } V;
static inline V v(float x, float y, float z) { V r = { x, y, z }; return r; }
static inline V add(V a, V b) { return v(a.x + b.x, a.y + b.y, a.z + b.z); }
static inline V sub(V a, V b) { return v(a.x - b.x, a.y - b.y, a.z - b.z); }
static inline V mul(V a, float k) { return v(a.x * k, a.y * k, a.z * k); }
static inline float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline float len(V a) { return sqrtf(dot(a, a)); }
static inline V norm(V a) { float l = len(a); return l > 1e-9f ? mul(a, 1 / l) : a; }
static inline V cross(V a, V b) { return v(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x); }
static inline float fmn(float a, float b) { return a < b ? a : b; }
static inline float fmx(float a, float b) { return a > b ? a : b; }

typedef struct { int id, mat, slope; V c, h; float r[9]; } Box;
typedef struct { int kind, mat; float k, e; V a, b; float ra, rb; float r[9]; V m; float br; } Shape;   // 0 cone 1 ball 2 slab 3 cut 4 tail
typedef struct { int id, first, n; V c; float rad; } Fig;
static Box *boxes; static int nbox;
static Shape *shapes; static int nshape;
static Fig *figs; static int nfig;

static inline V to(const float *r, V p) {   // into a thing's own axes (its columns)
	return v(r[0] * p.x + r[3] * p.y + r[6] * p.z, r[1] * p.x + r[4] * p.y + r[7] * p.z, r[2] * p.x + r[5] * p.y + r[8] * p.z);
}
static inline V from(const float *r, V p) {
	return v(r[0] * p.x + r[1] * p.y + r[2] * p.z, r[3] * p.x + r[4] * p.y + r[5] * p.z, r[6] * p.x + r[7] * p.y + r[8] * p.z);
}

static inline float hash(int x, int y, int z) {
	unsigned h = (unsigned)x * 374761393u + (unsigned)y * 668265263u + (unsigned)z * 2147483647u;
	h = (h ^ (h >> 13)) * 1274126177u;
	return ((h ^ (h >> 16)) & 0xffff) / 65535.0f;
}
static float noise(V p) {
	int x = (int)floorf(p.x), y = (int)floorf(p.y), z = (int)floorf(p.z);
	float fx = p.x - x, fy = p.y - y, fz = p.z - z;
	fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); fz = fz * fz * (3 - 2 * fz);
	float r = 0;
	for (int i = 0; i < 8; i++) {
		int a = i & 1, b = (i >> 1) & 1, c = i >> 2;
		r += (a ? fx : 1 - fx) * (b ? fy : 1 - fy) * (c ? fz : 1 - fz) * hash(x + a, y + b, z + c);
	}
	return r;
}
static inline float ridge(V p) { return 1 - fabsf(noise(p) * 2 - 1); }

static float shape(const Shape *s, V p) {
	if (s->kind == 4) {        // cloth: flat at its hem, in folds, the hem torn (e)
		V ba = sub(s->b, s->a), pa = sub(p, s->a);
		float l = len(ba);
		V u = mul(ba, 1 / fmx(l, 1e-6f));
		float t = dot(pa, u);
		V side = sub(pa, mul(u, t));
		float r = len(side), tc = fmn(fmx(t / l, 0), 1.2f);
		V sn = mul(side, 1 / fmx(r, 1e-4f));
		float a = atan2f(sn.z, sn.x) + s->a.x * 1.7f + s->a.z;
		float hem = l - s->e * (0.5f + 0.5f * sinf(a * 7 + 1.3f * sinf(a * 3))) - s->e * 0.8f * noise(v(sn.x * 5 + s->a.x * 9, sn.z * 5, 3));
		float w = (s->ra + (s->rb - s->ra) * tc) * (1 + 0.1f * tc * sinf(a * 6 + 1.5f * sinf(a * 2 + 1)));
		float dr = r - w, dl = fmx(t - hem, -t);
		return (fmn(fmx(dr, dl), 0) + len(v(fmx(dr, 0), fmx(dl, 0), 0))) * 0.75f;
	}
	if (s->kind == 0) {        // a round cone from a to b
		V ba = sub(s->b, s->a), pa = sub(p, s->a);
		float l2 = dot(ba, ba), t = l2 > 0 ? dot(pa, ba) / l2 : 0;
		float tc = t < 0 ? 0 : t > 1 ? 1 : t;
		float d = len(sub(pa, mul(ba, tc))) - (s->ra + (s->rb - s->ra) * tc);
		if (s->e > 0 && d < 0.5f) {
			// Creases: across the limb, drawn tight round it, more at its ends.
			float l = sqrtf(l2);
			V u = mul(ba, 1 / fmx(l, 1e-6f));
			V side = sub(pa, mul(u, dot(pa, u)));
			float ends = 0.45f + 0.55f * fabsf(tc * 2 - 1);
			V q = add(mul(u, t * l * 5.0f), mul(side, 1.5f));
			V o = add(q, v(s->a.x * 7 + 11, s->a.y * 5, s->a.z * 3));
			d -= s->e * ends * (powf(ridge(o), 3) - 0.3f);
		}
		return d;
	}
	V q = to(s->r, sub(p, s->a));
	if (s->kind == 2) {
		V a = v(fabsf(q.x) - s->b.x + s->e, fabsf(q.y) - s->b.y + s->e, fabsf(q.z) - s->b.z + s->e);
		V o = v(fmx(a.x, 0), fmx(a.y, 0), fmx(a.z, 0));
		return len(o) + fmn(fmx(a.x, fmx(a.y, a.z)), 0) - s->e;
	}
	V e = v(q.x / s->b.x, q.y / s->b.y, q.z / s->b.z);
	float k0 = len(e), k1 = len(v(e.x / s->b.x, e.y / s->b.y, e.z / s->b.z));
	float d = k1 > 1e-6f ? k0 * (k0 - 1) / k1 : -fmn(s->b.x, fmn(s->b.y, s->b.z));
	if (s->kind == 1 && s->e > 0 && d < 0.5f)
		d -= s->e * (powf(ridge(v(p.x * 2.2f + p.y * 1.2f, p.y * 3.6f, p.z * 2.2f)), 3) - 0.3f);
	return d;
}

static float field(const Fig *f, V p, int *mat) {
	float d = 1e9f, near = 1e9f;
	for (int i = f->first; i < f->first + f->n; i++) {
		const Shape *s = &shapes[i];
		if (s->kind != 3) {      // too far off to matter
			float far = fmx(d, 0) + s->k + s->br;
			V o = sub(p, s->m);
			if (dot(o, o) > far * far) continue;
		}
		float e = shape(s, p);
		if (s->kind == 3) {
			float h = fmx(s->k - fabsf(-e - d), 0) / fmx(s->k, 1e-6f);
			if (-e > d && mat) *mat = s->mat;
			d = fmx(d, -e) + h * h * s->k * 0.25f;
			continue;
		}
		if (e < near) { near = e; if (mat) *mat = s->mat; }
		float h = fmx(s->k - fabsf(e - d), 0) / fmx(s->k, 1e-6f);
		d = fmn(d, e) - h * h * s->k * 0.25f;
	}
	return d;
}

static int hitbox(const Box *b, V o, V d, float *t, V *n) {
	V p = to(b->r, sub(o, b->c)), q = to(b->r, d);
	float t0 = -1e9f, t1 = 1e9f;
	int ax = 0; float sg = 1;
	const float pp[3] = { p.x, p.y, p.z }, qq[3] = { q.x, q.y, q.z }, hh[3] = { b->h.x, b->h.y, b->h.z };
	for (int i = 0; i < 3; i++) {
		if (fabsf(qq[i]) < 1e-9f) { if (fabsf(pp[i]) > hh[i]) return 0; continue; }
		float a = (-hh[i] - pp[i]) / qq[i], c = (hh[i] - pp[i]) / qq[i], s = -1;
		if (a > c) { float w = a; a = c; c = w; s = 1; }
		if (a > t0) { t0 = a; ax = i; sg = s; }
		if (c < t1) t1 = c;
	}
	V nn = v(ax == 0 ? sg : 0, ax == 1 ? sg : 0, ax == 2 ? sg : 0);
	if (b->slope) {     // under the slope: low at -z, high at +z
		V m = norm(v(0, hh[2], -hh[1]));
		float a = dot(m, p), c = dot(m, q);
		if (fabsf(c) < 1e-9f) { if (a > 0) return 0; }
		else {
			float w = -a / c;
			if (c < 0) { if (w > t0) { t0 = w; nn = m; } }
			else if (w < t1) t1 = w;
		}
	}
	if (t1 < t0 || t0 < 0.02f || t0 >= *t) return 0;
	*t = t0;
	if (n) *n = norm(from(b->r, nn));
	return 1;
}

static int march(const Fig *f, V o, V d, float *t, float eps) {
	V oc = sub(f->c, o);
	float m = dot(oc, d), h = dot(oc, oc) - m * m;
	if (h > f->rad * f->rad) return 0;
	float w = sqrtf(f->rad * f->rad - h), at = fmx(m - w, 0.02f), end = fmn(m + w, *t);
	for (int i = 0; i < 160 && at < end; i++) {
		float e = field(f, add(o, mul(d, at)), 0);
		if (e < eps * (1 + at * 0.02f)) { *t = at; return 1; }
		at += fmx(e * 0.72f, 0.002f);
	}
	return 0;
}

static int dark(V p, V l, float far) {
	float t = far;
	for (int i = 0; i < nbox; i++) if (hitbox(&boxes[i], p, l, &t, 0)) return 1;
	for (int i = 0; i < nfig; i++) if (march(&figs[i], p, l, &t, 0.004f)) return 1;
	return 0;
}

int main(void) {
	char w[16];
	int W = 0, H = 0, point = 0;
	V eye = v(0, 0, 0), aim = v(0, 0, 1), sun = v(0, 1, 0);
	float fov = 50, roll = 0;
	boxes = malloc(sizeof(Box) * 4000); shapes = malloc(sizeof(Shape) * 6000); figs = malloc(sizeof(Fig) * 100);
#define F(p) if (scanf("%f", &(p)) != 1) return 2
#define F3(p) F((p).x); F((p).y); F((p).z)
#define F9(r) for (int q = 0; q < 9; q++) { F((r)[q]); }
	while (scanf("%15s", w) == 1) {
		if (!strcmp(w, "view")) { if (scanf("%d %d", &W, &H) != 2) return 2; F3(eye); F3(aim); F(fov); F(roll); }
		else if (!strcmp(w, "sun")) { F3(sun); sun = norm(sun); point = 0; }
		else if (!strcmp(w, "lamp")) { F3(sun); point = 1; }
		else if (!strcmp(w, "box")) {
			Box *b = &boxes[nbox++];
			if (scanf("%d %d", &b->id, &b->mat) != 2) return 2;
			F3(b->c); F3(b->h); F9(b->r);
			if (scanf("%d", &b->slope) != 1) return 2;
		}
		else if (!strcmp(w, "fig")) { Fig *f = &figs[nfig++]; if (scanf("%d", &f->id) != 1) return 2; f->first = nshape; f->n = 0; }
		else {
			Shape *s = &shapes[nshape++];
			figs[nfig - 1].n++;
			s->kind = !strcmp(w, "cone") ? 0 : !strcmp(w, "ball") ? 1 : !strcmp(w, "slab") ? 2 : !strcmp(w, "tail") ? 4 : 3;
			if (scanf("%d", &s->mat) != 1) return 2;
			F(s->k); s->e = 0; if (s->kind != 3) { F(s->e); }
			F3(s->a); F3(s->b);
			if (s->kind == 0 || s->kind == 4) { F(s->ra); F(s->rb); } else { F9(s->r); }
		}
	}
	for (int i = 0; i < nfig; i++) {
		V lo = v(1e9f, 1e9f, 1e9f), hi = v(-1e9f, -1e9f, -1e9f);
		for (int j = figs[i].first; j < figs[i].first + figs[i].n; j++) {
			Shape *s = &shapes[j];
			int line = s->kind == 0 || s->kind == 4;
			V a = s->a, b = line ? s->b : s->a;
			float r = !line ? len(s->b) : fmx(s->ra, s->rb);
			r += 0.1f;
			s->m = mul(add(a, b), 0.5f);
			s->br = r + len(sub(a, b)) / 2;
			if (s->kind == 3) continue;
			lo = v(fmn(lo.x, fmn(a.x, b.x) - r), fmn(lo.y, fmn(a.y, b.y) - r), fmn(lo.z, fmn(a.z, b.z) - r));
			hi = v(fmx(hi.x, fmx(a.x, b.x) + r), fmx(hi.y, fmx(a.y, b.y) + r), fmx(hi.z, fmx(a.z, b.z) + r));
		}
		figs[i].c = mul(add(lo, hi), 0.5f);
		figs[i].rad = len(sub(hi, lo)) / 2;
	}
	V fw = norm(sub(aim, eye)), rt = norm(cross(fw, v(0, 1, 0))), up = cross(rt, fw);
	float cr = cosf(roll), sr = sinf(roll);
	V r2 = add(mul(rt, cr), mul(up, sr)), u2 = sub(mul(up, cr), mul(rt, sr));
	float half = tanf(fov * (float)M_PI / 360);
	float *out = calloc((size_t)W * H * 8, sizeof(float));
#pragma omp parallel for schedule(dynamic, 4)
	for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
		float *o = out + ((size_t)y * W + x) * 8;
		float sx = ((x + 0.5f) / W * 2 - 1) * half * W / H, sy = (1 - (y + 0.5f) / H * 2) * half;
		V d = norm(add(fw, add(mul(r2, sx), mul(u2, sy))));
		float t = 2000; V n = v(0, 0, 0); int id = -1, mat = -1;
		for (int i = 0; i < nbox; i++) if (hitbox(&boxes[i], eye, d, &t, &n)) { id = boxes[i].id; mat = boxes[i].mat; }
		for (int i = 0; i < nfig; i++) if (march(&figs[i], eye, d, &t, 0.0015f)) {
			V p = add(eye, mul(d, t));
			const float e = 0.006f;
			field(&figs[i], p, &mat);
			id = figs[i].id;
			n = norm(v(field(&figs[i], add(p, v(e, 0, 0)), 0) - field(&figs[i], sub(p, v(e, 0, 0)), 0),
				field(&figs[i], add(p, v(0, e, 0)), 0) - field(&figs[i], sub(p, v(0, e, 0)), 0),
				field(&figs[i], add(p, v(0, 0, e)), 0) - field(&figs[i], sub(p, v(0, 0, e)), 0)));
		}
		o[0] = t; o[4] = (float)id; o[5] = (float)mat;
		if (id < 0) continue;
		o[1] = n.x; o[2] = n.y; o[3] = n.z;
		V p = add(add(eye, mul(d, t)), mul(n, 0.03f));
		V l = point ? sub(sun, p) : sun;
		float far = point ? len(l) : 1500;
		l = norm(l);
		float c = dot(n, l);
		o[6] = c;
		o[7] = c > 0 && !dark(p, l, far - 0.05f) ? 1 : 0;
	}
	int size[2] = { W, H };
	fwrite(size, sizeof(int), 2, stdout);
	fwrite(out, sizeof(float), (size_t)W * H * 8, stdout);
	return 0;
}
