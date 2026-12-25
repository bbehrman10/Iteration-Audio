#!/usr/bin/env python3
"""Build the per-user macOS installer from tested bundles. Never install or upload."""
import argparse
import hashlib
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess as sp
import tempfile
import xml.etree.ElementTree as ET

from catalog import DATA, VERSION, NAME, ROOT, ART, relative, component_id, check

def run(*cmd):
    return sp.run(cmd, check=True, stdout=sp.PIPE).stdout

def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()

def bundle_data(bundle):
    check(bundle.is_dir() and not bundle.is_symlink(), "Expected bundle "+str(bundle))
    files={}
    for file in bundle.rglob('*'):
        check(not file.is_symlink(), "Unexpected symlink "+str(file))
        if file.is_file():
            name=file.relative_to(bundle).as_posix()
            check(re.fullmatch(r'Contents/(Info\.plist|MacOS/[^/]+|_CodeSignature/CodeResources|Resources/(Snapshots/[A-F0-9]{32}_snapshot(_2\.0x)?\.png|moduleinfo\.json|vst3sdk\.txt|Horizon\.png))',name), "Unexpected file "+name)
            content=file.read_bytes()
            check(not re.search(rb'/(?:Users|Volumes|private/tmp|var/folders)/|-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----|(?:github_pat|ghp)_[A-Za-z0-9_]{20,}',content),
                  'Local path or credential marker in '+name)
            files[name]=hashlib.sha256(content).hexdigest()
    return files

def validate(bundle,item,developer=False):
    contents=bundle/'Contents'
    info=plistlib.loads((contents/'Info.plist').read_bytes())
    resources=contents/'Resources'
    module=(resources/'moduleinfo.json').read_text()
    check(info['CFBundleIdentifier']==item['id'] and info['CFBundleExecutable']==item['name'], "Bundle identity mismatch")
    check(info['CFBundleVersion']==info['CFBundleShortVersionString']==item['version'] and
          re.search(r'"Version"\s*:\s*"'+re.escape(item['version'])+'"',module), "Different version in "+str(bundle))
    check(re.search(r'"Vendor"\s*:\s*"'+re.escape(item['vendor'])+'"',module), 'Vendor mismatch')
    check(info.get('LSMinimumSystemVersion')=='13.0','Unexpected macOS requirement')
    check(item['cid'] in re.findall(r'"CID"\s*:\s*"([A-F0-9]{32})"',module), "Changed class ID")
    check(all((resources/'Snapshots'/(item['cid']+'_snapshot'+suffix+'.png')).is_file()
              for suffix in ['','_2.0x']),'Missing editor snapshots')
    check('MIT License' in (resources/'vst3sdk.txt').read_text(), "SDK notice missing")
    exe=contents/'MacOS'/item['name']
    check(os.access(exe,os.X_OK), "Missing executable permission")
    check(set(run('lipo','-archs',exe).split())=={b'arm64',b'x86_64'}, "A universal binary is required")
    run('codesign','--verify','--strict',bundle)
    if developer:
        meta=sp.run(['codesign','-dvv',bundle],check=True,capture_output=True).stderr
        check(b'Authority=Developer ID Application:' in meta and b'Timestamp=' in meta and b'runtime' in meta, "Invalid Developer ID signature")
    return bundle_data(bundle)

def distribution(output, rows=DATA):
    top=ET.Element('installer-gui-script',{'minSpecVersion':'2'})
    ET.SubElement(top,'title').text='Iteration Audio '+VERSION
    ET.SubElement(top,'options',{'customize':'allow','require-scripts':'false','hostArchitectures':'arm64,x86_64'})
    ET.SubElement(top,'domains',{'enable_anywhere':'false','enable_localSystem':'false','enable_currentUserHome':'true'})
    volume=ET.SubElement(top,'volume-check',{'script':'true'})
    limits=ET.SubElement(volume,'allowed-os-versions')
    ET.SubElement(limits,'os-version',{'min':'13.0'})
    ET.SubElement(top,'welcome',{'file':'Welcome.html','mime-type':'text/html'})
    ET.SubElement(top,'conclusion',{'file':'Finish.html','mime-type':'text/html'})
    outline=ET.SubElement(top,'choices-outline')
    for item in rows:
        tag=item['project']
        ET.SubElement(outline,'line',{'choice':tag})
        choice=ET.SubElement(top,'choice',{'id':tag,'title':item['name'],'description':item['description'],'start_selected':'true','start_enabled':'true','start_visible':'true'})
        ET.SubElement(choice,'pkg-ref',{'id':component_id(item)})
        ref=ET.SubElement(top,'pkg-ref',{'id':component_id(item),'version':item['version'],'onConclusion':'none'})
        ref.text='#'+tag+'.pkg'
    ET.ElementTree(top).write(output,encoding='utf-8',xml_declaration=True)

def check_output(pkg,expected,developer=False):
    with tempfile.TemporaryDirectory(prefix='iteration-check-') as tmp:
        unpack=Path(tmp)/'content'
        run('pkgutil','--expand-full',pkg,unpack)
        doc=ET.parse(unpack/'Distribution')
        dom=doc.find('domains')
        check(dom is not None and dom.get('enable_currentUserHome')=='true' and
              dom.get('enable_localSystem')=='false' and dom.get('enable_anywhere')=='false', "Unexpected install domain")
        check({p.name for p in unpack.glob('*.pkg')}=={i['project']+'.pkg' for i in DATA}, "Unexpected packages")
        check(doc.find('volume-check/allowed-os-versions/os-version').get('min')=='13.0','Wrong macOS minimum')
        check([c.get('id') for c in doc.findall('choice')]==[item['project'] for item in DATA],"Incorrect choices")
        check(not any(unpack.rglob('Scripts')), "Unexpected installer scripts")
        check({p.name for p in (unpack/'Resources').rglob('*') if p.is_file()}=={'Welcome.html','Finish.html'}, "Unexpected resources")
        for item in DATA:
            d=unpack/(item['project']+'.pkg')
            metadata=ET.parse(d/'PackageInfo').getroot()
            check(metadata.get('identifier')==component_id(item) and metadata.get('version')==item['version'],"Wrong component")
            check(metadata.get('install-location')=='/'+relative(item).parent.as_posix(), "Wrong target path")
            contents=list((d/'Payload').iterdir())
            check(len(contents)==1 and contents[0].name==relative(item).name,"Unexpected payload")
            got=validate(contents[0],item,developer)
            check(got==expected[item['project']], "Extracted contents differ from inputs")
    if developer:
        result=run('pkgutil','--check-signature',pkg)
        check(b'Developer ID Installer:' in result, 'Installer signature missing')

def assemble(folder,app_sign=None,pkg_sign=None,beta=False):
    check(not (beta and (app_sign or pkg_sign)), "Choose the unsigned beta or provide signing identities")
    check(bool(app_sign)==bool(pkg_sign),'Pass both signing identities or neither')
    folder.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(dir=folder,prefix='.iteration-') as tmp:
        staging=Path(tmp)
        expected={}
        resources=staging/'resources/en.lproj'
        resources.mkdir(parents=True)
        for name in ['Welcome.html','Finish.html']:
            html=(ART/'en.lproj'/name).read_text().replace('{{COUNT}}',str(len(DATA)))
            if not app_sign and name=='Welcome.html':
                label='Unsigned beta' if beta else 'Local test build'
                html=html.replace('<body>','<body><p><b>'+label+'. Developer ID signing and notarization are pending.</b></p>')
            (resources/name).write_text(html)
        for item in DATA:
            tag=item['project']
            project=ROOT/'Plugins'/tag
            report=project/'.build/release/vst-validation.log'
            check(report.exists() and re.search(r'Result: \d+ tests passed, 0 tests failed', report.read_text()), 'Run Scripts/build.sh for '+tag)
            source=project/'dist'/relative(item).name
            validate(source,item)
            payload=staging/tag
            bundle=payload/source.name
            shutil.copytree(source,bundle)
            if app_sign:
                run('codesign','--force','--options','runtime','--timestamp','--sign',app_sign,bundle)
            expected[tag]=validate(bundle,item,bool(app_sign))
            analysis=staging/(tag+'.plist')
            run('pkgbuild','--analyze','--root',payload,analysis)
            bundles=plistlib.loads(analysis.read_bytes())
            check(len(bundles)==1 and bundles[0]['RootRelativeBundlePath']==source.name,'Component not recognized as a bundle')
            bundles[0].update(BundleIsRelocatable=False,BundleHasStrictIdentifier=True,
                              BundleIsVersionChecked=True,BundleOverwriteAction='upgrade')
            analysis.write_bytes(plistlib.dumps(bundles))
            run('pkgbuild','--root',payload,'--component-plist',analysis,'--identifier',component_id(item),
                '--version',item['version'],'--install-location','/'+relative(item).parent.as_posix(),
                '--ownership','recommended',staging/(tag+'.pkg'))
            print('Packed',tag,flush=True)
        xml=staging/'Distribution.xml'
        distribution(xml)
        result=staging/NAME
        args=['productbuild','--distribution',xml,'--package-path',staging,'--resources',resources.parent]
        if pkg_sign:
            args.extend(['--sign',pkg_sign,'--timestamp'])
        run(*args,result)
        check_output(result,expected,bool(app_sign))
        final=folder/NAME
        os.replace(result,final)
        (folder/'SHA256SUMS.txt').write_text(digest(final)+'  '+NAME+'\n')
        print('Verified',len(DATA),'payloads, paths, plug-in IDs, signatures and both architectures.')
        print(str(final),'needs notarization' if app_sign else ('unsigned beta' if beta else 'local testing only, unsigned installer'))
        return final

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--application',help='Developer ID Application signing identity')
    parser.add_argument('--installer',help='Developer ID Installer signing identity')
    parser.add_argument('--unsigned-beta',action='store_true',help='Build an explicitly labeled unsigned beta in out/beta')
    args=parser.parse_args()
    destination='beta' if args.unsigned_beta else ('signed' if args.installer else 'local')
    assemble(ROOT/'out'/destination,args.application,args.installer,args.unsigned_beta)

