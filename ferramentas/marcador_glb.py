import json,struct,sys
from pathlib import Path
p=Path(sys.argv[1]);b=p.read_bytes();l=struct.unpack_from('<I',b,12)[0];d=json.loads(b[20:20+l]);a=next(a for a in d['animations'] if a['name']=='Bomba_Invisivel_Colocar')
a.setdefault('extras',{})['events']=[{'name':'PLANTAR_BOMBA','frame':10,'fps':30,'time':0.3,'socket':'Base_Bomba'}]
j=json.dumps(d,separators=(',',':'),ensure_ascii=False).encode();j+=b' '*((-len(j))%4);tail=b[20+l:];p.write_bytes(b'glTF'+struct.pack('<III',2,20+len(j)+len(tail),len(j))+b'JSON'+j+tail)
