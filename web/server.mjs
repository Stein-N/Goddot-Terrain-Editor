// Serves the web editor from release/web on the local network, so that it can be tested on the tablet.
// Usage: node web/server.mjs [port]
// Only for testing at home: the server only hands out release/web and the icons of the add-on and accepts no files.
// Build first: godot --headless --path . --export-release Web release/web/index.html
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { networkInterfaces } from 'node:os';
import { dirname, extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const PROJECT = join(dirname(fileURLToPath(import.meta.url)), '..');
const FOLDER = join(PROJECT, 'release', 'web');
const ICONS = join(PROJECT, 'addons', 'terrain_editor', 'icons');
const PORT = Number(process.argv[2] || process.env.PORT || 8060);
const KINDS = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm', '.svg': 'image/svg+xml', '.png': 'image/png' };
const packed = new Map(); // File -> [ident, content], because the engine is 32 MB in size.

createServer(async (request, response) => {
	let path;
	try {
		path = decodeURIComponent(new URL(request.url, 'http://x').pathname);
	} catch {
		response.writeHead(400).end();
		return;
	}
	if (request.method === 'POST' && path === '/message') {
		let text = '';
		for await (const piece of request) {
			text += piece;
			if (text.length > 4000) break;
		}
		console.log(`[${new Date().toLocaleTimeString('de-DE')}] ${request.socket.remoteAddress}: ${text.slice(0, 1600).replace(/[\x00-\x1f\x7f]+/g, ' ')}`);
		response.writeHead(204).end();
		return;
	}
	const icon = path.startsWith('/icons/') && path.endsWith('.svg');
	const root = icon ? ICONS : FOLDER;
	const file = normalize(join(root, icon ? path.slice(7) : path === '/' ? 'index.html' : path));
	if (!['GET', 'HEAD'].includes(request.method) || !file.startsWith(root + sep)) {
		response.writeHead(403).end();
		return;
	}
	try {
		let content = await readFile(file);
		const head = { 'Content-Type': KINDS[extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-cache' };
		if (/\bgzip\b/.test(request.headers['accept-encoding'] || '') && /\.(html|js|wasm|svg)$/.test(file)) {
			const ident = content.length + ':' + content.subarray(-64).toString('hex');
			if (packed.get(file)?.[0] !== ident) packed.set(file, [ident, gzipSync(content, { level: 6 })]);
			if (extname(file) === '.wasm' || extname(file) === '.js') content = packed.get(file)[1];
			else content = gzipSync(content);
			head['Content-Encoding'] = 'gzip';
		}
		head['Content-Length'] = content.length;
		response.writeHead(200, head).end(request.method === 'HEAD' ? undefined : content);
	} catch {
		response.writeHead(404).end('Not found');
	}
}).listen(PORT, '0.0.0.0', () => {
	console.log(`Here:       http://localhost:${PORT}`);
	for (const net of Object.values(networkInterfaces()).flat()) {
		if (net.family === 'IPv4' && !net.internal) console.log(`Network:    http://${net.address}:${PORT}`);
	}
});
