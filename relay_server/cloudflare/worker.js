import { DurableObject } from "cloudflare:workers";

const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

export class RoomHub extends DurableObject {
	async fetch(request) {
		const upgrade = request.headers.get("Upgrade") || "";
		if (upgrade.toLowerCase() !== "websocket") {
			return new Response("Expected WebSocket", { status: 426 });
		}

		const pair = new WebSocketPair();
		const [client, server] = Object.values(pair);
		this.ctx.acceptWebSocket(server);
		server.serializeAttachment({ roomCode: null, role: null });

		return new Response(null, { status: 101, webSocket: client });
	}

	async webSocketMessage(ws, message) {
		const meta = ws.deserializeAttachment() || { roomCode: null, role: null };

		if (typeof message === "string") {
			const msg = message.trim();
			if (msg === "HOST") {
				this._leaveRoom(ws, meta, true);
				const code = this._generateUniqueCode();
				const nextMeta = { roomCode: code, role: "host" };
				ws.serializeAttachment(nextMeta);
				ws.send(`ROOM:${code}`);
				return;
			}

			if (msg.startsWith("JOIN:")) {
				const code = msg.slice(5).trim().toUpperCase();
				const members = this._findRoomSockets(code);
				const hostWs = members.find((m) => m.meta.role === "host")?.ws;
				const guestWs = members.find((m) => m.meta.role === "guest")?.ws;

				if (!hostWs) {
					ws.send("ERR:ROOM NOT FOUND");
					ws.close(1000, "ROOM NOT FOUND");
					return;
				}
				if (guestWs) {
					ws.send("ERR:ROOM IS FULL");
					ws.close(1000, "ROOM IS FULL");
					return;
				}
				if (hostWs === ws) return;

				this._leaveRoom(ws, meta, true);
				ws.serializeAttachment({ roomCode: code, role: "guest" });
				hostWs.send("PAIRED");
				ws.send("PAIRED");
				return;
			}

			if (msg === "PING_ROOM") {
				ws.send("PONG_ROOM");
			}
			return;
		}

		if (!meta.roomCode) return;
		const peerRole = meta.role === "host" ? "guest" : "host";
		const peer = this._findRoomSockets(meta.roomCode).find((m) => m.meta.role === peerRole)?.ws;
		if (peer) {
			peer.send(message);
		}
	}

	async webSocketClose(ws) {
		const meta = ws.deserializeAttachment() || { roomCode: null, role: null };
		this._leaveRoom(ws, meta, true);
	}

	async webSocketError(ws) {
		const meta = ws.deserializeAttachment() || { roomCode: null, role: null };
		this._leaveRoom(ws, meta, true);
	}

	_findRoomSockets(code) {
		const list = [];
		for (const sock of this.ctx.getWebSockets()) {
			const meta = sock.deserializeAttachment();
			if (meta && meta.roomCode === code) {
				list.push({ ws: sock, meta });
			}
		}
		return list;
	}

	_generateUniqueCode() {
		const used = new Set();
		for (const sock of this.ctx.getWebSockets()) {
			const meta = sock.deserializeAttachment();
			if (meta?.roomCode) used.add(meta.roomCode);
		}
		for (let attempt = 0; attempt < 40; attempt++) {
			let code = "";
			const rnd = new Uint8Array(4);
			crypto.getRandomValues(rnd);
			for (let i = 0; i < 4; i++) {
				code += CODE_ALPHABET[rnd[i] % CODE_ALPHABET.length];
			}
			if (!used.has(code)) return code;
		}
		return crypto.randomUUID().slice(0, 6).toUpperCase();
	}

	_leaveRoom(ws, meta, notifyPeer) {
		if (!meta || !meta.roomCode) return;
		const code = meta.roomCode;
		const myRole = meta.role;
		ws.serializeAttachment({ roomCode: null, role: null });

		const members = this._findRoomSockets(code);
		for (const m of members) {
			if (m.ws === ws || m.meta.role === myRole) continue;
			m.ws.serializeAttachment({ roomCode: null, role: null });
			if (notifyPeer) {
				try {
					m.ws.send("PEER_LEFT");
				} catch {
					// ignore closed socket
				}
			}
		}
	}
}

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		if (url.pathname === "/health") {
			return Response.json({ ok: true, service: "office-kombat-relay" });
		}
		if (request.headers.get("Upgrade")?.toLowerCase() === "websocket") {
			const stub = env.ROOM_HUB.get(env.ROOM_HUB.idFromName("global-hub"));
			return stub.fetch(request);
		}
		return new Response("Office Kombat Cloudflare WebSocket Relay OK\n", { status: 200 });
	},
};
