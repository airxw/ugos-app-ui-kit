// 通用 UI 截图器（CDP，无第三方依赖）。
// 用法：
//   node scripts/ui-shots.mjs --url <url> --out <dir> --name <file> [--width 1440] [--height 900]
//        [--theme light|dark] [--wait "<js expression>"] [--eval "<js>"] [--eval-wait "<js expression>"] [--headers <json>] [--exe <browser>]
// 退出码：0 成功；1 失败（页面未就绪 / 横向溢出 / 浏览器异常）。
import { spawn } from 'node:child_process';
import { mkdir, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { once } from 'node:events';

const argv = process.argv.slice(2);
const args = {};
for (let i = 0; i < argv.length; i += 2) {
  if (!argv[i]?.startsWith('--')) continue;
  args[argv[i].slice(2)] = argv[i + 1];
}

const url = args.url;
const outDir = args.out || 'docs/ui-shots';
const name = args.name || 'shot';
const width = Number(args.width || 1440);
const height = Number(args.height || 900);
const theme = args.theme || '';
const full = argv.includes('--full');
const waitExpr = args.wait || 'document.readyState === "complete"';
const evalExpr = args.eval || '';
const evalWait = args['eval-wait'] || '';
const delay = Number(args.delay || 300);
const headers = args.headers ? JSON.parse(args.headers) : (process.env.UI_SHOT_HEADERS ? JSON.parse(process.env.UI_SHOT_HEADERS) : null);
const exe = args.exe || process.env.MSEDGE || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const profile = join(process.env.TEMP || '.', 'ui-shot-' + Date.now() + '-' + Math.random().toString(36).slice(2, 8));

if (!url) { console.error('missing --url'); process.exit(1); }

const pause = ms => new Promise(r => setTimeout(r, ms));
let ws;
const proc = spawn(exe, [
  '--headless=new', '--disable-gpu', '--no-first-run', '--disable-extensions',
  '--hide-scrollbars', '--remote-debugging-port=0', '--user-data-dir=' + profile, 'about:blank'
], { stdio: ['ignore', 'ignore', 'pipe'] });

try {
  const port = await new Promise((resolve, reject) => {
    let data = '';
    const timer = setTimeout(() => reject(new Error('browser startup timeout')), 15000);
    proc.stderr.on('data', b => {
      data += b;
      const m = /DevTools listening on ws:\/\/127[.]0[.]0[.]1:(\d+)/.exec(data);
      if (m) { clearTimeout(timer); resolve(m[1]); }
    });
    proc.once('error', reject);
  });

  const targets = await (await fetch('http://127.0.0.1:' + port + '/json/list')).json();
  const page = targets.find(t => t.type === 'page');
  if (!page) throw new Error('no page target');
  ws = new WebSocket(page.webSocketDebuggerUrl);
  await once(ws, 'open');

  let id = 0;
  const pending = new Map();
  const exceptions = [];
  ws.onmessage = e => {
    const r = JSON.parse(e.data);
    if (r.method === 'Runtime.exceptionThrown') exceptions.push(r.params.exceptionDetails.text);
    const p = pending.get(r.id);
    if (!p) return;
    pending.delete(r.id);
    r.error ? p.reject(new Error(r.error.message)) : p.resolve(r.result);
  };
  const send = (method, params = {}) => new Promise((resolve, reject) => {
    pending.set(++id, { resolve, reject });
    ws.send(JSON.stringify({ id, method, params }));
  });
  const evaluate = async expression => {
    const r = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
    return r.result.value;
  };
  const waitFor = async expr => {
    for (let i = 0; i < 100; i++) {
      if (await evaluate(expr)) return;
      await pause(100);
    }
    throw new Error('page not ready: ' + expr);
  };

  await send('Runtime.enable');
  await send('Network.enable');
  if (headers) await send('Network.setExtraHTTPHeaders', { headers });
  await send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: width < 600 });
  await send('Page.navigate', { url });
  await waitFor(waitExpr || 'document.readyState === "complete"');
  if (evalExpr) {
    await evaluate(evalExpr);
    if (evalWait) await waitFor(evalWait);
  }
  if (theme) {
    await evaluate(`document.documentElement.setAttribute('data-theme', ${JSON.stringify(theme)}); true`);
  }
  await evaluate('document.fonts.ready.then(() => true)');
  await pause(delay);
  const overflow = await evaluate('document.documentElement.scrollWidth > innerWidth + 1');
  if (overflow) throw new Error('horizontal overflow at ' + width + 'px');
  if (exceptions.length) throw new Error(exceptions.join('; '));

  let clip;
  if (full) {
    const metrics = await send('Page.getLayoutMetrics');
    const size = metrics.cssContentSize || metrics.contentSize;
    clip = { x: 0, y: 0, width: Math.ceil(size.width), height: Math.ceil(size.height), scale: 1 };
  }
  const shot = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: !!full, ...(clip ? { clip } : {}) });
  await mkdir(outDir, { recursive: true });
  const file = join(outDir, name + '.png');
  await writeFile(file, Buffer.from(shot.data, 'base64'));
  console.log('OK ' + file + ' (' + width + 'x' + height + (theme ? ', ' + theme : '') + ')');
} finally {
  ws?.close();
  proc.kill();
}
