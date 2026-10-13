import sys, json, threading, time, statistics, subprocess
from pathlib import Path
sys.path.insert(0, 'D:/_ref/navpill-tools')
sys.path.insert(0, 'tool')
import websocket
import review_qa as qa

def get_vm_url():
    out = qa.adb('logcat', '-d')
    lines = [line.decode(errors='ignore') for line in out.splitlines()]
    ws_line = [l for l in lines if 'The Dart VM service is listening on' in l]
    if not ws_line:
        raise RuntimeError('Dart VM service URL not found in logcat')
    import re
    match = re.search(r'http://(127\.0\.0\.1:\d+/[^/]+/)', ws_line[-1])
    if not match:
        raise RuntimeError('Could not parse VM service URL')
    port = int(re.search(r':(\d+)/', match.group(1)).group(1))
    qa.adb('forward', f'tcp:{port}', f'tcp:{port}')
    return 'ws://' + match.group(1) + 'ws'

class FrameCollector:
    def __init__(self, ws_url):
        self.ws = websocket.create_connection(ws_url, timeout=10, suppress_origin=True)
        self.frames = []
        self.active = True
        self.ws.send(json.dumps({'jsonrpc': '2.0', 'id': '1', 'method': 'streamListen', 'params': {'streamId': 'Extension'}}))
        self.thread = threading.Thread(target=self._run, daemon=True)
        self.thread.start()

    def _run(self):
        while self.active:
            try:
                m = json.loads(self.ws.recv())
                event = m.get('params', {}).get('event', {})
                if event.get('extensionKind') == 'Flutter.Frame':
                    self.frames.append(event['extensionData'])
            except Exception:
                break

    def clear(self):
        self.frames.clear()

    def get_and_clear(self):
        res = list(self.frames)
        self.frames.clear()
        return res

    def close(self):
        self.active = False
        self.ws.close()

def stats(data):
    if not data:
        return {'frames': 0, 'error': 'No frames captured'}
    result = {'frames': len(data), 'budget_ms': round(1000/60, 3)}
    for key in ('build', 'raster', 'elapsed'):
        values = sorted(x.get(key, 0)/1000 for x in data) # us to ms
        if values:
            result[key] = {
                'mean': round(statistics.mean(values), 3),
                'p90': round(values[round((len(values)-1)*0.9)], 3),
                'p99': round(values[round((len(values)-1)*0.99)], 3),
                'worst': round(max(values), 3)
            }
    result['missed_budget_frames'] = sum(max(x.get('build', 0), x.get('raster', 0)) > (1000000/60) for x in data)
    return result

def run_benchmarks():
    ws_url = get_vm_url()
    print('Connecting to:', ws_url)
    collector = FrameCollector(ws_url)
    results = {}

    # Transition 1: Root Tab Swipes (Library -> Search -> Favorites -> Settings -> Library)
    print('1. Benchmarking Root Tab Swipes...')
    collector.clear()
    for _ in range(3):
        qa.adb('shell', 'input', 'swipe', 850, 600, 220, 600, 350)
        time.sleep(0.6)
        qa.adb('shell', 'input', 'swipe', 220, 600, 850, 600, 350)
        time.sleep(0.6)
    time.sleep(0.5)
    results['1_root_tab_swipes'] = stats(collector.get_and_clear())

    # Return to Library
    qa.tap('Library')
    time.sleep(1)

    # Transition 2: Subject Open & Back (LibraryHome -> MaterialsList -> LibraryHome)
    print('2. Benchmarking Subject Open & Back...')
    collector.clear()
    qa.tap('Biology 2026')
    time.sleep(1.2)
    qa.tap('Back')
    time.sleep(1)
    results['2_subject_open_and_back'] = stats(collector.get_and_clear())

    # Transition 3: PDF Reader Open & Back
    print('3. Benchmarking PDF Reader Open & Back...')
    qa.tap('Biology 2026')
    time.sleep(1)
    collector.clear()
    qa.tap('Biology lecture 45')
    time.sleep(1.8)
    qa.tap('Back') # back to subject
    time.sleep(1)
    qa.tap('Back') # back to library home
    time.sleep(1)
    results['3_pdf_reader_open_and_back'] = stats(collector.get_and_clear())

    # Transition 4: Book Shelf Drag & Reorder
    print('4. Benchmarking Book Shelf Drag & Reorder...')
    collector.clear()
    # Down on first book [500, 780], hold 700ms to lift, drag down to [500, 980], release
    qa.adb('shell', 'input', 'motionevent', 'DOWN', 500, 780)
    time.sleep(0.7)
    for i in range(1, 16):
        qa.adb('shell', 'input', 'motionevent', 'MOVE', 500, round(780 + (980 - 780) * i / 15))
        time.sleep(0.03)
    time.sleep(0.2)
    qa.adb('shell', 'input', 'motionevent', 'UP', 500, 980)
    time.sleep(1.2)
    results['4_book_shelf_reorder_drag'] = stats(collector.get_and_clear())

    # Transition 5: Settings Scroll & Sheet Open
    print('5. Benchmarking Settings Scroll & Sheet...')
    qa.tap('Settings')
    time.sleep(1)
    collector.clear()
    for _ in range(2):
        qa.adb('shell', 'input', 'swipe', 540, 1600, 540, 700, 400)
        time.sleep(0.5)
    qa.tap('Appearance')
    time.sleep(1.0)
    qa.tap('Close') # dismiss sheet
    time.sleep(0.5)
    results['5_settings_scroll_and_sheet'] = stats(collector.get_and_clear())

    collector.close()

    out_file = Path('D:/APP/docs/review/profile-5-transitions.json')
    out_file.write_text(json.dumps(results, indent=2))
    print('Saved benchmark results to:', out_file)
    print(json.dumps(results, indent=2))

if __name__ == '__main__':
    run_benchmarks()
