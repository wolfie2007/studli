import cv2, os
cap = cv2.VideoCapture(r'D:\APP\screenshots\launch.mp4')
n = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
fps = cap.get(cv2.CAP_PROP_FPS)
print('frames', n, 'fps', fps, 'duration', n / fps if fps else 0)
out = r'D:\APP\screenshots\frames'
os.makedirs(out, exist_ok=True)
i = 0
while True:
    ok, frame = cap.read()
    if not ok:
        break
    cv2.imwrite(os.path.join(out, f'f_{i:03d}.png'), frame)
    i += 1
print('written', i)
