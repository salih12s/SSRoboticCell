from pathlib import Path
import csv,re
from datetime import datetime
root=Path(__file__).parent
lines=(root/'session.log').read_text(encoding='utf8').splitlines()
rows=list(csv.DictReader((root/'batch.csv').open()))
def point(needle):
 return datetime.fromisoformat(next(line[:19] for line in lines if needle in line))
start=point('Start accepted')
done=point('Done PLC=40')
assert len(rows)==30 and sum('Start accepted' in l for l in lines)==1
a=b=0
for i,r in enumerate(rows,1):
 assert int(r['part'])==int(r['plc_total'])==i
 assert r['result'] in ('OK','NOK')
 a+=r['result']=='OK'
 b+=r['result']=='NOK'
 assert (a,b)==(int(r['ok']),int(r['nok']))
 assert any(l[11:19]==r['readback_local'] and l.endswith(f'Fault=0 Connected=TRUE Counts={a}/{b} TotalPLC={i}') for l in lines)
assert (a,b)==(25,5) and done<point('HATA Timeout')<point('PLC RESET OK')
print(f'PASS: {a} OK + {b} NOK in {done-start}. Post-run timeout and subsequent reset documented.')
