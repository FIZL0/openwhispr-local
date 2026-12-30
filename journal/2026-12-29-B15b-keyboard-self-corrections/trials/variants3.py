import json, sys
S=sys.argv[1]
exec(open(S+"/variants2.py").read().rsplit("json.dump",1)[0])
sys.argv=["",S]
what=["nothing","nothing","\"Karen's at 4 PM\" by \"the garage at 5 PM\"","nothing","\"pasta\" by \"soup\"","nothing","\"Monday\" by \"Thursday\"","nothing","\"Ben ... Sunday at one\" by \"Nora ... Saturday at two\"","nothing","\"Tom\" by \"Lisa\"","nothing","\"the red chair\" by \"the green chair\"","nothing","\"Montag\" by \"Freitag\"","\"the pool at six\" by \"the park at seven\"","nothing","\"Order the lamp from the shop in town\" by \"buy two candles at the market\""]
assert len(what)==len(ex2)
more=[
 ["Mia has a piano lesson at 5 PM. Let's do dinner at 7 PM.","Mia has a piano lesson at 5 PM. Let's do dinner at 7 PM."],
 ["I actually sold the boat in May.","I actually sold the boat in May."],
 ["We drive to the lake on Friday. We drive to the farm on Monday.","We drive to the lake on Friday. We drive to the farm on Monday."],
 ["Take six plates, sorry, eight plates and the big bowl.","Take eight plates and the big bowl."],
 ["Meet Omar at the museum at 10 AM. Let's do the zoo at 11 AM.","Meet Omar at the zoo at 11 AM."]]
mw=["nothing","nothing","nothing","\"six plates\" by \"eight plates\"","\"the museum at 10 AM\" by \"the zoo at 11 AM\""]
ex3=ex2+more; w3=what+mw
csys=short.replace("Reply with the same text, cleaned, and nothing else.","Reply with two lines: \"Replaced:\" and what the speaker took back and replaced, or \"nothing\"; then \"Text:\" and the same text, cleaned.")
cot=[[a,f"Replaced: {w}\nText: {b}"] for (a,b),w in zip(ex3,w3)]
V={
 "G":{"system":short,"turns":ex3,"template":T},
 "E":{"system":csys,"turns":cot,"template":T},
 "F":{"system":csys,"turns":cot[:18],"template":T},
}
json.dump(V,open(S+"/spike.json","w"))
