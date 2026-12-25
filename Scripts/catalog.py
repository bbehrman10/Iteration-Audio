#!/usr/bin/env python3
"""Single catalog for the build, per-device install choices and user-facing index."""
from pathlib import Path
import argparse
import json
import plistlib
import re

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "packaging"
VERSION = (ROOT / 'VERSION').read_text().strip()
NAME = 'Iteration-Mac.pkg'
TOP = Path('Library/Audio/Plug-Ins/VST3')
VERSION_PATTERN = r'(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)'

def check(ok, message):
    if not ok:
        raise ValueError(message)

def catalog(rows, root=ROOT):
    check(re.fullmatch(VERSION_PATTERN, VERSION), 'Set VERSION to a numeric release version')
    check(isinstance(rows,list) and rows, 'Empty catalog')
    for item in rows:
        check(isinstance(item,dict), 'Invalid catalog item')
        for field,pattern in {
            'project': r'[A-Za-z][A-Za-z0-9]{0,63}', 'name': r'[A-Za-z0-9][A-Za-z0-9 -]{0,62}',
            'cid': r'[0-9A-F]{32}', 'id': r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+){2,}',
            'vendor': r'[A-Za-z0-9][A-Za-z0-9 -]{0,60}', 'folder': r'[A-Za-z0-9 -]{0,62}',
            'image': r'[A-Za-z0-9-]+\.png', 'version': VERSION_PATTERN,
            'description': r'[^|\n<>]{6,196}', 'try': r'[^|\n<>]{1,80}'
        }.items():
            value=item.get(field,'')
            check(field in item and isinstance(value,str) and value.strip()==value and re.fullmatch(pattern, value),
                  'Invalid '+field+' for '+str(item.get('project')))
        check(item['vendor']=='Iteration' and item['folder']=='Iteration', 'Every VST3 must be grouped under Iteration')
        if root is not None:
            p=root/'Plugins'/item['project']
            check(p.is_dir() and not p.is_symlink(), 'Project directory missing '+str(p))
            for path in ['CMakeLists.txt','README.md','Resources/VST.plist','Source/Plugin/VST.mm',
                         'Scripts/build.sh','Documentation/'+item['image']]:
                check((p/path).is_file() and not (p/path).is_symlink(), 'Missing '+str(p/path))
            info=plistlib.loads((p/'Resources/VST.plist').read_bytes())
            check(info['CFBundleIdentifier']==item['id'] and info['CFBundleName']==item['name'] and
                  info['CFBundleVersion']==info['CFBundleShortVersionString']==item['version'], 'VST metadata mismatch in '+str(p))
    for key in ['project','id','cid','name']:
        check(len({item[key].casefold() for item in rows})==len(rows),'Duplicate '+key)
    return rows

DATA = catalog(json.loads((ART/'instruments.json').read_text()))

def relative(item):
    return TOP / item['folder'] / (item['name']+'.vst3')

def component_id(item):
    return 'audio.iteration.pkg.'+item['project'].lower()

def names(rows):
    return [item['project'] for item in rows]

def md_table(rows):
    text = ['| Plug-in | What it does | First preset |', '| --- | --- | --- |']
    for item in rows:
        text.append("| [{name}](Plugins/{project}/README.md) | {description} | {try} |".format(**item))
    return '\n'.join(text)

def release_url(slug):
    """Use a stable asset link only when a repository with a release is configured."""
    if not slug:
        return ''
    check(re.fullmatch(r'[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?/[A-Za-z0-9][A-Za-z0-9_.-]{0,99}',slug),
          'Expected a GitHub owner and repo in packaging/repository.txt')
    return 'https://github.com/'+slug+'/releases/latest/download/'+NAME

SITE_PACKAGE='https://iteration.wtf/downloads/'+NAME
config=ART/'repository.txt'
DOWNLOAD=release_url(config.read_text().strip()) if config.exists() else SITE_PACKAGE

def insert(text, tag, body):
    start='<!-- '+tag+':start -->'
    end='<!-- '+tag+':end -->'
    check(text.count(start)==text.count(end)==1 and text.index(start)<text.index(end),
          'Check generated markers for '+tag)
    return text.split(start)[0]+start+'\n\n'+body+'\n\n'+end+text.split(end,1)[1]

def readme(source, rows, link=DOWNLOAD):
    body='## The collection · '+str(len(rows))+' plug-ins\n\n'+md_table(rows)
    if link == SITE_PACKAGE:
        action='**[Download for Mac]('+SITE_PACKAGE+')** · Signed and notarized · [Installation guide](https://iteration.wtf/install/)\n\nInstall the whole collection or pick individual effects with Customize.'
    elif link:
        action='**[Download for Mac · '+NAME+']('+link+')**'
    else:
        action='[Installation guide](https://iteration.wtf/install/)'
    return insert(insert(source,'catalog',body),'release',action)

def editors(rows):
    lines=['# The plug-ins','',
           '[Installation guide](Install.md) · [Collection](../README.md)','',
           'Open a name for the full guide. The offline gallery is available in the source folder as `docs/Download.html`.']
    for item in rows:
        path='../Plugins/'+item['project']+'/'
        lines+=['','## ['+item['name']+']('+path+'README.md)','',
                item['description']+' Try **'+item['try']+'**.','',
                '!['+item['name']+' editor]('+path+'Documentation/'+item['image']+')']
    return '\n'.join(lines)+'\n'

def index_page(rows, local=False, link=DOWNLOAD):
    from html import escape
    template=(ART/'Download.html').read_text()
    cards=[]
    for item in rows:
        project=item['project']
        image='Editors/'+project+'.png' if local else '../Plugins/'+project+'/Documentation/'+item['image']
        cards.append('<article><img loading="lazy" src="'+image+
                     '" alt="'+escape(item['name'])+' editor"><div><h2>'+escape(item['name'])+'</h2><p>'+
                     escape(item['description'])+'</p><small>Try '+escape(item['try'])+'</small></div></article>')
    guide='<a href="Install.md">Installation guide</a>'
    status='macOS 13 or later · Apple silicon and Intel'
    if local:
        link='Builds/'+NAME
        button='Get the local installer'
        status='Local test build. Apple signing and notarization are pending.'
        guide='<a href="Start%20Here.html">Listen to the collection</a>'
        template=template.replace(' from the release assets','')
    elif link:
        button='Download for Mac'
        if link == SITE_PACKAGE:
            status='Signed and notarized · macOS 13+ · Apple silicon and Intel'
            template=template.replace(' from the release assets','')
    else:
        link='https://iteration.wtf/install/'
        button='Installation guide'
        template=template.replace(' from the release assets','')
    action='<a class="buy" href="'+escape(link)+'"'+(' download' if local else '')+'>'+button+' <span aria-hidden="true">↓</span></a>'
    parts={'COUNT':str(len(rows)),'VERSION':VERSION,'ITEMS':'\n'.join(cards),'DOWNLOAD':action,'GUIDE':guide,'STATUS':status}
    for key,value in parts.items():
        template=template.replace('{{'+key+'}}',value)
    return template

def update(check_only=False):
    read=ROOT/'README.md'
    changes={read:readme(read.read_text(),DATA),ROOT/'docs/Download.html':index_page(DATA),
             ROOT/'docs/Editors.md':editors(DATA)}
    for path,body in changes.items():
        if check_only:
            check(path.exists() and body==path.read_text(),'Refresh published catalog with python3 Scripts/catalog.py update')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(body)
    print(len(DATA),'plug-ins verified')

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('verb',choices=['list','update','check'])
    a=parser.parse_args()
    if a.verb=='list':print('\n'.join(names(DATA)))
    else:update(a.verb=='check')
