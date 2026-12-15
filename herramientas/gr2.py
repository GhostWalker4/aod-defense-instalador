"""Lector genérico de archivos Granny 2 (.gr2, versión 7, punteros de 32 bits,
little-endian), como los de Army of Darkness Defense para Android.

El formato es autodescriptivo: el archivo trae las definiciones de tipos, así
que el resultado es un árbol de dicts/listas con los nombres de campo de Granny
(Skeletons, Meshes, Animations, ...). Las secciones con compresión Oodle1 se
descomprimen con oodle1.py.
"""
import struct
import oodle1

# tipos de miembro de Granny
END, INLINE, REF, REF_ARRAY, ARRAY_REFS, VARIANT_REF, _REMOVED, REF_VAR_ARRAY, \
    STRING, TRANSFORM, REAL32, INT8, UINT8, BINORMAL_INT8, NORMAL_UINT8, INT16, \
    UINT16, BINORMAL_INT16, NORMAL_UINT16, INT32, UINT32, REAL16, EMPTY_REF = range(23)

_SCALAR = {REAL32: ('f', 4), INT8: ('b', 1), UINT8: ('B', 1), BINORMAL_INT8: ('b', 1),
           NORMAL_UINT8: ('B', 1), INT16: ('h', 2), UINT16: ('H', 2),
           BINORMAL_INT16: ('h', 2), NORMAL_UINT16: ('H', 2), INT32: ('i', 4),
           UINT32: ('I', 4), REAL16: ('e', 2)}
_PTR_SIZE = {REF: 4, REF_ARRAY: 8, ARRAY_REFS: 8, VARIANT_REF: 8, REF_VAR_ARRAY: 12,
             STRING: 4, TRANSFORM: 68, EMPTY_REF: 4}
MEMBER_SIZE = 32  # definición de miembro en 32 bits


class GR2:
    def __init__(self, path_or_bytes):
        d = path_or_bytes if isinstance(path_or_bytes, (bytes, bytearray)) else open(path_or_bytes, 'rb').read()
        hdr_size, fmt = struct.unpack_from('<II', d, 16)
        (self.version, file_size, _crc, sec_off, nsec,
         rt_s, rt_o, rn_s, rn_o, self.tag) = struct.unpack_from('<10I', d, 32)
        if self.version != 7:
            raise ValueError('versión Granny no soportada: %d' % self.version)
        self.sections = []
        heads = [struct.unpack_from('<11I', d, 32 + sec_off + 44 * i) for i in range(nsec)]
        for (comp, off, csize, dsize, _al, s0, s1, *_rest) in heads:
            raw = d[off:off + csize]
            if comp == 0:
                data = bytearray(raw)
            elif comp == 2:
                data = bytearray(oodle1.decompress(raw, dsize, s0, s1))
            else:
                raise ValueError('compresión %d no soportada' % comp)
            self.sections.append(data)
        self.base = [(i + 1) << 24 for i in range(nsec)]
        for i, h in enumerate(heads):
            reloc_off, nreloc = h[7], h[8]
            sec = self.sections[i]
            for k in range(nreloc):
                src, dsec, doff = struct.unpack_from('<III', d, reloc_off + 12 * k)
                struct.pack_into('<I', sec, src, self.base[dsec] + doff)
        self.root_type = self.base[rt_s] + rt_o
        self.root_addr = self.base[rn_s] + rn_o
        self._str_cache = {}

    # ---- acceso a memoria virtual ----
    def _loc(self, addr):
        s = (addr >> 24) - 1
        return self.sections[s], addr & 0xffffff

    def u32(self, addr):
        b, o = self._loc(addr)
        return struct.unpack_from('<I', b, o)[0]

    def unpack(self, fmt, addr):
        b, o = self._loc(addr)
        return struct.unpack_from(fmt, b, o)

    def string(self, addr):
        if addr == 0:
            return None
        if addr in self._str_cache:
            return self._str_cache[addr]
        b, o = self._loc(addr)
        e = b.index(0, o)
        s = b[o:e].decode('latin-1')
        self._str_cache[addr] = s
        return s

    # ---- tipos ----
    def members(self, type_addr):
        out = []
        a = type_addr
        while True:
            t, name, children, arr = self.unpack('<IIIi', a)
            if t == END:
                break
            out.append((t, self.string(name), children, max(arr, 0)))
            a += MEMBER_SIZE
        return out

    def type_size(self, type_addr):
        size = 0
        for t, _n, ch, arr in self.members(type_addr):
            if t == INLINE:
                es = self.type_size(ch)
            elif t in _SCALAR:
                es = _SCALAR[t][1]
            else:
                es = _PTR_SIZE[t]
            size += es * (arr if arr else 1)
        return size

    def read(self, type_addr, addr, depth=0):
        obj = {}
        a = addr
        for t, name, ch, arr in self.members(type_addr):
            n = arr if arr else 1
            vals = []
            for _ in range(n):
                v, sz = self._read_member(t, ch, a, depth)
                vals.append(v)
                a += sz
            obj[name] = vals if arr else vals[0]
        return obj

    def _read_member(self, t, ch, a, depth):
        if t in _SCALAR:
            f, s = _SCALAR[t]
            return self.unpack('<' + f, a)[0], s
        if t == INLINE:
            return self.read(ch, a, depth + 1), self.type_size(ch)
        if t == STRING:
            return self.string(self.u32(a)), 4
        if t == TRANSFORM:
            v = self.unpack('<I3f4f9f', a)
            return {'Flags': v[0], 'Position': v[1:4], 'Orientation': v[4:8],
                    'ScaleShear': v[8:17]}, 68
        if t == REF:
            p = self.u32(a)
            return (self.read(ch, p, depth + 1) if p else None), 4
        if t == EMPTY_REF:
            return None, 4
        if t == REF_ARRAY:
            cnt, p = self.unpack('<II', a)
            return self._array(ch, cnt, p, depth), 8
        if t == ARRAY_REFS:
            cnt, p = self.unpack('<II', a)
            out = []
            for i in range(cnt if p else 0):
                q = self.u32(p + 4 * i)
                out.append(self.read(ch, q, depth + 1) if q else None)
            return out, 8
        if t == VARIANT_REF:
            ty, p = self.unpack('<II', a)
            return ({'__type': self._type_name(ty), **self.read(ty, p, depth + 1)} if (ty and p) else None), 8
        if t == REF_VAR_ARRAY:
            ty, cnt, p = self.unpack('<III', a)
            return (self._array(ty, cnt, p, depth) if ty else []), 12
        raise ValueError('tipo de miembro desconocido %d' % t)

    def _type_name(self, ty):
        return ','.join(m[1] or '' for m in self.members(ty)[:3])

    def _array(self, ch, cnt, p, depth):
        if not p or not cnt:
            return []
        ms = self.members(ch)
        # arrays de un solo escalar (índices, etc.): lectura rápida
        if len(ms) == 1 and ms[0][0] in _SCALAR and ms[0][3] == 0:
            f, s = _SCALAR[ms[0][0]]
            b, o = self._loc(p)
            return [{ms[0][1]: v} for v in struct.unpack_from('<%d%s' % (cnt, f), b, o)]
        size = self.type_size(ch)
        return [self.read(ch, p + i * size, depth + 1) for i in range(cnt)]

    def root(self):
        return self.read(self.root_type, self.root_addr)
