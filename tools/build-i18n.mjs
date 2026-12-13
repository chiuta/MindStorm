// MINDSTORM — i18n check + generator (Node >= 24, no dependencies).
// Usage: node tools/build-i18n.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const LANGS = [
  ['en', 'English'], ['ro', 'Română'], ['fr', 'Français'], ['it', 'Italiano'], ['es', 'Español'],
  ['pt', 'Português'], ['de', 'Deutsch'], ['hu', 'Magyar'], ['bg', 'Български'], ['cs', 'Čeština'],
  ['el', 'Ελληνικά'], ['hr', 'Hrvatski'], ['mk', 'Македонски'], ['pl', 'Polski'], ['ru', 'Русский'],
  ['sk', 'Slovenčina'], ['sr', 'Српски'], ['uk', 'Українська'], ['tr', 'Türkçe'], ['sq', 'Shqip'],
  ['hy', 'Հայերեն'], ['eo', 'Esperanto'], ['la', 'Latina'], ['crh', 'Qırımtatarca'],
  ['rmy', 'Romani'], ['rue', 'Русиньскый'], ['yi', 'ייִדיש'],
];
const RTL = new Set(['yi']);
// Acoperirea recunoașterii vocale — trebuie să coincidă cu Models.catalog și core/Recog.kt (verificat de testul Kotlin și de scriptul de mai jos).
const VOSK = ['en', 'fr', 'it', 'es', 'pt', 'de', 'ru', 'uk', 'tr', 'cs', 'pl', 'eo'];
const WHISPER = ['ro', 'hu', 'bg', 'hr', 'mk', 'sk', 'sr', 'sq', 'hy', 'el', 'la', 'yi'];
const APPROX = ['crh', 'rmy', 'rue'];
const nameOf = (c) => LANGS.find((l) => l[0] === c)[1];
const list = (a) => a.map(nameOf).join(', ');
const langsText = (s) => s.replace('%1$s', list(VOSK)).replace('%2$s', list(WHISPER)).replace('%3$s', list(APPROX));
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

// 1. app assets (everything except site/guide keys; s_d1..s_d4 are the demo-mode sample notes)
const outDir = join(root, 'app/src/main/assets/i18n');
mkdirSync(outDir, { recursive: true });
for (const [c] of LANGS) {
  const o = Object.fromEntries(Object.entries(data[c]).filter(([k]) => (!k.startsWith('s_') || /^s_d[1-4]$/.test(k)) && !k.startsWith('g_')));
  writeFileSync(join(outDir, c + '.json'), JSON.stringify(o, null, 1) + '\n');
}

// 2. READMEs
const REPO = 'https://github.com/chiuta/MindStorm';
const switcher = (cur) => LANGS.map(([c, n]) => c === cur ? `**${n}**` : `[${n}](${c === 'en' ? 'README.md' : `README.${c}.md`})`).join(' · ');
// Signing section: English for all languages except Romanian.
const SIGN = {en: "## Signing the Android APK\n\nRelease APKs are signed **only** with a private key read from environment variables (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). Without them the build is signed with the Android debug key and named `mindstorm-test-INSECURE.apk`: never distribute it. No key is kept in the repository.\n\n1. Generate a key once and keep it and its passwords safe, outside the repo: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`\n2. Add repository secrets (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (output of `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. A `v*` tag without them fails.\n3. Publish the certificate SHA-256 fingerprint (shown in the job summary, from `apksigner verify --print-certs`) so anyone can verify the APK.\n\nAPKs previously signed with the old public key (now removed) must be uninstalled and installed again once.\n", ro: "## Semnarea APK-ului Android\n\nAPK-urile de release se semneaz\u0103 **doar** cu o cheie privat\u0103, citit\u0103 din variabile de mediu (`MINDSTORM_KEYSTORE`, `MINDSTORM_STORE_PASS`, `MINDSTORM_KEY_PASS`, `MINDSTORM_KEY_ALIAS`). F\u0103r\u0103 ele, build-ul se semneaz\u0103 cu cheia debug Android \u0219i se nume\u0219te `mindstorm-test-INSECURE.apk`: nu \u00eel distribui. \u00cen repo nu se p\u0103streaz\u0103 nicio cheie.\n\n1. Genereaz\u0103 cheia o singur\u0103 dat\u0103 \u0219i p\u0103streaz\u0103-o, cu parolele, \u00een siguran\u021b\u0103, \u00een afara repo-ului: `keytool -genkeypair -v -keystore mindstorm.jks -alias mindstorm -keyalg RSA -keysize 4096 -validity 10000`\n2. Adaug\u0103 secretele repo-ului (Settings, Secrets and variables, Actions): `ANDROID_KEYSTORE_B64` (rezultatul `base64 -w0 mindstorm.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Un tag `v*` f\u0103r\u0103 ele e\u0219ueaz\u0103.\n3. Public\u0103 amprenta SHA-256 a certificatului (apare \u00een sumarul jobului, din `apksigner verify --print-certs`), ca oricine s\u0103 verifice APK-ul.\n\nAPK-urile semnate \u00eenainte cu vechea cheie public\u0103 (acum scoas\u0103) trebuie dezinstalate \u0219i reinstalate o dat\u0103.\n"};
const readme = (c) => {
  const t = data[c];
  const d = RTL.has(c) ? ' dir="rtl"' : '';
  const body = [
    `# MINDSTORM`, '', `> ${t.s_tagline}`, '', switcher(c), '',
    `<div${d}>`, '', t.s_lead, '',
    `**[${t.s_dl}](${REPO}/releases/latest/download/mindstorm.apk)** · **[${t.s_ios_dl}](${REPO}/releases/latest/download/mindstorm.ipa)** · [${t.s_src}](${REPO})`, '',
    `**[${t.g_title}](${c === 'en' ? 'GUIDE.md' : `GUIDE.${c}.md`})** · **[▶ ${t.g_video}](docs/video/${c}.mp4)**`, '',
    `## ${t.s_h_feat}`, '',
    ...[1, 2, 3, 4, 5, 6].map((i) => `- **${t['s_f' + i + 't']}** — ${t['s_f' + i + 'd']}`), '',
    `## ${t.s_h_how}`, '', `1. ${t.s_step1}`, `2. ${t.s_step2}`, `3. ${t.s_step3}`, '',
    `## ${t.s_h_langs}`, '', langsText(t.s_langs), '',
    `## ${t.s_h_privacy}`, '', t.s_privacy, '',
    `## ${t.s_h_clean}`, '', t.s_clean, '', `*${t.s_mt}*`, '', SIGN[c === 'ro' ? 'ro' : 'en'], `---`, t.s_foot, '', `</div>`, '',
  ];
  return body.join('\n');
};
for (const [c] of LANGS) writeFileSync(join(root, c === 'en' ? 'README.md' : `README.${c}.md`), readme(c));

// 3. presentation page
const SITE_APP = ['imp_important', 'imp_principle', 'imp_trial', 'kind_decision', 'kind_decision_pl', 'kind_action', 'kind_action_pl', 'kind_risk', 'kind_note', 'rep_by_importance', 'rep_transcript', 'exp_md', 'exp_zip'];
const tiers = Object.fromEntries([...VOSK.map((c) => [c, 'live']), ...WHISPER.map((c) => [c, 'near']), ...APPROX.map((c) => [c, 'approx'])]);
const site = Object.fromEntries(LANGS.map(([c]) => [c, Object.fromEntries(Object.entries(data[c]).filter(([k]) => k.startsWith('s_') || k.startsWith('g_') || SITE_APP.includes(k)).map(([k, v]) => [k, k === 's_langs' ? langsText(v) : v]))]));
if (new Set([...VOSK, ...WHISPER, ...APPROX]).size !== LANGS.length) { console.error('coverage lists do not cover all languages'); process.exit(1); }
const tpl = readFileSync(join(root, 'tools/site.template.html'), 'utf8');
const html = tpl
  .replace('/*__LANGS__*/', JSON.stringify(LANGS))
  .replace('/*__TIERS__*/', JSON.stringify(tiers))
  .replace('/*__LANGCODES__*/', JSON.stringify(LANGS.map((l) => l[0])))
  .replace('/*__RTL__*/', JSON.stringify([...RTL]))
  .replace('/*__I18N__*/', JSON.stringify(site).replace(/</g, '\\u003c'))
  .replaceAll('__REPO__', REPO);

function withCsp(h) {
  const hs = [...h.matchAll(/<script(?![^>]*\bsrc=)([^>]*)>([\s\S]*?)<\/script>/g)]
    .filter((m) => !/ld\+json/.test(m[1]))
    .map((m) => `'sha256-${createHash('sha256').update(m[2], 'utf8').digest('base64')}'`);
  return h.replace('__CSP_SCRIPT__', [...new Set(hs)].join(' '));
}
const htmlDocs = withCsp(html.replaceAll('__ASSETS__', ''));
const htmlRoot = withCsp(html.replaceAll('__ASSETS__', 'docs/'));
mkdirSync(join(root, 'docs'), { recursive: true });
writeFileSync(join(root, 'docs/index.html'), htmlDocs);
// Pages poate servi din rădăcină (CNAME-ul e acolo) sau din docs/: aceeași pagină în ambele locuri.
writeFileSync(join(root, 'index.html'), htmlRoot);
console.log(`ok: ${LANGS.length} languages, ${keys.length} keys each`);

// 4. User guide in 27 languages: GUIDE.<code>.md (repo root) + docs/guide/<code>.html (with real screenshots and the video)
const SHOTS = ['home', 'new', 'live', 'session', 'importance', 'speaker', 'export', 'settings', 'settings2'];
const HEAD = { home: null, new: 'new_session', live: 'rec_start', session: 'view_time', importance: 'view_importance', speaker: 'view_speaker', export: 'export', settings: 'settings', settings2: 'set_model' };
const lex = JSON.parse(readFileSync(join(root, 'shared/lexicon.json'), 'utf8'));
const lexOf = (c) => lex.voice[c] || lex.voice[c.slice(0, 2)] || lex.voice.en;
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
mkdirSync(join(root, 'docs/guide'), { recursive: true });
for (const [c] of LANGS) {
  const t = data[c];
  const ex = lexOf(c).example || '';
  const head = (k) => (HEAD[k] ? t[HEAD[k]] : 'MINDSTORM');
  // Markdown
  const md = [`# ${t.g_title} — MINDSTORM`, '', t.g_intro, '',
    `**[▶ ${t.g_video}](docs/video/${c}.mp4)**`, ''];
  SHOTS.forEach((k, i) => {
    md.push(`## ${i + 1}. ${head(k)}`, '', t['g_c_' + k], '',
      `<img src="docs/shots/android/${c}-${k}.webp" width="240" alt="Android"> <img src="docs/shots/ios/${c}-${k}.webp" width="240" alt="iPhone">`, '');
  });
  md.push(`## ${t.set_voice}`, '', t.set_voice_hint, '', ex ? `> ${ex}` : '', '');
  writeFileSync(join(root, c === 'en' ? 'GUIDE.md' : `GUIDE.${c}.md`), md.join('\n'));
  // HTML
  const steps = SHOTS.map((k, i) => `<section class="step"><div><h2><span class="n">${i + 1}</span>${esc(head(k))}</h2><p>${esc(t['g_c_' + k])}</p></div>` +
    `<div class="pair"><figure><img loading="lazy" onerror="this.parentNode.remove()" src="../shots/android/${c}-${k}.webp" alt="Android — ${esc(t['g_c_' + k])}"><figcaption>ANDROID</figcaption></figure>` +
    `<figure><img loading="lazy" onerror="this.parentNode.remove()" src="../shots/ios/${c}-${k}.webp" alt="iPhone — ${esc(t['g_c_' + k])}"><figcaption>IPHONE</figcaption></figure></div></section>`).join('\n');
  const alt = LANGS.map(([x]) => `<link rel="alternate" hreflang="${x}" href="${x}.html">`).join('\n');
  const opts = LANGS.map(([x, n]) => `<option value="${x}"${x === c ? ' selected' : ''}>${esc(n)}</option>`).join('');
  const page = readFileSync(join(root, 'tools/guide.template.html'), 'utf8')
    .replaceAll('__LANGCODE__', c).replaceAll('__LANG__', c).replace('__DIR__', RTL.has(c) ? 'rtl' : 'ltr')
    .replaceAll('__TITLE__', esc(t.g_title)).replaceAll('__INTRO__', esc(t.g_intro)).replace('__ALT__', alt)
    .replace('__OPTIONS__', opts).replace('__STEPS__', steps).replace('__VOICE_H__', esc(t.set_voice))
    .replace('__VOICE_P__', esc(t.set_voice_hint)).replace('__EXAMPLE__', esc(ex)).replace('__HOME__', '../index.html')
    .replaceAll('__REPO__', REPO);
  writeFileSync(join(root, 'docs/guide', c + '.html'), page);
}
console.log('guide: ' + LANGS.length + ' pages');
