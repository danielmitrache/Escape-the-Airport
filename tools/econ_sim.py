"""Monte Carlo economy model, reading live prices/rates from Config.luau.

No Robux. Optional sessions include capped offline income and real hatch timers.
Reach/run success are behavior assumptions, not measured combat results.
--prices compares candidates without editing the game.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import re
import statistics

ROOT = Path(__file__).resolve().parents[1]
RAR = ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret"]


def closing(text, start):
    depth, i = 0, start
    while i < len(text):
        if text.startswith("--", i):
            end = text.find("\n", i)
            i = len(text) if end < 0 else end + 1
            continue
        char = text[i]
        if char in "\"'":
            quote = char
            i += 1
            while i < len(text):
                if text[i] == "\\": i += 2
                elif text[i] == quote: i += 1; break
                else: i += 1
            continue
        if char == "{": depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0: return i + 1
        i += 1
    raise ValueError("Unclosed config table")


def table(text, key):
    match = re.search(r"\b" + re.escape(key) + r"\s*=\s*\{", text)
    if not match: raise ValueError(f"Missing config table {key}")
    start = match.end() - 1
    return text[start:closing(text, start)]


def entries(text):
    i = 1
    while i < len(text) - 1:
        if text.startswith("--", i):
            i = text.find("\n", i)
            if i < 0: return
        elif text[i] == "{":
            end = closing(text, i)
            yield text[i:end]
            i = end
        else: i += 1


def number(text, key, default=None):
    match = re.search(r"\b" + re.escape(key) + r"\s*=\s*([0-9]+(?:\.[0-9]+)?)", text)
    if match: return float(match.group(1))
    if default is not None: return default
    raise ValueError(f"Missing config number {key}")


def string(text, key):
    match = re.search(r"\b" + key + r'\s*=\s*("(?:\\.|[^"\\])*")', text)
    if not match: raise ValueError(f"Missing config string {key}")
    return json.loads(match.group(1))


def numbers(text):
    return [float(x) for x in re.findall(r"\d+(?:\.\d+)?", text)]


def read_config():
    source = (ROOT / "src/shared/Config.luau").read_text(encoding="utf-8")
    cfg = {"source_sha256": hashlib.sha256(source.encode()).hexdigest(), "shop": {}}
    shop, cell = table(source, "Shop"), table(source, "Cell")
    for section in [table(shop, "Products"), table(cell, "Upgrades")]:
        for entry in entries(section):
            cfg["shop"][string(entry, "Id")] = dict(prices=numbers(table(entry, "Prices")),
                unlock=number(entry, "UnlockGate", 0), per_level=number(entry, "PerLevel"))
    cfg["capacity"] = {k: int(number(cell, k)) for k in ["Pads", "Machines", "RackSpots"]}
    bags, ghosts = table(source, "Suitcases"), table(source, "Ghosts")
    cfg["depth"] = [(number(e, "MinGate"), numbers(table(e, "Weights"))) for e in entries(table(bags, "Depth"))]
    cfg["carry"] = int(number(bags, "MaxCarried"))
    cfg["bag_spacing"] = int(number(bags, "RoomsPerSuitcase"))
    cfg["types"] = {r: [(number(e, "Rate"), number(e, "Weight")) for e in entries(table(table(ghosts, "Types"), r))] for r in RAR}
    cfg["mutations"] = [(string(e, "Name"), number(e, "Weight")) for e in entries(table(ghosts, "Mutations"))]
    cfg["mutation_multiplier"] = {}
    for match in re.finditer(r'(?:\["([^\"]+)"\]|([A-Za-z]+))\s*=\s*([0-9.]+)', table(ghosts, "MutationMultiplier")):
        cfg["mutation_multiplier"][match[1] or match[2]] = float(match[3])
    for out, key in [("depth_factor","DepthFactor"),("destination_chance","RareDestinationChance"),("destination_mult","RareDestinationMultiplier")]:
        cfg[out] = number(ghosts, key)
    cfg["pity"] = {k: number(table(ghosts, "Pity"), k) for k in ["DestinationGrowth", "MutationGrowth", "MaxMultiplier"]}
    cfg["hatch"] = {r: number(table(table(source, "Hatch"), "Seconds"), r) for r in RAR}
    lucky = table(bags, "LuckyBreak")
    cfg["lucky"] = [dict(rarity=string(e,"Rarity"),chance=number(e,"Chance"),soft=number(e,"SoftAfter",0),hard=number(e,"HardAt",0),half="NewPlayerHalf = true" in e) for e in entries(table(lucky,"Tiers"))]
    cfg["new_player_bags"] = number(lucky, "NewPlayerSuitcases")
    cfg["first_epic_after"] = number(table(lucky, "FirstEpic"), "AfterSuitcases")
    cfg["terminals"] = [(int(number(e,"StartGate")),int(number(e,"UnlockGate"))) for e in entries(table(table(source,"Terminals"),"Departures"))]
    cfg["min_exit_doors"] = int(number(table(source,"Terminals"),"MinDoorsBeforeExit"))
    cfg["gate_pay"] = number(table(source,"Runs"),"MilesPerGate")
    cfg["gate_multipliers"] = [(int(number(e,"StartGate")), number(e,"RunRewardMultiplier")) for e in entries(table(table(source,"Terminals"),"Departures"))]
    cfg["faint_share"] = number(table(source,"Runs"),"FaintMilesShare")
    cfg["sell_ghost"] = number(table(source,"Sell"),"GhostSecondsOfProduction")
    cfg["sell_bag"] = number(table(source,"Sell"),"SuitcaseSecondsOfProduction")
    cfg["tutorial_rarity"] = string(table(source,"Tutorial"),"SuitcaseRarity")
    cfg["offline_cap_hours"] = number(table(source,"Data"),"OfflineProductionHours")
    return cfg


class Player:
    def __init__(self, cfg, seed, gate_seconds, extraction, reach_scale, session_hours=0, offline_hours=0):
        self.c, self.rng = cfg, random.Random(seed)
        self.gate_seconds, self.extraction, self.reach_scale = gate_seconds, extraction, reach_scale
        self.lv = {key: 0 for key in cfg["shop"]}
        self.t, self.miles, self.runs, self.best, self.extracted = 0., 0., 0, 0, 0
        self.active_time, self.session_elapsed = 0., 0.
        self.session_hours, self.offline_hours = session_hours, offline_hours
        self.offline_time, self.offline_income, self.sessions = 0., 0., 1
        self.pads, self.rack, self.machines = [], [], []
        self.taken = 0
        self.drought = {"Epic": 0, "Legendary": 0}
        self.mutation_drought = {n: 0 for n,_ in cfg["mutations"] if n != "None"}
        self.dest_drought = 0
        self.events, self.active_events, self.log = {}, {}, []
        self.avg = {r: sum(a*w for a,w in ts)/sum(w for _,w in ts) for r,ts in cfg["types"].items()}

    def mark(self, key):
        self.events.setdefault(key,self.t)
        self.active_events.setdefault(key,self.active_time)
    def income(self): return sum(self.pads)
    def capacity(self, key, base): return self.c["capacity"][base] + self.lv[key]*self.c["shop"][key]["per_level"]

    def ghost(self, rarity, gate):
        c, rng = self.c, self.rng
        depth, p = 1 + gate/c["depth_factor"], c["pity"]
        weights = [w if n=="None" else w*depth*min(p["MaxMultiplier"],1+p["MutationGrowth"]*self.mutation_drought[n]) for n,w in c["mutations"]]
        mutation = rng.choices([n for n,_ in c["mutations"]],weights)[0]
        rare = rng.random() < c["destination_chance"]*depth*min(p["MaxMultiplier"],1+p["DestinationGrowth"]*self.dest_drought)
        rate = rng.choices([a for a,_ in c["types"][rarity]],[w for _,w in c["types"][rarity]])[0]
        self.dest_drought = 0 if rare else self.dest_drought+1
        for name in self.mutation_drought: self.mutation_drought[name] = 0 if name==mutation else self.mutation_drought[name]+1
        return rate*c["mutation_multiplier"][mutation]*(c["destination_mult"] if rare else 1)

    def place(self, rarity, gate):
        self.pads.append(self.ghost(rarity,gate))
        self.pads.sort(reverse=True)
        while len(self.pads) > self.capacity("GhostSpace","Pads"):
            self.miles += self.pads.pop()*self.c["sell_ghost"]
        if RAR.index(rarity)>=3: self.mark("first_epic_active")
        if RAR.index(rarity)>=4: self.mark("first_legendary_active")

    def advance(self, seconds):
        self.miles += self.income()*seconds
        self.t += seconds
        self.active_time += seconds
        self.session_elapsed += seconds

    def take_break(self):
        """Claim once on return, based on ghosts active at logout; no backdated hatch income."""
        away = self.offline_hours*3600
        paid_seconds = min(away,self.c["offline_cap_hours"]*3600)
        earned = self.income()*paid_seconds
        self.miles += earned
        self.offline_income += earned
        self.offline_time += away
        self.t += away
        self.session_elapsed = 0
        self.sessions += 1
        # Hatches finish while away, but their ghosts start producing only now.
        self.release()
        self.shopping()

    def release(self):
        for machine in list(self.machines):
            if machine[0]<=self.t:
                self.machines.remove(machine)
                self.place(machine[1],machine[2])
        self.fill()

    def fill(self):
        while self.rack and len(self.machines)<self.capacity("Incubators","Machines"):
            self.rack.sort(key=lambda x:RAR.index(x[0]),reverse=True)
            rarity,gate=self.rack.pop(0)
            self.machines.append((self.t+self.c["hatch"][rarity],rarity,gate))

    def rarity(self, gate, first):
        c=self.c
        row=[w for g,w in c["depth"] if gate>=g][-1]
        rolled=self.rng.choices(RAR,row)[0]
        if first and self.taken>=c["first_epic_after"] and self.drought["Epic"]>=self.taken and RAR.index(rolled)<3: return "Epic"
        for tier in c["lucky"]:
            chance,soft,hard=tier["chance"],tier["soft"],tier["hard"]
            if hard:
                if tier["half"] and self.taken<c["new_player_bags"]: soft,hard=soft//2,hard//2
                drought=self.drought[tier["rarity"]]+1
                if drought>=hard: chance=1
                elif drought>soft: chance+=(1-chance)*((drought-soft)/(hard-soft))**3
            if self.rng.random()<chance: return max(rolled,tier["rarity"],key=RAR.index)
        return rolled

    def reach(self):
        # Explicit behavioral estimate. Core coefficients are the old model's,
        # adjusted for 5% Malaise. New counters improve modeled survival only.
        core=10+2.5*(self.c["shop"]["Battery"]["per_level"]/.2)*self.lv["Battery"]+(2.5*self.c["shop"]["Malaise"]["per_level"]/.06)*self.lv["Malaise"]
        counters=2*self.lv["Delay"]+1.5*self.lv["Respirator"]+2.5*self.lv["Sensor"]
        skill=min(15,self.runs*.25)
        return max(5,int((core+counters+skill)*self.reach_scale))

    def run(self):
        reach=self.reach()
        starts=[s for s,u in self.c["terminals"] if u<=self.extracted and s+self.c["min_exit_doors"]<=reach]
        start=max(starts or [1])
        seen=[(self.rarity(gate,i==0),gate) for i,gate in enumerate(range(start+1,reach+1,self.c["bag_spacing"]))]
        seen.sort(key=lambda x:RAR.index(x[0]),reverse=True)
        carry=seen[:self.c["carry"]]
        gates=reach-start+1
        first_paid=1 if start==1 else start+1
        gate_reward=0
        for i,(first,multiplier) in enumerate(self.c["gate_multipliers"]):
            last=self.c["gate_multipliers"][i+1][0]-1 if i+1<len(self.c["gate_multipliers"]) else reach
            gate_reward+=max(0,min(reach,last)-max(first_paid,first)+1)*self.c["gate_pay"]*multiplier
        self.advance(gates*self.gate_seconds+45)
        self.runs+=1
        self.best=max(self.best,reach)
        for gate in (10,25,50):
            if self.best>=gate: self.mark(f"gate_{gate}")
        self.release()
        if self.rng.random()<self.extraction:
            self.extracted=max(self.extracted,reach)
            self.miles+=math.floor(gate_reward)
            for rarity,gate in carry:
                self.taken+=1
                for name in self.drought: self.drought[name]=0 if RAR.index(rarity)>=RAR.index(name) else self.drought[name]+1
                if RAR.index(rarity)>=3: self.mark("first_epic_home")
                worst=min(self.pads) if len(self.pads)>=self.capacity("GhostSpace","Pads") else 0
                if self.avg[rarity]*4<worst or len(self.rack)>=self.capacity("RackSpace","RackSpots"):
                    self.miles+=math.floor(self.avg[rarity]*self.c["sell_bag"])
                else: self.rack.append((rarity,gate))
            self.fill()
        else: self.miles+=math.floor(gate_reward*self.c["faint_share"])
        self.advance(30)
        self.release()
        self.shopping()

    def shopping(self):
        while True:
            options=[(v["prices"][self.lv[k]],k) for k,v in self.c["shop"].items() if self.lv[k]<len(v["prices"]) and self.best>=v["unlock"]]
            if not options: break
            price,key=min(options)
            if price>self.miles: break
            income=self.income()
            self.miles-=price
            self.lv[key]+=1
            self.log.append(dict(minutes=self.t/60,active_minutes=self.active_time/60,item=key,level=self.lv[key],price=price,income=income,production_minutes=price/max(1,income)/60))
            self.mark("first_upgrade")
            if key in ("GhostSpace","Incubators","RackSpace"): self.mark("first_expansion")
            if self.lv[key]==1: self.mark("first_"+key)
            if self.lv[key]==len(self.c["shop"][key]["prices"]): self.mark("max_"+key)
            if all(self.lv[k]==len(self.c["shop"][k]["prices"]) for k in ("GhostSpace","Incubators","RackSpace")): self.mark("all_expansions")
            if all(self.lv[k]==len(v["prices"]) for k,v in self.c["shop"].items()): self.mark("everything_bought")


def simulate(cfg, seed, hours=48, gate_seconds=30, extraction=.85, reach_scale=1, session_hours=0, offline_hours=0):
    player=Player(cfg,seed,gate_seconds,extraction,reach_scale,session_hours,offline_hours)
    player.place(cfg["tutorial_rarity"],1)
    while player.active_time<hours*3600 and "everything_bought" not in player.events:
        player.run()
        if session_hours and player.session_elapsed>=session_hours*3600 and player.active_time<hours*3600 and "everything_bought" not in player.events:
            player.take_break()
    return player


def quantiles(values):
    values=sorted(values)
    def percentile(p):
        pos=(len(values)-1)*p
        lo,hi=math.floor(pos),math.ceil(pos)
        return values[lo]+(values[hi]-values[lo])*(pos-lo)
    return dict(median=statistics.median(values),p10=percentile(.1),p90=percentile(.9))


def report(cfg,args):
    players=[simulate(cfg,seed,args.hours,args.gate_seconds,args.extraction,args.reach_scale,args.session_hours,args.offline_hours) for seed in range(args.players)]
    stats={}
    active_stats={}
    for key in sorted({key for p in players for key in p.events}):
        vals=[p.events[key]/60 for p in players if key in p.events]
        stats[key]={**quantiles(vals),"reached":len(vals),"total":len(players)}
        active_stats[key]={**quantiles([p.active_events[key]/60 for p in players if key in p.active_events]),"reached":len(vals),"total":len(players)}
    stats["upgrades_30min"]=quantiles([sum(e["active_minutes"]<=30 for e in p.log) for p in players])
    active_stats["upgrades_30min"]=stats["upgrades_30min"]
    purchases={}
    for key,product in cfg["shop"].items():
        purchases[key]={}
        for level in range(1,len(product["prices"])+1):
            bought=[e for p in players for e in p.log if e["item"]==key and e["level"]==level]
            if bought:
                purchases[key][level]=dict(time_minutes=quantiles([e["minutes"] for e in bought]),
                    production_minutes=quantiles([e["production_minutes"] for e in bought]),players=len(bought))
    result=dict(inputs=cfg,assumptions=dict(players=args.players,active_hours_limit=args.hours,gate_seconds=args.gate_seconds,extraction=args.extraction,reach_scale=args.reach_scale,offline=args.offline_hours>0,session_hours=args.session_hours,offline_hours=args.offline_hours,robux=False,strategy="cheapest affordable unlocked; keep best ghosts; claim capped offline cash and release ready hatches at login",
        reach="(10 + 2.5*Battery + (2.5*0.05/0.06)*Malaise + 2*Delay + 1.5*Respirator + 2.5*Sensor + min(15,0.25*runs))*reach_scale",
        unmodeled="multiplayer, wings, carousel, trading, manual interaction delay, actual entity combat"),metrics=stats,metrics_active=active_stats,offline_income=quantiles([p.offline_income for p in players]),sessions=quantiles([p.sessions for p in players]),purchases=purchases,example=players[1 if len(players)>1 else 0].log)
    keys=["first_upgrade","upgrades_30min","first_epic_active","first_expansion","all_expansions","gate_10","gate_25","gate_50","max_Battery","max_Malaise","max_Delay","max_Respirator","max_Sensor","everything_bought"]
    for key in keys:
        m=stats.get(key)
        if m: print(f'{key:24} {m["median"]:9.1f} wall min  active {active_stats[key]["median"]:9.1f} min'+(f'  reached {m["reached"]}/{m["total"]}' if "reached" in m else ""))
        else: print(f'{key:24} NOT REACHED within {args.hours}h')
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--players",type=int,default=60)
    parser.add_argument("--hours",type=float,default=48)
    parser.add_argument("--gate-seconds",type=float,default=30)
    parser.add_argument("--extraction",type=float,default=.85)
    parser.add_argument("--reach-scale",type=float,default=1)
    parser.add_argument("--session-hours",type=float,default=0,help="0 = continuous; otherwise end sessions after a run at this active-time threshold")
    parser.add_argument("--offline-hours",type=float,default=0,help="time between sessions; cash is capped by Config.Data.OfflineProductionHours")
    parser.add_argument("--prices",type=Path)
    parser.add_argument("--out",type=Path)
    args=parser.parse_args()
    if args.players<1 or args.hours<=0 or args.gate_seconds<=0 or not 0<args.extraction<=1 or args.reach_scale<=0: parser.error("positive players/hours/pace/reach; extraction in (0,1]")
    if args.session_hours<0 or args.offline_hours<0 or bool(args.session_hours)!=bool(args.offline_hours): parser.error("set both session-hours and offline-hours to positive values, or leave both at 0")
    cfg=read_config()
    if args.prices:
        for key,prices in json.loads(args.prices.read_text()).items():
            if len(prices)!=len(cfg["shop"][key]["prices"]) or any(p<=0 for p in prices) or any(b<=a for a,b in zip(prices,prices[1:])): raise ValueError(f"Invalid price curve for {key}")
            cfg["shop"][key]["prices"]=prices
    result=report(cfg,args)
    if args.out:
        args.out.parent.mkdir(parents=True,exist_ok=True)
        args.out.write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")


if __name__=="__main__": main()
