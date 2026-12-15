# Descompresor Oodle1 (secciones de archivos Granny 2 .gr2), en Python puro.
#
# Port a Python de libopengrn/oodle1.c y compression.c de opengr2
# (https://github.com/arves100/opengr2), que a su vez deriva de
# nwn2mdk-lib/gr2_decompress.cpp (https://github.com/Arbos/nwn2mdk).
#
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
import struct


class _Decoder:
    __slots__ = ('numer', 'denom', 'next_denom', 'buf', 'pos')

    def __init__(self, buf, pos):
        self.buf = buf
        self.pos = pos
        self.numer = buf[pos] >> 1
        self.denom = 0x80
        self.next_denom = 0

    def decode(self, mx):
        buf = self.buf
        while self.denom <= 0x800000:
            p = self.pos
            self.numer = ((self.numer << 8) | ((buf[p] << 7) & 0x80) | ((buf[p + 1] >> 1) & 0x7f)) & 0xffffffff
            self.pos = p + 1
            self.denom = (self.denom << 8) & 0xffffffff
        self.next_denom = self.denom // mx
        v = self.numer // self.next_denom
        return v if v < mx - 1 else mx - 1

    def commit(self, mx, val, err):
        self.numer = (self.numer - self.next_denom * val) & 0xffffffff
        if val + err < mx:
            self.denom = (self.next_denom * err) & 0xffffffff
        else:
            self.denom = (self.denom - self.next_denom * val) & 0xffffffff
        return val

    def decode_commit(self, mx):
        return self.commit(mx, self.decode(mx), 1)


class _WeighWindow:
    __slots__ = ('count_cap', 'ranges', 'values', 'weights', 'weight_total',
                 'thresh_increase', 'thresh_increase_cap', 'thresh_range_rebuild',
                 'thresh_weight_rebuild')

    def __init__(self, max_value, count_cap):
        self.weight_total = 4
        self.count_cap = (count_cap + 1) & 0xffff
        self.ranges = [0, 0x4000]
        self.weights = [4]
        self.values = [0]
        self.thresh_increase = 4
        self.thresh_range_rebuild = 8
        self.thresh_weight_rebuild = max(256, min(32 * max_value, 15160)) & 0xffff
        if max_value > 64:
            self.thresh_increase_cap = min(2 * max_value, self.thresh_weight_rebuild // 2 - 32) & 0xffff
        else:
            self.thresh_increase_cap = 128

    def rebuild_ranges(self):
        n = len(self.weights)
        range_weight = (8 * 0x4000 // self.weight_total) & 0xffff
        rs = 0
        ranges = [0] * (n + 1)
        for i in range(n):
            ranges[i] = rs
            rs = (rs + (self.weights[i] * range_weight) // 8) & 0xffff
        ranges[n] = 0x4000
        self.ranges = ranges
        if self.thresh_increase > self.thresh_increase_cap // 2:
            self.thresh_range_rebuild = (self.weight_total + self.thresh_increase_cap) & 0xffff
        else:
            self.thresh_increase = (self.thresh_increase * 2) & 0xffff
            self.thresh_range_rebuild = (self.weight_total + self.thresh_increase) & 0xffff

    def rebuild_weights(self):
        w = [x // 2 for x in self.weights]
        v = self.values
        self.weight_total = sum(w) & 0xffff
        i = 1
        while i < len(w):
            while i < len(w) and w[i] == 0:
                w[i] = w[-1]
                v[i] = v[-1]
                w.pop()
                v.pop()
            i += 1
        # max_element desde el índice 1 (primer máximo estricto)
        best, it = 0, 1
        for j in range(1, len(w)):
            if w[j] > best:
                best, it = w[j], j
        if it < len(w):
            w[it], w[-1] = w[-1], w[it]
            v[it], v[-1] = v[-1], v[it]
        if len(w) < self.count_cap and w[0] == 0:
            w[0] = 1
            self.weight_total = (self.weight_total + 1) & 0xffff
        self.weights = w
        self.values = v

    def try_decode(self, dec):
        """Devuelve (nuevo_indice o None, valor)."""
        if self.weight_total >= self.thresh_range_rebuild:
            if self.thresh_range_rebuild >= self.thresh_weight_rebuild:
                self.rebuild_weights()
            self.rebuild_ranges()
        value = dec.decode(0x4000)
        ranges = self.ranges
        r = len(ranges) - 1
        for i in range(len(ranges)):
            if ranges[i] > value:
                r = i
                break
        r -= 1
        dec.commit(0x4000, ranges[r], ranges[r + 1] - ranges[r])
        w = self.weights
        w[r] = (w[r] + 1) & 0xffff
        self.weight_total = (self.weight_total + 1) & 0xffff
        if r > 0:
            return None, self.values[r]
        if len(w) >= len(ranges) and dec.decode_commit(2) == 1:
            idx = len(ranges) + dec.decode_commit(len(w) - len(ranges) + 1) - 1
            w[idx] = (w[idx] + 2) & 0xffff
            self.weight_total = (self.weight_total + 2) & 0xffff
            return None, self.values[idx]
        self.values.append(0)
        w.append(2)
        self.weight_total = (self.weight_total + 2) & 0xffff
        if len(w) == self.count_cap:
            self.weight_total = (self.weight_total - w[0]) & 0xffff
            w[0] = 0
        return len(self.values) - 1, 0

    def get(self, dec, mx):
        idx, val = self.try_decode(dec)
        if idx is not None:
            val = dec.decode_commit(mx)
            self.values[idx] = val
        return val


_SIZES = (128, 192, 256, 512)


def _parse_params(raw):
    out = []
    for i in range(3):
        w0, w1 = struct.unpack_from('<II', raw, 12 * i)
        sizes = raw[12 * i + 8:12 * i + 12]
        out.append({
            'decoded_value_max': w0 & 0x1ff,
            'backref_value_max': w0 >> 9,
            'decoded_count': w1 & 0x1ff,
            'highbit_count': w1 >> 19,
            'sizes_count': sizes,
        })
    return out


def decompress(data, decompressed_size, stop0, stop1):
    """data: bytes comprimidos de la sección; stop0/stop1: 'first16bit'/'first8bit'."""
    if len(data) == 0 or decompressed_size == 0:
        return bytes(decompressed_size)
    params = _parse_params(data[:36])
    buf = bytes(data) + b'\0' * 8
    dec = _Decoder(buf, 36)
    out = bytearray(decompressed_size + 1024)
    pos = 0
    for step, p in zip((stop0, stop1, decompressed_size), params):
        dvm = p['decoded_value_max']
        bvm = p['backref_value_max']
        low_max = min(bvm + 1, 4)
        mid_max = min(bvm // 4 + 1, 256)
        high_max = bvm // 1024 + 1
        lowbit = _WeighWindow(low_max - 1, low_max)
        highbit = _WeighWindow(high_max - 1, p['highbit_count'] + 1)
        midbit = [_WeighWindow(mid_max - 1, mid_max) for _ in range(high_max)]
        decoded = [_WeighWindow(dvm - 1, p['decoded_count']) for _ in range(4)]
        sc = p['sizes_count']
        size_w = [_WeighWindow(64, sc[3 - i]) for i in range(4) for _ in range(16)]
        size_w.append(_WeighWindow(64, sc[0]))
        backref_size = 0
        decoded_size = 0
        while pos < step:
            backref_size = size_w[backref_size].get(dec, 65)
            if backref_size > 0:
                n = backref_size + 1 if backref_size < 61 else _SIZES[backref_size - 61]
                rng = min(bvm, decoded_size)
                d3 = lowbit.get(dec, low_max)
                d4 = highbit.get(dec, rng // 1024 + 1)
                d5 = midbit[d4].get(dec, min(rng // 4 + 1, 256))
                off = (d4 << 10) + (d5 << 2) + d3 + 1
                decoded_size += n
                chunk = out[pos - off:pos]
                if off >= n:
                    out[pos:pos + n] = chunk[:n]
                else:
                    out[pos:pos + n] = (chunk * (n // off + 1))[:n]
                pos += n
            else:
                out[pos] = decoded[pos & 3].get(dec, dvm) & 0xff
                decoded_size += 1
                pos += 1
    return bytes(out[:decompressed_size])
