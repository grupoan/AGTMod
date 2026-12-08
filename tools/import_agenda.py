"""Convert the public forum's schedule text to data consumed by AdminGT."""
import argparse,datetime as dt,json,re,unicodedata
from pathlib import Path
def plain(text):return ''.join(c for c in unicodedata.normalize('NFD',text)if unicodedata.category(c)!='Mn')
def convert(text,monday,source):
    base=dt.date.fromisoformat(monday)
    if base.weekday()!=0:raise ValueError('A data inicial precisa ser segunda-feira.')
    days={'SEGUNDA':0,'TERCA':1,'QUARTA':2,'QUINTA':3,'SEXTA':4,'SABADO':5,'DOMINGO':6}
    day=None;events=[];seen=set();used=set()
    for line in text.splitlines():
        line=line.strip()
        if not line:continue
        key=plain(line.upper()).split('-')[0].strip()
        if key in days:day=days[key];used.add(day);continue
        if line.upper()=='VAGO':
            if day is None:raise ValueError('VAGO sem dia.')
            continue
        match=re.fullmatch(r'(\d{2}:\d{2})\s*-\s*(.+?)\s+(?:[xX]|vs\.?)\s+(.+?)\s*\|\s*(.+)',line,re.IGNORECASE)
        if not match or day is None:raise ValueError('Linha nao reconhecida: '+line)
        time,a,b,competition=match.groups();dt.time.fromisoformat(time)
        competition=competition.strip().strip('()').strip()
        kind='CF' if competition.startswith('CF') else 'X5' if competition.startswith('X5') else 'CAMP'
        date=base+dt.timedelta(days=day)
        slug=re.sub('[^a-z0-9]+','-',plain(a+'-'+b+'-'+competition).lower()).strip('-')
        ident = f"{date:%Y%m%d}-{time.replace(':', '')}-{len(events)+1}"
        if ident in seen:raise ValueError('Confronto duplicado: '+line)
        seen.add(ident)
        events.append({'id':ident,'date':date.isoformat(),'time':time,'team_a':a.strip(),'team_b':b.strip(),'kind':kind,'competition':competition.strip()})
    if not used:raise ValueError('Agenda sem dias.')
    return {'schema':1,'timezone':'America/Sao_Paulo','week_start':base.isoformat(),'week_end':(base+dt.timedelta(days=max(used))).isoformat(),'source':source,'events':events}
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('text',type=Path);p.add_argument('--monday',required=True);p.add_argument('--source',required=True);p.add_argument('--out',type=Path,default=Path('data/agenda.json'));a=p.parse_args()
    data=convert(a.text.read_text(encoding='utf-8-sig'),a.monday,a.source)
    a.out.parent.mkdir(parents=True,exist_ok=True);a.out.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(f'{len(data["events"])} confrontos importados: {data["week_start"]} a {data["week_end"]}.')
