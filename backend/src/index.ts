import http from 'http';
import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import { env } from './config/env';
import { pgPool } from './db/postgres';
import { redis } from './db/redis';
import { authRouter } from './routes/auth';
import { friendsRouter } from './routes/friends';
import { gamesRouter } from './routes/games';
import { invitesRouter } from './routes/invites';
import { privacyRouter } from './routes/privacy';
import { radarRouter } from './routes/radar';
import { attachWebSocketServer } from './ws/server';

const app = express();

app.use(helmet());
app.use(cors());
app.use(express.json());

app.get('/health', async (_req, res) => {
  try {
    await pgPool.query('SELECT 1');
    const pong = await redis.ping();
    res.json({ status: 'ok', postgres: 'connected', redis: pong });
  } catch (err) {
    res.status(503).json({ status: 'degraded', error: (err as Error).message });
  }
});

app.use('/api/auth', authRouter);
app.use('/api/games', gamesRouter);
app.use('/api/friends', friendsRouter);
app.use('/api/radar', radarRouter);
app.use('/api/sessions', radarRouter);
app.use('/api/privacy', privacyRouter);
app.use('/api/invites', invitesRouter);

const server = http.createServer(app);
attachWebSocketServer(server);

async function bootstrap() {
  try {
    await redis.connect();
  } catch (err) {
    console.warn('Redis initial connect warning (will retry on demand):', (err as Error).message);
  }

  server.listen(env.port, () => {
    console.log(`GameHub backend listening on http://localhost:${env.port}`);
  });
}

bootstrap();
