import { Server as HttpServer } from 'http';
import jwt from 'jsonwebtoken';
import { WebSocket, WebSocketServer } from 'ws';
import { env } from '../config/env';
import { AuthPayload } from '../middleware/auth';

const userSockets = new Map<string, Set<WebSocket>>();

export function notifyUser(userId: string, payload: Record<string, unknown>): boolean {
  const sockets = userSockets.get(userId);
  if (!sockets || sockets.size === 0) return false;

  const encoded = JSON.stringify(payload);
  let delivered = false;
  for (const ws of sockets) {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(encoded);
      delivered = true;
    }
  }
  return delivered;
}

export function attachWebSocketServer(httpServer: HttpServer): WebSocketServer {
  const wss = new WebSocketServer({ server: httpServer, path: '/ws' });

  wss.on('connection', (ws: WebSocket, req) => {
    const url = new URL(req.url ?? '/', `http://${req.headers.host ?? 'localhost'}`);
    const token = url.searchParams.get('token');

    if (!token) {
      ws.close(4001, 'Missing auth token');
      return;
    }

    let user: AuthPayload;
    try {
      user = jwt.verify(token, env.jwtSecret) as AuthPayload;
    } catch {
      ws.close(4002, 'Invalid auth token');
      return;
    }

    let set = userSockets.get(user.userId);
    if (!set) {
      set = new Set<WebSocket>();
      userSockets.set(user.userId, set);
    }
    set.add(ws);

    ws.send(
      JSON.stringify({
        type: 'connected',
        userId: user.userId,
        username: user.username,
      }),
    );

    ws.on('message', (raw) => {
      try {
        const msg = JSON.parse(raw.toString()) as { type?: string };
        if (msg.type === 'ping') {
          ws.send(JSON.stringify({ type: 'pong', ts: Date.now() }));
        }
      } catch {
        // Ignore malformed client frames
      }
    });

    ws.on('close', () => {
      const userSet = userSockets.get(user.userId);
      if (!userSet) return;
      userSet.delete(ws);
      if (userSet.size === 0) {
        userSockets.delete(user.userId);
      }
    });
  });

  return wss;
}
