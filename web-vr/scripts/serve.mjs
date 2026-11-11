import http from 'node:http';
import {readFile, stat} from 'node:fs/promises';
import path from 'node:path';
import {isIP} from 'node:net';
const root = path.resolve('dist');
const bindHost=process.env.VR_BIND_HOST || '127.0.0.1';
if(isIP(bindHost)!==4 || !/^(127\.0\.0\.1|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(bindHost)) throw new Error('VR_BIND_HOST must be localhost or a private LAN IPv4 address.');
const types = {'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.png':'image/png'};
const server = http.createServer(async (req,res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url,'http://localhost').pathname);
    const file = path.resolve(root,'.' + (pathname === '/' ? '/index.html' : pathname));
    if (!file.startsWith(root + path.sep)) {res.writeHead(403).end();return;}
    if (!(await stat(file)).isFile()) throw new Error('Not found');
    res.writeHead(200,{'Content-Type':types[path.extname(file)] || 'application/octet-stream','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});
    res.end(await readFile(file));
  } catch {res.writeHead(404).end('Not found');}
});
server.listen(Number(process.env.PORT || 4173),bindHost,()=>console.log('Open: http://' + bindHost + ':' + server.address().port));
