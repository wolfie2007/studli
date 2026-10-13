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
            m=json.loads(ws.recv())
            event=m.get('params',{}).get('event',{})
            if event.get('extensionKind')=='Flutter.Frame': frames.append(event['extensionData'])
        except websocket.WebSocketTimeoutException: continue
        except Exception: return
threading.Thread(target=read,daemon=True).start()
qa.tap('Settings'); time.sleep(1)
frames.clear()
for _ in range(3):
    qa.adb('shell','input','swipe',850,300,220,300,350)
    time.sleep(.7)
    qa.adb('shell','input','swipe',220,300,850,300,350)
    time.sleep(.7)
time.sleep(1.2)
swipes=frames.copy(); frames.clear()
qa.tap('Settings'); time.sleep(.7); frames.clear()
for _ in range(3):
    qa.adb('shell','input','swipe',540,1800,540,700,650)
    time.sleep(.5)
for _ in range(3):
    qa.adb('shell','input','swipe',540,700,540,1800,650)
    time.sleep(.5)
time.sleep(1.2)
scroll=frames.copy()
def stats(data):
    result={'frames':len(data),'budget_ms':1000/60}
    for key in ('build','raster'):
        values=sorted(x[key]/1000 for x in data)
        if values: result[key]={'mean':statistics.mean(values),'p90':values[round((len(values)-1)*.9)],'p99':values[round((len(values)-1)*.99)],'worst':max(values)}
    result['missed_budget_frames']=sum(max(x['build'],x['raster'])>1000000/60 for x in data)
    return result
out={'method':'Flutter.Frame native FrameTiming events; 60Hz budget; three left/right root swipe pairs and three down/up Settings scroll pairs; profile; API35 emulator','tab_swipes':stats(swipes),'long_scroll':stats(scroll),'raw':{'tab_swipes':swipes,'long_scroll':scroll}}
Path('D:/APP/docs/polish/'+sys.argv[2]+'.json').write_text(json.dumps(out,indent=2))
print(json.dumps({k:v for k,v in out.items() if k!='raw'},indent=2)); ws.close()



