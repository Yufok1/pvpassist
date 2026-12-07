from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import hashlib, shutil, subprocess, tempfile
root=Path.cwd()
stage=root/'goblin-eye-staging'
integration=stage/'integrations/target-watch'
addon=integration/'GoblinEyeTargetWatch'
toc=addon/'GoblinEyeTargetWatch.toc'
lines=toc.read_text(encoding='utf-8').splitlines()
assert '## Version: 0.34.5' in lines
source=[toc,*[addon/x for x in lines if x.endswith('.lua')],addon/'LICENSE',integration/'README.md']
assert set(addon.iterdir())==set(source[:-1])
with tempfile.TemporaryDirectory(prefix='gewatch-0324-',dir='D:/temp/claude/s/726492252035/scratchpad') as tmp:
    t=Path(tmp)
    package=t/'GoblinEyeEnemyRadar.zip'
    with ZipFile(package,'w',compression=ZIP_DEFLATED) as z:
        for p in sorted(source): z.write(p,addon.name+'/'+p.name)
    with ZipFile(package) as z:
        assert z.testzip() is None and len(z.namelist())==len(source)
        assert all(z.read(addon.name+'/'+p.name)==p.read_bytes() for p in source)
        z.extractall(t/'unpacked')
    extracted=t/'unpacked'/addon.name
    for fixture in (root/'tests/radar.lua',Path('D:/temp/gewatch-range-review.lua')):
        subprocess.run(['nvim','--headless','-u','NONE','-i','NONE','-n','-l',str(fixture),str(extracted)],check=True)
    patchpath=root/'goblin-eye-target-watch.patch'
    patch=bytearray(patchpath.read_bytes().split(b'diff --git a/integrations/',1)[0])
    assert patch.count(b'diff --git')==1
    for p in sorted(source):
        n=p.relative_to(stage).as_posix()
        data=p.read_bytes().replace(b'\r\n',b'\n')
        assert data.endswith(b'\n')
        oid=hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()[:12]
        plines=data.splitlines(keepends=True)
        header=f'diff --git a/{n} b/{n}\nnew file mode 100644\nindex 000000000000..{oid}\n--- /dev/null\n+++ b/{n}\n@@ -0,0 +1,{len(plines)} @@\n'
        patch.extend(header.encode()+b''.join(b'+'+line for line in plines))
    patchfile=t/patchpath.name
    patchfile.write_bytes(patch)
    upstream=root.parent/'Goblin-Eye'
    subprocess.run(['git','apply','--check',str(patchfile)],cwd=upstream,check=True)
    check=t/'apply'
    check.mkdir()
    shutil.copy2(upstream/'START-HERE.md',check/'START-HERE.md')
    subprocess.run(['git','apply',str(patchfile)],cwd=check,check=True)
    assert all((check/p.relative_to(stage)).read_text(encoding='utf-8')==p.read_text(encoding='utf-8') for p in source)
    for new,dest in ((patchfile,patchpath),(package,root/package.name)):
        tmpfile=dest.with_suffix(dest.suffix+'.new')
        shutil.copyfile(new,tmpfile)
        tmpfile.replace(dest)
print('ZIP verified, both suites passed, patch applied and verified.')
