#!/usr/bin/env python3
"""Corrige modelos .ydd das Umas: vira as pecas _em/_fr que estao do avesso e define o brilho proprio da _em.
Uso: corrigir_modelos.py PASTA_LML_ORIGEM PASTA_LML_DESTINO [BRILHO]   (precisa de numpy; o original era 2.8)"""
import sys, os, glob, struct, zlib, numpy as np
VB, IB = bytes.fromhex('0024914001000000'), bytes.fromhex('e023914001000000')
EM_SHADER = bytes.fromhex('52e9218b6174656d')
def geoms(r):
    P = lambda a: struct.unpack_from('<Q', r, a)[0]; D = ({}, {})
    for t, d in zip((VB, IB), D):
        i = 0
        while (i := r.find(t, i)) >= 0: d[0x50000000 + i] = struct.unpack_from('<IH', r, i + 8) + (P(i + 0x18) & 0xfffffff,); i += 8
    out = []
    for v in D[0]:
        k = struct.pack('<Q', v); i = 0
        while (i := r.find(k, i)) >= 0:
            if i % 8 == 0 and i + 16 <= len(r) and P(i + 8) in D[1]: out.append((D[0][v], D[1][P(i + 8)]))
            i += 8
    return out
def volume(r, g):
    (n, s, o), (c, _, io) = g; assert s == 60
    t = np.frombuffer(r, '<f4', n * 3, o).reshape(n, 3).astype(float)[np.frombuffer(r, '<u2', c, io).reshape(-1, 3)]
    return np.einsum('ij,ij->i', t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() / 6
def flip(r, g):
    (n, _, o), (c, _, io) = g
    ix = np.frombuffer(r, '<u2', c, io).reshape(-1, 3)[:, [0, 2, 1]].astype('<u2'); r[io:io + c * 2] = ix.tobytes()
    a = o + n * 12; w = np.frombuffer(r, '<u4', n, a); r[a:a + n * 4] = (w ^ np.uint32(0x3fffffff)).astype('<u4').tobytes()   # normal 10:10:10 -> -normal
def main(src, dst, glow=0.3):
    for f in sorted(glob.glob(os.path.join(glob.escape(src), '*', 'uma', '*.ydd'))):
        kind = f[:-4].rsplit('_', 1)[1].lower()
        if kind not in ('em', 'fr'): continue
        d = open(f, 'rb').read(); assert d[:4] == b'RSC8'
        r = bytearray(zlib.decompressobj(-15).decompress(d[16:])); gs = geoms(r); assert len(gs) == 3 and len({g[0][2] for g in gs}) == 3 and len({g[1][2] for g in gs}) == 3
        fl = 0
        for g in gs:
            if volume(r, g) < 0: flip(r, g); fl += 1
            assert volume(r, g) > 0
        note = ''
        if kind == 'em':
            P = lambda a: struct.unpack_from('<Q', r, a)[0] & 0xfffffff
            assert r.count(EM_SHADER) == 1; t = P(r.find(EM_SHADER) + 8)                 # tabela com 4 copias dos parametros
            pos = [P(t + 8 * k) + 20 for k in range(4)]; old = {round(struct.unpack_from('<f', r, q)[0], 2) for q in pos}
            assert len(set(pos)) == 4 and len(old) == 1 and 2 < min(old) < 3, (f, pos, old)
            for q in pos: struct.pack_into('<f', r, q, glow)
            note = f'brilho {min(old)} -> {glow}'
        c = zlib.compressobj(9, zlib.DEFLATED, -15); out = d[:16] + c.compress(bytes(r)) + c.flush()
        assert zlib.decompressobj(-15).decompress(out[16:]) == r
        p = os.path.join(dst, os.path.relpath(f, src)); open(p + '.novo', 'wb').write(out); os.replace(p + '.novo', p)
        print(f'{os.path.basename(f):26} malhas viradas {fl}/3 {note}')
if __name__ == '__main__': main(sys.argv[1], sys.argv[2], float(sys.argv[3]) if len(sys.argv) > 3 else 0.3)
