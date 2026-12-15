"""Decodificación y evaluación de curvas de animación de Granny 2.

Decodifica los formatos de curva comprimidos (DaK32fC32f, D3K16uC16u,
D4nK16uC15u, ...) a nudos + puntos de control, y evalúa la B-spline del grado
indicado en la cabecera de la curva (algoritmo de de Boor), como hace el
runtime de Granny al muestrear una pista.
"""
import struct
import math

# Tablas de escala/desplazamiento de los cuaterniones comprimidos D4n*.
# Valores: S = ±sqrt(2)/2^k, O = ±(combinaciones de sqrt(2)/2^k); son
# constantes matemáticas del formato.
_R2 = math.sqrt(2.0)
_S = [_R2, _R2 / 2, _R2 / 4, _R2 / 4, _R2 / 4, _R2 / 8, _R2 / 8, _R2 / 8]
_S = _S + [-x for x in _S]
_O = [-_R2 / 2, -_R2 / 4, -_R2 * 3 / 8, -_R2 / 8, _R2 / 8, -_R2 / 8, -_R2 / 16, 0.0]
_O = _O + [-x for x in _O]


def _trunc_float(u16):
    return struct.unpack('<f', struct.pack('<I', (u16 & 0xffff) << 16))[0]


def _kc(cd):
    return [x[next(iter(x))] if isinstance(x, dict) else x for x in cd['KnotsControls']]


class Curve:
    """degree, knots (lista de float), controls (lista de tuplas de dim floats).
    Si identity: sin datos (valor por defecto de la pista)."""

    def __init__(self, degree, knots, controls, dim):
        self.degree = degree
        self.knots = knots
        self.controls = controls
        self.dim = dim


def decode(curve, dim_hint):
    cd = curve['CurveData']
    if cd is None:
        return None
    typ = cd['__type'].split(',')[0].replace('CurveDataHeader_', '')
    hdr = cd['CurveDataHeader_' + typ]
    deg = hdr['Degree']
    if typ == 'DaIdentity':
        return None
    if typ in ('DaConstant32f', 'D3Constant32f', 'D4Constant32f'):
        c = tuple(x['Real32'] if isinstance(x, dict) else x for x in cd['Controls'])
        return Curve(0, [0.0], [c], len(c))
    if typ == 'DaK32fC32f':
        knots = [x['Real32'] if isinstance(x, dict) else x for x in cd['Knots']]
        ctr = [x['Real32'] if isinstance(x, dict) else x for x in cd['Controls']]
        n = len(knots)
        dim = len(ctr) // n if n else dim_hint
        return Curve(deg, knots, [tuple(ctr[i * dim:(i + 1) * dim]) for i in range(n)], dim)
    kc = _kc(cd)
    if typ.startswith('D4n'):
        bits = 16 if 'K16u' in typ else 8
        n = len(kc) // 4
        sel = cd['ScaleOffsetTableEntries']
        top = 1 << (bits - 1)
        mx = float(top - 1)
        sc = [_S[(sel >> (4 * i)) & 15] / mx for i in range(4)]
        of = [_O[(sel >> (4 * i)) & 15] for i in range(4)]
        oks = cd['OneOverKnotScale']
        knots = [kc[i] / oks for i in range(n)]
        ctr = []
        for i in range(n):
            a, b, c = kc[n + 3 * i:n + 3 * i + 3]
            s1 = ((b & top) >> (bits - 2)) | ((c & top) >> (bits - 1))
            s2, s3, s4 = (s1 + 1) & 3, (s1 + 2) & 3, (s1 + 3) & 3
            da = (a & (top - 1)) * sc[s2] + of[s2]
            db = (b & (top - 1)) * sc[s3] + of[s3]
            dc = (c & (top - 1)) * sc[s4] + of[s4]
            dd = math.sqrt(max(0.0, 1.0 - (da * da + db * db + dc * dc)))
            if a & top:
                dd = -dd
            q = [0.0] * 4
            q[s2], q[s3], q[s4], q[s1] = da, db, dc, dd
            ctr.append(tuple(q))
        return Curve(deg, knots, ctr, 4)
    oks = _trunc_float(cd['OneOverKnotScaleTrunc'])
    if typ.startswith('DaK'):
        so = [x['Real32'] if isinstance(x, dict) else x for x in cd['ControlScaleOffsets']]
        dim = len(so) // 2
        n = len(kc) // (dim + 1)
        scale, off = so[:dim], so[dim:]
        knots = [kc[i] / oks for i in range(n)]
        ctr = [tuple(kc[n + i * dim + j] * scale[j] + off[j] for j in range(dim)) for i in range(n)]
        return Curve(deg, knots, ctr, dim)
    if typ.startswith('D3I1') or typ.startswith('D9I1'):
        n = len(kc) // 2
        knots = [kc[i] / oks for i in range(n)]
        if typ.startswith('D3I1'):
            s, o = cd['ControlScales'], cd['ControlOffsets']
            ctr = [tuple(kc[n + i] * s[j] + o[j] for j in range(3)) for i in range(n)]
            return Curve(deg, knots, ctr, 3)
        s, o = cd['ControlScale'], cd['ControlOffset']
        ctr = []
        for i in range(n):
            v = kc[n + i] * s + o
            ctr.append((v, 0, 0, 0, v, 0, 0, 0, v))
        return Curve(deg, knots, ctr, 9)
    if typ.startswith('D3K') or typ.startswith('D9I3'):
        n = len(kc) // 4
        knots = [kc[i] / oks for i in range(n)]
        s, o = cd['ControlScales'], cd['ControlOffsets']
        v3 = [tuple(kc[n + 3 * i + j] * s[j] + o[j] for j in range(3)) for i in range(n)]
        if typ.startswith('D3K'):
            return Curve(deg, knots, v3, 3)
        return Curve(deg, knots, [(a, 0, 0, 0, b, 0, 0, 0, c) for a, b, c in v3], 9)
    raise ValueError('formato de curva no soportado: ' + typ)


def evaluate(cv, t, quat=False):
    n = len(cv.knots)
    if n == 1 or cv.degree == 0:
        if cv.degree == 0 and n > 1:
            k = 0
            while k + 1 < n and cv.knots[k + 1] <= t:
                k += 1
            return cv.controls[k]
        return cv.controls[0]
    T, C, d = cv.knots, cv.controls, cv.degree
    # índice k: primer nudo > t, acotado a [1, n-1]
    k = 1
    while k < n - 1 and T[k] <= t:
        k += 1
    t = min(max(t, T[0]), T[-1])

    def knot(i):
        # fuera del rango: nudos repetidos en los extremos (B-spline anclada)
        return T[min(max(i, 0), n - 1)]

    def ctrl(i):
        return C[min(max(i, 0), n - 1)]

    # de Boor: tramo [T[k-1], T[k]), controles C[k-d..k]
    pts = [list(ctrl(k - d + r)) for r in range(d + 1)]
    if quat:
        # mantener cuaterniones en el mismo hemisferio
        for r in range(1, d + 1):
            if sum(a * b for a, b in zip(pts[r - 1], pts[r])) < 0:
                pts[r] = [-x for x in pts[r]]
    for r in range(1, d + 1):
        for j in range(d, r - 1, -1):
            lo = knot(k - 1 - d + j)
            hi = knot(k - 1 + j - r + 1)
            a = 0.0 if hi == lo else (t - lo) / (hi - lo)
            pts[j] = [(1 - a) * x + a * y for x, y in zip(pts[j - 1], pts[j])]
    res = pts[d]
    if quat:
        l = math.sqrt(sum(x * x for x in res)) or 1.0
        res = [x / l for x in res]
    return tuple(res)
