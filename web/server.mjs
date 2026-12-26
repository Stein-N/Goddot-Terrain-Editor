// Zeigt den Web-Editor aus release/web im lokalen Netz, damit man ihn auf dem Tablet testen kann.
// Aufruf: node web/server.mjs [Port]
// Nur zum Testen zu Hause: Der Server gibt nur release/web und die Icons des Addons heraus und nimmt keine Dateien an.
// Vorher bauen: godot --headless --path . --export-release Web release/web/index.html
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { networkInterfaces } from 'node:os';
import { dirname, extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const PROJEKT = join(dirname(fileURLToPath(import.meta.url)), '..');
const ORDNER = join(PROJEKT, 'release', 'web');
const ICONS = join(PROJEKT, 'addons', 'terrain_editor', 'icons');
const PORT = Number(process.argv[2] || process.env.PORT || 8060);
const ARTEN = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm', '.svg': 'image/svg+xml', '.png': 'image/png' };
const gepackt = new Map(); // Datei -> [Kennung, Inhalt], denn die Engine ist 32 MB gross.

createServer(async (frage, antwort) => {
	let pfad;
	try {
		pfad = decodeURIComponent(new URL(frage.url, 'http://x').pathname);
	} catch {
		antwort.writeHead(400).end();
		return;
	}
	if (frage.method === 'POST' && pfad === '/meldung') {
		let text = '';
		for await (const stueck of frage) {
			text += stueck;
			if (text.length > 4000) break;
		}
		console.log(`[${new Date().toLocaleTimeString('de-DE')}] ${frage.socket.remoteAddress}: ${text.slice(0, 1600).replace(/[\x00-\x1f\x7f]+/g, ' ')}`);
		antwort.writeHead(204).end();
		return;
	}
	const icon = pfad.startsWith('/icons/') && pfad.endsWith('.svg');
	const wurzel = icon ? ICONS : ORDNER;
	const datei = normalize(join(wurzel, icon ? pfad.slice(7) : pfad === '/' ? 'index.html' : pfad));
	if (!['GET', 'HEAD'].includes(frage.method) || !datei.startsWith(wurzel + sep)) {
		antwort.writeHead(403).end();
		return;
	}
	try {
		let inhalt = await readFile(datei);
		const kopf = { 'Content-Type': ARTEN[extname(datei)] || 'application/octet-stream', 'Cache-Control': 'no-cache' };
		if (/\bgzip\b/.test(frage.headers['accept-encoding'] || '') && /\.(html|js|wasm|svg)$/.test(datei)) {
			const kennung = inhalt.length + ':' + inhalt.subarray(-64).toString('hex');
			if (gepackt.get(datei)?.[0] !== kennung) gepackt.set(datei, [kennung, gzipSync(inhalt, { level: 6 })]);
			if (extname(datei) === '.wasm' || extname(datei) === '.js') inhalt = gepackt.get(datei)[1];
			else inhalt = gzipSync(inhalt);
			kopf['Content-Encoding'] = 'gzip';
		}
		kopf['Content-Length'] = inhalt.length;
		antwort.writeHead(200, kopf).end(frage.method === 'HEAD' ? undefined : inhalt);
	} catch {
		antwort.writeHead(404).end('Nicht gefunden');
	}
}).listen(PORT, '0.0.0.0', () => {
	console.log(`Hier:       http://localhost:${PORT}`);
	for (const netz of Object.values(networkInterfaces()).flat()) {
		if (netz.family === 'IPv4' && !netz.internal) console.log(`Im Netz:    http://${netz.address}:${PORT}`);
	}
});
