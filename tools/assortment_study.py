"""Optional design experiment only. It has no connection to the live Godot spawner.
Usage: python tools/assortment_study.py
Each goods tuple holds (package family, tactile signature, hidden rack sound).
"""
import itertools
import random


def trial(seed, correct):
    rng = random.Random(seed)
    look, touch, signal = correct

    def near_misses(field, count):
        different = [i for i in range(count) if i != correct[field]]
        return rng.sample(different, 2)

    # Reserve the target and two convincing near misses per pair.
    base = [correct]
    base += [(look, touch, v) for v in near_misses(2, 6)]
    base += [(look, v, signal) for v in near_misses(1, 8)]
    base += [(v, touch, signal) for v in near_misses(0, 6)]
    channels = []
    for j, count in enumerate((6, 8, 6)):
        values = list(range(count)) * (72 // count)
        for spec in base:
            values.remove(spec[j])
        hits = values.count(correct[j])
        other = [x for x in values if x != correct[j]]
        rng.shuffle(other)
        channels.append((hits, other))

    # Disjoint slots prevent other pairs from matching. Non-candidate items
    # can repeat, like real packs of milk on a shelf.
    slots = list(range(72 - len(base)))
    rng.shuffle(slots)
    rows = [[] for _ in slots]
    for j, (n, other) in enumerate(channels):
        matches = set(slots[:n])
        slots = slots[n:]
        for i, row in enumerate(rows):
            row.append(correct[j] if i in matches else other.pop())
    products = base + list(map(tuple, rows))
    rng.shuffle(products)
    signals = list(range(6))
    rng.shuffle(signals)
    racks = [[p for p in products if p[2] == s] for s in signals]

    assert len(products) == 72 and products.count(correct) == 1
    assert all(len(rack) == 12 for rack in racks)
    for j, n in enumerate((6, 8, 6)):
        assert all(sum(p[j] == k for p in products) == 72 // n for k in range(n))
    for a, b in itertools.combinations(range(3), 2):
        assert sum(p[a] == correct[a] and p[b] == correct[b] for p in products) == 3
    return racks


if __name__ == '__main__':
    orders = list(itertools.product(range(6), range(8), range(6)))
    for seed in range(1200):
        trial(seed, orders[seed % len(orders)])
    print("PASS 1200 layouts / 288 orders / singles 12,9,12 / pairs 3 / all 1")
