"""Holding Pattern economy v3 simulation (see vault: games/test/economie.md): one typical player, no Robux, continuous play.

Model (assumptions, not measured):
- Reach (deepest gate a run gets to) = 10 + 2.5*battery + 2.5*malaise + 1.5*speed + skill (skill +0.25/run, max 15).
- A run starts at the deepest unlocked terminal (unlocked by extracting at its UnlockGate) and goes to reach.
- One suitcase every 2 rooms; the player carries 3 out (keeps the best 3 seen). 85% extract, 15% faint
  (suitcases lost, half the gate pay).
- 25 s a gate (minus 2.5% per speed level), 45 s overhead, 30 s in the hangar between runs.
- Suitcases go to the rack (sold if full, or if worse than every ghost on full pads), incubators hatch
  the best first, pads keep the best ghosts (displaced ghosts are sold for an hour of production).
- Buys the cheapest affordable shop level after every run.
"""
import random, sys, statistics

RAR = ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret"]
TYPES = {  # (rate, weight)
    "Common": [(1, 30), (2, 25), (3, 20), (5, 15), (8, 10)],
    "Uncommon": [(12, 30), (18, 25), (25, 20), (40, 15), (60, 10)],
    "Rare": [(100, 30), (150, 25), (220, 20), (330, 15), (500, 10)],
    "Epic": [(1000, 35), (1800, 28), (3000, 22), (5000, 15)],
    "Legendary": [(10000, 35), (18000, 28), (30000, 22), (50000, 15)],
    "Mythic": [(150000, 45), (280000, 35), (500000, 20)],
    "Secret": [(1500000, 45), (2800000, 35), (5000000, 20)],
}
AVG = {r: sum(a * w for a, w in t) / sum(w for _, w in t) for r, t in TYPES.items()}
DEPTH = [(1, [70, 25, 5, 0, 0, 0, 0]), (11, [45, 33, 17, 5, 0, 0, 0]), (26, [25, 32, 27, 13, 3, 0, 0]),
         (51, [12, 25, 32, 21, 8, 1.9, 0.1]), (81, [5, 18, 32, 27, 13, 4.5, 0.5]),
         (120, [2, 10, 28, 32, 19, 7.5, 1.5]), (160, [0, 5, 20, 35, 25, 11, 4])]
MUT = [("None", 85, 1), ("Soaked", 9, 2), ("Delayed", 5, 5), ("Cancelled", 0.9, 15), ("RedEye", 0.1, 50)]
DEPTH_FACTOR, DEST_CHANCE, DEST_MULT = 25, 0.03, 3
HATCH = {"Common": 60, "Uncommon": 180, "Rare": 420, "Epic": 900, "Legendary": 2700, "Mythic": 7200, "Secret": 14400}
LUCKY = [("Secret", 0.0001, None, None), ("Mythic", 0.0005, None, None), ("Legendary", 0.003, 40, 90), ("Epic", 0.015, 12, 30)]
TERMINALS = [(1, 0), (11, 20), (26, 35), (51, 60), (81, 90)]  # (start gate, unlock gate)


def geo(first, ratio, n):
    return [round(first * ratio ** i, -int(max(0, len(str(int(first * ratio ** i))) - 2))) for i in range(n)]


def make_shop(p):
    return {
        "Battery": geo(p["b1"], p["rb"], 10),
        "Malaise": geo(p["b1"], p["rb"], 10),
        "Speed": geo(p["b1"] * 1.5, p["rb"], 10),
        "Luck": geo(p["l1"], p["rl"], 5),
        "GhostSpace": p["ghost"],
        "Incubators": p["inc"],
        "RackSpace": p["rack"],
    }


class Player:
    def __init__(self, rng, p):
        self.rng, self.p = rng, p
        self.shop = make_shop(p)
        self.lv = {k: 0 for k in self.shop}
        self.t = 0.0
        self.miles = 0.0
        self.pads = []  # ghost rates
        self.rack = []  # rarities
        self.machines = []  # (done_time, rarity, gate)
        self.runs = 0
        self.unlocked = 1
        self.drought = {"Epic": 0, "Legendary": 0}
        self.taken = 0
        self.events = {}
        self.bought = 0
        self.log_upgrades = []

    # --- rolls
    def rarity(self, gate):
        newp = self.taken < 12
        for name, chance, soft, hard in LUCKY:
            c = chance
            if soft is not None:
                d = self.drought[name]
                if name == "Epic" and newp:
                    soft, hard = soft / 2, hard / 2
                if d >= hard:
                    c = 1
                elif d > soft:
                    c = chance + (1 - chance) * ((d - soft) / (hard - soft)) ** 3
            if self.rng.random() < c:
                return name
        row = [w for g, w in DEPTH if gate >= g][-1]
        luck = 1 + 0.2 * self.lv["Luck"]
        weights = [w * (luck if i >= 2 else 1) for i, w in enumerate(row)]
        return self.rng.choices(RAR, weights)[0]

    def ghost(self, rarity, gate):
        rate = self.rng.choices([a for a, _ in TYPES[rarity]], [w for _, w in TYPES[rarity]])[0]
        bonus = 1 + gate / DEPTH_FACTOR
        mw = [w if n == "None" else w * bonus for n, w, _ in MUT]
        rate *= self.rng.choices([m for _, _, m in MUT], mw)[0]
        if self.rng.random() < DEST_CHANCE * bonus:
            rate *= DEST_MULT
        return rate

    # --- capacity
    def npads(self): return 8 + 2 * self.lv["GhostSpace"]
    def nmach(self): return 3 + self.lv["Incubators"]
    def nrack(self): return 6 + 2 * self.lv["RackSpace"]
    def income(self): return sum(self.pads)

    def mark(self, key):
        self.events.setdefault(key, self.t)

    def place(self, rate):
        self.pads.append(rate)
        self.pads.sort(reverse=True)
        while len(self.pads) > self.npads():
            self.miles += self.pads.pop() * 3600
        if rate >= 1000: self.mark("first Epic+ ghost")
        if rate >= 10000: self.mark("first Legendary+ ghost")

    def advance(self, seconds):
        # production and hatching, in 10 s steps
        end = self.t + seconds
        while self.t < end:
            dt = min(10, end - self.t)
            self.miles += self.income() * dt
            self.t += dt
            for m in list(self.machines):
                if m[0] <= self.t:
                    self.machines.remove(m)
                    self.place(self.ghost(m[1], m[2]))
            self.fill_machines()

    def fill_machines(self):
        while self.rack and len(self.machines) < self.nmach():
            self.rack.sort(key=lambda s: RAR.index(s[0]), reverse=True)
            r, g = self.rack.pop(0)
            self.machines.append((self.t + HATCH[r], r, g))

    def deliver(self, suitcases):
        for r, g in suitcases:
            worst = min(self.pads) if len(self.pads) >= self.npads() else 0
            if AVG[r] * 4 < worst or len(self.rack) >= self.nrack():
                self.miles += AVG[r] * 1200
            else:
                self.rack.append((r, g))
        self.fill_machines()

    def reach(self):
        skill = min(15, self.runs * 0.25)
        return int(10 + 2.5 * self.lv["Battery"] + 2.5 * self.lv["Malaise"] + 1.5 * self.lv["Speed"] + skill)

    def run(self):
        reach = self.reach()
        start = max(s for s, u in TERMINALS if u <= self.unlocked or u == 0)
        start = min(start, max(1, reach - 8))
        seen = []
        for room in range(2, reach - start + 2, 2):
            r = self.rarity(start + room - 1)
            # FirstEpic (Config.Suitcases.LuckyBreak): home suitcases but never an Epic, the first one is.
            if not seen and self.taken >= 1 and self.drought["Epic"] >= self.taken and RAR.index(r) < 3:
                r = "Epic"
            seen.append((r, start + room - 1))
        seen.sort(key=lambda s: RAR.index(s[0]), reverse=True)
        carry = seen[:3]
        gates = reach - start + 1
        duration = gates * 25 * (1 - 0.025 * self.lv["Speed"]) + 45
        self.advance(duration)
        self.runs += 1
        if self.rng.random() < 0.85:
            self.miles += gates * self.p["gate_pay"]
            self.unlocked = max(self.unlocked, reach)
            for r, _ in carry:
                self.taken += 1
                if r == "Epic" and "first Epic suitcase home" not in self.events:
                    self.mark("first Epic suitcase home")
                    self.events["run of first Epic home"] = self.runs
                for name in self.drought:
                    if RAR.index(r) >= RAR.index(name): self.drought[name] = 0
                    else: self.drought[name] += 1
            self.deliver(carry)
        else:
            self.miles += gates * self.p["gate_pay"] * 0.5
        self.advance(30)
        self.shopping()

    def shopping(self):
        while True:
            options = [(prices[self.lv[k]], k) for k, prices in self.shop.items() if self.lv[k] < len(prices)]
            if not options: self.mark("everything bought"); return
            price, key = min(options)
            if price > self.miles: return
            self.miles -= price
            self.lv[key] += 1
            self.bought += 1
            self.log_upgrades.append((self.t, key, self.lv[key], price, self.income()))
            if self.bought == 1: self.mark("first upgrade")
            if key in ("GhostSpace", "Incubators", "RackSpace"):
                self.mark("first expansion")
                if all(self.lv[k] == len(self.shop[k]) for k in ("GhostSpace", "Incubators", "RackSpace")):
                    self.mark("all expansions")
            if self.t <= 1800: self.events["upgrades in 30 min"] = self.bought


def simulate(p, seed, hours=40):
    rng = random.Random(seed)
    pl = Player(rng, p)
    pl.place(pl.ghost("Uncommon", 1))  # the tutorial's Uncommon
    pl.advance(10)
    while pl.t < hours * 3600 and "everything bought" not in pl.events:
        pl.run()
    pl.events.setdefault("upgrades in 30 min", 0)
    return pl


PARAMS = dict(b1=3000, rb=6.5, l1=100000, rl=18, ghost=[3000000, 1500000000], inc=[20000000, 8000000000], rack=[500000, 200000000], gate_pay=40)

if __name__ == "__main__":
    for arg in sys.argv[1:]:
        k, v = arg.split("=")
        PARAMS[k] = eval(v)
    shop = make_shop(PARAMS)
    for k, v in shop.items(): print(f"{k:11s}", v)
    keys = ["first upgrade", "upgrades in 30 min", "run of first Epic home", "first Epic suitcase home", "first Epic+ ghost", "first expansion", "first Legendary+ ghost", "all expansions", "everything bought"]
    results = {k: [] for k in keys}
    incomes = {m: [] for m in (10, 30, 60, 180, 600, 1200, 2400)}
    for seed in range(60):
        pl = simulate(PARAMS, seed)
        for k in keys:
            v = pl.events.get(k)
            results[k].append(v if k in ("upgrades in 30 min", "run of first Epic home") else (v / 60 if v is not None else None))
        # income at minute marks, from the upgrade log is not enough: rerun quickly with sampling
    for k in keys:
        vals = [v for v in results[k] if v is not None]
        missing = len(results[k]) - len(vals)
        if vals:
            q = statistics.quantiles(vals, n=10) if len(vals) > 2 else [vals[0]] * 9
            unit = "" if k in ("upgrades in 30 min", "run of first Epic home") else " min"
            print(f"{k:24s} median {statistics.median(vals):8.1f}{unit}   p10 {q[0]:8.1f}   p90 {q[-1]:8.1f}   never: {missing}")
        else:
            print(f"{k:24s} never (all {missing})")
    pl = simulate(PARAMS, 1)
    print("\nOne player (seed 1): minute, upgrade, level, price, income/s at the time")
    for t, k, lv, price, inc in pl.log_upgrades[:60]:
        print(f"{t/60:7.1f}  {k:11s} {lv:2d}  {price:>14,.0f}  {inc:>14,.0f}/s")
