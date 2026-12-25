#!/usr/bin/env python3
"""Test one extra catalog item without touching real plug-ins or DAW folders."""
from pathlib import Path
import json
import plistlib
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

from catalog import (DATA,ROOT,VERSION,check,catalog,names,component_id,relative,update,
                     index_page,readme,release_url,editors)
from package import distribution

def invalid(rows):
    try:
        catalog(rows, None)
    except ValueError:
        return
    raise AssertionError('Invalid catalog accepted')

def exercise(base):
    item=dict(project='ExampleFuture',name='Example Future',id='org.example.future.vst3',
              cid='FF102938475610293847561029384756',description='Example for the catalog test.',
              version='1.0.0',vendor='Iteration',folder='Iteration',image='Editor.png',**{'try':'Example'})
    rows=catalog(DATA+[item],None)
    for key in ['id','cid','name','project']:
        invalid(DATA+[dict(item,**{key:DATA[0][key]})])
    for key,bad in [('vendor','Other'),('folder',''),('folder','../'),('project','../Escape'),('image','/tmp/Pic.png'),('cid','xyz'),
                    ('description','<script>'),('version','1.0'),('name','')]:
        invalid(DATA+[dict(item,**{key:bad})])
    check(relative(item)==Path('Library/Audio/Plug-Ins/VST3/Iteration/Example Future.vst3'),'Bad location')
    check(len(set(map(component_id,rows)))==len(rows),'Colliding package identifiers')
    xml=base/'Distribution'
    distribution(xml,rows)
    dist=ET.parse(xml)
    check([c.get('id') for c in dist.findall('choice')]==names(rows),'Missing choice')
    check([e.get('choice') for e in dist.findall('choices-outline/line')]==names(rows),'Incomplete outline')
    check(dist.findall('pkg-ref')[-1].get('version')==item['version'],'Collection version leaked into component')
    check(editors(rows).count('Example Future editor')==1,'Missing GitHub screenshot')
    source=(ROOT/'README.md').read_text()
    site='https://iteration.wtf/downloads/Iteration-Mac.pkg'
    site_docs=readme(source,rows,site)
    site_gallery=index_page(rows,link=site)
    check(']('+site+')' in site_docs and 'href="'+site+'"' in site_gallery,'Site download missing')
    check('Unsigned beta' not in site_docs+site_gallery,'Stale beta notice')
    check('release assets' not in site_gallery,'Incorrect download instructions')
    for url in ['', release_url('example/Iteration-Audio')]:
        mock=readme(source,rows,url)
        gallery=index_page(rows,link=url)
        check(mock.count('](Plugins/ExampleFuture/README.md)')==1,'New row missing')
        check(mock==readme(mock,rows,url),'Non-repeatable documentation')
        check(gallery.count('<article>')==len(rows) and 'Example Future editor' in gallery,'Missing editor card')
        check(('releases/latest/download/' in mock)==bool(url),'Unexpected readme download')
        check(('releases/latest/download/' in gallery)==bool(url),'Unexpected gallery download')
    check('href="Builds/Iteration-Mac.pkg"' in index_page(rows,local=True),'Local installer absent')
    # Run the real top-level build driver against temporary stub projects on macOS.
    # The stubs only record their names. They never compile or install an example.
    if sys.platform=='darwin':
        for folder in ('packaging','Scripts'):
            (base/folder).mkdir()
        (base/'VERSION').write_text(VERSION+'\n')
        (base/'packaging/instruments.json').write_text(json.dumps(rows))
        for script in ['catalog.py','build.sh']:
            shutil.copy2(ROOT/'Scripts'/script,base/'Scripts'/script)
        for row in rows:
            folder=base/'Plugins'/row['project']
            for name in ['CMakeLists.txt','README.md','Source/Plugin/VST.mm','Documentation/'+row['image'],
                         'Resources/VST.plist','Scripts/build.sh','.build/release/vst-validation.log']:
                path=folder/name
                path.parent.mkdir(exist_ok=True,parents=True)
                path.touch()
            (folder/'Resources/VST.plist').write_bytes(plistlib.dumps(dict(
                CFBundleIdentifier=row['id'],CFBundleName=row['name'],CFBundleVersion=row['version'],
                CFBundleShortVersionString=row['version'])))
            driver=folder/'Scripts/build.sh'
            driver.write_text('#!/bin/bash\nbasename "$PWD" >>../../ran.txt\n')
            driver.chmod(0o755)
        subprocess.run(['Scripts/build.sh'],cwd=base,capture_output=True,check=True)
        check((base/'ran.txt').read_text().splitlines()==names(rows),'Builder skipped a project')
        subprocess.run(['Scripts/build.sh',item['project']],cwd=base,capture_output=True,check=True)
        check((base/'ran.txt').read_text().splitlines()==names(rows)+[item['project']],'Individual build failed')
        check(subprocess.run(['Scripts/build.sh','NoSuchProject'],cwd=base,capture_output=True).returncode!=0,
              'Unknown project accepted')
    print('Verified',len(DATA),'→',len(rows),'entries, per-device versions, choices, paths, guides and duplicate checks.')

if __name__=='__main__':
    update(True)
    with tempfile.TemporaryDirectory(prefix='iteration-catalog-') as tmp:
        exercise(Path(tmp))
