// Generează ios/MindStorm/Resources/<cod>.lproj/InfoPlist.strings din cheia notif_text (27 de limbi).
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs';
const codes = readdirSync('i18n').filter(f => f.endsWith('.json')).map(f => f.slice(0, -5));
const q = s => s.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, ' ');
for (const c of codes) {
  const d = JSON.parse(readFileSync(`i18n/${c}.json`, 'utf8'));
  const t = q(d.notif_text || JSON.parse(readFileSync('i18n/en.json', 'utf8')).notif_text);
  const dir = `ios/MindStorm/Resources/${c}.lproj`;
  mkdirSync(dir, { recursive: true });
  writeFileSync(`${dir}/InfoPlist.strings`, `"NSMicrophoneUsageDescription" = "${t}";\n"NSSpeechRecognitionUsageDescription" = "${t}";\n`);
}
console.log(codes.length + ' limbi');
