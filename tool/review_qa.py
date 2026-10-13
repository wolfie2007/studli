import sys, subprocess, re, json, time, sqlite3, xml.etree.ElementTree as ET
from pathlib import Path

ADB = 'D:/SDK/android/platform-tools/adb.exe'
PACKAGE = 'app.studylibrary.study_library'
SCREENSHOTS = Path('D:/APP/docs/review/screenshots')
SCREENSHOTS.mkdir(parents=True, exist_ok=True)
SNAPSHOT = Path('D:/_ref/studli-polish-before/emulator')

def adb(*args):
    return subprocess.check_output([ADB, '-s', 'emulator-5554', *map(str, args)], timeout=30)

def nodes():
    adb('shell', 'uiautomator', 'dump', '/sdcard/review-ui.xml')
    raw = adb('exec-out', 'cat', '/sdcard/review-ui.xml')
    return list(ET.fromstring(raw).iter('node'))

def labels():
    res = []
    for n in nodes():
        l = n.get('text') or n.get('content-desc')
        if l:
            res.append((l, n.get('bounds')))
    return res

def tap(label):
    text_matches = [n for n in nodes() if (n.get('text') or '').strip() == label]
    if text_matches:
        match = text_matches[0]
    else:
        matches = [n for n in nodes() if (label in (n.get('text') or '')) or (label in (n.get('content-desc') or ''))]
        if not matches:
            raise RuntimeError('Observed UI label absent: ' + label)
        match = matches[0]
    x1, y1, x2, y2 = map(int, re.findall(r'\d+', match.get('bounds')))
    adb('shell', 'input', 'tap', (x1+x2)//2, (y1+y2)//2)

def tap_coords(x, y):
    adb('shell', 'input', 'tap', x, y)

def capture(name):
    target = SCREENSHOTS / (name + '.png')
    target.write_bytes(adb('exec-out', 'screencap', '-p'))
    print(f'Captured {target.name}')

def fixture(count=None, theme='light'):
    adb('shell', 'am', 'force-stop', PACKAGE)
    target = SCREENSHOTS / 'fixture.db'
    source = sqlite3.connect(str(SNAPSHOT/'library.db'))
    dest = sqlite3.connect(str(target))
    source.backup(dest)
    source.close()
    if count is not None:
        dest.execute('DELETE FROM materials')
        dest.execute('DELETE FROM subjects')
        for i in range(count):
            row = {
                'id': f'polish-{i}',
                'name': ('A deliberately long subject title about biology and the margins of a notebook' if i==1 else f'Subject {i+1}'),
                'cover': ['paper','orange','ink'][i%3],
                'position': i,
                'sort': i,
                'normalized': f'subject {i+1}'
            }
            cols = [r[1] for r in dest.execute('pragma table_info(subjects)')]
            values = {k:v for k,v in row.items() if k in cols}
            if 'created' in cols: values['created'] = int(time.time()*1000)
            dest.execute('INSERT INTO subjects ('+','.join(values)+') VALUES ('+','.join('?' for _ in values)+')', list(values.values()))
    settings = json.loads(dest.execute("SELECT value FROM meta WHERE key='settings'").fetchone()[0])
    settings.update(theme=theme, lastTab=0)
    settings.pop('resumeItem', None)
    dest.execute("UPDATE meta SET value=? WHERE key='settings'", (json.dumps(settings),))
    dest.commit()
    dest.close()
    install_db(target)
    if count is None:
        install_original_files()
    target.unlink(missing_ok=True)

def install_db(source):
    active = (SNAPSHOT/'active.txt').read_text().strip()
    folder = f'files/library/generations/{active}'
    adb('push', str(source), '/data/local/tmp/studli-review.db')
    adb('shell', 'run-as', PACKAGE, 'cp', '/data/local/tmp/studli-review.db', folder+'/library.db')
    adb('shell', 'run-as', PACKAGE, 'rm', '-f', folder+'/library.db-wal', folder+'/library.db-shm')

def install_original_files():
    active = (SNAPSHOT/'active.txt').read_text().strip()
    files = SNAPSHOT/'files'
    adb('shell', 'mkdir', '-p', '/data/local/tmp/studli-original-files')
    adb('push', str(files)+'/.' , '/data/local/tmp/studli-original-files/')
    adb('shell', 'run-as', PACKAGE, 'cp', '-R', '/data/local/tmp/studli-original-files/.', f'files/library/generations/{active}/files/')

def launch():
    out = adb('shell', 'am', 'start', '-W', '-n', PACKAGE+'/.MainActivity').decode()
    print(out)
    return out

def back():
    adb('shell', 'input', 'keyevent', '4')

if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'capture':
        capture(sys.argv[2])
    elif cmd == 'tap':
        tap(sys.argv[2])
    elif cmd == 'labels':
        for l, b in labels():
            print(repr(l), b)
    elif cmd == 'fixture':
        count = int(sys.argv[2]) if sys.argv[2] != 'none' else None
        theme = sys.argv[3] if len(sys.argv) > 3 else 'light'
        fixture(count, theme)
        launch()
    elif cmd == 'launch':
        launch()
    elif cmd == 'back':
        back()
