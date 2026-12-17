"""End-to-end test with a made-up .TZR and JPEG (standard library only): pixels, lossless compression, thumbnail,
metadata, JPEG errors. No real photos.
    python3 test_conversion.py /path/to/tz8dng"""
import os, random, struct, subprocess, sys, tempfile
W, H, STRIDE, ROWS = 4016, 3018, 4640, 1006
failed = []
def check(what, ok):
    print(('ok    ' if ok else 'FAIL  ') + what)
    if not ok: failed.append(what)

def true_row(y):             # smooth values, green and blue/red on different levels, changing along the frame
    par = y % 2; base = (900 if par == 0 else 600) + (y * 7) % 300
    return [base + (0 if (x + par) % 2 == 0 else -300 + 40 * par) + (x // 7) % 90 for x in range(W)]
def encode(r):               # 14 pixels in 16 bytes, shift 0 (lossless for small differences)
    o = b''; r = r + [r[-2 + (i & 1)] for i in range(14 * 290 - W)]
    for b in range(290):
        p = r[14 * b:14 * b + 14]; v = 0
        for i, x in enumerate(p):
            if i % 3 == 2: v <<= 2
            if i < 2: v = v << 12 | x
            else: j = x - p[i - 2] + 128; assert 0 < j < 256; v = v << 8 | j
        o += v.to_bytes(16, 'little')
    return o
def make_tzr(p):
    h = bytearray(0x1000); tot = 0x1000 + 3 * ROWS * STRIDE
    for o, v in ((4, 2), (8, 0x1000), (12, 23), (0x10, 100), (0x14, 7), (0x18, 4), (0x1C, 1), (0x28, STRIDE), (0x2C, ROWS), (0x30, W), (0x34, H),
                 (0x3C, 0x800C), (0x80, tot), (0x88, tot), (0x4A8, 0x310C)): struct.pack_into('<I', h, o, v)
    h[:4] = b'TZ8R'
    with open(p, 'wb') as f:
        f.write(h)
        for z in range(3): f.write(b''.join(encode(true_row(3 * r + z)) for r in range(ROWS)))

def ifd(entries, base):      # entries: (tag, type, count, bytes or function of the offset)
    n = 2 + 12 * len(entries) + 4; t = struct.pack('<H', len(entries)); x = b''
    for tag, ty, c, b in entries:
        if callable(b): b = b(base + n + len(x))
        t += struct.pack('<HHI', tag, ty, c) + (b.ljust(4, b'\0') if len(b) <= 4 else struct.pack('<I', base + n + len(x)))
        if len(b) > 4: x += b + b'\0' * (len(b) % 2)
    return t + b'\0' * 4 + x
def pana_note(pos):
    v = [(1, 3, 1, b'\2\0'), (0x25, 7, 16, b'TEST-SERIAL-0001'), (0x8004, 3, 1, struct.pack('<H', 1600)), (0x8005, 3, 1, struct.pack('<H', 1054)), (0x8006, 3, 1, struct.pack('<H', 2100))]
    return b'Panasonic\0\0\0' + ifd(v, pos + 12)
def make_jpeg(p, model=b'DMC-TZ8\0', orient=6):
    ln = len(pana_note(0)); date = b'2026:12:16 12:16:21\0'
    R = lambda a, b: struct.pack('<II', a, b); S = lambda a: struct.pack('<H', a)
    ex = [(0x829A, 5, 1, R(10, 3200)), (0x829D, 5, 1, R(56, 10)), (0x8827, 3, 1, S(80)), (0x9003, 2, 20, date), (0x920A, 5, 1, R(225, 10)),
          (0x927C, 7, ln, pana_note), (0xA001, 3, 1, S(1)), (0xA002, 4, 1, struct.pack('<I', 4000)), (0xA405, 3, 1, S(137))]
    i0 = lambda e: [(0x10F, 2, 10, b'Panasonic\0'), (0x110, 2, len(model), model), (0x112, 3, 1, S(orient)), (0x132, 2, 20, date), (0x8769, 4, 1, struct.pack('<I', e))]
    oe = 8 + len(ifd(i0(0), 8)); t = b'II*\0\x08\0\0\0' + ifd(i0(oe), 8) + ifd(ex, oe)
    e = b'Exif\0\0' + t
    open(p, 'wb').write(b'\xff\xd8\xff\xe1' + struct.pack('>H', len(e) + 2) + e + b'\xff\xda\0\2\xff\xd9')

def read_ifd(d, o):
    r = {}; n = struct.unpack_from('<H', d, o)[0]; last = -1
    for i in range(n):
        tag, ty, c = struct.unpack_from('<HHI', d, o + 2 + 12 * i); k = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 7: 1, 10: 8}[ty] * c
        a = o + 10 + 12 * i if k <= 4 else struct.unpack_from('<I', d, o + 10 + 12 * i)[0]
        assert tag > last; last = tag; r[tag] = (a, d[a:a + k])
    return r
U = lambda b: struct.unpack('<%dI' % (len(b) // 4), b)
def run(*a): return subprocess.run([sys.argv[1], *a], capture_output=True).returncode

def ljpeg_decode(s):
    """Lossless JPEG decoder written from T.81 (process 14), independent of the encoder: returns rows of samples."""
    p = 2; huff = {}; comps = []
    assert s[:2] == b'\xff\xd8'
    while True:
        m = s[p + 1]; l = s[p + 2] << 8 | s[p + 3]; seg = s[p + 4:p + 2 + l]; p += 2 + l
        if m == 0xC3: prec = seg[0]; hi = seg[1] << 8 | seg[2]; wi = seg[3] << 8 | seg[4]; nc = seg[5]
        elif m == 0xC4:
            q = 0
            while q < len(seg):
                th = seg[q] & 15; counts = seg[q + 1:q + 17]; vals = seg[q + 17:q + 17 + sum(counts)]; q += 17 + sum(counts)
                code = 0; k = 0; t = {}
                for ln in range(1, 17):
                    for _ in range(counts[ln - 1]): t[(ln, code)] = vals[k]; k += 1; code += 1
                    code <<= 1
                huff[th] = t
        elif m == 0xDA: ns = seg[0]; tabs = [seg[2 + 2 * i] >> 4 for i in range(ns)]; psv = seg[1 + 2 * ns]; break
    assert psv == 1
    data = bytearray(); i = p
    while True:
        b = s[i]
        if b == 0xFF:
            if s[i + 1] == 0: data.append(0xFF); i += 2; continue
            break
        data.append(b); i += 1
    bits = int.from_bytes(data, 'big'); nb = len(data) * 8; pos = 0
    def get(k):
        nonlocal pos
        v = (bits >> (nb - pos - k)) & ((1 << k) - 1); pos += k; return v
    out = [[0] * (wi * nc) for _ in range(hi)]
    for y in range(hi):
        for x in range(wi * nc):
            c = x % nc; t = huff[tabs[c]]; code = 0
            for ln in range(1, 17):
                code = code << 1 | get(1)
                if (ln, code) in t: ssss = t[(ln, code)]; break
            if ssss == 0: d = 0
            elif ssss == 16: d = 32768
            else:
                d = get(ssss)
                if d < (1 << (ssss - 1)): d -= (1 << ssss) - 1
            if y == 0 and x < nc: pr = 1 << (prec - 1)
            elif x < nc: pr = out[y - 1][x]
            else: pr = out[y][x - nc]
            out[y][x] = (pr + d) & 0xFFFF
    return out

with tempfile.TemporaryDirectory() as T:
    c = os.path.join(T, 'test è ü'); os.mkdir(c); tz, jp, dn = (os.path.join(c, 'P1000007.' + e) for e in ('TZR', 'JPG', 'DNG'))
    make_tzr(tz); make_jpeg(jp)
    truth = [struct.pack('<%dH' % W, *true_row(y)) for y in range(H)]
    check('with the JPEG: exit code 0', run('--uncompressed', tz) == 0)
    d = open(dn, 'rb').read(); i = read_ifd(d, 8); e = read_ifd(d, U(i[34665][1])[0]); s = read_ifd(d, U(i[330][1])[0])
    off = U(s[273][1])[0]
    check('uncompressed: pixels unchanged', all(d[off + y * 2 * W:off + (y + 1) * 2 * W] == truth[y] for y in range(H)) and len(d) == off + 2 * W * H)
    check('IFD0 is a 256 x 192 RGB thumbnail', U(i[254][1]) == (1,) and U(i[256][1]) == (256,) and U(i[257][1]) == (192,) and i[262][1] == b'\2\0')
    th = d[U(i[273][1])[0]:][:256 * 192 * 3]; check('thumbnail has content', len(set(th)) > 20 and 40 < sum(th) / len(th) < 230)
    check('raw in the SubIFD', U(s[254][1]) == (0,) and s[262][1] == b'\x23\x80' and s[33422][1] == b'\1\2\0\1' and U(s[50714][1]) == (143,))
    check('orientation and date', i[274][1] == b'\6\0' and i[306][1] == b'2026:12:16 12:16:21\0')
    check('exposure time, aperture, ISO, focal length', U(e[0x829A][1]) == (10, 3200) and U(e[0x829D][1]) == (56, 10) and e[0x8827][1] == b'\x50\0' and U(e[0x920A][1]) == (225, 10))
    check('JPEG color space and size left out', 0xA001 not in e and 0xA002 not in e and 0xA405 in e)
    n = read_ifd(d, e[0x927C][0] + 12); check('Panasonic maker notes readable in their new place', n[0x25][1] == b'TEST-SERIAL-0001')
    check('camera white balance', U(i[50728][1]) == (1054, 1600, 1, 1, 1054, 2100))
    check('lossless is the default: exit code 0', run(tz) == 0)
    d = open(dn, 'rb').read(); i = read_ifd(d, 8); s = read_ifd(d, U(i[330][1])[0])
    offs, lens = U(s[324][1]), U(s[325][1])
    check('lossless: compression 7, 256 x 256 tiles, 16 x 12', s[259][1] == b'\7\0' and U(s[322][1]) == (256,) and U(s[323][1]) == (256,) and len(offs) == 192 == len(lens))
    check('lossless: smaller', len(d) < W * H * 2 * 0.8)
    for t in (0, 15, 176, 191):                  # first, right edge, bottom edge, last
        tx, ty = t % 16 * 256, t // 16 * 256; rows = ljpeg_decode(d[offs[t]:offs[t] + lens[t]])
        good = all(rows[r][cc] == struct.unpack_from('<H', truth[ty + r], 2 * (tx + cc))[0]
                   for r in range(256) if ty + r < H for cc in range(256) if tx + cc < W)
        check('lossless: tile %d decoded with an independent decoder equals the raw' % t, good)
    os.remove(jp); os.remove(dn)
    check('no JPEG: error, but the DNG is there', run('--uncompressed', tz) == 1 and os.path.getsize(dn) > 2 * W * H)
    i = read_ifd(open(dn, 'rb').read(), 8); check('no JPEG: no invented metadata', 306 not in i and 34665 not in i)
    root = os.path.join(c, 'DCIM', '100_PANA'); os.makedirs(root); make_jpeg(os.path.join(root, 'P1000007.JPG'))
    check('.TZR in the card root: JPEG found in DCIM', run(tz) == 0); os.remove(os.path.join(root, 'P1000007.JPG'))
    make_jpeg(jp, b'DMC-FZ45\0'); check('JPEG from another camera: error', run(tz) == 1)
    open(jp, 'wb').write(b'\xff\xd8broken'); check('unreadable JPEG: error', run(tz) == 1)
    open(tz, 'wb').write(b'TZ8R'); check('damaged .TZR: error', run(tz) == 1)
    check('no partial files left', not [x for x in os.listdir(c) if x.endswith('.partial')])
print('%d failed' % len(failed)); sys.exit(bool(failed))
