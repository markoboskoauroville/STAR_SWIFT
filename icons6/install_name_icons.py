# install_name_icons.py: puts out_names/<key>/AppIcon.icns into every app in /Applications (re-signed "Mantra Apps"),
# and with --repos into each app's repository (the six_1024.png its build copies). python3 install_name_icons.py [--repos]
import json,os,subprocess,plistlib,shutil,glob,sys
H=os.path.dirname(os.path.abspath(__file__)); D=os.path.expanduser('~/Developer'); O=H+'/out_names'
rows={r['key']:r for r in json.load(open(os.path.expanduser('~/.config/star-rows.json')))['rows']}
t=json.load(open(H+'/icons.json')); m=json.load(open(H+'/repos.json')); ok=[]; bad=[]
for k,*_ in t['icons']:
    app=t.get('paths',{}).get(k) or rows.get(k,{}).get('app')
    if not app or not os.path.isdir(os.path.expanduser(app)): bad.append((k,'no app')); continue
    app=os.path.expanduser(app); ip=app+'/Contents/Info.plist'; info=plistlib.load(open(ip,'rb'))
    f=info.get('CFBundleIconFile') or 'AppIcon'; f+='' if f.endswith('.icns') else '.icns'
    if not info.get('CFBundleIconFile'):
        info['CFBundleIconFile']='AppIcon'; info.pop('CFBundleIconName',None); plistlib.dump(info,open(ip,'wb'))
    os.makedirs(app+'/Contents/Resources',exist_ok=True); shutil.copy(f'{O}/{k}/AppIcon.icns',app+'/Contents/Resources/'+f)
    r=subprocess.run(['codesign','--force','--deep','--preserve-metadata=entitlements,identifier,requirements','-s','Mantra Apps',app],capture_output=True,text=True)
    if r.returncode: bad.append((k,'not signed: '+r.stderr.strip()[-80:]))
    else: ok.append(k)
    os.utime(app); subprocess.run(['/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister','-f',app])
    if '--repos' in sys.argv and k in m:
        bd=os.path.dirname(D+'/'+m[k])
        for p in [p for p in glob.glob(bd+'/**/six_1024.png',recursive=True) if '/build/' not in p]: shutil.copy(f'{O}/{k}/icon_1024.png',p)
print('installed',len(ok),'problems:',bad)
