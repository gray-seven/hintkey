// Headless Chrome renderer, no dependencies (Node 22+).
// node render.mjs jobs.json        jobs: [{url|file, out, w, h, scale?, wait?, transparent?, js?, dark?, full?, frames?:{n,fps,dir}}]
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync, readFileSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve, dirname } from 'node:path';
import { pathToFileURL } from 'node:url';
const jobs = JSON.parse(process.argv[2].endsWith('.json') ? readFileSync(process.argv[2]) : process.argv[2]);
const prof = mkdtempSync(join(tmpdir(), 'hk-render-'));
const port = 9400 + Math.floor(Math.random() * 400);
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, '--no-first-run', '--hide-scrollbars',
   '--allow-file-access-from-files', '--force-color-profile=srgb', 'about:blank'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let ok; for (let i = 0; i < 240 && !ok; i++) { try { ok = (await fetch(`http://127.0.0.1:${port}/json/version`)).ok } catch { await sleep(500) } }
let failed = 0;
for (const j of jobs) {
  try {
    const t = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: 'PUT' })).json();
    const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let id = 0; const pend = new Map(); let loaded; const onload = new Promise(r => loaded = r);
    ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id) { pend.get(d.id)?.(d); pend.delete(d.id) }
      else if (d.method === 'Page.loadEventFired') loaded();
      else if (d.method === 'Runtime.exceptionThrown') failed++, console.error('JS', d.params.exceptionDetails.exception?.description) };
    const send = (method, params = {}) => new Promise(r => { pend.set(++id, r); ws.send(JSON.stringify({ id, method, params })) });
    await send('Page.enable'); await send('Runtime.enable');
    await send('Emulation.setDeviceMetricsOverride', { width: j.w, height: j.h, deviceScaleFactor: j.scale ?? 1, mobile: !!j.mobile });
    const feats = [{ name: 'prefers-color-scheme', value: j.dark ? 'dark' : 'light' }]; if (j.reduce) feats.push({ name: 'prefers-reduced-motion', value: 'reduce' });
    await send('Emulation.setEmulatedMedia', { features: feats });
    if (j.transparent) await send('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });
    await send('Page.navigate', { url: j.url ?? pathToFileURL(resolve(j.file.split(/[?#]/)[0])).href + (j.file.match(/[?#].*/)?.[0] ?? '') });
    await Promise.race([onload, sleep(45000)]);
    await send('Runtime.evaluate', { expression: 'document.fonts.ready.then(()=>1)', awaitPromise: true });
    await sleep(j.wait ?? 200);
    if (j.js) { const r = await send('Runtime.evaluate', { expression: j.js, awaitPromise: true, returnByValue: true }); if (r.result?.result?.value !== undefined) console.log(j.out, JSON.stringify(r.result.result.value)); await sleep(j.after ?? 60) }
    const shot = async out => { const r = await send('Page.captureScreenshot', { format: out.endsWith('.jpg') ? 'jpeg' : 'png', ...(out.endsWith('.jpg') ? { quality: 84 } : {}), captureBeyondViewport: !!j.full,
        ...(j.full ? { clip: { x: 0, y: 0, width: j.w, height: (await send('Runtime.evaluate', { expression: 'document.documentElement.scrollHeight', returnByValue: true })).result.result.value, scale: 1 } } : {}) });
      mkdirSync(dirname(resolve(out)), { recursive: true }); writeFileSync(out, Buffer.from(r.result.data, 'base64')) };
    if (j.frames) { for (let f = 0; f < j.frames.n; f++) { await send('Runtime.evaluate', { expression: `window.seek(${f / j.frames.fps})` }); await shot(join(j.frames.dir, String(f).padStart(4, '0') + '.png')) } }
    else if (j.out) await shot(j.out);
    console.log('ok', j.out ?? j.frames?.dir); ws.close(); await fetch(`http://127.0.0.1:${port}/json/close/${t.id}`);
  } catch (e) { failed++; console.error('FAIL', j.out, e.message) }
}
chrome.kill(); await sleep(400); try { rmSync(prof, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 }) } catch {}
process.exit(failed ? 1 : 0);
