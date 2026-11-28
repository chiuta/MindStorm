// MINDSTORM — i18n check + generator (Node >= 24, no dependencies).
// Usage: node tools/build-i18n.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const LANGS = [
  ['en', 'English'], ['ro', 'Română'], ['fr', 'Français'], ['it', 'Italiano'], ['es', 'Español'],
  ['pt', 'Português'], ['de', 'Deutsch'], ['hu', 'Magyar'], ['bg', 'Български'], ['cs', 'Čeština'],
  ['el', 'Ελληνικά'], ['hr', 'Hrvatski'], ['mk', 'Македонски'], ['pl', 'Polski'], ['ru', 'Русский'],
  ['sk', 'Slovenčina'], ['sr', 'Српски'], ['uk', 'Українська'], ['tr', 'Türkçe'], ['sq', 'Shqip'],
  ['hy', 'Հայերեն'], ['eo', 'Esperanto'], ['la', 'Latina'], ['crh', 'Qırımtatarca'],
  ['rmy', 'Romani'], ['rue', 'Русинськый'], ['yi', 'ייִדיש'],
];
const RTL = new Set(['yi']);
const load = (c) => JSON.parse(readFileSync(join(root, 'i18n', c + '.json'), 'utf8'));
const data = Object.fromEntries(LANGS.map(([c]) => [c, load(c)]));
const ref = data.en, keys = Object.keys(ref);
const ph = (s) => (s.match(/%\d\$[ds]|%%/g) || []).sort().join(',');
let bad = 0;
for (const [c] of LANGS) {
  const d = data[c];
  for (const k of keys) {
    if (!(k in d)) { console.error(`${c}: missing ${k}`); bad++; }
    else if (ph(d[k]) !== ph(ref[k])) { console.error(`${c}: placeholder mismatch in ${k}`); bad++; }
  }
  for (const k of Object.keys(d)) if (!(k in ref)) { console.error(`${c}: extra ${k}`); bad++; }
}
if (bad) { console.error(`${bad} problem(s)`); process.exit(1); }

// 1. app assets (everything except site keys)
const outDir = join(root, 'app/src/main/assets/i18n');
mkdirSync(outDir, { recursive: true });
for (const [c] of LANGS) {
  const o = Object.fromEntries(Object.entries(data[c]).filter(([k]) => !k.startsWith('s_')));
  writeFileSync(join(outDir, c + '.json'), JSON.stringify(o, null, 1) + '\n');
}

// 2. READMEs
const REPO = 'https://github.com/chiuta/MindStorm';
const switcher = (cur) => LANGS.map(([c, n]) => c === cur ? `**${n}**` : `[${n}](${c === 'en' ? 'README.md' : `README.${c}.md`})`).join(' · ');
const readme = (c) => {
  const t = data[c];
  const d = RTL.has(c) ? ' dir="rtl"' : '';
  const body = [
    `# MINDSTORM`, '', `> ${t.s_tagline}`, '', switcher(c), '',
    `<div${d}>`, '', t.s_lead, '',
    `**[${t.s_dl}](${REPO}/releases/latest)** · [${t.s_src}](${REPO})`, '',
    `## ${t.s_h_feat}`, '',
    ...[1, 2, 3, 4, 5, 6].map((i) => `- **${t['s_f' + i + 't']}** — ${t['s_f' + i + 'd']}`), '',
    `## ${t.s_h_how}`, '', `1. ${t.s_step1}`, `2. ${t.s_step2}`, `3. ${t.s_step3}`, '',
    `## ${t.s_h_langs}`, '', t.s_langs, '',
    `## ${t.s_h_privacy}`, '', t.s_privacy, '',
    `## ${t.s_h_clean}`, '', t.s_clean, '', `*${t.s_mt}*`, '', `---`, t.s_foot, '', `</div>`, '',
  ];
  return body.join('\n');
};
for (const [c] of LANGS) writeFileSync(join(root, c === 'en' ? 'README.md' : `README.${c}.md`), readme(c));

// 3. presentation page
const site = Object.fromEntries(LANGS.map(([c]) => [c, Object.fromEntries(Object.entries(data[c]).filter(([k]) => k.startsWith('s_')))]));
const tpl = readFileSync(join(root, 'tools/site.template.html'), 'utf8');
const html = tpl
  .replace('/*__LANGS__*/', JSON.stringify(LANGS))
  .replace('/*__RTL__*/', JSON.stringify([...RTL]))
  .replace('/*__I18N__*/', JSON.stringify(site).replace(/</g, '\\u003c'))
  .replaceAll('__REPO__', REPO);
mkdirSync(join(root, 'docs'), { recursive: true });
writeFileSync(join(root, 'docs/index.html'), html);
console.log(`ok: ${LANGS.length} languages, ${keys.length} keys each`);
