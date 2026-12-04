"""Build the 2.x transition and the Lua-only version payload from the same sources."""
from pathlib import Path
import hashlib,json,re,zipfile
ROOT=Path(__file__).resolve().parent.parent

def lua_string(data):
    if isinstance(data,str):data=data.encode('ascii')
    return '"'+''.join(chr(b)if 32<=b<127 and b not in(34,92)else '\\"'if b==34 else '\\\\'if b==92 else '\\%03d'%b for b in data)+'"'

def lua_literal(value):
    if isinstance(value,str):return lua_string(value)
    if isinstance(value,int):return str(value)
    if isinstance(value,list):return '{'+','.join(lua_literal(v)for v in value)+'}'
    return '{'+','.join('['+lua_string(k)+']='+lua_literal(v)for k,v in value.items())+'}'

def build():
    source=(ROOT/'mod/lib/BulletTrack/github_source.lua').read_text()
    version=re.search(r"version='(\d+\.\d+\.\d+)'",source)[1]
    number=int(re.search(r'number=(\d+)',source)[1])
    policy=(ROOT/'mod/lib/BulletTrack/update_policy.lua').read_text()
    names=re.findall(r"'([^']+)'",re.search(r'local names=\{(.*?)\}',policy,re.S)[1])
    legacy_paths=[n if n=='AdminGT.lua'else'lib/BulletTrack/'+n+'.lua'for n in names]
    assert len(legacy_paths)==26 and not any('private'in n.lower()or'autoolhar'in n.lower()for n in legacy_paths)
    version_paths=['core.lua']+legacy_paths[1:]
    core=(ROOT/'mod/AdminGT/core.lua').read_bytes()
    assert f'script_version("{version}")'.encode()in core and f'script_version_number({number})'.encode()in core
    folder=ROOT/'dist'/f'v{version}';folder.mkdir(parents=True,exist_ok=True)
    def entry(path,data,lua=False):
        asset=('lua__'if lua else'')+path.replace('/','__')
        assert 0<len(data)<=2097152
        assert not re.search(rb'(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY)',data),path
        (folder/asset).write_bytes(data)
        return {'path':path,'size':len(data),'sha256':hashlib.sha256(data).hexdigest(),'url':f'https://github.com/grupoan/AGTMod/releases/download/v{version}/{asset}'}
    payload={p:core if p=='core.lua'else(ROOT/'mod'/p).read_bytes()for p in version_paths}
    manifest={'schema':2,'loader_protocol':1,'channel':'normal','version':version,'version_number':number,'files':[entry(p,d,True)for p,d in payload.items()]}
    assert sum(f['size']for f in manifest['files'])<=12582912
    (folder/'update-lua.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
    seed='{manifest='+lua_literal(manifest)+',core='+lua_string(core)+'}'
    initializer=(ROOT/'mod/AdminGT.lua').read_text(encoding='utf-8')
    assert initializer.count('__ADMINGT_SEED__')==1
    initializer=re.sub(r'script_version_number\(\d+\)',f'script_version_number({number})',initializer)
    initializer=re.sub(r'script_version\("[\d.]+"\)',f'script_version("{version}")',initializer)
    bundled=initializer.replace('__ADMINGT_SEED__',seed).encode('ascii')
    legacy_payload={p:bundled if p=='AdminGT.lua'else(ROOT/'mod'/p).read_bytes()for p in legacy_paths}
    legacy={'schema':1,'channel':'normal','version':version,'version_number':number,'files':[entry(p,d)for p,d in legacy_payload.items()]}
    (folder/'update-normal.json').write_text(json.dumps(legacy,indent=2)+'\n',encoding='utf-8')
    archive=folder/f'AdminGT-{version}-Normal-Update.zip'
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED)as z:
        for path,data in legacy_payload.items():z.writestr(path,data)
        z.write(ROOT/'README.md','LEIA-ME.md')
    with zipfile.ZipFile(archive)as z:assert z.testzip()is None
    metadata={'version':version,'folder':str(folder),'files':len(legacy_paths),'lua_files':len(version_paths),'archive':str(archive),'loader_protocol':1}
    (ROOT/'dist/release-meta.json').write_text(json.dumps(metadata,indent=2))
    return metadata

if __name__=='__main__':print(json.dumps(build()))
