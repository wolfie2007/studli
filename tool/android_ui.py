"""Inspect and interact with Studli's isolated QA emulator by observed labels."""
import sys
import subprocess
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ADB = "D:/SDK/android/platform-tools/adb.exe"
def adb(*args):
    return subprocess.check_output([ADB, "-s", "emulator-5554", *args], encoding="utf-8", errors="replace")
def nodes():
    for attempt in range(3):
        adb("shell", "rm", "-f", "/sdcard/studli-ui.xml")
        adb("shell", "uiautomator", "dump", "/sdcard/studli-ui.xml")
        try:
            xml = adb("shell", "cat", "/sdcard/studli-ui.xml")
            current = list(ET.fromstring(xml).iter("node"))
            if len(current) < 2:
                continue
            Path("docs/studli-native-ui.xml").write_text(xml, encoding="utf-8")
            return current
        except subprocess.CalledProcessError:
            continue
    raise SystemExit("The Android surface is transitioning; inspect it again.")
action = sys.argv[1] if len(sys.argv) > 1 else "list"
if action == "list":
    for node in nodes():
        label = node.get("text") or node.get("content-desc")
        if label or node.get("class") == "android.widget.EditText":
            print(node.get("class"), repr(label), node.get("bounds"), "clickable=" + str(node.get("clickable")))
elif action == "tap":
    target = sys.argv[2]
    found = [n for n in nodes() if target in (n.get("text"), n.get("content-desc"))]
    if not found:
        raise SystemExit("No observed UI node with exact label: " + target)
    node = found[-1]
    x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
    print("Tap", repr(target), node.get("bounds"))
    print(adb("shell", "input", "tap", str((x1+x2)//2), str((y1+y2)//2)))
elif action == "back":
    print(adb("shell", "input", "keyevent", "4"))
elif action in ("type", "replace"):
    fields = [n for n in nodes() if n.get("class") == "android.widget.EditText"]
    node = fields[int(sys.argv[2])]
    x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
    print("Type in observed field", node.get("bounds"))
    adb("shell", "input", "tap", str((x1+x2)//2), str((y1+y2)//2))
    if action == "replace":
        adb("shell", "input", "keyevent", "123")
        existing = node.get("text") or ""
        if existing:
            adb("shell", "input", "keyevent", *(["67"] * len(existing)))
    print(adb("shell", "input", "text", sys.argv[3].replace(" ", "%s")))
elif action == "capture":
    name = sys.argv[2]
    assert re.fullmatch(r"[a-z0-9-]+", name)
    adb("shell", "screencap", "-p", "/sdcard/studli-test.png")
    print(adb("pull", "/sdcard/studli-test.png", "docs/studli-previews/"+name+".png"))
