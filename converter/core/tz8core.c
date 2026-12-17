// tz8core.c: from the .TZR file of the Lumix DMC-TZ8 (experimental RAW) to DNG. C99, no dependencies.
// The pixels are the same as the reference converter of the project (tz8dng.py); on top of that: full metadata from the
// JPEG, shifted columns put back in place, an RGB thumbnail and optional lossless JPEG compression.
// This product includes DNG technology under license by Adobe.
#include "tz8core.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <math.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#endif

#define WIDTH 4016
#define HEIGHT 3018
#define FIELD_ROWS 1006
#define STRIDE10 3616
#define CROP_X 8
#define CROP_Y 10
#define CROP_W 4000
#define CROP_H 3000
#define THUMB_W 256
#define THUMB_H 192
#define TILE 256

// ColorChecker calibration of the project (calibrazione.json): XYZ (D65) to camera
static const double COLOR_MATRIX1[9] = {
    0.9094501311498885, -0.21334890867245884, -0.07519716390238036,
    -0.16169002013123954, 0.8519031826214174, 0.2771583542083906,
    -0.0076102940959394925, 0.11037996386650387, 0.39094454635637654};
static const double FALLBACK_NEUTRAL[3] = {0.5820433497428894, 1.0, 0.5201238393783569};

// ---------------------------------------------------------------- report
typedef struct { char *p; int n, len; } Text;
static void say(Text *t, const char *fmt, ...) {
    if (!t->p || t->len >= t->n - 1) return;
    va_list a; va_start(a, fmt);
    int k = vsnprintf(t->p + t->len, (size_t)(t->n - t->len), fmt, a);
    va_end(a);
    if (k > 0) t->len += k;
    if (t->len > t->n - 1) t->len = t->n - 1;
}

static uint32_t R32(const uint8_t *d, size_t o) {
    return (uint32_t)d[o] | (uint32_t)d[o + 1] << 8 | (uint32_t)d[o + 2] << 16 | (uint32_t)d[o + 3] << 24;
}

// file names are always UTF-8, Windows included
#ifdef _WIN32
static wchar_t *wide(const char *s) {
    int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
    wchar_t *w = n > 0 ? (wchar_t *)malloc(sizeof(wchar_t) * (size_t)n) : NULL;
    if (w) MultiByteToWideChar(CP_UTF8, 0, s, -1, w, n);
    return w;
}
static FILE *open_file(const char *p, const char *mode) {
    wchar_t *a = wide(p), *b = wide(mode); FILE *f = (a && b) ? _wfopen(a, b) : NULL; free(a); free(b); return f;
}
static int replace_file(const char *from, const char *to) {
    wchar_t *x = wide(from), *y = wide(to); int ok = x && y && MoveFileExW(x, y, MOVEFILE_REPLACE_EXISTING); free(x); free(y); return ok;
}
static void delete_file(const char *p) { wchar_t *w = wide(p); if (w) _wremove(w); free(w); }
#else
static FILE *open_file(const char *p, const char *mode) { return fopen(p, mode); }
static int replace_file(const char *from, const char *to) { return rename(from, to) == 0; }
static void delete_file(const char *p) { remove(p); }
#endif

static uint8_t *read_file(const char *path, size_t *len) {
    FILE *f = open_file(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    if (n < 0) { fclose(f); return NULL; }
    uint8_t *b = (uint8_t *)malloc((size_t)n + 16);
    if (!b) { fclose(f); return NULL; }
    size_t r = fread(b, 1, (size_t)n, f);
    fclose(f);
    *len = r;
    return b;
}

// ---------------------------------------------------------------- decoding
// A 16-byte block is a 128-bit little-endian integer, read from the top bit down.
typedef struct { uint64_t lo, hi; int pos; } Bits;
static inline int64_t get_bits(Bits *b, int k) {
    int p = b->pos, s = p - k;
    uint64_t v, m = (k >= 64) ? ~0ULL : ((1ULL << k) - 1);
    if (s >= 64) v = b->hi >> (s - 64);
    else if (p <= 64) v = b->lo >> s;
    else { int nh = p - 64, nl = k - nh;
        uint64_t h = b->hi & ((1ULL << nh) - 1);
        uint64_t l = (nl > 0) ? (b->lo >> (64 - nl)) : 0;
        v = (h << nl) | l; }
    b->pos = s;
    return (int64_t)(v & m);
}
static inline void load_block(Bits *b, const uint8_t *q) {
    uint64_t lo = 0, hi = 0;
    for (int i = 7; i >= 0; i--) { lo = lo << 8 | q[i]; hi = hi << 8 | q[8 + i]; }
    b->lo = lo; b->hi = hi; b->pos = 128;
}

// 12 bit: 14 pixels per block, dcraw's rules, threshold 11
static void decode12_row(const uint8_t *row, int stride, int32_t *out, int nout) {
    int nb = stride / 16, o = 0;
    for (int bl = 0; bl < nb; bl++) {
        Bits b; load_block(&b, row + 16 * bl);
        int64_t pred[2] = {0, 0}, nonz[2] = {0, 0}, sh = 0;
        for (int i = 0; i < 14; i++) {
            int k = i & 1;
            if (i % 3 == 2) sh = 4 >> (3 - get_bits(&b, 2));
            int64_t val = pred[k];
            if (nonz[k] != 0) {
                int64_t j = get_bits(&b, 8);
                int64_t q = pred[k] - ((int64_t)0x80 << sh);
                if (q < 0 || sh == 4) q &= ((int64_t)1 << sh) - 1;
                q += j << sh;
                if (j != 0) val = q;
            } else {
                int64_t va = get_bits(&b, 8);
                if (va != 0 || i > 11) { int64_t vb = get_bits(&b, 4); val = (va << 4) | vb; }
                nonz[k] = va;
            }
            pred[k] = val;
            if (o < nout) out[o] = (int32_t)(val > 4095 ? 4095 : (val < 0 ? 0 : val));
            o++;
        }
    }
}

// 10 bit (burst mode of early test builds): 18 pixels per block
static void decode10_row(const uint8_t *row, int stride, int32_t *out, int nout) {
    int nb = stride / 16, o = 0;
    for (int bl = 0; bl < nb; bl++) {
        Bits b; load_block(&b, row + 16 * bl);
        int64_t v[18], pred[2];
        pred[0] = get_bits(&b, 10); v[0] = pred[0];
        pred[1] = get_bits(&b, 10); v[1] = pred[1];
        int i = 2;
        for (int g = 0; g < 6; g++) {
            int64_t h = get_bits(&b, 2), sh = 4 >> (3 - h);
            for (int t = 0; t < (g < 5 ? 3 : 1); t++) {
                int64_t j = get_bits(&b, 6); int k = i & 1;
                int64_t q = pred[k] - ((int64_t)32 << sh);
                if (q < 0 || sh == 4) q &= ((int64_t)1 << sh) - 1;
                pred[k] = q + (j << sh);
                v[i++] = pred[k];
            }
        }
        for (int t = 0; t < 18; t++, o++)
            if (o < nout) out[o] = (int32_t)(v[t] > 1023 ? 1023 : (v[t] < 0 ? 0 : v[t]));
    }
}

// Overwritten rows (10 bit only): long runs that repeat every 5 bytes
static void overwritten_rows(const uint8_t *x, int n, int stride, int z, uint8_t *bad) {
    long L = (long)n * stride, per = 5, minimum = 2000;
    long a = -1;
    for (long i = 0; i <= L - per; i++) {
        int e = (i < L - per) && x[i] == x[i + per];
        if (e && a < 0) a = i;
        if (!e && a >= 0) {
            long bb = i;
            if (bb - a >= minimum) {
                int same = 1;
                for (long t = a; t < bb; t++) if (x[t] != x[a]) { same = 0; break; }
                if (!same) {
                    long a2 = a / STRIDE10, b2 = (bb + per) / STRIDE10;
                    if (b2 > n - 1) b2 = n - 1;
                    for (long r = a2; r <= b2; r++) { long y = 3 * r + z; if (y < HEIGHT) bad[y] = 1; }
                }
            }
            a = -1;
        }
    }
}

// ---------------------------------------------------------------- metadata from the JPEG
// Copied: orientation, dates, artist and copyright, the whole EXIF of the shot, the Panasonic maker notes and GPS.
// Left out: the entries that describe the JPEG file itself (size, compression, color space, thumbnail).
enum { T_BYTE = 1, T_ASCII = 2, T_SHORT = 3, T_LONG = 4, T_RATIONAL = 5, T_UNDEF = 7, T_SRATIONAL = 10 };
#define MAX_ENTRIES 160
typedef struct { uint16_t tag, typ; uint32_t cnt, len; uint8_t *raw; } Entry;
typedef struct { Entry v[MAX_ENTRIES]; int n; } Ifd;
typedef struct {
    Ifd ifd0, exif, gps;
    uint32_t note_at;        // position of the MakerNote in the JPEG: its pointers count from the start of the TIFF
    uint32_t wb[3];          // R, G, B white balance levels (Panasonic maker notes)
    char model[64], date[32];
} Meta;

static void free_ifd(Ifd *d) { for (int i = 0; i < d->n; i++) free(d->v[i].raw); d->n = 0; }
static void free_meta(Meta *m) { if (m) { free_ifd(&m->ifd0); free_ifd(&m->exif); free_ifd(&m->gps); free(m); } }

static uint8_t *new_entry(Ifd *d, int tag, int typ, uint32_t cnt, uint32_t len) {
    if (d->n >= MAX_ENTRIES) return NULL;
    uint8_t *r = (uint8_t *)calloc(1, (size_t)len + 4); if (!r) return NULL;
    Entry *v = &d->v[d->n++]; v->tag = (uint16_t)tag; v->typ = (uint16_t)typ; v->cnt = cnt; v->len = len; v->raw = r;
    return r;
}
static const Entry *find(const Ifd *d, int tag) { for (int i = 0; i < d->n; i++) if (d->v[i].tag == tag) return &d->v[i]; return NULL; }

typedef struct { const uint8_t *t; size_t n; int be; } Tiff;
static uint32_t tu16(const Tiff *x, size_t o) { if (o > x->n || x->n - o < 2) return 0;
    return x->be ? (uint32_t)(x->t[o] << 8 | x->t[o + 1]) : (uint32_t)(x->t[o] | x->t[o + 1] << 8); }
static uint32_t tu32(const Tiff *x, size_t o) { if (o > x->n || x->n - o < 4) return 0;
    return x->be ? ((uint32_t)x->t[o] << 24 | (uint32_t)x->t[o + 1] << 16 | (uint32_t)x->t[o + 2] << 8 | x->t[o + 3])
                 : ((uint32_t)x->t[o] | (uint32_t)x->t[o + 1] << 8 | (uint32_t)x->t[o + 2] << 16 | (uint32_t)x->t[o + 3] << 24); }
static const uint8_t TYPE_SIZE[13] = {0, 1, 1, 2, 4, 8, 1, 1, 2, 4, 8, 4, 8};

// copies an entry of the JPEG (at 'e') into d, always little endian; returns where its data was, 0 if invalid
static size_t copy_entry(Ifd *d, const Tiff *x, size_t e) {
    uint32_t tag = tu16(x, e), typ = tu16(x, e + 2), cnt = tu32(x, e + 4);
    if (typ < 1 || typ > 12 || !cnt || cnt > 0x10000) return 0;
    uint32_t tot = TYPE_SIZE[typ] * cnt; size_t o = tot <= 4 ? e + 8 : tu32(x, e + 8);
    if (o > x->n || x->n - o < tot || find(d, (int)tag)) return 0;
    uint8_t *r = new_entry(d, (int)tag, (int)typ, cnt, tot); if (!r) return 0;
    memcpy(r, x->t + o, tot);
    uint32_t w = (typ == 5 || typ == 10) ? 4 : TYPE_SIZE[typ];          // rationals: two 4-byte integers
    if (x->be && w > 1) for (uint32_t i = 0; i + w <= tot; i += w)
        for (uint32_t j = 0; j < w / 2; j++) { uint8_t q = r[i + j]; r[i + j] = r[i + w - 1 - j]; r[i + w - 1 - j] = q; }
    return o;
}
static int in_list(uint32_t tag, const uint16_t *l, int n) { for (int i = 0; i < n; i++) if (l[i] == tag) return 1; return 0; }

static int panasonic_note(const uint8_t *m, size_t n) { return n >= 18 && !memcmp(m, "Panasonic\0\0\0", 12); }

// 1 = read; 0 = unreadable JPEG or no EXIF
static int read_meta(const char *path, Meta *m) {
    size_t n = 0; uint8_t *b = read_file(path, &n); int ok = 0;
    if (!b) return 0;
    static const uint16_t from_ifd0[] = {0x010E, 0x0112, 0x011A, 0x011B, 0x0128, 0x0132, 0x013B, 0x4746, 0x4749, 0x8298};
    static const uint16_t not_exif[] = {0x9101, 0x9102, 0xA000, 0xA001, 0xA002, 0xA003, 0xA005};
    size_t p = 2;
    if (n < 4 || b[0] != 0xFF || b[1] != 0xD8) { free(b); return 0; }
    while (!ok && p + 4 <= n && b[p] == 0xFF && b[p + 1] != 0xDA) {
        size_t l = (size_t)(b[p + 2] << 8 | b[p + 3]);
        if (l < 2 || p + 2 + l > n) break;
        if (b[p + 1] == 0xE1 && l >= 16 && !memcmp(b + p + 4, "Exif\0\0", 6)) {
            Tiff x = {b + p + 10, l - 8, b[p + 10] == 'M'};
            size_t i0 = tu32(&x, 4), exo = 0, gpo = 0; uint32_t ne = tu16(&x, i0);
            for (uint32_t i = 0; i < ne && i < 512; i++) {
                size_t e = i0 + 2 + 12 * (size_t)i; uint32_t tag = tu16(&x, e);
                if (tag == 0x8769) exo = tu32(&x, e + 8);
                else if (tag == 0x8825) gpo = tu32(&x, e + 8);
                else if (tag == 0x0110 && tu16(&x, e + 2) == T_ASCII) {
                    uint32_t c = tu32(&x, e + 4); size_t o = c <= 4 ? e + 8 : tu32(&x, e + 8);
                    for (uint32_t j = 0; j < c && j < sizeof m->model - 1 && o + j < x.n; j++) m->model[j] = (char)x.t[o + j];
                } else if (in_list(tag, from_ifd0, (int)(sizeof from_ifd0 / 2))) copy_entry(&m->ifd0, &x, e);
            }
            if (exo) { ne = tu16(&x, exo);
                for (uint32_t i = 0; i < ne && i < 512; i++) {
                    size_t e = exo + 2 + 12 * (size_t)i; uint32_t tag = tu16(&x, e);
                    if (in_list(tag, not_exif, (int)(sizeof not_exif / 2))) continue;
                    if (tag == 0x927C) {       // only little-endian Panasonic notes: others cannot be moved safely
                        size_t o = tu32(&x, e + 8);
                        if (x.be || o > x.n || !panasonic_note(x.t + o, x.n - o)) continue;
                        m->note_at = (uint32_t)o;
                    }
                    copy_entry(&m->exif, &x, e);
                } }
            if (gpo) { ne = tu16(&x, gpo); for (uint32_t i = 0; i < ne && i < 512; i++) copy_entry(&m->gps, &x, gpo + 2 + 12 * (size_t)i); }
            const Entry *q = find(&m->exif, 0x927C);
            if (q && q->len >= 14) { Tiff y = {q->raw, q->len, 0}; ne = tu16(&y, 12);
                for (uint32_t i = 0; i < ne && i < 512; i++) { size_t e = 14 + 12 * (size_t)i; uint32_t tag = tu16(&y, e);
                    if (tag >= 0x8004 && tag <= 0x8006 && tu16(&y, e + 2) == T_SHORT) m->wb[tag - 0x8004] = tu16(&y, e + 8); } }
            q = find(&m->exif, 0x9003); if (!q) q = find(&m->ifd0, 0x0132);
            if (q) snprintf(m->date, sizeof m->date, "%.20s", (const char *)q->raw);
            ok = m->exif.n > 0;
        }
        p += 2 + l;
    }
    free(b);
    return ok;
}

// ---------------------------------------------------------------- TIFF/DNG writer
static void put32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24); }
static void put16(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); }
static void t_long(Ifd *d, int tag, const uint32_t *x, int k) { uint8_t *r = new_entry(d, tag, T_LONG, (uint32_t)k, (uint32_t)(4 * k)); if (r) for (int i = 0; i < k; i++) put32(r + 4 * i, x[i]); }
static void t_long1(Ifd *d, int tag, uint32_t x) { t_long(d, tag, &x, 1); }
static void t_short(Ifd *d, int tag, const uint32_t *x, int k) { uint8_t *r = new_entry(d, tag, T_SHORT, (uint32_t)k, (uint32_t)(2 * k)); if (r) for (int i = 0; i < k; i++) put16(r + 2 * i, x[i]); }
static void t_short1(Ifd *d, int tag, uint32_t x) { t_short(d, tag, &x, 1); }
static void t_bytes(Ifd *d, int tag, int typ, const void *x, uint32_t k) { uint8_t *r = new_entry(d, tag, typ, k, k); if (r) memcpy(r, x, k); }
static void t_ascii(Ifd *d, int tag, const char *s) { t_bytes(d, tag, T_ASCII, s, (uint32_t)strlen(s) + 1); }
static void t_rat(Ifd *d, int tag, int typ, const uint32_t *nd, int k) { uint8_t *r = new_entry(d, tag, typ, (uint32_t)k, (uint32_t)(8 * k)); if (r) for (int i = 0; i < 2 * k; i++) put32(r + 4 * i, nd[i]); }
static int32_t rat10000(double x) { return (int32_t)nearbyint(x * 10000.0); }
static int cmp_entry(const void *a, const void *b) { return (int)((const Entry *)a)->tag - (int)((const Entry *)b)->tag; }

static uint32_t ifd_size(const Ifd *d) {
    uint32_t n = 2 + 12 * (uint32_t)d->n + 4;
    for (int i = 0; i < d->n; i++) if (d->v[i].len > 4) n += d->v[i].len + d->v[i].len % 2;
    return n;
}
// writes the IFD to 'out', which sits at 'base' in the file; note_at: old position of the MakerNote, whose pointers move
static void lay_out(Ifd *d, uint32_t base, uint8_t *out, uint32_t note_at) {
    qsort(d->v, (size_t)d->n, sizeof(Entry), cmp_entry);
    uint32_t p = 2, x = 2 + 12 * (uint32_t)d->n + 4;
    memset(out, 0, ifd_size(d)); put16(out, (uint32_t)d->n);
    for (int i = 0; i < d->n; i++, p += 12) {
        const Entry *v = &d->v[i];
        put16(out + p, v->tag); put16(out + p + 2, v->typ); put32(out + p + 4, v->cnt);
        if (v->len <= 4) { memcpy(out + p + 8, v->raw, v->len); continue; }
        put32(out + p + 8, base + x); memcpy(out + x, v->raw, v->len);
        if (v->tag == 0x927C && note_at && panasonic_note(v->raw, v->len)) {
            uint8_t *m = out + x; Tiff y = {m, v->len, 0}; uint32_t ne = tu16(&y, 12);
            for (uint32_t k = 0; k < ne && 14 + 12 * (size_t)(k + 1) <= v->len; k++) {
                uint8_t *e = m + 14 + 12 * k; uint32_t t = tu16(&y, 14 + 12 * k + 2), c = tu32(&y, 14 + 12 * k + 4), o = tu32(&y, 14 + 12 * k + 8);
                if (t >= 1 && t <= 12 && (uint64_t)TYPE_SIZE[t] * c > 4 && o >= note_at && o - note_at < v->len) put32(e + 8, o - note_at + base + x);
            }
        }
        x += v->len + v->len % 2;
    }
}

// ---------------------------------------------------------------- lossless JPEG (ITU T.81, process 14, predictor 1)
// Each 256 x 256 tile is one JPEG image with two interleaved components, 128 samples wide: the predictor then always
// works on pixels of the same CFA color. 16-bit precision, one Huffman table per tile, optimized for the tile.
typedef struct { uint8_t *p; size_t n, cap; uint32_t acc; int bits; int fail; } Out;
static void out_byte(Out *o, uint8_t b) {
    if (o->n == o->cap) {
        size_t c = o->cap ? o->cap * 2 : 1 << 20; uint8_t *q = (uint8_t *)realloc(o->p, c);
        if (!q) { o->fail = 1; return; } o->p = q; o->cap = c; }
    o->p[o->n++] = b;
}
static void out_bits(Out *o, uint32_t v, int k) {
    if (!k) return;
    o->acc = (o->acc << k) | (v & ((1u << k) - 1)); o->bits += k;
    while (o->bits >= 8) {
        uint8_t b = (uint8_t)(o->acc >> (o->bits - 8)); out_byte(o, b);
        if (b == 0xFF) out_byte(o, 0);              // byte stuffing
        o->bits -= 8;
    }
}
static void out_marker(Out *o, int m, const uint8_t *seg, int len) {
    out_byte(o, 0xFF); out_byte(o, (uint8_t)m);
    if (seg) { out_byte(o, (uint8_t)((len + 2) >> 8)); out_byte(o, (uint8_t)(len + 2)); for (int i = 0; i < len; i++) out_byte(o, seg[i]); }
}

// code lengths of an optimal Huffman table for the 17 categories (T.81 Annex K.2, limited to 16 bits)
static int huffman_table(const uint32_t count[17], uint8_t bits[17], uint8_t vals[17]) {
    long freq[18]; int size[18], other[18], nb[40] = {0}, n = 0;
    for (int i = 0; i < 18; i++) { freq[i] = i < 17 ? (long)count[i] : 1; size[i] = 0; other[i] = -1; }   // 17: reserved
    for (;;) {
        int v1 = -1, v2 = -1;
        for (int i = 0; i < 18; i++) if (freq[i] > 0 && (v1 < 0 || freq[i] <= freq[v1])) v1 = i;
        for (int i = 0; i < 18; i++) if (freq[i] > 0 && i != v1 && (v2 < 0 || freq[i] <= freq[v2])) v2 = i;
        if (v2 < 0) break;
        freq[v1] += freq[v2]; freq[v2] = 0;
        size[v1]++; while (other[v1] >= 0) { v1 = other[v1]; size[v1]++; }
        other[v1] = v2;
        size[v2]++; while (other[v2] >= 0) { v2 = other[v2]; size[v2]++; }
    }
    for (int i = 0; i < 18; i++) if (size[i]) nb[size[i]]++;
    for (int i = 39; i > 16; i--)
        while (nb[i] > 0) { int j = i - 2; while (nb[j] == 0) j--; nb[i] -= 2; nb[i - 1]++; nb[j + 1] += 2; nb[j]--; }
    int i = 16; while (i > 0 && nb[i] == 0) i--;
    nb[i]--;                                        // drop the reserved all-ones code
    for (int len = 1; len < 40; len++) for (int s = 0; s < 17; s++) if (size[s] == len) vals[n++] = (uint8_t)s;
    bits[0] = 0; for (int k = 1; k <= 16; k++) bits[k] = (uint8_t)nb[k];
    return n;
}

static int category(int d) { int a = d < 0 ? -d : d, s = 0; while (a) { s++; a >>= 1; } return s; }

// one tile: (tx, ty) is its top left corner; pixels past the edge repeat the last column or row of the same color
static void encode_tile(const uint16_t *img, int tx, int ty, int32_t *diff, Out *o) {
    uint32_t count[17] = {0};
    for (int r = 0; r < TILE; r++) {
        int y = ty + r; if (y >= HEIGHT) y = HEIGHT - 2 + (y & 1);
        int yu = ty + r - 1; if (yu >= HEIGHT) yu = HEIGHT - 2 + (yu & 1);
        for (int c = 0; c < TILE; c++) {
            int x = tx + c; if (x >= WIDTH) x = WIDTH - 2 + (x & 1);
            int pred;
            if (r == 0 && c < 2) pred = 1 << 15;
            else if (c < 2) pred = img[(size_t)yu * WIDTH + x];
            else { int xl = tx + c - 2; if (xl >= WIDTH) xl = WIDTH - 2 + (xl & 1); pred = img[(size_t)y * WIDTH + xl]; }
            int d = (img[(size_t)y * WIDTH + x] - pred) & 0xFFFF; if (d > 32768) d -= 65536;
            diff[r * TILE + c] = d; count[category(d)]++;
        }
    }
    uint8_t bits[17], vals[17]; int nv = huffman_table(count, bits, vals);
    uint16_t code[17] = {0}; uint8_t len[17] = {0};
    { int k = 0; uint32_t c = 0; for (int l = 1; l <= 16; l++) { for (int i = 0; i < bits[l]; i++, k++) { code[vals[k]] = (uint16_t)c++; len[vals[k]] = (uint8_t)l; } c <<= 1; } }
    out_marker(o, 0xD8, NULL, 0);
    { uint8_t s[12] = {16, TILE >> 8, TILE & 255, (TILE / 2) >> 8, (TILE / 2) & 255, 2, 1, 0x11, 0, 2, 0x11, 0}; out_marker(o, 0xC3, s, 12); }
    { uint8_t s[34]; s[0] = 0; memcpy(s + 1, bits + 1, 16); memcpy(s + 17, vals, (size_t)nv); out_marker(o, 0xC4, s, 17 + nv); }
    { uint8_t s[8] = {2, 1, 0, 2, 0, 1, 0, 0}; out_marker(o, 0xDA, s, 8); }
    o->acc = 0; o->bits = 0;
    for (int i = 0; i < TILE * TILE; i++) {
        int d = diff[i], s = category(d);
        out_bits(o, code[s], len[s]);
        if (s && s < 16) out_bits(o, (uint32_t)(d < 0 ? d - 1 : d), s);
    }
    if (o->bits) out_bits(o, 0x7F, 8 - o->bits);    // pad with ones
    out_marker(o, 0xD9, NULL, 0);
}

// all tiles, row by row; len[i] = size of tile i
static uint8_t *encode_lossless(const uint16_t *img, uint32_t *len, size_t *total) {
    Out o = {0}; int32_t *diff = (int32_t *)malloc(sizeof(int32_t) * TILE * TILE); int i = 0;
    if (!diff) return NULL;
    for (int ty = 0; ty < HEIGHT; ty += TILE)
        for (int tx = 0; tx < WIDTH; tx += TILE) {
            size_t start = o.n; encode_tile(img, tx, ty, diff, &o); len[i++] = (uint32_t)(o.n - start);
            if (o.fail) break;
        }
    free(diff);
    if (o.fail) { free(o.p); return NULL; }
    *total = o.n;
    return o.p;
}
#define TILES_ACROSS ((WIDTH + TILE - 1) / TILE)
#define TILES_DOWN ((HEIGHT + TILE - 1) / TILE)
#define N_TILES (TILES_ACROSS * TILES_DOWN)

// ---------------------------------------------------------------- thumbnail
// 256 x 192 sRGB, from the raw itself (also without the JPEG): average of each area of the crop, camera white balance,
// color matrix, exposure brought up for dark scenes (at most 3 stops), sRGB curve. Not corrected for distortion,
// like the DNG.
static void invert3(const double m[9], double r[9]) {
    double d = m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6]);
    r[0] = (m[4] * m[8] - m[5] * m[7]) / d; r[1] = (m[2] * m[7] - m[1] * m[8]) / d; r[2] = (m[1] * m[5] - m[2] * m[4]) / d;
    r[3] = (m[5] * m[6] - m[3] * m[8]) / d; r[4] = (m[0] * m[8] - m[2] * m[6]) / d; r[5] = (m[2] * m[3] - m[0] * m[5]) / d;
    r[6] = (m[3] * m[7] - m[4] * m[6]) / d; r[7] = (m[1] * m[6] - m[0] * m[7]) / d; r[8] = (m[0] * m[4] - m[1] * m[3]) / d;
}
static int cmp_float(const void *a, const void *b) { float x = *(const float *)a, y = *(const float *)b; return (x > y) - (x < y); }
static int make_thumbnail(const uint16_t *img, int black, int white, const double neutral[3], uint8_t *out) {
    static const double XYZ_SRGB[9] = {0.4124564, 0.3575761, 0.1804375, 0.2126729, 0.7151522, 0.0721750, 0.0193339, 0.1191920, 0.9503041};
    double cam_rgb[9], rgb_cam[9], mul[3];
    for (int i = 0; i < 3; i++) {
        double s = 0;
        for (int j = 0; j < 3; j++) { double v = 0; for (int k = 0; k < 3; k++) v += COLOR_MATRIX1[3 * i + k] * XYZ_SRGB[3 * k + j]; cam_rgb[3 * i + j] = v; s += v; }
        for (int j = 0; j < 3; j++) cam_rgb[3 * i + j] /= s;
        mul[i] = neutral[1] / neutral[i];
    }
    invert3(cam_rgb, rgb_cam);
    double *acc = (double *)calloc((size_t)THUMB_W * THUMB_H * 4, sizeof(double));
    float *rgb = (float *)malloc(sizeof(float) * THUMB_W * THUMB_H * 3), *mx = (float *)malloc(sizeof(float) * THUMB_W * THUMB_H);
    if (!acc || !rgb || !mx) { free(acc); free(rgb); free(mx); return 0; }
    for (int cy = 0; cy < CROP_H; cy += 2) {
        int oy = cy * THUMB_H / CROP_H; const uint16_t *r0 = img + (size_t)(CROP_Y + cy) * WIDTH + CROP_X, *r1 = r0 + WIDTH;
        for (int cx = 0; cx < CROP_W; cx += 2) {           // G B / R G
            double *a = acc + 4 * ((size_t)oy * THUMB_W + (size_t)(cx * THUMB_W / CROP_W));
            a[0] += r1[cx]; a[1] += (r0[cx] + r1[cx + 1]) * 0.5; a[2] += r0[cx + 1]; a[3] += 1;
        }
    }
    double range = white - black;
    for (int i = 0; i < THUMB_W * THUMB_H; i++) {
        double c[3], m = 0;
        for (int k = 0; k < 3; k++) { double v = (acc[4 * i + k] / acc[4 * i + 3] - black) / range * mul[k]; c[k] = v < 0 ? 0 : v > 1 ? 1 : v; }
        for (int k = 0; k < 3; k++) { double v = rgb_cam[3 * k] * c[0] + rgb_cam[3 * k + 1] * c[1] + rgb_cam[3 * k + 2] * c[2];
            rgb[3 * i + k] = (float)v; if (v > m) m = v; }
        mx[i] = (float)m;
    }
    qsort(mx, (size_t)THUMB_W * THUMB_H, sizeof(float), cmp_float);
    double p = mx[(size_t)(THUMB_W * THUMB_H * 0.99)], gain = p > 0 ? 1.0 / p : 8;
    if (gain < 1) gain = 1;
    if (gain > 8) gain = 8;
    for (int i = 0; i < THUMB_W * THUMB_H * 3; i++) {
        double v = rgb[i] * gain; v = v <= 0 ? 0 : v >= 1 ? 1 : v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055;
        out[i] = (uint8_t)(v * 255 + 0.5);
    }
    free(acc); free(rgb); free(mx);
    return 1;
}

// ---------------------------------------------------------------- DNG
// IFD0: thumbnail and the tags of the whole file (color, EXIF, GPS). SubIFD: the raw, one strip or 256 x 256 tiles.
typedef struct { int lossless; uint32_t data_at, thumb_at, sub_at, exif_at, gps_at; uint32_t len[N_TILES]; size_t raw_len; } Layout;

static void build_ifd0(Ifd *d, const Meta *m, const Layout *L, const uint32_t neutral[6]) {
    t_long1(d, 254, 1); t_long1(d, 256, THUMB_W); t_long1(d, 257, THUMB_H);
    { uint32_t x[3] = {8, 8, 8}; t_short(d, 258, x, 3); }
    t_short1(d, 259, 1); t_short1(d, 262, 2); t_ascii(d, 271, "Panasonic"); t_ascii(d, 272, "DMC-TZ8");
    t_long1(d, 273, L->thumb_at); t_short1(d, 277, 3); t_long1(d, 278, THUMB_H); t_long1(d, 279, THUMB_W * THUMB_H * 3);
    t_short1(d, 284, 1); t_ascii(d, 305, "TZ8 Converter " TZ8_VERSION);
    t_long1(d, 330, L->sub_at);
    if (L->exif_at) t_long1(d, 34665, L->exif_at);
    if (L->gps_at) t_long1(d, 34853, L->gps_at);
    { uint8_t x[4] = {1, 4, 0, 0}; t_bytes(d, 50706, T_BYTE, x, 4); }
    { uint8_t x[4] = {1, 1, 0, 0}; t_bytes(d, 50707, T_BYTE, x, 4); }
    t_ascii(d, 50708, "Panasonic DMC-TZ8 (experimental RAW)");
    { uint32_t x[18]; for (int i = 0; i < 9; i++) { x[2 * i] = (uint32_t)rat10000(COLOR_MATRIX1[i]); x[2 * i + 1] = 10000; } t_rat(d, 50721, T_SRATIONAL, x, 9); }
    t_rat(d, 50728, T_RATIONAL, neutral, 3);
    t_short1(d, 50778, 21);
    for (int i = 0; i < m->ifd0.n; i++) { const Entry *v = &m->ifd0.v[i]; uint8_t *r = new_entry(d, v->tag, v->typ, v->cnt, v->len); if (r) memcpy(r, v->raw, v->len); }
    if (!find(d, 274)) t_short1(d, 274, 1);
}
static void build_raw_ifd(Ifd *d, const Layout *L, int black, int white) {
    t_long1(d, 254, 0); t_long1(d, 256, WIDTH); t_long1(d, 257, HEIGHT); t_short1(d, 258, 16);
    t_short1(d, 259, L->lossless ? 7 : 1); t_short1(d, 262, 32803); t_short1(d, 277, 1); t_short1(d, 284, 1);
    if (L->lossless) {
        uint32_t off[N_TILES]; uint32_t p = L->data_at;
        for (int i = 0; i < N_TILES; i++) { off[i] = p; p += L->len[i]; }
        t_long1(d, 322, TILE); t_long1(d, 323, TILE); t_long(d, 324, off, N_TILES); t_long(d, 325, L->len, N_TILES);
    } else {
        t_long1(d, 273, L->data_at); t_long1(d, 278, HEIGHT); t_long1(d, 279, WIDTH * HEIGHT * 2);
    }
    { uint32_t x[2] = {2, 2}; t_short(d, 33421, x, 2); }
    { uint8_t x[4] = {1, 2, 0, 1}; t_bytes(d, 33422, T_BYTE, x, 4); }          // GBRG
    { uint8_t x[3] = {0, 1, 2}; t_bytes(d, 50710, T_BYTE, x, 3); }
    t_short1(d, 50711, 1);
    { uint32_t x[2] = {1, 1}; t_short(d, 50713, x, 2); }
    t_long1(d, 50714, (uint32_t)black); t_long1(d, 50717, (uint32_t)white);
    { uint32_t x[2] = {CROP_X, CROP_Y}; t_long(d, 50719, x, 2); }
    { uint32_t x[2] = {CROP_W, CROP_H}; t_long(d, 50720, x, 2); }
}

static uint32_t up16(uint32_t x) { return x + (16 - x % 16) % 16; }

static int write_dng(const char *path, const uint16_t *img, Meta *m, int black, int white, const uint32_t neutral[6],
                     int lossless, size_t *size) {
    Layout L; memset(&L, 0, sizeof L); L.lossless = lossless;
    uint8_t *data = NULL, *thumb = (uint8_t *)malloc(THUMB_W * THUMB_H * 3);
    double nd[3]; for (int i = 0; i < 3; i++) nd[i] = (double)neutral[2 * i] / neutral[2 * i + 1];
    if (!thumb || !make_thumbnail(img, black, white, nd, thumb)) { free(thumb); return 0; }
    if (lossless) { data = encode_lossless(img, L.len, &L.raw_len); if (!data) { free(thumb); return 0; } }
    else {
        L.raw_len = (size_t)WIDTH * HEIGHT * 2; data = (uint8_t *)malloc(L.raw_len); if (!data) { free(thumb); return 0; }
        for (size_t i = 0; i < (size_t)WIDTH * HEIGHT; i++) put16(data + 2 * i, img[i]);
    }
    Ifd *d0 = (Ifd *)calloc(1, sizeof *d0), *ds = (Ifd *)calloc(1, sizeof *ds);
    if (!d0 || !ds) { free(d0); free(ds); free(data); free(thumb); return 0; }
    // first pass for the sizes only (the number of entries does not depend on the offsets)
    L.exif_at = m->exif.n ? 1 : 0; L.gps_at = m->gps.n ? 1 : 0;
    build_ifd0(d0, m, &L, neutral); build_raw_ifd(ds, &L, black, white);
    uint32_t l0 = ifd_size(d0), le = m->exif.n ? ifd_size(&m->exif) : 0, lg = m->gps.n ? ifd_size(&m->gps) : 0, ls = ifd_size(ds);
    free_ifd(d0); free_ifd(ds);
    L.exif_at = le ? 8 + l0 : 0; L.gps_at = lg ? 8 + l0 + le : 0; L.sub_at = 8 + l0 + le + lg;
    L.thumb_at = up16(L.sub_at + ls); L.data_at = up16(L.thumb_at + THUMB_W * THUMB_H * 3);
    build_ifd0(d0, m, &L, neutral); build_raw_ifd(ds, &L, black, white);
    uint8_t *head = (uint8_t *)calloc(1, L.data_at);
    size_t lp = strlen(path) + 16; char *tmp = (char *)malloc(lp);
    int ok = 0; FILE *f = NULL;
    if (head && tmp && ifd_size(d0) == l0 && ifd_size(ds) == ls) {
        memcpy(head, "II*\0\10\0\0\0", 8);
        lay_out(d0, 8, head + 8, 0);
        if (le) lay_out(&m->exif, L.exif_at, head + L.exif_at, m->note_at);
        if (lg) lay_out(&m->gps, L.gps_at, head + L.gps_at, 0);
        lay_out(ds, L.sub_at, head + L.sub_at, 0);
        memcpy(head + L.thumb_at, thumb, THUMB_W * THUMB_H * 3);
        snprintf(tmp, lp, "%s.partial", path);          // the DNG gets its name only once complete
        f = open_file(tmp, "wb");
    }
    if (f) {
        ok = fwrite(head, 1, L.data_at, f) == L.data_at && fwrite(data, 1, L.raw_len, f) == L.raw_len && !ferror(f);
        if (fclose(f) != 0) ok = 0;
        if (ok) ok = replace_file(tmp, path);
        if (!ok) delete_file(tmp);
    }
    *size = L.data_at + L.raw_len;
    free_ifd(d0); free_ifd(ds); free(d0); free(ds); free(head); free(tmp); free(data); free(thumb);
    return ok;
}

// ---------------------------------------------------------------- repairs
static const char *base_name(const char *p) {
    const char *s = p;
    for (const char *q = p; *q; q++) if (*q == '/'
#ifdef _WIN32
        || *q == '\\' || *q == ':'
#endif
        ) s = q + 1;
    return s;
}

// Shifted columns. The sensor sends each row in three thirds: first columns 3k+1, then 3k+2, then 3k. In one shot
// (P1000139) in the first pass, on alternate rows, the stream was one step late: each third landed in the place of the
// next one and the last one in the following row (6 rows further down in the frame). The defect happens before the raw
// is stored: the JPEG has it too. All the values are there and go back to their place, without interpolation.
// For each pass and row parity the readings "in place", "shifted forward" and "shifted backward" are compared with the
// rows at +-2 (same color, other passes), in 10 bands. ORIGIN[hypothesis][true column % 3] = {row, column}.
static const int ORIGIN[3][3][2] = {
    {{0, 0}, {0, 1}, {0, 2}},
    {{6, 1}, {0, 2}, {0, 0}},          // forward: the case seen in P1000139
    {{0, 2}, {-6, 0}, {0, 1}}};        // backward: the opposite case, never seen so far
static double thirds_error(const int32_t *f, int y, int ip) {
    const int32_t *r = f + (size_t)y * WIDTH, *up = r - 2 * WIDTH, *down = r + 2 * WIDTH;
    double s = 0; int n = 0;
    for (int j = 0; j < 3; j++) {
        const int32_t *o = r + ORIGIN[ip][j][0] * WIDTH + ORIGIN[ip][j][1];
        for (int k = 4; k < WIDTH / 3 - 4; k++) {
            double d = fabs(o[3 * k] - (up[3 * k + j] + down[3 * k + j]) / 2.0);
            s += d > 300 ? 300 : d; n++;
        }
    }
    return s / n;
}
static int fix_columns(int32_t *f, const uint8_t *bad, Text *T) {
    int warnings = 0, shift[3][2] = {{0}};
    for (int z = 0; z < 3; z++) for (int par = 0; par < 2; par++) {
        double tot[3] = {0}; int votes[3] = {0}, bands = 0;
        for (int b = 0; b < 10; b++) {
            double q[3] = {0}; int n = 0;
            for (int y = 12 + b * 299; y < 12 + (b + 1) * 299 && y < HEIGHT - 6; y++) {
                if (y % 3 != z || y % 2 != par || (y / 6) % 4) continue;
                if (bad[y] || bad[y - 2] || bad[y + 2] || bad[y - 6] || bad[y + 6]) continue;
                for (int i = 0; i < 3; i++) q[i] += thirds_error(f, y, i);
                n++;
            }
            if (!n) continue;
            int m = q[1] < q[2] ? 1 : 2;
            votes[q[m] < 0.85 * q[0] ? m : 0]++; bands++;
            for (int i = 0; i < 3; i++) tot[i] += q[i] / n;
        }
        int m = tot[1] < tot[2] ? 1 : 2;
        if (bands && votes[m] >= 0.7 * bands && tot[m] < 0.75 * tot[0]) shift[z][par] = m;
        else if (votes[1] + votes[2] >= 2) {
            say(T, "WARNING: possibly shifted columns in part of the frame (pass %d, %s rows): left as they are\n",
                z + 1, par ? "odd" : "even"); warnings++; }
    }
    for (int z = 0; z < 3; z++) for (int par = 0; par < 2; par++) {
        int ip = shift[z][par], n = 0; if (!ip) continue;
        int y0 = z; while (y0 % 2 != par) y0 += 3;
        int32_t *c = (int32_t *)malloc(sizeof(int32_t) * WIDTH * (HEIGHT / 6 + 1)); if (!c) return warnings + 1;
        for (int y = y0, i = 0; y < HEIGHT; y += 6, i++) memcpy(c + (size_t)i * WIDTH, f + (size_t)y * WIDTH, sizeof(int32_t) * WIDTH);
        for (int y = y0, i = 0; y < HEIGHT; y += 6, i++) {
            int32_t *r = f + (size_t)y * WIDTH;
            for (int j = 0; j < 3; j++) {
                int yo = y + ORIGIN[ip][j][0];
                if (yo < 0 || yo >= HEIGHT) {               // first or last row, outside the crop: the value is not there
                    const int32_t *v = f + (size_t)(y < 6 ? y + 2 : y - 2) * WIDTH;
                    for (int k = 0; k < WIDTH / 3; k++) r[3 * k + j] = v[3 * k + j];
                } else {
                    const int32_t *o = c + (size_t)(i + ORIGIN[ip][j][0] / 6) * WIDTH + ORIGIN[ip][j][1];
                    for (int k = 0; k < WIDTH / 3; k++) r[3 * k + j] = o[3 * k];
                }
            }
            n++;
        }
        free(c);
        say(T, "WARNING: columns put back in place in pass %d, %s rows (%d rows, no interpolated values): "
               "the sensor sent them shifted; the JPEG keeps the defect\n", z + 1, par ? "odd" : "even", n); warnings++;
    }
    return warnings;
}

// Zero pixels: the defective sensor pixels, which the camera sets to zero in the raw. Median of the 8 nearest
// neighbours of the same color, only for isolated zeros (at most 2 in the row, no other one within 2 pixels).
static int fix_pixels(int32_t *f, const uint8_t *bad, int *left) {
    static const int straight[4][2] = {{0, -2}, {0, 2}, {-2, 0}, {2, 0}};
    static const int diag[4][2] = {{-1, -1}, {-1, 1}, {1, -1}, {1, 1}};
    typedef struct { int y, x, v; } Point;
    Point *p = NULL; int np = 0, cap = 0;
    *left = 0;
    for (int y = 0; y < HEIGHT; y++) {
        if (bad[y]) continue;
        const int32_t *r = f + (size_t)y * WIDTH;
        int nr = 0; for (int x = 0; x < WIDTH; x++) nr += r[x] == 0;
        if (!nr) continue;
        if (nr > 2) { *left += nr; continue; }
        for (int x = 0; x < WIDTH; x++) {
            if (r[x] != 0) continue;
            int nearby = 0;
            for (int a = -2; a <= 2; a++) for (int b = -2; b <= 2; b++) {
                int yy = y + a, xx = x + b;
                if (yy >= 0 && yy < HEIGHT && xx >= 0 && xx < WIDTH && !bad[yy] && f[(size_t)yy * WIDTH + xx] == 0) nearby++;
            }
            int32_t v[8]; int k = 0, m = (x + y) % 2 == 0 ? 1 : 2;
            for (int t = 0; t < 8; t++) {
                int yy = y + (t < 4 ? straight[t][0] : m * diag[t - 4][0]), xx = x + (t < 4 ? straight[t][1] : m * diag[t - 4][1]);
                if (yy < 0 || yy >= HEIGHT || xx < 0 || xx >= WIDTH) continue;
                int32_t q = f[(size_t)yy * WIDTH + xx]; if (q <= 0) continue;
                int j = k++; while (j > 0 && v[j - 1] > q) { v[j] = v[j - 1]; j--; } v[j] = q;
            }
            if (nearby > 1 || !k) { (*left)++; continue; }
            if (np == cap) { int c = cap ? cap * 2 : 128; Point *n = (Point *)realloc(p, sizeof(Point) * (size_t)c);
                if (!n) { (*left)++; continue; } p = n; cap = c; }
            p[np++] = (Point){y, x, (v[(k - 1) / 2] + v[k / 2]) / 2};
        }
    }
    for (int i = 0; i < np; i++) f[(size_t)p[i].y * WIDTH + p[i].x] = p[i].v;
    free(p);
    return np;
}

static int exists(const char *p) { FILE *f = open_file(p, "rb"); if (f) fclose(f); return f != NULL; }

// JPEG with the same name next to the .TZR; then in DCIM/100_PANA/, for .TZR files that ended up in the card root
static int find_jpeg(const char *tzr, uint32_t folder, uint32_t number, char *out, size_t n) {
    static const char *ext[] = {".JPG", ".jpg", ".Jpg", ".JPEG", ".jpeg"};
    size_t dir = (size_t)(base_name(tzr) - tzr); const char *pt = strrchr(base_name(tzr), '.');
    int base = pt ? (int)(pt - tzr) : (int)strlen(tzr);
    for (int i = 0; i < 5; i++) { snprintf(out, n, "%.*s%s", base, tzr, ext[i]); if (exists(out)) return 1; }
    for (int i = 0; i < 2 && folder < 1000 && number < 10000; i++) {
        snprintf(out, n, "%.*sDCIM/%03u_PANA/P%03u%04u%s", (int)dir, tzr, folder, folder, number, ext[i]); if (exists(out)) return 1; }
    return 0;
}

// ---------------------------------------------------------------- conversion
int tz8_convert(const char *tzr, const char *jpg, const char *dng, int flags, char *report, int report_len) {
    Text T = {report, report_len, 0}; if (report && report_len) report[0] = 0;
    int repair = flags & TZ8_REPAIR, lossless = (flags & TZ8_LOSSLESS) != 0;
    size_t n = 0; uint8_t *d = read_file(tzr, &n);
    if (!d) { say(&T, "cannot read the file"); return TZ8_ERROR; }
    if (n < 0x1000 || memcmp(d, "TZ8R", 4) || R32(d, 8) != 0x1000) { free(d); say(&T, "not a valid .TZR file (header)"); return TZ8_ERROR; }
    int warnings = 0;
    uint32_t folder = R32(d, 0x10), number = R32(d, 0x14), quality = R32(d, 0x18), info = R32(d, 0x1C);
    uint32_t counter = R32(d, 0x20), stride = R32(d, 0x28), rows = R32(d, 0x2C), width = R32(d, 0x30), height = R32(d, 0x34);
    uint32_t format = R32(d, 0x3C), log_at = R32(d, 0x80), log_len = R32(d, 0x84), expected = R32(d, 0x88), redirected = R32(d, 0xA0);
    uint32_t code = R32(d, 0x400 + 0xA8);
    int native = R32(d, 4) >= 2;   // format 2 and later: raw in the sensor's own layout, no log
    int bits = ((code & 0x1F) == 10 || (code & 0x1F) == 12) ? (int)(code & 0x1F) : ((format & 0xFF) == 0x0C ? 12 : 10);
    int black = bits == 12 ? 143 : 47, white = bits == 12 ? 4095 : 1023;
    size_t field, start = 0x1000, data_len;
    if (info & 1) {
        if (rows != FIELD_ROWS || width != WIDTH || height != HEIGHT || stride != (uint32_t)(bits == 10 ? 3616 : 4640)) {
            say(&T, "WARNING: unexpected geometry (%u rows of %u bytes, %u x %u)\n", rows, stride, width, height); warnings++; }
        field = (size_t)stride * rows; data_len = 3 * field;
    } else {
        field = native ? (R32(d, 0x90) ? R32(d, 0x90) : (bits == 12 ? 0x500000 : 0x400000))
                       : (bits == 12 ? 0x4A0000 : 0x3A0000);
        data_len = R32(d, 0x44);
    }
    if (start > n) data_len = 0; else if (start + data_len > n) data_len = n - start;
    const uint8_t *data = d + start;
    // log at the end of the file (early test builds)
    const uint8_t *lg = NULL; size_t llg = 0;
    if (log_at < n) { lg = d + log_at; llg = log_len; if (log_at + llg > n) llg = n - log_at; }
    int nv = 0, nr = 0;
    if (lg && llg >= 64 + 256 * 64)
        for (int i = 0; i < 256; i++) { const uint8_t *e = lg + 64 + 64 * i;
            if (e[34] == 0x4C && (e[35] == 0x37 || e[35] == 0x38)) { nv++; if (e[33] == 1) nr++; } }
    char qname[32];
    if (quality == 4) snprintf(qname, sizeof qname, "RAW+Fine"); else if (quality == 5) snprintf(qname, sizeof qname, "RAW+Standard");
    else snprintf(qname, sizeof qname, "quality %u", quality);
    if (native)
        say(&T, "%s: P%03u%04u, %s, %d-bit, %s, firmware build %u%s\n", base_name(tzr), folder, number, qname, bits,
            (info & 1) ? "three fields" : "single block", R32(d, 0x0C), (info & 2) ? ", file in the card root" : "");
    else
        say(&T, "%s: P%03u%04u, %s, %d-bit, %s; redirected structures %u; log: %d entries, %d redirected%s\n",
            base_name(tzr), folder, number, qname, bits, (info & 1) ? "three fields" : "single block", redirected, nv, nr,
            (info & 2) ? ", file in the card root" : "");
    if (n < expected) { say(&T, "WARNING: file shorter than expected (%zu instead of %u bytes): card full?\n", n, expected); warnings++; }
    if (native && !memcmp(d + 0xE00, "TZ7C", 4) && R32(d, 0xE00 + 88)) {
        say(&T, "WARNING: %u raw blocks not copied by the camera: some rows are not valid\n", R32(d, 0xE00 + 88)); warnings++; }
    if (!native && redirected == 0) { say(&T, "WARNING: no redirected structure in this shot: the raw may not belong to it\n"); warnings++; }
    if (lg && llg >= 8) {
        uint32_t f0 = R32(lg, 0), f1 = R32(lg, 4);
        if (f1 != 0 || f0 != counter) {
            say(&T, "WARNING: the sensor wrote again while saving (%u structures): the raw may belong to the next shot or be mixed\n", f1);
            warnings++; }
    }
    // frame
    int st = bits == 10 ? 3616 : 4640;
    int32_t *f = (int32_t *)calloc((size_t)HEIGHT * WIDTH, sizeof(int32_t));
    uint8_t *bad = (uint8_t *)calloc(HEIGHT, 1);
    int32_t *tmp = (int32_t *)malloc(sizeof(int32_t) * (size_t)(st / 16) * 18);
    if (!f || !bad || !tmp) { free(d); free(f); free(bad); free(tmp); say(&T, "out of memory"); return TZ8_ERROR; }
    for (int z = 0; z < 3; z++) {
        long avail = (long)data_len - (long)(z * field);
        int nz = avail > 0 ? (int)(avail / st) : 0; if (nz > FIELD_ROWS) nz = FIELD_ROWS;
        for (int r = 0; r < FIELD_ROWS; r++) {
            int y = 3 * r + z; if (y >= HEIGHT) break;
            if (r >= nz) { bad[y] = 1; continue; }
            const uint8_t *row = data + z * field + (size_t)r * st;
            if (bits == 12) decode12_row(row, st, tmp, WIDTH); else decode10_row(row, st, tmp, WIDTH);
            memcpy(f + (size_t)y * WIDTH, tmp, sizeof(int32_t) * WIDTH);
        }
        if (bits == 10 && nz > 0) overwritten_rows(data + z * field, nz, st, z, bad);
    }
    int nb = 0; for (int y = 0; y < HEIGHT; y++) nb += bad[y];
    if (repair && nb) {
        for (int y = 0; y < HEIGHT; y++) {
            if (!bad[y]) continue;
            int nbr[2], k = 0; static const int dd[4] = {-2, 2, -4, 4};
            for (int t = 0; t < 4 && k < 2; t++) { int v = y + dd[t]; if (v >= 0 && v < HEIGHT && !bad[v]) nbr[k++] = v; }
            if (!k) continue;
            int32_t *o = f + (size_t)y * WIDTH;
            for (int x = 0; x < WIDTH; x++) {
                double s = 0; for (int t = 0; t < k; t++) s += f[(size_t)nbr[t] * WIDTH + x];
                o[x] = (int32_t)(s / k);
            }
        }
    }
    if (nb) {
        say(&T, "WARNING: damaged or missing rows %s: %d (", repair ? "rebuilt" : "left as they are", nb);
        int c = 0; for (int y = 0; y < HEIGHT && c < 12; y++) if (bad[y]) { say(&T, c ? ", %d" : "%d", y); c++; }
        say(&T, nb > 12 ? ", ...)\n" : ")\n"); warnings++;
    }
    if (repair) {
        warnings += fix_columns(f, bad, &T);
        int left = 0, done = fix_pixels(f, bad, &left);
        if (done) say(&T, "defective sensor pixels rebuilt: %d\n", done);
        if (left) { say(&T, "WARNING: %d non-isolated zero pixels left as they are: the raw may be damaged in those rows\n", left); warnings++; }
    }
    uint16_t *img = (uint16_t *)malloc(sizeof(uint16_t) * (size_t)HEIGHT * WIDTH);
    double sum = 0;
    if (img) for (size_t i = 0; i < (size_t)HEIGHT * WIDTH; i++) { img[i] = (uint16_t)f[i]; sum += f[i]; }
    free(f); free(bad); free(tmp); free(d);
    if (!img) { say(&T, "out of memory"); return TZ8_ERROR; }
    // JPEG of the same shot
    Meta *m = (Meta *)calloc(1, sizeof *m);
    if (!m) { free(img); say(&T, "out of memory"); return TZ8_ERROR; }
    char jp[4096], why[256] = ""; int found = 0, nojpeg = 0;
    if (jpg) { snprintf(jp, sizeof jp, "%s", jpg); found = exists(jp); }
    else found = find_jpeg(tzr, folder, number, jp, sizeof jp);
    if (!found) { nojpeg = 1; snprintf(why, sizeof why, "original JPEG not found"); }
    else if (!read_meta(jp, m)) { nojpeg = 1; snprintf(why, sizeof why, "the JPEG %.80s has no readable metadata", base_name(jp)); }
    else if (!strstr(m->model, "TZ8") && !strstr(m->model, "ZS5")) {
        nojpeg = 1; snprintf(why, sizeof why, "the JPEG %.80s is not from this camera (%.60s)", base_name(jp), m->model[0] ? m->model : "no model"); }
    if (nojpeg) { free_meta(m); m = (Meta *)calloc(1, sizeof *m); if (!m) { free(img); say(&T, "out of memory"); return TZ8_ERROR; } }
    // white balance chosen by the camera, if there is one
    uint32_t neutral[6]; const uint32_t *w = m->wb;
    if (w[0] > w[1] / 4 && w[1] > 0 && w[2] > w[1] / 4 && w[0] < 16 * w[1] && w[2] < 16 * w[1]) {
        uint32_t x[6] = {w[1], w[0], 1, 1, w[1], w[2]}; memcpy(neutral, x, sizeof x);
    } else for (int i = 0; i < 3; i++) { neutral[2 * i] = (uint32_t)rat10000(FALLBACK_NEUTRAL[i]); neutral[2 * i + 1] = 10000; }
    size_t size = 0;
    int ok = write_dng(dng, img, m, black, white, neutral, lossless, &size);
    free(img);
    if (!ok) { free_meta(m); say(&T, "cannot write %s\n", dng); return TZ8_ERROR; }
    if (nojpeg) say(&T, "ERROR: %s: DNG created without metadata\n", why);
    else say(&T, "metadata copied from %s: %d EXIF entries%s%s, shot on %s\n", base_name(jp), m->exif.n + m->ifd0.n,
             find(&m->exif, 0x927C) ? ", Panasonic maker notes" : "", m->gps.n ? ", GPS" : "", m->date[0] ? m->date : "(no date)");
    say(&T, "  -> %s: %d x %d, black %d, white %d, mean %.1f, %s, %.1f MB\n", base_name(dng), WIDTH, HEIGHT, black, white,
        sum / ((double)HEIGHT * WIDTH), lossless ? "lossless compression" : "uncompressed", size / 1e6);
    free_meta(m);
    return nojpeg ? TZ8_NO_JPEG : warnings ? TZ8_WARNING : TZ8_OK;
}

const char *tz8_version(void) { return TZ8_VERSION; }
