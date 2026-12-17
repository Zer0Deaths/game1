"""Shared structure for a tower's gear set.

A tower script makes Parts and declares KITS: for each kind of equipment,
its slots and the options for each slot. Every option is a list of part
names that go together (a blade and its glowing inlay, a shield body and its
rim). The catalogue is every combination of options x every rarity, so two
blades, two guards and two pommels are already 8 swords, 40 with rarities.

All parts of one item share the item frame, so the game assembles an item by
placing every part's MeshPart at the same CFrame (plus each part's centre
offset from the manifest).
"""

import itertools
import math

from gear import Part, cf, deg


class Tower:
    def __init__(self, key, title):
        self.key = key
        self.title = title
        self.parts = {}
        self.kits = {}

    def part(self, name, role):
        if name in self.parts:
            raise ValueError(f"{self.key}: part {name} defined twice")
        p = Part(f"{self.key}_{name}", role)
        self.parts[name] = p
        return p

    def kit(self, kind, slots, flair=None, frame="item", names=None):
        """slots: {slot: {option_key: [part names]}}; flair: CFrame matrix for
        the legendary/mythic flair in the item frame (None = no flair).
        names: optional {option_key: display word} used to name variants."""
        for slot, options in slots.items():
            for key, plist in options.items():
                for p in plist:
                    if p not in self.parts:
                        raise ValueError(f"{self.key}/{kind}: slot {slot} option {key} uses unknown part {p}")
        self.kits[kind] = {"slots": slots, "flair": flair, "frame": frame, "names": names or {}, "sets": {}}

    def full_set(self, kind, vid, slots, name):
        """A second, complete look for a kit (armour set B): its own part for
        every slot. It is one variant with its own id, never mixed with the
        kit's other options, so set A keeps its id ("base")."""
        kit = self.kits[kind]
        if set(slots) != set(kit["slots"]):
            raise ValueError(f"{self.key}/{kind}/{vid}: a full set needs exactly the slots {list(kit['slots'])}")
        for slot, plist in slots.items():
            for p in plist:
                if p not in self.parts:
                    raise ValueError(f"{self.key}/{kind}/{vid}: slot {slot} uses unknown part {p}")
        kit["sets"][vid] = {"slots": slots, "name": name}

    def variants(self, kind):
        """Every combination of a kit's options: [(variant_id, [part names])]."""
        kit = self.kits[kind]
        slot_names = list(kit["slots"])
        choices = [list(kit["slots"][s].items()) for s in slot_names]
        out = []
        for combo in itertools.product(*choices):
            vid = "-".join(k for s, (k, _) in zip(slot_names, combo) if len(kit["slots"][s]) > 1) or "base"
            parts = [p for _, plist in combo for p in plist]
            out.append((vid, parts))
        for vid, st in kit["sets"].items():
            out.append((vid, [p for plist in st["slots"].values() for p in plist]))
        return out

    # -- flair: the same two meshes ride on every legendary/mythic item -------

    def make_flair(self, shard):
        """Legendary: a broken glyph ring. Mythic: the ring plus five orbiting
        tower-themed shards. Both sit around the Y axis at the origin, radius
        about 0.7 studs; each kit's flair CFrame places and scales them."""
        ring = self.part("flair_ring", "glow")
        for i in range(6):
            ring.torus(0.7, 0.035, cf(ry=deg(i * 60)), segments=6, sides=6, arc=48)
            ring.box((0.08, 0.08, 0.08), cf(0.7 * math.cos(deg(i * 60 + 54)), 0, -0.7 * math.sin(deg(i * 60 + 54)),
                                             ry=deg(i * 60), rx=deg(45)), bevel=0.0)
        orbit = self.part("flair_orbit", "glow")
        for i in range(5):
            a = deg(i * 72 + 18)
            shard(orbit, cf(0.95 * math.cos(a), 0.12 * math.sin(3 * a), -0.95 * math.sin(a), ry=a))
        return ring, orbit
