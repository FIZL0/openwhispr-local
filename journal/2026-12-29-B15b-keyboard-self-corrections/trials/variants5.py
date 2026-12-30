import json, sys
S=sys.argv[1]
exec(open(S+"/variants4.py").read().rsplit("json.dump",1)[0])
def add(a,b): return [a,b]
new=[
 ["The shop opens at ten, at ten fifteen.","The shop opens at 10:15."],
 ["I went with Tom, with Lisa to the fair.","I went with Lisa to the fair."],
 ["Get me from the pier at 1 p.m. Actually let's do the tower at 2 p.m.","Get me from the tower at 2 p.m."],
 ["Turn left at the church, then right at the bridge at the end.","Turn left at the church, then right at the bridge at the end."],
]
ex4=[e for e in ex3 if "called Tom" not in e[0]]
ex4=ex4[:-1]+new+ex4[-1:]
# a smaller one: the shapes once each
drop=("Leave the ladder","I actually sold","Put the red chair","No, the red car")
ex5=[e for e in ex4 if not e[0].startswith(drop)]
V={
 "M":{"system":nolist,"turns":ex4,"template":T},
 "N":{"system":nolist,"turns":ex4},
 "O":{"system":short,"turns":ex4,"template":T},
 "P":{"system":nolist,"turns":ex5,"template":T},
}
print(len(ex4),len(ex5),file=sys.stderr)
json.dump(V,open(S+"/spike.json","w"))
