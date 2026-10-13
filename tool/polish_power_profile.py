"""Record Flutter frame counts under ADB lifecycle/accessibility/power changes."""
import sys, json, threading, time, statistics
from pathlib import Path
sys.path.insert(0,'D:/_ref/navpill-tools')
import websocket
import polish_emulator as qa

ws=websocket.create_connection(sys.argv[1],timeout=5,suppress_origin=True)
frames=[]
ws.send(json.dumps({'jsonrpc':'2.0','id':'1','method':'streamListen','params':{'streamId':'Extension'}}))
def read():
    while True:
        try:
            event=json.loads(ws.recv()).get('params',{}).get('event',{})
            if event.get('extensionKind')=='Flutter.Frame': frames.append(event['extensionData'])
        except websocket.WebSocketTimeoutException: continue
        except Exception: return
threading.Thread(target=read,daemon=True).start()
out={}
def measure(name):
    time.sleep(3); frames.clear(); time.sleep(5)
    data=frames.copy(); values=[x['raster']/1000 for x in data]
    out[name]={'seconds':5,'frames':len(data),'raster_mean_ms':statistics.mean(values) if values else None}
    Path('D:/APP/docs/polish/power-profile.json').write_text(json.dumps(out,indent=2))
    print(name,out[name],flush=True)
for _ in range(3): qa.tap('Library'); time.sleep(1)
measure('visible_cup')
qa.adb('shell','input','swipe',540,1800,540,700,350)
measure('cup_offscreen')
qa.tap('Library'); time.sleep(2); qa.tap('Settings'); time.sleep(2); measure('library_hidden')
qa.tap('Library'); time.sleep(2)
for _ in range(3): qa.tap('Library'); time.sleep(1)
qa.adb('shell','dumpsys','battery','unplug');qa.adb('shell','cmd','power','set-mode',1)
measure('battery_saver')
qa.adb('shell','cmd','power','set-mode',0);qa.adb('shell','dumpsys','battery','reset')
qa.adb('shell','input','keyevent',3);measure('background')
qa.adb('shell','am','start','-n',qa.PACKAGE+'/.MainActivity')
qa.adb('shell','settings','put','global','transition_animation_scale','0')
measure('system_reduce_motion')
qa.adb('shell','settings','delete','global','transition_animation_scale')
Path('D:/APP/docs/polish/power-profile.json').write_text(json.dumps(out,indent=2))
ws.close()
