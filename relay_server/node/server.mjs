import http from "node:http";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath, pathToFileURL } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MAX_FRAME_BYTES = 65536;
const STALE_ROOM_MS = 15 * 60 * 1000;
const COMPRESSIBLE_EXTS = new Set([".html", ".js", ".mjs", ".css", ".json", ".svg", ".wasm", ".pck"]);

const MIME_TYPES = {
	".html": "text/html; charset=utf-8",
	".js": "application/javascript; charset=utf-8",
	".mjs": "application/javascript; charset=utf-8",
	".css": "text/css; charset=utf-8",
	".wasm": "application/wasm",
	".pck": "application/octet-stream",
	".png": "image/png",
	".jpg": "image/jpeg",
	".svg": "image/svg+xml",
	".ico": "image/x-icon",
	".json": "application/json; charset=utf-8",
	".audio.worklet.js": "application/javascript; charset=utf-8",
};

function encodeWsFrame(opcode, payloadBuf) {
	const len = payloadBuf.length;
	let header;
	if (len < 126) {
		header = Buffer.allocUnsafe(2);
		header[0] = 0x80 | opcode;
		header[1] = len;
	} else if (len < 65536) {
		header = Buffer.allocUnsafe(4);
		header[0] = 0x80 | opcode;
		header[1] = 126;
		header.writeUInt16BE(len, 2);
	} else {
		header = Buffer.allocUnsafe(10);
		header[0] = 0x80 | opcode;
		header[1] = 127;
		header.writeBigUInt64BE(BigInt(len), 2);
	}
	return Buffer.concat([header, payloadBuf]);
}

function sendWsText(client, text) {
	if (client.closed || client.socket.destroyed) return;
	client.socket.write(encodeWsFrame(0x1, Buffer.from(text, "utf8")));
}

function sendWsBinary(client, buf) {
	if (client.closed || client.socket.destroyed) return;
	client.socket.write(encodeWsFrame(0x2, buf));
}

function closeWsGraceful(client) {
	if (client.closed) return;
	client.closed = true;
	if (!client.socket.destroyed) {
		try {
			client.socket.end(encodeWsFrame(0x8, Buffer.alloc(0)));
		} catch {
			client.socket.destroy();
		}
	}
}

function generateRoomCode(rooms) {
	for (let attempt = 0; attempt < 40; attempt++) {
		let code = "";
		for (let i = 0; i < 4; i++) {
			code += CODE_ALPHABET[crypto.randomInt(CODE_ALPHABET.length)];
		}
		if (!rooms.has(code)) return code;
	}
	return crypto.randomBytes(3).toString("hex").toUpperCase();
}

export function createRelayServer(options = {}) {
	const webDir = options.webDir ?? process.env.OFFICE_KOMBAT_WEB_DIR ?? path.resolve(__dirname, "../../build/web");
	const rooms = new Map();
	const clients = new Set();

	function removeClientFromRoom(client, notifyPeer) {
		const code = client.roomCode;
		if (!code) return;
		client.roomCode = null;
		const role = client.role;
		client.role = null;

		const room = rooms.get(code);
		if (!room) return;
		const peer = role === "host" ? room.guest : room.host;
		rooms.delete(code);

		if (notifyPeer && peer && !peer.closed) {
			peer.roomCode = null;
			peer.role = null;
			sendWsText(peer, "PEER_LEFT");
		}
	}

	function handleControlText(client, text) {
		const msg = text.trim();
		if (msg === "HOST") {
			removeClientFromRoom(client, true);
			const code = generateRoomCode(rooms);
			rooms.set(code, { host: client, guest: null, updatedAt: Date.now() });
			client.roomCode = code;
			client.role = "host";
			sendWsText(client, `ROOM:${code}`);
			return;
		}

		if (msg.startsWith("JOIN:")) {
			const code = msg.slice(5).trim().toUpperCase();
			const room = rooms.get(code);
			if (!room || room.host.closed) {
				if (room) rooms.delete(code);
				sendWsText(client, "ERR:ROOM NOT FOUND");
				closeWsGraceful(client);
				return;
			}
			if (room.guest && !room.guest.closed) {
				sendWsText(client, "ERR:ROOM IS FULL");
				closeWsGraceful(client);
				return;
			}
			if (room.host === client) return;

			removeClientFromRoom(client, true);
			room.guest = client;
			room.updatedAt = Date.now();
			client.roomCode = code;
			client.role = "guest";

			sendWsText(room.host, "PAIRED");
			sendWsText(room.guest, "PAIRED");
			return;
		}

		if (msg === "PING_ROOM") {
			if (client.roomCode && rooms.has(client.roomCode)) {
				rooms.get(client.roomCode).updatedAt = Date.now();
			}
			sendWsText(client, "PONG_ROOM");
		}
	}

	function handleBinary(client, buf) {
		if (!client.roomCode) return;
		const room = rooms.get(client.roomCode);
		if (!room) return;
		room.updatedAt = Date.now();
		const peer = client.role === "host" ? room.guest : room.host;
		if (peer && !peer.closed) {
			sendWsBinary(peer, buf);
		}
	}

	const server = http.createServer((req, res) => {
		const isHead = req.method === "HEAD";
		const rawUrl = (req.url || "/").split("?")[0];
		if (rawUrl === "/health") {
			res.writeHead(200, {
				"Content-Type": "application/json; charset=utf-8",
				"Access-Control-Allow-Origin": "*",
			});
			res.end(isHead ? undefined : JSON.stringify({ ok: true, rooms: rooms.size, clients: clients.size }));
			return;
		}

		if (fs.existsSync(path.join(webDir, "index.html"))) {
			const safeRel = path.posix.normalize(rawUrl === "/" ? "/index.html" : rawUrl).replace(/^\/+/, "");
			if (!safeRel.startsWith("..")) {
				const fullPath = path.join(webDir, safeRel);
				if (fullPath.startsWith(webDir) && fs.existsSync(fullPath)) {
					const stat = fs.statSync(fullPath);
					if (stat.isFile()) {
						const ext = path.extname(fullPath).toLowerCase();
						const acceptEnc = String(req.headers["accept-encoding"] || "");
						const useGzip = COMPRESSIBLE_EXTS.has(ext) && /\bgzip\b/i.test(acceptEnc);
						if (ext === ".html") {
							let html = fs.readFileSync(fullPath, "utf8");
							const pckPath = path.join(webDir, "index.pck");
							const verStat = fs.existsSync(pckPath) ? fs.statSync(pckPath) : stat;
							const ver = Math.trunc(verStat.mtimeMs).toString(36);
							const bustScript =
								`<script>(function(){var v="${ver}",f=window.fetch;if(f){window.fetch=function(u,o){` +
								`if(typeof u==="string"&&/^index\\.(pck|wasm)(\\?|$)/.test(u)&&u.indexOf("v=")<0){` +
								`u+=(u.indexOf("?")<0?"?":"&")+"v="+v;}return f.call(this,u,o);};}})();</script>\n\t\t` +
								`<script src="index.js?v=${ver}"></script>`;
							html = html.replace('<script src="index.js"></script>', bustScript);
							const rawBuf = Buffer.from(html, "utf8");
							const htmlHeaders = {
								"Content-Type": MIME_TYPES[ext] || "text/html; charset=utf-8",
								"Cache-Control": "no-store, no-cache, must-revalidate",
							};
							if (useGzip) {
								const gzBuf = zlib.gzipSync(rawBuf, { level: zlib.constants.Z_BEST_SPEED });
								htmlHeaders["Content-Encoding"] = "gzip";
								htmlHeaders["Vary"] = "Accept-Encoding";
								htmlHeaders["Content-Length"] = gzBuf.length;
								res.writeHead(200, htmlHeaders);
								res.end(isHead ? undefined : gzBuf);
							} else {
								htmlHeaders["Content-Length"] = rawBuf.length;
								res.writeHead(200, htmlHeaders);
								res.end(isHead ? undefined : rawBuf);
							}
							return;
						}

						const etag = `W/"${stat.size.toString(16)}-${Math.trunc(stat.mtimeMs).toString(16)}"`;
						if (req.headers["if-none-match"] === etag) {
							res.writeHead(304, {
								"Cache-Control": "no-cache",
								"ETag": etag,
							});
							res.end();
							return;
						}
						const headers = {
							"Content-Type": MIME_TYPES[ext] || "application/octet-stream",
							"Cache-Control": "no-cache",
							"ETag": etag,
						};
						if (useGzip) {
							headers["Content-Encoding"] = "gzip";
							headers["Vary"] = "Accept-Encoding";
							res.writeHead(200, headers);
							if (isHead) {
								res.end();
							} else {
								fs.createReadStream(fullPath)
									.pipe(zlib.createGzip({ level: zlib.constants.Z_BEST_SPEED }))
									.pipe(res);
							}
							return;
						}
						headers["Content-Length"] = stat.size;
						res.writeHead(200, headers);
						if (isHead) {
							res.end();
						} else {
							fs.createReadStream(fullPath).pipe(res);
						}
						return;
					}
				}
			}
		}

		res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
		res.end(isHead ? undefined : "Office Kombat WebSocket Relay OK (connect via /ws)\n");
	});

	server.on("upgrade", (req, socket, head) => {
		const wsKey = req.headers["sec-websocket-key"];
		if (!wsKey || typeof wsKey !== "string") {
			socket.destroy();
			return;
		}

		const accept = crypto
			.createHash("sha1")
			.update(wsKey + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
			.digest("base64");

		socket.setNoDelay(true);
		socket.write(
			"HTTP/1.1 101 Switching Protocols\r\n" +
			"Upgrade: websocket\r\n" +
			"Connection: Upgrade\r\n" +
			`Sec-WebSocket-Accept: ${accept}\r\n\r\n`
		);

		const client = {
			socket,
			closed: false,
			roomCode: null,
			role: null,
			rxBuf: Buffer.alloc(0),
			fragOpcode: 0,
			fragChunks: [],
		};
		clients.add(client);

		const onData = (chunk) => {
			if (client.closed) return;
			client.rxBuf = Buffer.concat([client.rxBuf, chunk]);

			while (client.rxBuf.length >= 2) {
				const b0 = client.rxBuf[0];
				const b1 = client.rxBuf[1];
				const fin = (b0 & 0x80) !== 0;
				const opcode = b0 & 0x0f;
				const masked = (b1 & 0x80) !== 0;
				let payloadLen = b1 & 0x7f;
				let offset = 2;

				if (payloadLen === 126) {
					if (client.rxBuf.length < 4) break;
					payloadLen = client.rxBuf.readUInt16BE(2);
					offset = 4;
				} else if (payloadLen === 127) {
					if (client.rxBuf.length < 10) break;
					payloadLen = Number(client.rxBuf.readBigUInt64BE(2));
					offset = 10;
				}

				if (!masked || payloadLen > MAX_FRAME_BYTES) {
					closeWsGraceful(client);
					break;
				}
				const totalLen = offset + 4 + payloadLen;
				if (client.rxBuf.length < totalLen) break;

				const mask = client.rxBuf.subarray(offset, offset + 4);
				const payload = Buffer.allocUnsafe(payloadLen);
				for (let i = 0; i < payloadLen; i++) {
					payload[i] = client.rxBuf[offset + 4 + i] ^ mask[i & 3];
				}
				client.rxBuf = client.rxBuf.subarray(totalLen);

				if (opcode === 0x8) {
					closeWsGraceful(client);
					break;
				}
				if (opcode === 0x9) {
					if (!client.closed && !socket.destroyed) {
						socket.write(encodeWsFrame(0xA, payload));
					}
					continue;
				}
				if (opcode === 0xA) continue;

				let fullOpcode = opcode;
				let fullPayload = payload;
				if (opcode !== 0x0) {
					if (!fin) {
						client.fragOpcode = opcode;
						client.fragChunks = [payload];
						continue;
					}
				} else {
					client.fragChunks.push(payload);
					if (!fin) continue;
					fullOpcode = client.fragOpcode;
					fullPayload = Buffer.concat(client.fragChunks);
					client.fragChunks = [];
					client.fragOpcode = 0;
				}

				if (fullOpcode === 0x1) {
					handleControlText(client, fullPayload.toString("utf8"));
				} else if (fullOpcode === 0x2) {
					handleBinary(client, fullPayload);
				}
			}
		};
		socket.on("data", onData);
		if (head && head.length > 0) {
			onData(head);
		}

		const cleanup = () => {
			if (client.closed) {
				clients.delete(client);
				removeClientFromRoom(client, true);
				return;
			}
			client.closed = true;
			clients.delete(client);
			removeClientFromRoom(client, true);
		};
		socket.on("close", cleanup);
		socket.on("error", cleanup);
	});

	const sweepTimer = setInterval(() => {
		const now = Date.now();
		for (const [code, room] of rooms.entries()) {
			if (room.host.closed || (!room.guest && now - room.updatedAt > STALE_ROOM_MS)) {
				rooms.delete(code);
			}
		}
	}, 60_000);
	sweepTimer.unref();

	server.on("close", () => clearInterval(sweepTimer));
	return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
	const port = Number(process.env.PORT || 8787);
	const server = createRelayServer();
	server.listen(port, "0.0.0.0", () => {
		console.log(`[Office Kombat Relay] listening on port ${port} (WebSocket path: /ws)`);
	});
}
