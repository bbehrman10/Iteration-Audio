#!/usr/bin/env python3
"""Inspect the distribution without installing it or modifying plug-in folders."""
from pathlib import Path
import plistlib
import tempfile
import sys
from package import run,check,ROOT,DATA,NAME

pkg=Path(sys.argv[1]).resolve() if len(sys.argv)>1 else ROOT/'out/local'/NAME
expected={item['project']:item['name'] for item in DATA}
domain='CurrentUserHomeDirectory'
check(run('/usr/sbin/installer','-dominfo','-pkg',pkg).decode().strip()==domain,'Unexpected domain')
def inspect(*flags):
    data=run('/usr/sbin/installer',*flags,'-pkg',pkg,'-target',domain)
    rows=plistlib.loads(data)
    items=[row for row in rows if row.get('choiceIdentifier') in expected]
    if items and 'choiceAttribute' in items[0]:
        attrs={tag:{} for tag in expected}
        for item in items:
            attrs[item['choiceIdentifier']][item['choiceAttribute']]=item['attributeSetting']
        check(all('selected' in row for row in attrs.values()),'Missing selected state')
        return {tag for tag,row in attrs.items() if row['selected']}
    if not items: items=rows[0]['childItems']
    check({row['choiceIdentifier']:row['choiceTitle'] for row in items}==expected,'Missing choices')
    check(all(row['choiceIsEnabled'] and row['choiceIsVisible'] for row in items),'Hidden or locked choice')
    return {row['choiceIdentifier'] for row in items if row['choiceIsSelected']}
check(inspect('-showChoicesXML')==set(expected),'Defaults changed')
print(len(expected),'choices visible, selectable and checked by default. Home installation only.')
with tempfile.TemporaryDirectory() as temp:
    for name in expected:
        prefs=Path(temp)/'selection.plist'
        changes=[dict(choiceIdentifier=t,choiceAttribute='selected',attributeSetting=int(t==name)) for t in expected]
        prefs.write_bytes(plistlib.dumps(changes))
        got=inspect('-showChoicesAfterApplyingChangesXML',prefs)
        check(got=={name},'Unexpected selection '+repr(got))
        print('Can install',expected[name],'alone')
print('All choice checks passed. No installation was performed.')

