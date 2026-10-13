"""ADB-only polish inspection. Fixtures are confined to the running QA emulator.

The original DB is snapshotted outside the repo and restored after inspection.
No application data, backup, or storage format is changed by the polish code.
"""
import sys, subprocess, re, json, time, sqlite3, xml.etree.ElementTree as ET
from pathlib import Path

ADB = 'D:/SDK/android/platform-tools/adb.exe'
PACKAGE = 'app.studylibrary.study_library'
EVIDENCE = Path('D:/APP/docs/polish')
SNAPSHOT = Path('D:/_ref/studli-polish-before/emulator')

def adb(*args):
    return subprocess.check_output([ADB, '-s', 'emulator-5554', *map(str, args)], timeout=30)

def nodes():
    adb('shell', 'uiautomator', 'dump', '/sdcard/polish-ui.xml')
    raw = adb('exec-out', 'cat', '/sdcard/polish-ui.xml')
    return list(ET.fromstring(raw).iter('node'))

def tap(label):
    matches = [n for n in nodes() if label in (n.get('text'), n.get('content-desc'))]
    if not matches:
        raise RuntimeError('Observed UI label absent: ' + label)
    x1, y1, x2, y2 = map(int, re.findall(r'\d+', matches[-1].get('bounds')))
    adb('shell', 'input', 'tap', (x1+x2)//2, (y1+y2)//2)

def capture(name):
    EVIDENCE.mkdir(exist_ok=True)
    (EVIDENCE/(name+'.png')).write_bytes(adb('exec-out', 'screencap', '-p'))

def fixture(count=None, theme='light'):
    adb('shell', 'am', 'force-stop', PACKAGE)
    target = EVIDENCE/'qa-fixture.db'
    source = sqlite3.connect(str(SNAPSHOT/'library.db'))
    dest = sqlite3.connect(str(target)); source.backup(dest); source.close()
    if count is not None:
        dest.execute('DELETE FROM materials'); dest.execute('DELETE FROM subjects')
        for i in range(count):
            # Match the existing schema; no migrations or new model fields.
            row = {'id': f'polish-{i}', 'name': ('A deliberately long subject title about biology and the margins of a notebook' if i==1 else f'Subject {i+1}'),
                   'cover': ['paper','orange','ink'][i%3], 'position': i, 'sort': i, 'normalized': 'subject '+str(i+1)}
            cols = [r[1] for r in dest.execute('pragma table_info(subjects)')]
            values = {k:v for k,v in row.items() if k in cols}
            if 'created' in cols: values['created'] = int(time.time()*1000)
            dest.execute('INSERT INTO subjects ('+','.join(values)+') VALUES ('+','.join('?' for _ in values)+')',list(values.values()))
    settings = json.loads(dest.execute("SELECT value FROM meta WHERE key='settings'").fetchone()[0])
    settings.update(theme=theme, lastTab=0); settings.pop('resumeItem',None)
    dest.execute("UPDATE meta SET value=? WHERE key='settings'",(json.dumps(settings),)); dest.commit(); dest.close()
    install_db(target)
    if count is None: install_original_files()

def install_db(source):
    active = (SNAPSHOT/'active.txt').read_text().strip()
    folder = f'files/library/generations/{active}'
    adb('push', str(source), '/data/local/tmp/studli-polish.db')
    adb('shell','run-as',PACKAGE,'cp','/data/local/tmp/studli-polish.db',folder+'/library.db')
    adb('shell','run-as',PACKAGE,'rm','-f',folder+'/library.db-wal',folder+'/library.db-shm')

def install_original_files():
    active = (SNAPSHOT/'active.txt').read_text().strip()
    files = SNAPSHOT/'files'
    refs = sqlite3.connect(str(SNAPSHOT/'library.db')).execute('SELECT DISTINCT fileId FROM materials WHERE fileId IS NOT NULL').fetchall()
    if any(not (files/row[0]).is_file() for row in refs):
        raise RuntimeError('Original private-file snapshot is incomplete; do not launch a replacement fixture.')
    adb('shell','mkdir','-p','/data/local/tmp/studli-original-files')
    adb('push', str(files)+'/.' , '/data/local/tmp/studli-original-files/')
    adb('shell','run-as',PACKAGE,'cp','-R','/data/local/tmp/studli-original-files/.',f'files/library/generations/{active}/files/')

def restore():
    adb('shell','am','force-stop',PACKAGE)
    target = EVIDENCE/'qa-restore.db'
    source = sqlite3.connect(str(SNAPSHOT/'library.db')); dest = sqlite3.connect(str(target))
    source.backup(dest); source.close(); dest.close(); install_db(target); install_original_files()
    target.unlink(missing_ok=True); (EVIDENCE/'qa-fixture.db').unlink(missing_ok=True)

def launch():
    print(adb('shell','am','start','-W','-n',PACKAGE+'/.MainActivity').decode())

def drag(x, y, target_x, target_y, duration=450):
    adb('shell','input','motionevent','DOWN',x,y); time.sleep(.65)
    steps=12
    for i in range(1,steps+1):
        adb('shell','input','motionevent','MOVE',round(x+(target_x-x)*i/steps),round(y+(target_y-y)*i/steps))
        time.sleep(duration/1000/steps)
    adb('shell','input','motionevent','UP',target_x,target_y)

if __name__ == '__main__':
    action = sys.argv[1]
    if action == 'capture': capture(sys.argv[2])
    elif action == 'tap': tap(sys.argv[2])
    elif action == 'labels':
        for n in nodes():
            label = n.get('text') or n.get('content-desc')
            if label: print(repr(label), n.get('bounds'))
    elif action == 'fixture': fixture(int(sys.argv[2]),sys.argv[3] if len(sys.argv)>3 else 'light'); launch()
    elif action == 'original': fixture(); launch()
    elif action == 'restore': restore(); launch()
    elif action == 'launch': launch()
    elif action == 'drag': drag(*map(int,sys.argv[2:]))
