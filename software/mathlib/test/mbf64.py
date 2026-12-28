#!/usr/bin/env python3
"""MBF64 and IEEE double, as bytes, for generating and checking test vectors.

MBF64 is what z88dk's compiler writes for a double constant, and the format
was read off the library's own `l_f64_uint2f`, not guessed:

  byte 7      the exponent, excess 128. Zero means the value is zero, whatever
              the rest holds.
  byte 6 b7   the sign. The leading 1 of the mantissa is implicit and sits in
              exactly this bit position, so the sign replaces it.
  bytes 6-0   the mantissa, 56 bits, the top one being that implicit 1.

  value = (-1)^sign * field / 2**56 * 2**(exponent - 128)
  where field is bytes 6..0 with the top bit forced to 1.

So the mantissa is normalised to [0.5, 1), where IEEE normalises to [1, 2).
That one difference is the whole of the exponent arithmetic below.

MBF64 carries 56 bits of mantissa against IEEE double's 53, so going to IEEE
drops 3 bits and coming back is exact.
"""
import struct


def mbf_to_float(b):
    """The exact value of 8 MBF64 bytes, as a Python float where it fits."""
    e = b[7]
    if e == 0:
        return 0.0
    field = int.from_bytes(bytes(b[:7]), "little") | (1 << 55)
    sign = -1.0 if (b[6] & 0x80) else 1.0
    return sign * field / float(1 << 56) * 2.0 ** (e - 128)


def float_to_mbf(x):
    """8 MBF64 bytes for a float. Exact for anything MBF can hold."""
    if x == 0.0:
        return bytes(8)
    sign = 0x80 if x < 0 else 0
    x = abs(x)
    e = 0
    while x >= 1.0:
        x /= 2.0
        e += 1
    while x < 0.5:
        x *= 2.0
        e -= 1
    field = int(round(x * (1 << 56)))
    if field >> 56:                     # rounded up out of [0.5, 1)
        field >>= 1
        e += 1
    m = bytearray(field.to_bytes(7, "little"))
    m[6] = (m[6] & 0x7F) | sign
    return bytes(m) + bytes([e + 128])


def mbf_to_ieee(b):
    """What the Z80 routine should produce: MBF64 bytes to IEEE double bytes.

    The 3 bits that do not fit are dropped, not rounded, which is what the
    assembly does; see the note on MCD_M2I.
    """
    if b[7] == 0:
        return bytes(8)
    sign = (b[6] >> 7) & 1
    # The 55 explicit mantissa bits, with the sign taken back out.
    m55 = int.from_bytes(bytes(b[:6]) + bytes([b[6] & 0x7F]), "little")
    frac = m55 >> 3                     # keep 52
    exp = b[7] + 894                    # -128 -1 +1023
    return struct.pack("<Q", (sign << 63) | (exp << 52) | frac)


def ieee_to_mbf(b):
    """IEEE double bytes to MBF64 bytes. Exact, with no bits to lose.

    Returns None where MBF cannot hold it: a zero, a denormal, an infinity or
    a NaN, or an exponent outside MBF's narrower range. The assembly answers
    zero for the small ones and saturates for the large, and says which in
    its error byte.
    """
    q = struct.unpack("<Q", bytes(b))[0]
    sign = (q >> 63) & 1
    exp = (q >> 52) & 0x7FF
    frac = q & ((1 << 52) - 1)
    if exp == 0 or exp == 0x7FF:
        return None
    e = exp - 894
    if not 1 <= e <= 255:
        return None
    field = ((1 << 52) | frac) << 3     # 56 bits, top bit the implicit 1
    m = bytearray((field & ((1 << 56) - 1)).to_bytes(7, "little"))
    m[6] = (m[6] & 0x7F) | (sign << 7)
    return bytes(m) + bytes([e])


def vectors():
    """The MBF64 values the conversion test runs on, each with a label.

    Chosen for the places the arithmetic can go wrong rather than for being
    interesting numbers: both ends of the exponent range, a mantissa of all
    ones and of all zeros, the low three bits that the trip to IEEE has to
    drop, and both signs of each.
    """
    v = []

    def add(name, b):
        v.append((name, bytes(b)))

    add("zero", bytes(8))
    for name, x in (("one", 1.0), ("minus one", -1.0), ("two and a half", 2.5),
                    ("minus two and a half", -2.5), ("a tenth", 0.1),
                    ("pi", 3.141592653589793), ("a half", 0.5),
                    ("just under one", 0.9999999999999999),
                    ("1e10", 1e10), ("1e-10", 1e-10),
                    ("minus 1e10", -1e10)):
        add(name, float_to_mbf(x))

    # The exponent at each end. MBF's range is 2**-128 to just under 2**127.
    add("smallest exponent", bytes([0, 0, 0, 0, 0, 0, 0x00, 0x01]))
    add("largest exponent", bytes([0, 0, 0, 0, 0, 0, 0x00, 0xFF]))
    add("largest value", bytes([0xFF] * 6 + [0x7F, 0xFF]))
    add("largest negative", bytes([0xFF] * 6 + [0xFF, 0xFF]))

    # Mantissa patterns. The last three bits are the ones IEEE cannot keep.
    add("all mantissa bits", bytes([0xFF] * 6 + [0x7F, 0x80]))
    add("low three bits only", bytes([0x07, 0, 0, 0, 0, 0, 0x00, 0x80]))
    add("low three bits, negative", bytes([0x07, 0, 0, 0, 0, 0, 0x80, 0x80]))
    add("alternating bits", bytes([0xAA, 0x55] * 3 + [0x2A, 0x90]))
    add("one bit at the bottom", bytes([0x01, 0, 0, 0, 0, 0, 0x00, 0x7F]))
    return v
