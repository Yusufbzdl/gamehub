import { Router, Response } from 'express';
import { z } from 'zod';
import { pgPool } from '../db/postgres';
import { redis } from '../db/redis';
import { env } from '../config/env';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth';
import { blurCoordinates, findContainingSafeZone, SafeZone } from '../utils/privacy';

export const radarRouter = Router();

const heartbeatSchema = z.object({
  gameId: z.string().uuid(),
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
});

radarRouter.post('/heartbeat', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = heartbeatSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid heartbeat payload', details: parsed.error.flatten() });
    return;
  }

  const userId = req.user!.userId;
  try {
    const userRes = await pgPool.query(
      `SELECT username, privacy_mode FROM users WHERE user_id = $1`,
      [userId],
    );
    if (userRes.rowCount === 0) {
      res.status(404).json({ error: 'User not found' });
      return;
    }

    const { username, privacy_mode: privacyMode } = userRes.rows[0];
    if (privacyMode === 'ghost') {
      await redis.zrem('radar:geo', userId);
      await redis.del(`session:${userId}`);
      res.json({ active: false, reason: 'ghost_mode' });
      return;
    }

    const zonesRes = await pgPool.query(
      `SELECT zone_id, label, lat, lng, radius_meters FROM safe_zones WHERE user_id = $1`,
      [userId],
    );
    const hitZone = findContainingSafeZone(
      parsed.data.lat,
      parsed.data.lng,
      zonesRes.rows as SafeZone[],
    );
    if (hitZone) {
      await redis.zrem('radar:geo', userId);
      await redis.del(`session:${userId}`);
      res.json({
        active: false,
        reason: 'safe_zone',
        zoneLabel: hitZone.label,
      });
      return;
    }

    const gameRes = await pgPool.query(
      `SELECT game_id, title, genre FROM games WHERE game_id = $1`,
      [parsed.data.gameId],
    );
    if (gameRes.rowCount === 0) {
      res.status(404).json({ error: 'Game not found' });
      return;
    }

    const blurred = blurCoordinates(
      parsed.data.lat,
      parsed.data.lng,
      env.locationBlurMeters,
    );

    const sessionKey = `session:${userId}`;
    await redis.geoadd('radar:geo', blurred.lng, blurred.lat, userId);
    await redis.hset(sessionKey, {
      userId,
      username,
      privacyMode,
      gameId: gameRes.rows[0].game_id,
      gameTitle: gameRes.rows[0].title,
      gameGenre: gameRes.rows[0].genre,
      geohash: blurred.geohash,
      lat: String(blurred.lat),
      lng: String(blurred.lng),
      updatedAt: new Date().toISOString(),
    });
    await redis.expire(sessionKey, env.sessionTtlSeconds);

    res.json({
      active: true,
      geohash: blurred.geohash,
      blurredLat: blurred.lat,
      blurredLng: blurred.lng,
      expiresInSeconds: env.sessionTtlSeconds,
    });
  } catch (err) {
    console.error('Heartbeat error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

radarRouter.delete('/current', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const userId = req.user!.userId;
  try {
    await redis.zrem('radar:geo', userId);
    await redis.del(`session:${userId}`);
    res.status(204).send();
  } catch (err) {
    console.error('Delete session error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

radarRouter.get('/nearby', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const lat = Number(req.query.lat);
  const lng = Number(req.query.lng);
  const radiusKm = Math.min(Math.max(Number(req.query.radiusKm ?? 5), 0.5), 50);
  const filterGenre = typeof req.query.genre === 'string' && req.query.genre.trim() !== ''
    ? req.query.genre.trim().toLowerCase()
    : null;
  const filterGameId = typeof req.query.gameId === 'string' && req.query.gameId.trim() !== ''
    ? req.query.gameId.trim()
    : null;

  if (Number.isNaN(lat) || Number.isNaN(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
    res.status(400).json({ error: 'Valid lat and lng query parameters are required' });
    return;
  }

  const me = req.user!.userId;
  try {
    const rawResults = (await redis.call(
      'GEOSEARCH',
      'radar:geo',
      'FROMLONLAT',
      String(lng),
      String(lat),
      'BYRADIUS',
      String(radiusKm),
      'km',
      'WITHDIST',
      'WITHCOORD',
      'COUNT',
      '100',
    )) as Array<[string, string, [string, string]]>;

    if (!rawResults || rawResults.length === 0) {
      res.json({ players: [] });
      return;
    }

    const relRes = await pgPool.query(
      `SELECT requester_id, addressee_id, status
       FROM friendships
       WHERE requester_id = $1 OR addressee_id = $1`,
      [me],
    );

    const friendIds = new Set<string>();
    const blockedIds = new Set<string>();
    for (const row of relRes.rows) {
      const other = row.requester_id === me ? row.addressee_id : row.requester_id;
      if (row.status === 'accepted') friendIds.add(other);
      if (row.status === 'blocked') blockedIds.add(other);
    }

    const players = [];
    for (const [candidateId, distStr] of rawResults) {
      if (candidateId === me || blockedIds.has(candidateId)) continue;

      const session = await redis.hgetall(`session:${candidateId}`);
      if (!session || !session.userId) {
        // Stale geo entry whose session hash expired
        await redis.zrem('radar:geo', candidateId);
        continue;
      }

      if (session.privacyMode === 'ghost') continue;
      if (session.privacyMode === 'friends' && !friendIds.has(candidateId)) continue;
      if (filterGameId && session.gameId !== filterGameId) continue;
      if (filterGenre && session.gameGenre?.toLowerCase() !== filterGenre) continue;

      players.push({
        userId: session.userId,
        username: session.username,
        gameId: session.gameId,
        gameTitle: session.gameTitle,
        gameGenre: session.gameGenre,
        geohash: session.geohash,
        lat: Number(session.lat),
        lng: Number(session.lng),
        distanceKm: Number(Number(distStr).toFixed(2)),
        isFriend: friendIds.has(candidateId),
      });
    }

    res.json({ players });
  } catch (err) {
    console.error('Nearby radar error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});
