// One source for the painted mark, SVG layers and Android adaptive foreground.
const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '..');
const ink = '#191817';
const paper = '#FFFEFC';
const ribbon = 'M100 16 C79 9 50 19 41 40 C30 63 51 73 74 84 C88 91 94 98 90 109 C86 119 73 124 59 128 C57 134 57 142 57 150 L67 145 L77 150 L77 137 C97 129 108 116 105 102 C102 85 88 78 69 68 C55 61 49 54 53 44 C58 29 79 22 97 29 Z';
const data = {
  'logo-book': [
    {d: 'M45 40 Q83 33 124 41 L124 135 Q83 143 45 134 Z', fill: paper, stroke: ink, 'stroke-width': '2.3'},
    {d: 'M39 33 Q77 25 118 33 L117 126 Q79 135 40 126 Z', fill: paper, stroke: ink, 'stroke-width': '2.7'},
    {d: 'M39 33 Q44 31 52 31 L52 129 L40 126 Z', fill: ink, stroke: 'none'},
    {d: 'M45 38 L45 120', fill: 'none', stroke: paper, 'stroke-width': '1.2'},
  ],
  'logo-ribbon': [
    {d: ribbon, fill: '#EB603C', stroke: ink, 'stroke-width': '2.4'},
    {d: 'M52 37 Q58 29 68 25', fill: 'none', stroke: paper, 'stroke-width': '1.1', opacity: '.65'},
  ],
  mask: 'M99 23 C73 14 47 29 47 48 C47 69 95 76 97 102 C99 120 77 129 67 134 L67 146',
};
const escape = s => s.replace(/&/g, '&amp;').replace(/"/g, '&quot;');
for (const name of ['logo-book', 'logo-ribbon']) {
  const paths = data[name].map(attrs => '<path ' + Object.entries(attrs).map(([k,v]) => `${k}="${escape(v)}"`).join(' ') + ' stroke-linecap="round" stroke-linejoin="round"/>').join('');
  fs.writeFileSync(path.join(root, `assets/studli/${name}.svg`), `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 160">${paths}</svg>\n`);
}
fs.writeFileSync(path.join(root, 'assets/studli/logo-paths.json'), JSON.stringify(data) + '\n');
const colors = c => c === 'none' ? '#00000000' : c;
const paths = [...data['logo-book'], ...data['logo-ribbon']].map(p => `<path android:pathData="${p.d}" android:fillColor="${colors(p.fill)}" android:strokeColor="${colors(p.stroke)}" android:strokeWidth="${p['stroke-width'] || 0}" android:strokeAlpha="${p.opacity || 1}" android:strokeLineCap="round" android:strokeLineJoin="round"/>`).join('\n');
const res = path.join(root, 'android/app/src/main/res/drawable');
// The 0.69 scale keeps the entire narrow mark inside Android's central 66dp circle.
fs.writeFileSync(path.join(res, 'studli_mark.xml'), `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="160" android:viewportHeight="160"><group android:scaleX="0.69" android:scaleY="0.69" android:translateX="23.765" android:translateY="23.075">${paths}</group></vector>\n`);
// A separate, solid S-ribbon reads at notification size without page-line noise.
fs.writeFileSync(path.join(res, 'studli_notification.xml'), `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24"><path android:fillColor="#FFFFFFFF" android:pathData="M18.5,3.4 C13.3,0.8 5.1,3.1 4.3,8 C3.5,12.2 8.3,13.9 12.5,15.6 C15.5,16.8 16.2,18.2 14.3,19.1 C12.7,19.9 10.8,19.8 8.8,19.3 L8.8,23 L11,21.8 L13.2,23 L13.2,21.8 C18.5,21.7 21.3,17.1 17.2,13.8 C14.6,11.7 8.1,10.7 8.4,8.3 C8.7,5.7 13.3,4.5 17.2,6.4 Z"/></vector>\n`);
// Themed launchers use the same silhouette, centred in their own safe area.
fs.writeFileSync(path.join(res, 'studli_monochrome.xml'), `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="24" android:viewportHeight="24"><group android:scaleX="0.65" android:scaleY="0.65" android:translateX="4.2" android:translateY="4.2"><path android:fillColor="#FFFFFFFF" android:pathData="M18.5,3.4 C13.3,0.8 5.1,3.1 4.3,8 C3.5,12.2 8.3,13.9 12.5,15.6 C15.5,16.8 16.2,18.2 14.3,19.1 C12.7,19.9 10.8,19.8 8.8,19.3 L8.8,23 L11,21.8 L13.2,23 L13.2,21.8 C18.5,21.7 21.3,17.1 17.2,13.8 C14.6,11.7 8.1,10.7 8.4,8.3 C8.7,5.7 13.3,4.5 17.2,6.4 Z"/></group></vector>\n`);
