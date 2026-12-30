import sys,csv,importlib.util,re
S,res=sys.argv[1],sys.argv[2]; only=sys.argv[3] if len(sys.argv)>3 else None
src=open("/home/ryha/runs/openwhispr-local/s1/tools/cleanup_score.py").read().rsplit("\nmain()",1)[0]
g={}; exec(src,g)
rows={r["name"]:(r,s) for s in ("docs","hold") for r in g["read_set"]({"docs":"/home/ryha/runs/openwhispr-local/s1/docs/research/self-corrections.tsv","hold":S+"/holdout.tsv"}[s])}
out={}
for l in open(res,encoding="utf-8"):
  if l.startswith("#"): continue
  n,sec,notes,text=l.rstrip("\n").split("\t",3)
  why=text.split('\\nText:')[0] if '\\nText:' in text else ''; text=text.split('\\nText:')[-1].strip(); notes+=why
  v,name=n.split("@"); name=name.split("#")[0]
  r,s=rows[name]; out.setdefault(v,[]).append((s,r,float(sec),notes,text,g["passes"](r,text)))
for v,x in out.items():
  def c(s,k): a=[t[5] for t in x if t[0]==s and t[1]["kind"]==k]; return f"{sum(a)}/{len(a)}"
  sec=sorted(t[2] for t in x)
  print(f"== {v}: set {c('docs','corrected')} keep {c('docs','kept whole')} | holdout {c('hold','corrected')} keep {c('hold','kept whole')} | s avg {sum(sec)/len(sec):.2f} max {sec[-1]:.2f}")
  if only is None or v in only.split(","):
    for s,r,_,notes,text,ok in x:
      if not ok: print(f"   {r['name']}: {text} {notes}")
