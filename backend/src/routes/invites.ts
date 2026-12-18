import { randomUUID } from 'crypto';
import { Router, Response } from 'express';
import { z } from 'zod';
import { pgPool } from '../db/postgres';
import { redis } from '../db/redis';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth';
import { notifyUser } from '../ws/server';

export const invitesRouter = Router();

const INVITE_TTL_SECONDS = 600;

const sendInviteSchema = z.object({
  targetUserId: z.string().uuid(),
  gameId: z.string().uuid(),
  message: z.string().max(160).optional(),
});

const respondInviteSchema = z.object({
  action: z.enum(['accept', 'decline']),
});

invitesRouter.post('/', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = sendInviteSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid invite payload', details: parsed.error.flatten() });
    return;
  }

  const fromUserId = req.user!.userId;
  const { targetUserId, gameId, message } = parsed.data;
  if (fromUserId === targetUserId) {
    res.status(400).json({ error: 'Cannot invite yourself' });
    return;
  }

  try {
    const blockCheck = await pgPool.query(
      `SELECT 1 FROM friendships
       WHERE ((requester_id = $1 AND addressee_id = $2)
           OR (requester_id = $2 AND addressee_id = $1))
         AND status = 'blocked'`,
      [fromUserId, targetUserId],
    );
    if (blockCheck.rowCount && blockCheck.rowCount > 0) {
      res.status(403).json({ error: 'Cannot invite this user' });
      return;
    }

    const gameRes = await pgPool.query(
      `SELECT game_id, title FROM games WHERE game_id = $1`,
      [gameId],
    );
    if (gameRes.rowCount === 0) {
      res.status(404).json({ error: 'Game not found' });
      return;
    }

    const inviteId = randomUUID();
    const invite = {
      inviteId,
      fromUserId,
      fromUsername: req.user!.username,
      targetUserId,
      gameId,
      gameTitle: gameRes.rows[0].title as string,
      message: message ?? 'Oyun daveti gönderdi!',
      status: 'pending',
      createdAt: new Date().toISOString(),
    };

    await redis.set(
      `invite:${inviteId}`,
      JSON.stringify(invite),
      'EX',
      INVITE_TTL_SECONDS,
    );
    await redis.sadd(`invites:inbox:${targetUserId}`, inviteId);
    await redis.expire(`invites:inbox:${targetUserId}`, INVITE_TTL_SECONDS);

    notifyUser(targetUserId, { type: 'game_invite', invite });
    res.status(201).json({ invite });
  } catch (err) {
    console.error('Send invite error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

invitesRouter.get('/', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const me = req.user!.userId;
  try {
    const ids = await redis.smembers(`invites:inbox:${me}`);
    const invites = [];
    for (const id of ids) {
      const raw = await redis.get(`invite:${id}`);
      if (!raw) {
        await redis.srem(`invites:inbox:${me}`, id);
        continue;
      }
      invites.push(JSON.parse(raw));
    }
    res.json({ invites });
  } catch (err) {
    console.error('List invites error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

invitesRouter.post('/:inviteId/respond', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = respondInviteSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid response action' });
    return;
  }

  const me = req.user!.userId;
  const inviteId = String(req.params.inviteId);
  try {
    const raw = await redis.get(`invite:${inviteId}`);
    if (!raw) {
      res.status(404).json({ error: 'Invite expired or not found' });
      return;
    }

    const invite = JSON.parse(raw) as {
      inviteId: string;
      fromUserId: string;
      targetUserId: string;
      gameTitle: string;
      status: string;
    };
    if (invite.targetUserId !== me) {
      res.status(403).json({ error: 'Not authorized to respond to this invite' });
      return;
    }

    invite.status = parsed.data.action === 'accept' ? 'accepted' : 'declined';
    await redis.del(`invite:${inviteId}`);
    await redis.srem(`invites:inbox:${me}`, inviteId);

    notifyUser(invite.fromUserId, {
      type: 'invite_response',
      inviteId: invite.inviteId,
      responderUsername: req.user!.username,
      gameTitle: invite.gameTitle,
      status: invite.status,
    });

    res.json({ invite });
  } catch (err) {
    console.error('Respond invite error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});
