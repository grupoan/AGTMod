"""Build a normal-only update, without personal settings or credentials."""
from pathlib import Path
import re,json,hashlib,zipfile,shutil
ROOT=Path(__file__).resolve().parent.parent
def build():
    source=(ROOT/'mod/lib/BulletTrack/github_source.lua').read_text()
    version=re.search(r"version='(\d+\.\d+\.\d+)'",source)[1]
    number=int(re.search(r'number=(\d+)',source)[1])
    names=re.findall(r"'([^']+)'",re.search(r'local names=\{(.*?)\}',(ROOT/'mod/lib/BulletTrack/update_policy.lua').read_text(),re.S)[1])
    paths=[n if n=='AdminGT.lua'else'lib/BulletTrack/'+n+'.lua'for n in names]
    assert all('autoolhar'not in name.lower()and'private'not in name.lower()for name in paths),'Private extension in release allowlist'
    main=(ROOT/'mod/AdminGT.lua').read_bytes()
    assert f'script_version("{version}")'.encode()in main and f'script_version_number({number})'.encode()in main
    assert not re.search(rb'script_version\("[^"\r\n]*-rpt',main)
    folder=ROOT/'dist'/f'v{version}';folder.mkdir(parents=True,exist_ok=True)
    manifest={'schema':1,'channel':'normal','version':version,'version_number':number,'files':[]}
    for path in paths:
        f=ROOT/'mod'/path;data=f.read_bytes()
        assert 0<len(data)<=2097152 and len(data)<12582912
        # Detect access-bearing credentials accidentally pasted into source code.
        assert not re.search(rb'(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY)',data),path
        asset=path.replace('/','__');(folder/asset).write_bytes(data)
        manifest['files'].append({'path':path,'size':len(data),'sha256':hashlib.sha256(data).hexdigest(),'url':f'https://github.com/grupoan/AGTMod/releases/download/v{version}/{asset}'})
    (folder/'update-normal.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
    archive=folder/f'AdminGT-{version}-Normal-Update.zip'
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED)as z:
        for path in paths:z.write(ROOT/'mod'/path,path)
        z.write(ROOT/'README.md','LEIA-ME.md')
    metadata={'version':version,'folder':str(folder),'files':len(paths),'archive':str(archive)}
    (ROOT/'dist/release-meta.json').write_text(json.dumps(metadata,indent=2))
    return metadata
if __name__=='__main__':print(json.dumps(build()))
