"""Check the supplied Winter OTBM and server item coverage without a game database."""
import re
import struct
from hashlib import sha256
from pathlib import Path


def fields(data):
    # The Appearance envelope and its flags use varints and length-delimited fields.
    it = iter(data)

    def number(first):
        value = first & 127
        for shift in range(7, 71, 7):
            if first < 128:
                return value
            first = next(it)
            value |= (first & 127) << shift
        raise ValueError("Invalid varint")

    for first in it:
        key, wire = divmod(number(first), 8)
        if wire == 0:
            yield key, number(next(it))
        elif wire == 2:
            yield key, bytes(next(it) for _ in range(number(next(it))))
        else:
            raise ValueError(f"Unexpected protobuf wire type {wire}")


def catalog():
    objects = {}
    for kind, body in fields(Path("data/items/appearances.dat").read_bytes()):
        if kind != 1:
            continue
        obj = dict(fields(body))
        if 3 in obj:
            assert obj[1] not in objects, obj[1]
            objects[obj[1]] = dict(fields(obj[3]))
    return objects


data = Path("data-global/world/15.40/winter.otbm").read_bytes()
assert sha256(data).hexdigest() == "611261302792a3b274662374d7e539717ae079741f03621b78dc6a845a2016b7"
objects = catalog()
tiles, items = set(), set()
for match in re.finditer(rb"\xfe((?:[^\xfd-\xff]|\xfd.)*)", data[4:], re.S):
    node = re.sub(rb"\xfd(.)", rb"\1", match[1], flags=re.S)
    if node[0] == 4:
        x, y, z = struct.unpack_from("<HHB", node, 1)
    elif node[0] == 5:
        pos = x + node[1], y + node[2], z
        assert pos not in tiles and z < 16, pos
        tiles.add(pos)
        attrs = node[3:]
        if attrs[:1] == b"\x03":
            attrs = attrs[5:]
        if attrs:
            assert attrs[0] == 9 and len(attrs) == 3
            ground = int.from_bytes(attrs[1:], "little")
            assert 1 in objects[ground], (pos, ground)
            items.add(ground)
    elif node[0] == 6:
        items.add(struct.unpack_from("<H", node, 1)[0])
    else:
        assert node[0] in (0, 2, 12, 15), node[0]
assert len(tiles) == 88139 and len(items) == 2618
assert not items.difference(objects), sorted(items.difference(objects))
print(f"OK: {len(tiles)} distinct tiles, {len(items)} registered item IDs, original OTBM checksum")
