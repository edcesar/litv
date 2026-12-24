// Servidor de testes no PC: serve a interface (app/assets/www) e repassa as
// requisições para os sites em /proxy (no Android, isso é feito pela ponte nativa).
// Uso: node dev/server.mjs [porta]  ->  http://localhost:8765/
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'app', 'assets', 'www');
const port = Number(process.argv[2] || 8765);
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.wav': 'audio/wav', '.json': 'application/json' };

http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  if (url.pathname === '/proxy') {
    try {
      const headers = JSON.parse(url.searchParams.get('headers') || '{}');
      const r = await fetch(url.searchParams.get('url'), { headers: { 'User-Agent': 'LidraughtsLichessTV/1.0 (dev)', ...headers } });
      res.writeHead(r.status, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(await r.text());
    } catch (e) { res.writeHead(502); res.end(String(e)); }
    return;
  }
  const file = path.join(root, decodeURIComponent(url.pathname === '/' ? '/index.html' : url.pathname));
  if (!file.startsWith(root) || !fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': types[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
}).listen(port, () => console.log('http://localhost:' + port + '/'));
