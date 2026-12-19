// Tutorial video per language, built from the real screenshots (docs/shots) with headless Chrome + ffmpeg.
// Usage: node tools/make-videos.mjs [code ...]   (default: all 27). Needs google-chrome and ffmpeg.
import { readFileSync, writeFileSync, mkdirSync, existsSync, rmSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const LANGS = ['en', 'ro', 'fr', 'it', 'es', 'pt', 'de', 'hu', 'bg', 'cs', 'el', 'hr', 'mk', 'pl', 'ru', 'sk', 'sr', 'uk', 'tr', 'sq', 'hy', 'eo', 'la', 'crh', 'rmy', 'rue', 'yi'];
const SHOTS = ['home', 'new', 'live', 'session', 'importance', 'speaker', 'export', 'settings', 'settings2', 'vault', 'vaultnote', 'vaultgraph', 'vaultopts', 'vaultcmd', 'vaultview'];
const HEAD = { home: null, new: 'new_session', live: 'rec_start', session: 'view_time', importance: 'view_importance', speaker: 'view_speaker', export: 'export', settings: 'settings', settings2: 'set_model', vault: 'v_vault', vaultnote: 'v_preview', vaultgraph: 'v_graph', vaultopts: 'v_options', vaultcmd: 'v_commands', vaultview: 'c_view_table' };
const args = process.argv.slice(2);
const want = args.length ? args : LANGS;
// Fără argumente: împarte limbile în procese paralele (JOBS, implicit 9), fiecare cu propriul director temporar.
if (!args.length) {
  const { spawn } = await import('node:child_process');
  const jobs = Number(process.env.JOBS || 9);
  const groups = Array.from({ length: jobs }, (_, i) => LANGS.filter((_, j) => j % jobs === i)).filter((g) => g.length);
  const codes = await Promise.all(groups.map((g) => new Promise((res) => spawn('node', [fileURLToPath(import.meta.url), ...g], { stdio: 'inherit' }).on('exit', res))));
  process.exit(codes.some((c) => c) ? 1 : 0);
}
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const css = `*{box-sizing:border-box}html,body{margin:0;width:1280px;height:720px;overflow:hidden}
body{font-family:"Noto Sans","DejaVu Sans","Liberation Sans",sans-serif;color:#f3eeff;background:radial-gradient(800px 560px at 85% -10%,#4a2bb0cc,transparent 60%),radial-gradient(700px 500px at -10% 90%,#0e8c76aa,transparent 60%),#0d0722;display:flex;align-items:center;padding:0 70px;gap:50px}
.t{flex:1 1 0}.n{display:inline-grid;place-items:center;width:54px;height:54px;border-radius:50%;background:linear-gradient(135deg,#7c4dff,#5E35B1);font-weight:800;font-size:26px}
h2{font-size:44px;margin:16px 0 12px;line-height:1.15}p{font-size:31px;line-height:1.45;margin:0;opacity:.92}
.ph{display:flex;gap:26px}.ph img{height:620px;border-radius:34px;border:2px solid #ffffff30;box-shadow:0 20px 60px #000a;display:block}
.logo{position:absolute;left:70px;top:26px;font-weight:800;letter-spacing:.18em;font-size:22px;opacity:.8}
.c{justify-content:center;text-align:center;flex-direction:column;gap:18px}.c h1{font-size:96px;letter-spacing:.14em;margin:0}.c .s{font-size:36px;opacity:.9;max-width:980px}.c .b{font-size:26px;opacity:.75}`;
const page = (dir, body) => `<!doctype html><html dir="${dir}"><meta charset="utf-8"><style>${css}</style><body${body.cls ? ` class="${body.cls}"` : ''}>${body.html}</body></html>`;
const sh = (url, file) => execFileSync('google-chrome', ['--headless=new', '--no-sandbox', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', '--window-size=1280,720', `--screenshot=${file}`, url], { stdio: 'ignore' });

for (const c of want) {
  const t = JSON.parse(readFileSync(join(root, 'i18n', c + '.json'), 'utf8'));
  const dir = c === 'yi' ? 'rtl' : 'ltr';
  const tmp = join(root, '.video-tmp', c);
  mkdirSync(join(root, '.video-tmp'), { recursive: true });
  rmSync(tmp, { recursive: true, force: true });
  mkdirSync(tmp, { recursive: true });
  const frames = []; // [png, seconds]
  const add = (name, html, cls, secs) => {
    const f = join(tmp, name + '.html');
    writeFileSync(f, page(dir, { html, cls }));
    sh('file://' + f, join(tmp, name + '.png'));
    frames.push([join(tmp, name + '.png'), secs]);
  };
  add('00', `<h1>MINDSTORM</h1><div class="s">${esc(t.s_tagline)}</div><div class="b">${esc(t.g_title)} · Android · iPhone · 27</div>`, 'c', 4);
  SHOTS.forEach((k, i) => {
    const a = join(root, `docs/shots/android/${c}-${k}.webp`), b = join(root, `docs/shots/ios/${c}-${k}.webp`);
    const imgs = [a, b].filter(existsSync).map((p) => `<img src="file://${p}">`).join('');
    const head = HEAD[k] ? t[HEAD[k]] : 'MINDSTORM';
    const cap = t['g_c_' + k];
    add(String(i + 1).padStart(2, '0'), `<div class="logo">MINDSTORM</div><div class="t"><span class="n">${i + 1}</span><h2>${esc(head)}</h2><p>${esc(cap)}</p></div><div class="ph">${imgs}</div>`, '', Math.max(4.2, Math.min(8, 2.6 + cap.length / 17)));
  });
  add('99', `<h1>MINDSTORM</h1><div class="s">${esc(t.s_dl)} · ${esc(t.s_ios_dl)}</div><div class="b">github.com/chiuta/MindStorm · Apache-2.0</div>`, 'c', 4);
  // ffmpeg: xfade chain
  const tr = 0.6;
  const args = ['-y', '-loglevel', 'error'];
  frames.forEach(([f, s]) => args.push('-loop', '1', '-framerate', '25', '-t', String(s + tr), '-i', f));
  let filt = '', last = '[0:v]', acc = 0;
  for (let i = 1; i < frames.length; i++) {
    acc += frames[i - 1][1];
    const out = i === frames.length - 1 ? '[v]' : `[x${i}]`;
    filt += `${last}[${i}:v]xfade=transition=fade:duration=${tr}:offset=${(acc).toFixed(2)}${out};`;
    last = out;
  }
  mkdirSync(join(root, 'docs/video'), { recursive: true });
  args.push('-filter_complex', filt.slice(0, -1), '-map', '[v]', '-c:v', 'libx264', '-preset', process.env.PRESET || 'veryfast', '-crf', '28', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', join(root, 'docs/video', c + '.mp4'));
  execFileSync('ffmpeg', args, { stdio: 'inherit' });
  rmSync(tmp, { recursive: true, force: true });
  console.log(c, 'ok');
}
try { rmSync(join(root, '.video-tmp'), { recursive: false }); } catch {}
