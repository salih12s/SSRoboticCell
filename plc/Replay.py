"""Offline replay only. Translate the assignment, IF, CASE and TON subset in V3.scl."""
from pathlib import Path
import csv,re,hashlib
from types import SimpleNamespace
root=Path(__file__).parent
raw=(root/'V3.scl').read_bytes()
s=raw.decode('ascii')
print('OFFLINE / M5 replay / V3.scl SHA256',hashlib.sha256(raw).hexdigest())
p=SimpleNamespace(**{x:0 for x in re.findall(r'^\s*(\w+) : (?:Bool|Int)',s,re.M)})
class Ton:
 def __init__(self):self.start=None
 def __call__(self,on,period):
  if not on:self.start=None
  if on and self.start is None:self.start=t
  self.Q=on and t-self.start>=period
for name in ['Watchdog','AckTimer','RunTimer']:setattr(p,name,Ton())
def expr(x):
 x=re.sub(r'#(\w+)',r'p.\1',x).replace('<>','!=')
 x=re.sub(r'(?<![<>!])=','==',x)
 return re.sub(r'\b(AND|OR|NOT|TRUE|FALSE)\b',lambda m:m[0].lower() if m[0] not in ['TRUE','FALSE'] else m[0].title(),x)
code=[]
for line in s.split('\nBEGIN\n')[1].split('END_FUNCTION_BLOCK')[0].replace('; #Pulse',';\n    #Pulse').splitlines():
 a=line.strip().rstrip(';')
 if not a or a.startswith('END_'):continue
 indent=' '*(len(line)-len(line.lstrip()))
 if a.startswith('CASE'):a='match p.StepMem:'
 elif a[0].isdigit():a='case '+a
 elif a=='ELSE':a='case _:' if len(indent)==12 else 'else:'
 elif a.endswith(' THEN'):a=('elif ' if a.startswith('ELSIF') else 'if ')+expr(a.split(' ',1)[1][:-5])+':'
 elif '.TON(' in a:
  k,v,n,u=re.fullmatch(r'#(\w+).TON\(IN := (.*), PT := T#(\d+)([sm])\)',a).groups()
  a=f'p.{k}({expr(v)},{int(n)*(60000 if u=="m" else 1000)})'
 else:
  k,v=a.split(' := ');a=expr(k)+'='+expr(v)
 code.append(indent+a)
import ast
tree=ast.parse('def scan():\n'+'\n'.join(code))
for node in ast.walk(tree):
 if isinstance(node,ast.Name):assert node.id=='p'
 if isinstance(node,ast.Attribute):assert not node.attr.startswith('_')
exec(compile(tree,'M6','exec'),{'p':p},ns:={})
t=0
def run(ms=10,beat=True,**kw):
 global t
 vars(p).update(kw)
 for _ in range(ms//10):
  t+=10
  if beat and t%500==0:p.Heartbeat=not p.Heartbeat
  ns['scan']()
run(1000,LinkValid=True,CellReady=True)
assert p.Ready
run(100,HmiStart=True);assert p.StartReq
run(500,CellReady=False,CellBusy=True);assert p.Busy
run(HmiStart=False)
rows=list(csv.DictReader((root/'M5.csv').open(encoding='utf-8-sig'),delimiter=';'))
assert len(rows)==30
for i,r in enumerate(rows,1):
 assert int(r['Parca'])==i and r['Sonuc'] in ('OK','NOK')
 run(round(float(r['Sure_s'])*100)*10)
 assert p.Busy and not p.StartReq
 setattr(p,'Count'+r['Sonuc'],getattr(p,'Count'+r['Sonuc'])+1)
 run(CellBusy=i!=30,CellDone=i==30)
 assert p.Total==i and not p.Fault
 print(i,r['Sonuc'],p.CountOK,p.CountNOK,p.StateNo)
assert p.Done and (p.CountOK,p.CountNOK)==(25,5)
print('PASS 30/30, 25 OK, 5 NOK, state 40')
def reset():
 run(1000,CellReady=True,CellDone=False,CellBusy=False,CountOK=0,CountNOK=0,HmiStart=False)
 run(600,HmiReset=True);run(100,HmiReset=False);assert p.Ready
reset()
run(3500,beat=False);assert p.FaultCode==10
run(1000);assert p.Fault and not p.StartReq
reset()
run(600,HmiStart=True);run(5100,HmiStart=False);assert p.FaultCode==30
reset()
run(CountOK=31);assert p.FaultCode==22
reset()
run(CellBusy=True);assert p.FaultCode==21
reset()
print('PASS reset, heartbeat loss, reconnect latch, missing ACK, invalid count, contradictory states')
run(CellFault=True);assert p.FaultCode==20
run(CellFault=False);reset()
run(100,HmiStart=True);run(500,CellReady=False,CellBusy=True,HmiStart=False);assert p.Busy
run(CellBusy=False);assert p.FaultCode==31
reset()
print('PASS cell fault, lost busy, reset')
