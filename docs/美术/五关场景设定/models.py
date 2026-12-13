import math, struct, json, random
from math import sin, cos, pi, tau, sqrt
from pathlib import Path

out = Path("game/world/landscapes")
out.mkdir(exist_ok=True)


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def mul(a, s):
    return tuple(x * s for x in a)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def unit(v):
    return mul(v, 1 / max(1e-9, sqrt(dot(v, v))))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def rgb(c, f):
    return tuple(min(1, (int(c[i : i + 2], 16) / 255 * f) ** 2.2) for i in [0, 2, 4])


def new():
    global parts
    parts = {}
    random.seed(43)


def select(name, pivot=(0, 0, 0), parent=None):
    global shape
    shape = parts.setdefault(name, {"p": pivot, "parent": parent, "v": [], "n": [], "c": [], "i": []})


def grid(rows, col, closed=True, flip=False, flat=0.18):
    v = shape["v"]
    n = shape["n"]
    c = shape["c"]
    idx = shape["i"]
    base = len(v)
    m = len(rows[0])
    nrows = len(rows)
    for j, row in enumerate(rows):
        for i, pt in enumerate(row):
            pos, f = pt
            v.append(sub(pos, shape["p"]))
            c.append(rgb(col, f * random.uniform(0.963, 1.037)))
            n.append((0, 0, 0))
    for j in range(nrows - 1):
        for i in range(m if closed else m - 1):
            a = base + j * m + i
            b = base + j * m + (i + 1) % m
            for tri in [(a, b, b + m), (a, b + m, a + m)]:
                u, vv, w = tri if not flip else tuple(reversed(tri))
                normal = unit(cross(sub(v[vv], v[u]), sub(v[w], v[u])))
                if dot(normal, normal) < 0.1:
                    continue
                idx.extend((u, vv, w))
                for k in tri:
                    n[k] = add(n[k], normal)
    for k in range(base, len(v)):
        n[k] = unit(n[k]) if dot(n[k], n[k]) > 0.00001 else (0, 1, 0)


def orb(p, r, c, m=12, k=7, tilt=0, twist=0):
    rows = []
    for j in range(k + 1):
        a = (j / k - 0.5) * (pi - 0.002)
        row = []
        for i in range(m):
            t = tau * i / m
            x, y, z = r[0] * sin(t) * cos(a), r[1] * sin(a), r[2] * cos(t) * cos(a)
            x, y = x * cos(tilt) - y * sin(tilt), x * sin(tilt) + y * cos(tilt)
            y, z = y * cos(twist) - z * sin(twist), y * sin(twist) + z * cos(twist)
            row.append((add(p, (x, y, z)), 0.88 + 0.15 * sin(a)))
        rows.append(row)
    grid(rows, c)


def sweep(path, radii, c, sides=8, axis=(0, 0, 1), ellipse=1):
    rows = []
    for j, p in enumerate(path):
        tangent = unit(sub(path[min(j + 1, len(path) - 1)], path[max(0, j - 1)]))
        u = unit(cross(tangent, axis))
        v = unit(cross(u, tangent))
        r = radii[j] if isinstance(radii, list) else radii
        row = []
        for i in range(sides):
            t = tau * i / sides
            row.append(
                (add(p, add(mul(u, r * cos(t)), mul(v, r * ellipse * sin(t)))), 0.88 + 0.11 * cos(t))
            )
        rows.append(row)
    grid(rows, c, flip=True)


def ring(p, x, y, c, r=0.008, start=0, end=tau, k=22):
    sweep(
        [
            add(p, (x * cos(start + (end - start) * j / k), y * sin(start + (end - start) * j / k), 0))
            for j in range(k + 1)
        ],
        r,
        c,
        6,
    )


def lathe(profiles, c, m=24, deform=None, start=0, end=tau):
    rows = []
    for j, profile in enumerate(profiles):
        x, y, z, rx, rz = profile[:5]
        row = []
        f = profile[5] if len(profile) > 5 else 1.0
        for i in range(m):
            t = start + (end - start) * i / (m if end - start == tau else m - 1)
            pt = (x + rx * sin(t), y, z + rz * cos(t))
            if deform:
                pt = deform(pt, t, j)
            row.append((pt, f * (0.95 + 0.05 * cos(t * 7))))
        rows.append(row)
    grid(rows, c, end - start == tau)


def spool(p, levels, c, m=14):
    lathe([(*add(p, (0, y, 0)), r, r) for y, r in levels], c, m)


def gem(p, r, h, c):
    spool(p, [(-h, 0.0001), (-0.05 * h, r), (h, 0.0001)], c, 5)


def export(name):
    data = bytearray()
    doc = dict(
        asset={"version": "2.0", "generator": "Lantern Keeper atelier"},
        scenes=[{"nodes": []}],
        scene=0,
        nodes=[],
        meshes=[],
        bufferViews=[],
        accessors=[],
        buffers=[],
        materials=[
            {
                "name": "Pigment",
                "doubleSided": True,
                "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.88},
            }
        ],
    )

    def buffer(array, kind, dim):
        while len(data) % 4:
            data.append(0)
        offset = len(data)
        for item in array:
            data.extend(struct.pack("<" + kind * dim, *item))
        doc["bufferViews"].append(dict(buffer=0, byteOffset=offset, byteLength=len(data) - offset))
        acc = dict(
            bufferView=len(doc["bufferViews"]) - 1,
            componentType=5126 if kind == "f" else 5125,
            count=len(array),
            type="VEC3" if dim == 3 else "SCALAR",
        )
        if dim == 3:
            acc["min"] = list(map(min, zip(*array)))
            acc["max"] = list(map(max, zip(*array)))
        doc["accessors"].append(acc)
        return len(doc["accessors"]) - 1

    for key, s in parts.items():
        parent = s["parent"]
        pos = s["p"]
        nid = len(doc["nodes"])
        if parent:
            pos = sub(pos, parts[parent]["p"])
            doc["nodes"][list(parts).index(parent)].setdefault("children", []).append(nid)
        else:
            doc["scenes"][0]["nodes"].append(nid)
        node = dict(name=key, translation=pos)
        doc["nodes"].append(node)
        if not s["v"]:
            continue
        attributes = {
            k: buffer(s[j], "f", 3) for k, j in [("POSITION", "v"), ("NORMAL", "n"), ("COLOR_0", "c")]
        }
        prim = dict(attributes=attributes, material=0, indices=buffer([(i,) for i in s["i"]], "I", 1))
        node["mesh"] = len(doc["meshes"])
        doc["meshes"].append(dict(name=key, primitives=[prim]))
    while len(data) % 4:
        data.append(0)
    doc["buffers"] = [dict(byteLength=len(data))]
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((-len(js)) % 4)
    (out / (name + ".glb")).write_bytes(
        struct.pack("<4sII", b"glTF", 2, 28 + len(data) + len(js))
        + struct.pack("<I4s", len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    print(name, len(data), sum(len(s["i"]) // 3 for s in parts.values()))


# Scenery in Godot world units. Separate named meshes provide animation pivots.
U = random.uniform
pick = random.choice
gold = "da9043"
brass = "ab6431"
rim = "ffd078"
slate = "433647"
wood = "78402c"
oak = "af6740"
bark = "4f2930"
iron = "393143"
blue = "293554"
ice = "6af5ff"
flame = "ffbc39"
white = "ffe99a"


def box(p, size, col, a=0, b=0):
    x, y, z = mul(size, 0.5)

    def pt(x, y, z):
        x, y = x * cos(a) - y * sin(a), x * sin(a) + y * cos(a)
        return add(p, (x * cos(b) - z * sin(b), y, z * cos(b) + x * sin(b)))

    for j, (h, d) in enumerate([(x, z), (z, -x), (-x, -z), (-z, x)]):

        def corner(i, k):
            return pt(i * h, k * y, d) if j % 2 == 0 else pt(-d, k * y, i * h)

        grid([[(corner(i, k), (0.75 if k < 0 else 1.06)) for i in [-1, 1]] for k in [-1, 1]], col, False)
    for k in [-1, 1]:
        grid(
            [[(pt(i * x, k * y, j * z), 0.64 if k < 0 else 1.09) for i in [-1, 1]] for j in [1, -1]],
            col,
            False,
            k < 0,
        )


def rod(a, b, r, c, sides=6):
    axis = (0, 0, 1) if abs(unit(sub(b, a))[2]) < 0.92 else (1, 0, 0)
    sweep([a, b], r, c, sides, axis)


def disk(p, r, h, c, n=10):
    spool(p, [(-h / 2, 0.001), (-h / 2, r), (h / 2, r), (h / 2, 0.001)], c, n)


def rock(p, r, h, c):
    x, y, z = p
    n = 7
    noise = [U(0.73, 1.2) for i in range(n)]

    def face(pt, t, j):
        return add(p, mul(sub(pt, p), noise[round(t * n / tau) % n]))

    lathe(
        [
            (x, y - 0.18, z, r * 0.75, r * 0.8, 0.53),
            (x, y + h * 0.28, z, r, r * 0.94, 0.84),
            (x + r * 0.1, y + h * 0.77, z, r * 0.77, r * 0.78, 0.95),
            (x, y + h, z, r * 0.46, r * 0.42, 1.07),
            (x, y + h, z, 0.001, 0.001, 1.1),
        ],
        c,
        n,
        face,
    )


def lamp(p, s=1, col=flame):
    def part(y, r, h, c):
        disk(add(p, (0, y * s, 0)), r * s, h * s, c, 6)

    part(0.0, 0.126, 0.29, col)
    part(0.16, 0.158, 0.046, brass)
    part(-0.16, 0.153, 0.047, brass)
    part(0.205, 0.085, 0.063, gold)
    for i in range(4):
        a = i * pi / 2 + 0.7
        box(add(p, (0.118 * s * cos(a), 0, 0.118 * s * sin(a))), mul((0.021, 0.32, 0.021), s), iron)


def chain(a, b, drop, c=brass, r=0.025):
    path = [add(add(a, mul(sub(b, a), i / 12)), (0, -drop * sin(pi * i / 12), 0)) for i in range(13)]
    sweep(path, r, c, 5, axis=(1, 0, 0) if abs(a[2] - b[2]) > abs(a[0] - b[0]) else (0, 0, 1))


def flower(p, h, colors):
    for i in range(10):
        a = i * 2.4
        f = U(0.48, 1) * h
        dx, dz = cos(a) * h * 0.34, sin(a) * h * 0.34
        d = (dx * 1.26, f, dz * 1.26) if i else (0, 1.17 * h, 0)
        lathe(
            [
                (*add(p, add(mul(d, t), (dx, 0, dz))), h * r, h * r, v)
                for t, r, v in [
                    (0, 0.13, 0.72),
                    (0.27, 0.188, 0.9),
                    (0.78, 0.127, 1.06),
                    (1, 0.001, 1.21),
                ]
            ],
            pick(colors),
            5,
        )


def wheel(p, r, c, spokes=8):
    ring(p, r, r, c, 0.063 * r, k=28)
    ring(add(p, (0, 0, r * 0.03)), r * 0.92, r * 0.92, gold, 0.03 * r, k=28)
    for j in range(spokes):
        a = tau * j / spokes
        rod(p, add(p, (r * cos(a), r * sin(a), 0)), 0.042 * r, c)
    orb(p, mul((0.19, 0.19, 0.14), r), gold, 8, 4)


def window(p, w, h, c):
    x, y, z = p
    box(p, (w + 0.115, h + 0.12, 0.105), bark)
    box((x, y, z + 0.066), (w, h, 0.045), c)
    for i in [-1, 0, 1]:
        box((x + i * w * 0.51, y, z + 0.1), (0.036, h + 0.04, 0.05), wood)
    for i in [-1, 1]:
        box((x, y + i * h * 0.54, z + 0.105), (w + 0.21, 0.072, 0.12), oak)
    box((x, y + 0.035, z + 0.105), (w, 0.036, 0.06), wood)


def hut(p, w, h, roof=blue, c=flame):
    x, y, z = p
    box(add(p, (0, h * 0.5, 0)), (w, h, w * 0.63), "98583b")
    for i in range(8):
        box(
            add(p, (0, h * (i + 0.5) / 8, w * 0.32)),
            (w, h * 0.115, 0.072),
            pick([wood, "87422f", "6d3931"]),
        )
    for i in [-1, 1]:
        for j in [-1, 1]:
            box(add(p, (w * 0.488 * i, h * 0.51, w * 0.31 * j)), (0.13, h * 1.08, 0.14), bark, 0.046 * i)
        window(add(p, (w * 0.32 * i, h * 0.57, w * 0.35)), w * 0.177, h * 0.41, c)
    box(add(p, (0, h * 0.435, w * 0.35)), (w * 0.23, h * 0.87, 0.104), bark)
    for i in range(5):
        box(add(p, ((i - 2) * w * 0.042, h * 0.39, w * 0.35 + 0.07)), (w * 0.037, h * 0.78, 0.06), wood)
    lamp(add(p, (w * 0.117, h * 0.69, w * 0.36 + 0.12)), 0.8, c)
    for i in range(3):
        box(
            add(p, (0, 0.24 - i * 0.091, w * 0.372 + i * 0.18)),
            (w * (0.32 + 0.055 * i), 0.125, 0.26),
            "88706a",
        )
    # Swept, overlapping shingles follow two curved roof pitches.
    for i in [-1, 1]:
        for k in range(6):
            t = k / 6
            for j in range(10):
                u = (j + 0.5) / 10 - 0.5
                rows = []
                for q in [t - 0.04, t + 0.185]:
                    rows.append(
                        [
                            (
                                add(
                                    p,
                                    (
                                        (u + b) * w * 1.18,
                                        h
                                        + w * (0.45 * max(q, 0) ** 1.32 + 0.28 * u * u)
                                        + (0.035 if q < t else -0.03),
                                        i * (1 - q) * w * 0.425,
                                    ),
                                ),
                                1.11 if q < t else 0.87,
                            )
                            for b in [-0.061, 0.061]
                        ]
                    )
                grid(rows, pick([roof, roof, roof, "3f415f", "52455c"]), False, i < 0)
        rod(add(p, (w * 0.6 * i, h + 0.1, -w * 0.43)), add(p, (w * 0.6 * i, h + w * 0.54, 0)), 0.086, oak)
        rod(add(p, (w * 0.6 * i, h + 0.1, w * 0.43)), add(p, (w * 0.6 * i, h + w * 0.54, 0)), 0.081, oak)
    sweep([add(p, (w * i * 0.2, h + w * (0.46 + 0.01 * i * i), 0)) for i in range(-3, 4)], 0.085, brass)
    box(add(p, (w * 0.31, h + w * 0.38, -0.25)), (0.39, w * 0.65, 0.38), bark, -0.12)
    box(add(p, (w * 0.26, h + w * 0.72, -0.25)), (0.52, 0.16, 0.51), oak)


def flag(p, s=1):
    rod(add(p, (0, -2 * s, 0)), p, 0.042 * s, oak)
    orb(p, mul((0.097, 0.12, 0.097), s), gold, 7, 4)
    for i in range(3):
        grid(
            [
                [
                    (
                        add(
                            p,
                            mul(
                                (
                                    j * 0.166,
                                    -0.08 - i * 0.135 - 0.15 * k + 0.1 * sin(j * 0.9),
                                    0.13 * cos(j),
                                ),
                                s,
                            ),
                        ),
                        1 - 0.17 * k,
                    )
                    for j in range(12 - i % 2 * 3)
                ]
                for k in [0, 1]
            ],
            "bc293d",
            False,
        )


def meadow(w, h, cave=False):
    for side in [-1, 1]:
        select("Wildflowers" + ("East" if side > 0 else "West"))
        for i in range(144):
            x, z = (
                (U(-w, w), side * U(h + 0.08, h + 2.85))
                if i < 150
                else (side * U(w + 0.05, w + 2.45), U(-h, h))
            )
            if cave and (abs(x) < 1.6 or (z > 5.12 and -3.61 < x < -0.7)):
                continue
            if not cave and z < -7.7 and abs(x) < 3.8:
                continue
            if i % 4 == 1:
                rock((x, -0.08, z), U(0.15, 0.52), U(0.22, 0.6), pick(["463749", "51435c", "39354b"]))
            for j in range(9):
                dx = U(-0.23, 0.23)
                dz = U(-0.2, 0.2)
                height = U(0.16, 0.67)
                col = pick(
                    ["225060", "397075", "358080", "53607a"]
                    if cave
                    else ["af603a", "e5a45b", "ab6553", "703946", "8b5249"]
                )
                grid(
                    [
                        [
                            (
                                (
                                    x + dx + t * t * 0.19 + k * (1 - t) * 0.05,
                                    t * height,
                                    z + dz * t * 1.7,
                                ),
                                0.52 + t * 0.71,
                            )
                            for k in [-1, 1]
                        ]
                        for t in [0, 0.55, 0.999]
                    ],
                    col,
                    False,
                )
            if i % 3 == 0:
                for j in range(3):
                    orb(
                        (x + U(-0.14, 0.14), U(0.28, 0.48), z + U(-0.2, 0.2)),
                        (0.082, 0.105, 0.082),
                        pick(["9d87fd", "6262c5", "f6c275"]),
                        5,
                        3,
                    )


def fringe(w, h, cave):
    # Low overlapping banks hide the ground seam without obstructing the player.
    for sign in [-1, 1]:
        select("Verge" + str(sign + 1))
        for axis in [0, 1]:
            R = w if axis == 0 else h
            for i in range(round(R * 7)):
                u = -R + i * 0.29
                if cave and axis == 0 and (abs(u) < 1.64 or (sign > 0 and -3.67 < u < -0.7)):
                    continue
                x, z = (u, h * sign) if axis == 0 else (w * sign, u)
                if not cave and axis == 0 and sign < 0 and abs(u) < 3.65:
                    continue
                palette = (
                    ["222645", "403356", "393752", "423c61"]
                    if cave
                    else ["543451", "6d434e", "482a43", "4d2c49"]
                )
                for k in range(3):
                    delta = U(0.08, 0.34) + k * 0.82
                    px, pz = x + sign * delta * axis, z + sign * delta * (1 - axis)
                    rock(
                        (px, -0.17, pz),
                        U(0.37, 0.82) + k * 0.4,
                        (U(0.26, 0.48) + k * 0.21) * (0.56 if not cave else 0.87),
                        pick(palette),
                    )
                for k in range(17):
                    u1 = U(-0.32, 0.32)
                    v = U(-0.238, 1.08)
                    b = (
                        x + v * sign * axis + u1 * (1 - axis),
                        0.014,
                        z + v * sign * (1 - axis) + u1 * axis,
                    )
                    h1 = U(0.32, 0.88) if v > -0.09 else U(0.11, 0.29)
                    c = pick(
                        ["3d7583", "316265", "236778", "4d6687"]
                        if cave
                        else ["9d4a38", "df8834", "cd5d45", "eca95d", "813c4b"]
                    )
                    grid(
                        [
                            [
                                (
                                    add(
                                        b,
                                        (
                                            (t * t * 0.48) * h1 + 0.055 * q * (1 - t),
                                            t * h1,
                                            h1 * t * (0.27 - 0.54 * (k % 2)),
                                        ),
                                    ),
                                    0.37 + t * 0.87,
                                )
                                for q in [-1, 1]
                            ]
                            for t in [0, 0.61, 0.999]
                        ],
                        c,
                        False,
                    )
    select("Outland")
    for i in range(118):
        x, z = U(-w - 5, w + 5), U(-h - 7, -h - 3.6)
        if cave and abs(x) < 1.99:
            continue
        rock(
            (x, -0.55, z),
            U(0.97, 2.26),
            U(0.69, 1.76),
            pick(["303049", "2e2841", "2e2743"] if cave else ["552942", "603044", "452035"]),
        )


def more_mine():
    select("GalleryMouth")
    for s in [-1, 1]:
        for k in range(60):
            z = U(1.64, 8.31)
            rock(
                (U(-14.31, -11.3), -0.11, z * s),
                U(0.43, 1.21),
                U(0.5, 1.66),
                pick(["383454", "2d2943", "493551"]),
            )
        x, z = -11.2, 1.4 * s
        box((x, 0.64, z), (0.31, 1.61, 0.314), wood)
        lamp((x, 1.11, z - 0.18 * s), 1.13)
        for i in range(24):
            rock(
                (U(-10.92, -2.56), -0.017, (1.37 + U(0, 0.27)) * s),
                U(0.05, 0.25),
                U(0.1, 0.3),
                pick([iron, "694957", "534060"]),
            )
        for x, z in [(-9.0, 3.43), (-4.2, 3.18), (-7.0, 5.53), (3.61, 2.72)]:
            flower(
                (x, 1.0, z * s), U(0.91, 1.55), ["be57ef", "ad4fee"] if x < -4.6 else ["31abde", "61deeb"]
            )
    box((-13.0, -0.094, 0), (3.62, 0.14, 3.91), "32263c")
    tracks([(-14.2, 0.013, 0), (-11.2, 0.013, 0)])
    for j in range(14):
        disk((-7.9 + 0.33 * j, 0.038, -0.405), 0.041, 0.018, brass, 5)


def more_city():
    select("Ramparts")
    for sign in [-1, 1]:
        for axis in [0, 1]:
            for j in range(29 if axis == 0 else 20):
                x, z = (-10.28 + 0.736 * j, 7.48 * sign) if axis == 0 else (10.59 * sign, -7 + 0.736 * j)
                box(
                    (x, -0.31, z),
                    (0.713 if axis == 0 else 0.46, 1.11, 0.46 if axis == 0 else 0.713),
                    pick(["433957", "373254", "453963"]),
                )
                box(
                    (x, 0.266, z),
                    (0.73 if axis == 0 else 0.47, 0.064, 0.47 if axis == 0 else 0.73),
                    brass,
                )
                if j % 2 == 1:
                    gem((x, 0.384, z), 0.085, 0.16, rim)
        for j in range(13):
            x = -13 + 2.1 * j
            box((x, -0.35, sign * 10.61), (2.18, 0.38, 6.51), "1f193a")
            if abs(x) > 1.51:
                tower((x, 0, sign * 9.67), 0.63, U(0.97, 1.98), flame)
        box((sign * 12.16, -0.415, 0), (3.72, 0.62, 16.53), "211d41")
        for i in range(8):
            tower((sign * 11.91, 0, -6.9 + i * 1.59), 0.78, U(1.32, 2.38), flame)
        for j in range(4):
            x = sign * 7.18
            box((x, 0.027 + j * 0.061, -6.61 - j * 0.185), (1.87, 0.087, 0.194), "807490")
            for k in [-1, 1]:
                box((x + 0.91 * k, 0.091 + j * 0.061, -6.61 - j * 0.185), (0.085, 0.082, 0.194), gold)
    select("Portals")
    for i in range(4):
        x, z = (6.25 if i % 2 else -6.25), (-3.0 if i < 2 else 3.0)
        c = ["64d2ff", "ff8847", "ffcd58", "d27bff"][i]
        for k in [-1, 1]:
            p = (x + k * 0.423, 0, z)
            disk(add(p, (0, 0.27, 0)), 0.114, 0.536, blue, 6)
            for y in [0.04, 0.43, 0.62]:
                disk(add(p, (0, y, 0)), 0.147, 0.07, gold, 6)
            gem(add(p, (0, 0.74, 0)), 0.103, 0.161, c)
        ring((x, 0.34, z), 0.419, 0.48, gold, 0.046, 0, pi, 15)
        ring((x, 0.34, z), 0.338, 0.38, c, 0.021, 0, pi, 15)
        gem((x, 0.81, z), 0.099, 0.151, c)


def moor():
    new()
    meadow(12.8, 7.8)
    select("Wayside")
    hut((0.1, -0.03, -9.32), 3.9, 1.9, "59343b")
    for s in [-1, 1]:
        for i in range(5):
            p = (s * (5.4 + i * 1.75), 0, -8.1 + U(-0.21, 0.21))
            box(p, (0.163, 1.52, 0.14), oak, U(-0.17, 0.17))
            if i < 4:
                rod(add(p, (0, 0.45, 0)), add(p, (s * 1.8, 0.31, 0)), 0.09, wood)
    for i in range(110):
        a = U(0, tau)
        r = U(6.9, 9.2)
        p = (min(12.81, r * 1.68) * cos(a), 0, min(r, 7.95) * sin(a))
        rock(p, U(0.15, 0.46), U(0.035, 0.14), pick(["624b4a", "66515a", "776158"]))
    for i in range(420):
        x, z = U(-12.7, 12.7), U(-7.7, 7.7)
        if abs(x) < 7 and abs(z) < 5 and i % 5:
            continue
        box(
            (x, 0.012, z),
            (U(0.035, 0.124), 0.013, 0.045),
            pick(["cb6a34", "96604b", "dd9548", "62404a"]),
            0,
            U(0, tau),
        )

    def limb(p, a, h, r, d):
        path = [p]
        for j in range(4):
            a += U(-0.49, 0.51)
            path.append(add(path[-1], mul((sin(a), cos(a), U(-0.33, 0.36)), h * 0.25)))
        sweep(
            path,
            [r, r * 0.83, r * 0.63, r * 0.46, r * (0.32 if d else 0.025)],
            pick([bark, "5e3633", "452330"]),
            7,
        )
        if d:
            limb(path[-1], a + U(-0.55, 0.55), h * 0.71, r * 0.51, d - 1)
            limb(path[2], a + pick([-1, 1]) * U(0.49, 1), h * 0.62, r * 0.48, d - 1)
        if d == 1 and U(0, 1) < 0.84:
            hook = path[3]
            tip = add(hook, (0, -U(0.48, 1.14), 0))
            rod(hook, tip, 0.017, brass)
            lamp(tip, U(0.76, 1.06))

    select("Thorn")
    p = (-3.53, -0.08, -8.05)
    for j in range(10):
        a = tau * j / 10
        sweep(
            [
                add(p, (cos(a) * t, 1.25 / (1 + t * 2.7) - 0.08, sin(a) * t))
                for t in [0.03, 0.45, 0.76, 1.22, 1.8]
            ],
            [0.4, 0.37, 0.25, 0.14, 0.012],
            bark,
            6,
        )
    sweep(
        [p, add(p, (0.2, 0.7, 0)), add(p, (-0.23, 1.45, 0)), add(p, (0, 2.08, 0))],
        [0.94, 0.64, 0.53, 0.38],
        bark,
        10,
    )
    for a in [-1.43, -0.85, -0.3, 0.61, 1.29]:
        limb(add(p, (0, 1.85, 0)), a, 1.82, 0.29, 3)
    select("Pennant")
    flag((2.43, 2.92, -8.25), 1.57)
    select("Cart")
    cart((10.15, 0, 7.85))
    for x, z in [(-11.98, 3.7), (12.54, -1.8), (5.68, 7.76), (-8.4, -7.64)]:
        rod((x, 0, z), (x, 1.31, z), 0.071, wood)
        lamp((x, 1.41, z), 1.16)
    fringe(12.8, 7.8, False)
    select("Sedge")
    for i in range(1540):
        x, z = (
            (U(-12.78, 12.78), pick([-1, 1]) * U(7.57, 9.46))
            if i < 940
            else (pick([-1, 1]) * U(12.58, 14.11), U(-7.68, 7.68))
        )
        if z < -7.4 and -5.46 < x < 2.62:
            continue
        p = (x, 0.01, z)
        d = (U(0.06, 0.53), U(0.31, 0.96), U(-0.36, 0.31))
        grid(
            [
                [
                    (add(add(p, mul(d, t)), (k * 0.066 * (1 - t), 0.21 * t * (1 - t), 0)), 0.5 + t * 0.71)
                    for k in [-1, 1]
                ]
                for t in [0, 0.63, 0.996]
            ],
            pick(["b2622d", "e59741", "bb6951", "f9cd72"]),
            False,
        )
        if i % 11 == 0:
            tip = add(p, d)
            orb(tip, (0.053, 0.086, 0.046), pick(["ea973c", "995de4", "ce88ff"]), 4, 3)
    export("moor")


def cart(p):
    box(add(p, (0, 0.4, 0)), (1.82, 0.14, 0.9), wood)
    for i in [-1, 1]:
        for j in range(3):
            box(add(p, (0, 0.53 + j * 0.148, i * 0.47)), (1.93, 0.135, 0.084), oak)
            box(add(p, (i * 0.91, 0.53 + j * 0.148, 0)), (0.08, 0.135, 0.93), wood)
        for k in [-1, 1]:
            box(add(p, (k * 0.75, 0.73, i * 0.523)), (0.095, 0.87, 0.084), bark)
        wheel(add(p, (0, 0.44, i * 0.61)), 0.474, wood)


def ferry():
    new()
    meadow(8.65, 5.35, True)
    select("Banks")
    for s in [-1, 1]:
        for i in range(21):
            z = -5.1 + 0.506 * i
            if abs(z + 1.85) < 1.04 or abs(z - 3.1) < 1.04:
                continue
            box((1.54 * s, -0.115, z), (0.27, 0.382, 0.484), "716377", 0, U(-0.04, 0.04))
            if i % 3 == 0:
                rock((s * 1.38, -0.31, z), 0.28, 0.34, slate)
        for i in range(9):
            rock((s * U(0.55, 1.6), -0.41, U(-8.4, -5.69)), U(0.36, 0.63), U(0.52, 1.14), "3e4556")
        x = s * 1.67
        for z in [-2.94, -0.78]:
            box((x, 0.35, z), (0.238, 0.88, 0.264), wood)
            box((x, 0.814, z), (0.306, 0.09, 0.309), gold)
            lamp((x, 1.01, z), 0.84)
            chain((x, 0.725, z), (-x, 0.725, z), 0.58, brass, 0.031) if s > 0 else None
        for i in [-1, 1]:
            box((x + i * 0.235, 0.17, -2.78), (0.088, 0.41, 0.38), iron)
            wheel((x + i * 0.25, 0.305, -2.73), 0.18, brass)
        rod((x - 0.31, 0.277, -2.7), (x + 0.31, 0.277, -2.7), 0.14, brass, 10)
        for z in [2, 4.25]:
            disk((x, 0.205, z), 0.098, 0.47, wood)
            disk((x, 0.337, z), 0.114, 0.083, gold)
    for i in range(5):
        for j in range(3):
            x = (i - 2) * 0.61 + U(-0.036, 0.036)
            z = 3.1 + (j - 1) * 0.653 + U(-0.056, 0.056)
            lathe(
                [
                    (x, -0.3, z, 0.39, 0.384, 0.47),
                    (x, 0.001, z, 0.37, 0.379, 0.78),
                    (x, 0.031, z, 0.302, 0.31, 1.08),
                    (x, 0.031, z, 0.001, 0.001, 1),
                ],
                pick(["b6a596", "9e9291", "a6a4a1"]),
                7,
            )
    for s in [-1, 1]:
        select("SpanWest" if s < 0 else "SpanEast", (s * 1.53, 0, -1.85))
        for i in range(6):
            x = s * (1.421 - 0.259 * i)
            box((x, 0.009, -1.85), (0.247, 0.063, 2.058), pick([wood, oak, "965138"]))
            for k in [-1, 1]:
                disk((x, 0.043, -1.85 + k * 0.865), 0.024, 0.014, gold, 5)
        for k in [-1, 1]:
            box((s * 0.776, -0.05, -1.85 + 0.83 * k), (1.58, 0.126, 0.098), bark)
    select("LightHouse")
    p = (9.42, -0.03, 1.04)
    spool(p, [(0, 1.26), (0.28, 1.12), (0.34, 0.97), (2.87, 0.72), (3.03, 0.99)], "4b4862", 12)
    for y, r in [(0.24, 1.14), (1.77, 0.87), (2.86, 0.93), (3.11, 1.05), (4.23, 0.97)]:
        disk(add(p, (0, y, 0)), r, 0.118, brass, 12)
    for i in range(12):
        a = tau * i / 12
        box(add(p, (0.83 * cos(a), 3.66, 0.83 * sin(a))), (0.064, 1.12, 0.066), wood)
        if i % 2 == 0:
            box(add(p, (0.935 * cos(a), 1.32, 0.935 * sin(a))), (0.147, 0.51, 0.149), flame)
    spool(add(p, (0, 3.12, 0)), [(0, 0.57), (0.21, 0.7), (0.78, 0.68), (1, 0.54)], flame, 12)
    lathe(
        [
            (*add(p, (d, t, 0)), r, r)
            for t, r, d in [
                (4.24, 1.19, 0),
                (4.52, 0.78, 0.03),
                (5.2, 0.35, 0.18),
                (5.47, 0.14, 0.46),
                (5.39, 0.01, 0.71),
            ]
        ],
        blue,
        12,
    )
    lamp(add(p, (0.76, 5.17, 0)), 0.75)
    hut((9.73, 0, 3.22), 2.29, 1.31)
    select("Skiff", (-1.9, 0, 5.52))
    p = (-1.9, -0.143, 5.52)
    for i in range(4):
        lathe(
            [
                (*add(p, (0, 0.108 * i + t, 0)), 1 + 0.082 * i + t, 0.364 + i * 0.038 + t * 0.29)
                for t in [0, 0.097]
            ],
            wood if i % 2 == 0 else oak,
            12,
        )
    for x in [-0.56, 0, 0.55]:
        box(add(p, (x, 0.31, 0)), (0.24, 0.084, 0.83), oak)
    lamp(add(p, (0.85, 0.62, 0)), 1.25)
    select("Willow")
    for i in range(50):
        x, z = -8.83 + U(-0.8, 1.6), -5.53 + U(-0.83, 0.78)
        sweep(
            [(x, 3, z), (x + 0.34, 1.88, z + 0.17), (x + 0.45, U(0.28, 1.47), z + 0.5)],
            [0.11, 0.082, 0.005],
            pick(["245358", "6c7849", "938541"]),
            4,
        )
    fringe(8.65, 5.35, True)
    select("Wharf")
    for i in range(8):
        box((-3.84 + i * 0.193, 0.021, 5.67), (0.18, 0.086, 1.12), wood if i % 2 else oak)
    for x in [-3.78, -2.43]:
        disk((x, 0.1, 6.12), 0.087, 0.49, wood)
        disk((x, 0.211, 6.12), 0.103, 0.083, gold)
    export("ferry")


def tracks(path):
    length = 0
    rails = [[], []]
    for i, p in enumerate(path):
        v = unit(sub(path[min(i + 1, len(path) - 1)], path[max(i - 1, 0)]))
        n = (-v[2], 0, v[0])
        for k in range(2):
            rails[k].append(add(p, mul(n, (k - 0.5) * 0.8)))
        if i == 0:
            continue
        d = math.dist(p, path[i - 1])
        while length < d:
            pt = add(path[i - 1], mul(sub(p, path[i - 1]), length / d))
            box(
                add(pt, (0, -0.025, 0)),
                (0.132, 0.022, 1.13),
                pick([wood, "755047", "653736"]),
                0,
                math.atan2(v[2], v[0]),
            )
            length += 0.387
        length -= d
    for path in rails:
        sweep(path, 0.028, "c78951", 6, (0, 1, 0), 0.48)


def mine():
    new()
    select("Turnout")
    tracks([(-11.2, 0.031, 0), (7.43, 0.031, 0)])
    rod((0.49, 0.03, -0.43), (0.72, 0.32, -0.45), 0.032, brass)
    orb((0.72, 0.32, -0.45), (0.072,) * 3, rim)
    for s in [-1, 1]:
        tracks(
            [(-1.7 + 1.7 * sin(i * pi / 20), 0.031, s * 1.7 * (1 - cos(i * pi / 20))) for i in range(11)]
            + [
                (1.4 - 1.4 * cos(i * pi / 20), 0.031, s * (4.64 + 1.4 * sin(i * pi / 20)))
                for i in range(11)
            ]
            + [
                (5.1 + 1.52 * sin(i * pi / 20), 0.031, s * (4.52 + 1.52 * cos(i * pi / 20)))
                for i in range(11)
            ]
            + [
                (7.85 - 1.23 * cos(i * pi / 20), 0.031, s * (1.23 - 1.23 * sin(i * pi / 20)))
                for i in range(11)
            ]
        )
        p = (0, 0.035, s * 5.6)
        disk(p, 0.48, 0.06, brass, 12)
        disk(add(p, (0, 0.028, 0)), 0.41, 0.045, ice, 12)
        disk(add(p, (0, 0.055, 0)), 0.31, 0.015, blue, 12)
    for i in range(72):
        a = tau * i / 72
        box(
            (8.21 + 2.66 * cos(a), 0.011, 2.66 * sin(a)),
            (0.24, 0.01, 0.078 if i % 6 == 0 else 0.032),
            gold,
            0,
            a + pi / 2,
        )
    for s in [-1, 1]:
        select("Quartz" + str(s + 1))
        for x1, x2, z1, z2 in [(-11.2, -2.3, 1.4, 7.2), (2.35, 5, 1.4, 5.15)]:
            box(((x1 + x2) / 2, -0.044, s * (z1 + z2) / 2), (x2 - x1, 0.253, z2 - z1), iron)
            for i in range(int((x2 - x1) * (z2 - z1) * 3.15)):
                x, z = U(x1 + 0.34, x2 - 0.34), U(z1 + 0.32, z2 - 0.31)
                h = min(z - z1 + 0.23, 1.8 if x < 0 else 0.97) * U(0.49, 1.38)
                if s < 0 and -10.65 < x < -5.4 and z < 4.65:
                    h *= 0.25
                rock((x, 0, z * s), U(0.36, 0.81), h, pick([iron, slate, "49405b", "574351", "352739"]))
            for i in range(4 if x1 < 0 else 2):
                x, z = U(x1 + 0.53, x2 - 0.53), U(z1 + 0.51, z2 - 0.57)
                flower(
                    (x, 0.42, s * z), U(0.61, 1.33), [ice, "3ab1e7"] if i % 2 else ["de7eff", "9855ef"]
                )
        for i in range(40):
            rock(
                (U(-11.5, 12), -0.15, s * U(7.65, 8.88)),
                U(0.61, 1.12),
                U(0.68, 2.33),
                pick([iron, slate, "49405b"]),
            )
        for z in range(-8, 9):
            rock((11.87, -0.16, z), 0.87, U(0.74, 2.01), slate)
    select("Timber")
    for x, z in [(-3.87, -1.71), (3.62, -1.77), (6.89, -7.51), (-7.73, 3.17), (3.62, 3.67)]:
        for s in [-1, 1]:
            box((x + s * 1.16, 0.87, z), (0.214, 1.91, 0.26), wood, 0.093 * s)
            rod((x + s * 1.11, 0.95, z + 0.1), (x + 0.51 * s, 1.8, z + 0.1), 0.095, oak)
        box((x, 1.86, z), (2.91, 0.23, 0.36), oak, 0.051)
        lamp((x + 0.44, 1.52, z + 0.18), 1.21)
    cart((-5.68, 0.16, -1.97))
    p = (-8.12, 1.92, -2.47)
    ring(p, 1.89, 1.89, brass, 0.171, k=48)
    ring(add(p, (0, 0, 0.042)), 1.68, 1.68, gold, 0.043, k=48)
    orb(add(p, (0, 0, -0.32)), (1.91, 1.87, 0.126), "191327", 28, 8)
    for i in range(16):
        a = tau * i / 16
        orb(add(p, (1.88 * cos(a), 1.88 * sin(a), 0.154)), (0.06,) * 3, rim, 6, 3)
    for s in [-1, 1]:
        chain(add(p, (1.73 * s, 0.87, 0.29)), add(p, (s * 3.67, 2.16, 0.06)), 0.63)
    select("Fan", p)
    for i in range(8):
        a = tau * i / 8
        rows = []
        for r, b, width in [(0.18, 0, 0.07), (0.66, 0.22, 0.22), (1.33, 0.37, 0.29), (1.63, 0.53, 0.165)]:
            rows.append(
                [
                    (
                        add(p, (r * cos(a + b + t * width), r * sin(a + b + t * width), t * 0.123)),
                        1 - 0.32 * t,
                    )
                    for t in [-1, 0, 1]
                ]
            )
        grid(rows, "977355", False)
    orb(add(p, (0, 0, 0.13)), (0.366, 0.366, 0.204), brass)
    ring(add(p, (0, 0, 0.291)), 0.227, 0.227, rim, 0.036)
    more_mine()
    select("Rubble")
    for s in [-1, 1]:
        for j in range(53):
            rock(
                (U(-11.6, 11.6), -0.16, s * U(7.43, 7.94)),
                U(0.34, 0.73),
                U(0.46, 1.25),
                pick(["48385a", "313047", "3c2d43"]),
            )
        for j in range(36):
            rock((U(-11.6, 11.6), -0.38, s * U(8.79, 10.48)), U(0.62, 1.36), U(0.64, 1.72), iron)
    export("mine")


def salt():
    new()
    select("Saltflowers")
    for s in [-1, 1]:
        for i in range(45):
            x, z = (
                (U(-11.64, 11.64), s * U(7.47, 9.47)) if i < 30 else (s * U(11.55, 13.49), U(-7.4, 7.4))
            )
            rock((x, -0.29, z), U(0.39, 0.91), U(0.4, 0.98), "64546f")
            if i % 3 == 1:
                flower((x, 0.1, z), U(0.63, 1.39), ["ffbedb", "ffe1c3", "ffa2ca", "ccbbff"])
        for x in [-10.37, -7.15, -3.26, 3.92, 9.66]:
            p = (x, -0.13, s * 7.43)
            disk(add(p, (0, 0.68, 0)), 0.084, 1.56, wood)
            for i in range(5):
                disk(add(p, (0, 0.45 + i * 0.18, 0)), 0.092, 0.073, white)
            flag(add(p, (0, 1.5, 0)), 0.45)
        for x in [-10.6, -7, -3.3, 2.95, 5.26]:
            p = (x, 0.054, s * 1.37)
            box(p, (0.24, 0.104, 0.166), "cca388")
            box(add(p, (0, 0.06, 0)), (0.188, 0.018, 0.126), rim)
    select("Windmill")
    p = (-7.83, 2.14, -7.05)
    hut((-8, 0, -8.52), 2.97, 1.59, "535179")
    for i in range(4):
        p0 = (-6.27 + i * 0.91, 0, -7.53)
        rod(p0, add(p0, (0, 1.24, 0)), 0.051, wood)
        if i:
            chain(add(p0, (0, 1.21, 0)), add(p0, (-0.91, 1.21, 0)), 0.09)
            for j in range(7):
                box(add(p0, (-0.124 * j, 0.928, 0)), (0.116, U(0.33, 0.6), 0.074), "fcd6c4")
            disk(add(p0, (-0.38, 0.124, 0)), 0.273, 0.373, oak)
            orb(add(p0, (-0.38, 0.33, 0)), (0.24, 0.15, 0.24), "ffe1d0", 7, 4)
    select("Sails", p)
    for i in range(5):
        a = tau * i / 5
        tip = add(p, (1.82 * cos(a), 1.82 * sin(a), 0))
        rod(p, tip, 0.053, oak)
        grid(
            [
                [
                    (
                        add(p, (r * cos(a + t * 0.348), r * sin(a + t * 0.348), sin(t * 4) * 0.091)),
                        1 - 0.14 * t,
                    )
                    for t in [0, 0.28, 0.59, 1]
                ]
                for r in [0.42, 0.92, 1.36, 1.72]
            ],
            "ffdeae",
            False,
        )
        rod(tip, add(p, (1.76 * cos(a + 0.39), 1.76 * sin(a + 0.39), 0)), 0.043, wood)
    orb(p, (0.182, 0.182, 0.153), gold)
    select("Levee")
    for s in [-1, 1]:
        for j in range(39):
            x = -10.93 + j * 0.576
            box((x, -0.145, s * 7.22), (0.561, 0.405, 0.282), pick(["ac9194", "988894", "bf9c93"]))
            if j % 6 == 2:
                disk((x, 0.074, s * 7.21), 0.113, 0.196, brass, 6)
        for j in range(25):
            box(
                (11.2 * s, -0.126, -6.9 + j * 0.575),
                (0.219, 0.362, 0.563),
                pick(["b48c90", "836f87", "9d838c"]),
            )
        for j in range(110):
            x = U(-10.91, 10.91)
            rock(
                (x, -0.189, s * U(7.39, 7.83)),
                U(0.14, 0.49),
                U(0.14, 0.54),
                pick(["a8859b", "625676", "86638c", "6b6684"]),
            )
        for j in range(32):
            x = -10.91 + j * 0.504
            if min(abs(x - 1.11), abs(x + 4.2), abs(x + 8.5)) < 0.65:
                continue
            box((x, -0.027, 1.42 * s), (0.48, 0.102, 0.153), "b28b73")
        for j in range(20):
            a = j * pi / 40
            box((8.2 - 2.92 * cos(a), 0.013, s * 3.69 * sin(a)), (0.033, 0.011, 0.241), gold, 0, -a * s)
    export("salt")


def tower(p, r, h, c):
    x, y, z = p
    spool(p, [(0, r * 1.14), (0.22, r * 1.14), (0.32, r), (h - 0.24, r), (h, 1.13 * r)], "494167", 8)
    for j in range(8):
        a = tau * j / 8
        for k in range(int(h / 0.69)):
            box(
                (x + r * 0.99 * sin(a), 0.44 + 0.69 * k, z + r * 0.99 * cos(a)),
                (0.138, 0.31, 0.124),
                c,
                0,
                -a,
            )
    for t in [0, 0.4, 0.76]:
        spool((x, h + t * r, z), [(0, (1.29 - t) * r), (0.06, (1.29 - t) * r)], gold, 8)
        spool((x, h + t * r + 0.05, z), [(0, (1.28 - t) * r), (0.85 * r, (0.58 - t * 0.66) * r)], blue, 8)
    spool((x, h + 1.54 * r, z), [(0, 0.25 * r), (0.81 * r, 0.01)], blue, 8)
    gem((x, h + 2.36 * r, z), 0.087, 0.21, gold)


def city():
    new()
    select("Skyline")
    for s in [-1, 1]:
        for i in range(17):
            x, z = (
                (U(-13.7, 13.7), s * U(10.07, 12.22)) if i < 10 else (s * U(12.25, 14.17), U(-8.57, 8.59))
            )
            tower((x, 0, z), U(0.46, 0.91), U(0.89, 3.7), flame)
        for i in range(25):
            p = (s * 10.51, 0, (i - 6) * 1.14) if i < 13 else ((i - 18.5) * 1.62, 0, s * 7.37)
            disk(add(p, (0, 0.354, 0)), 0.152, 0.719, slate, 8)
            disk(add(p, (0, 0.719, 0)), 0.18, 0.073, gold, 8)
            step = (0, 0, 1.14) if i < 13 else (1.62, 0, 0)
            rod(add(p, (0, 0.51, 0)), add(add(p, step), (0, 0.51, 0)), 0.051, brass)
            if i % 3 == 0:
                lamp(add(p, (0, 0.917, 0)), 0.69)
    select("Belfry")
    for s in [-1, 1]:
        p = (7.24 * s, 0, -7.95)
        color = "549aff" if s < 0 else "ff6b20"
        tower(p, 1.28, 3.33, color)
        for i in [-1, 1]:
            tower(add(p, (1.45 * i, 0, 0.06)), 0.56, 1.91, color)
        c = add(p, (0, 2.21, 1.37))
        orb(c, (0.89, 0.89, 0.102), color, 24, 8)
        for a in [0.94, 0.73]:
            ring(add(c, (0, 0, 0.08)), a, a, gold, 0.05)
        if s < 0:
            for i in range(12):
                a = tau * i / 12
                box(add(c, (0.586 * cos(a), 0.586 * sin(a), 0.128)), (0.128, 0.034, 0.034), white, a)
            for a in [0.65, 2.68]:
                rod(add(c, (0, 0, 0.15)), add(c, (0.54 * cos(a), 0.54 * sin(a), 0.15)), 0.036, white)
        else:
            orb(add(c, (0, 0, 0.23)), (0.34, 0.34, 0.2), white)
    select("OwlGate")
    p = (0, 0.084, -7.72)
    for r in [2.24, 2.45, 3.41, 3.69]:
        ring(p, r, r, gold, 0.074, 0, pi, 44)
    for j in range(29):
        a = pi * j / 28
        box(add(p, (3.73 * cos(a), 3.73 * sin(a), 0)), (0.37, 0.179, 0.14), brass, a)
    for s in [-1, 1]:
        x = 3.28 * s
        disk((x, 0.79, -7.36), 0.366, 1.66, slate)
        disk((x, 1.66, -7.36), 0.45, 0.17, gold)
        p0 = (x, 2.14, -7.36)
        orb(p0, (0.306, 0.478, 0.303), "c8c3e6")
        orb(add(p0, (0, 0.39, 0.049)), (0.324, 0.302, 0.28), "eee9f4")
        for k in [-1, 1]:
            orb(add(p0, (0.137 * k, 0.426, 0.298)), (0.088, 0.103, 0.052), iron)
            orb(add(p0, (0.137 * k, 0.431, 0.342)), (0.041, 0.055, 0.038), flame)
            gem(add(p0, (0.232 * k, 0.614, 0.03)), 0.086, 0.223, "dcdcff")
            for j in range(6):
                rod(
                    add(p0, (k * 0.18, -0.138 + j * 0.049, 0.01)),
                    add(p0, (k * (0.76 + j * 0.059), 0.128 + j * 0.19, 0)),
                    [0.104, 0.008],
                    "d6d4e3",
                    7,
                )
        gem(add(p0, (0, 0.312, 0.323)), 0.058, 0.119, gold)
    select("CoachInn")
    hut((10.92, 0, 5.35), 2.88, 1.61, blue, "efa0ff")
    lamp((9.61, 1.45, 6.45), 1.74, "eb6eff")
    for j in [-1, 1]:
        wheel((7.41 + j * 0.56, 0.48, 8.55), 0.45, brass)
    box((7.4, 0.91, 8.04), (1.58, 1.14, 0.914), blue)
    window((7.41, 1.02, 8.52), 0.64, 0.51, "d685ff")
    box((7.4, 1.56, 8.04), (1.79, 0.128, 1.12), brass)
    select("Forge")
    hut((-11.15, 0, 5.04), 2.86, 1.59)
    for i in range(2):
        wheel((-9.93 - i * 1.12, 1.83, 6.31), 0.69 + i * 0.17, gold)
    box((-9.06, 0.29, 7.64), (1.7, 0.62, 1.12), slate)
    for i in range(13):
        gem(
            (-9.06 + U(-0.56, 0.54), 0.619, U(7.38, 7.93)),
            0.16,
            U(0.26, 0.69),
            pick([white, flame, "ff6b24"]),
        )
    more_city()
    export("city")


def beacon():
    new()
    select("Octagon")
    for y, r, h, c in [
        (0.054, 0.48, 0.098, iron),
        (0.115, 0.46, 0.042, brass),
        (0.193, 0.424, 0.126, "684037"),
        (0.259, 0.451, 0.049, gold),
        (0.29, 0.368, 0.022, iron),
        (0.32, 0.191, 0.073, gold),
    ]:
        disk((0, y, 0), r, h, c, 8)
    for i in range(8):
        a = i * pi / 4
        gem((0.431 * cos(a), 0.191, 0.431 * sin(a)), 0.043, 0.092, rim)
    select("Jewel", (0, 0.644, 0))
    gem((0, 0.644, 0), 0.154, 0.274, "ffac26")
    for i in range(5):
        a = i * tau / 5
        sweep([(0, 0.37, 0), (0.156 * sin(a), 0.63, 0.156 * cos(a)), (0, 0.918, 0)], 0.012, white, 4)
    export("beacon")


if __name__ == "__main__":
    import sys

    for build in (moor, ferry, mine, salt, city, beacon):
        if len(sys.argv) == 1 or build.__name__ in sys.argv[1:]:
            build()
