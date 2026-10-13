"""Create local, disposable study material for the isolated Android QA emulator."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from reportlab.pdfgen import canvas

folder = Path('docs/studli-native-fixtures')
folder.mkdir(exist_ok=True)
pdf = canvas.Canvas(str(folder / 'Studli-QA.pdf'), pagesize=(420, 595), invariant=True)
for title, lines in [
    ('Binary trees', ['A binary tree has at most two children per node.', 'In-order traversal visits left, root, then right.']),
    ('Mitochondria', ['Mitochondria convert glucose into usable energy.', 'ATP supplies energy for cellular activity.']),
]:
    pdf.setFont('Helvetica-Bold', 24)
    pdf.drawString(30, 520, title)
    pdf.setFont('Helvetica', 13)
    for index, line in enumerate(lines):
        pdf.drawString(30, 475 - index * 28, line)
    pdf.showPage()
pdf.save()
image = Image.new('RGB', (1000, 550), '#fffefc')
draw = ImageDraw.Draw(image)
heading = ImageFont.truetype('assets/fonts/CabinetGrotesk-800.ttf', 56)
body = ImageFont.truetype('assets/fonts/Satoshi-500.ttf', 34)
draw.text((50, 55), 'Deadlock revision', font=heading, fill='#191817')
for index, line in enumerate(['Four necessary conditions:', 'Mutual exclusion', 'Hold and wait', 'No preemption', 'Circular wait']):
    draw.text((50, 150 + index * 58), line, font=body, fill='#191817')
image.save(folder / 'Studli-QA-board.png')
