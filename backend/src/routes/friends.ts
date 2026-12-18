import { Router, Response } from 'express';
import { z } from 'zod';
import { pgPool } from '../db/postgres';
import { redis } from '../db/redis';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth';

export const friendsRouter = Router();

const requestSchema = z.object({
  username: z.string().min(3).max(32),
});

const userIdSchema = z.object({
  userId: z.string().uuid(),
});

friendsRouter.get('/', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const me = req.user!.userId;
  try {
    const result = await pgPool.query(
      `SELECT u.user_id, u.username, u.avatar_url, u.is_available, f.status,
              CASE WHEN f.requester_id = $1 THEN 'outgoing' ELSE 'incoming' END AS direction
       FROM friendships f
       JOIN users u ON u.user_id = CASE WHEN f.requester_id = $1 THEN f.addressee_id ELSE f.requester_id END
       WHERE (f.requester_id = $1 OR f.addressee_id = $1) AND f.status <> 'blocked'
       ORDER BY f.updated_at DESC`,
      [me],
    );

    const friends = await Promise.all(
      result.rows.map(async (row) => {
        if (row.status !== 'accepted') {
          return { ...row, active_game: null };
        }
        const session = await redis.hgetall(`session:${row.user_id}`);
        const isGhost = session?.privacyMode === 'ghost';
        return {
          ...row,
          active_game: !isGhost && session?.gameTitle ? session.gameTitle : null,
        };
      }),
    );

    res.json({ friends });
  } catch (err) {
    console.error('List friends error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

friendsRouter.post('/request', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = requestSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid username' });
    return;
  }

  const me = req.user!.userId;
  try {
    const targetRes = await pgPool.query(
      `SELECT user_id FROM users WHERE username = $1`,
      [parsed.data.username],
    );
    if (targetRes.rowCount === 0) {
      res.status(404).json({ error: 'User not found' });
      return;
    }

    const targetId = targetRes.rows[0].user_id as string;
    if (targetId === me) {
      res.status(400).json({ error: 'Cannot add yourself as a friend' });
      return;
    }

    const existingRes = await pgPool.query(
      `SELECT requester_id, addressee_id, status
       FROM friendships
       WHERE (requester_id = $1 AND addressee_id = $2)
          OR (requester_id = $2 AND addressee_id = $1)`,
      [me, targetId],
    );

    if (existingRes.rowCount && existingRes.rowCount > 0) {
      const existing = existingRes.rows[0];
      if (existing.status === 'blocked') {
        res.status(403).json({ error: 'Cannot send friend request to this user' });
        return;
      }
      if (existing.status === 'accepted') {
        res.status(409).json({ error: 'Already friends' });
        return;
      }
      // If the target already sent a pending request to me, auto-accept it
      if (existing.requester_id === targetId && existing.status === 'pending') {
        await pgPool.query(
          `UPDATE friendships SET status = 'accepted', updated_at = NOW()
           WHERE requester_id = $1 AND addressee_id = $2`,
          [targetId, me],
        );
        res.json({ status: 'accepted', addresseeId: targetId });
        return;
      }
      res.status(409).json({ error: 'Friend request already pending' });
      return;
    }

    await pgPool.query(
      `INSERT INTO friendships (requester_id, addressee_id, status)
       VALUES ($1, $2, 'pending')`,
      [me, targetId],
    );

    res.status(201).json({ status: 'pending', addresseeId: targetId });
  } catch (err) {
    console.error('Friend request error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

friendsRouter.post('/accept', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = userIdSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid userId' });
    return;
  }

  const me = req.user!.userId;
  try {
    const result = await pgPool.query(
      `UPDATE friendships
       SET status = 'accepted', updated_at = NOW()
       WHERE requester_id = $1 AND addressee_id = $2 AND status = 'pending'
       RETURNING requester_id, addressee_id, status`,
      [parsed.data.userId, me],
    );
    if (result.rowCount === 0) {
      res.status(404).json({ error: 'Pending friend request not found' });
      return;
    }
    res.json({ friendship: result.rows[0] });
  } catch (err) {
    console.error('Friend accept error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

friendsRouter.post('/block', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = userIdSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid userId' });
    return;
  }

  const me = req.user!.userId;
  const targetId = parsed.data.userId;
  if (me === targetId) {
    res.status(400).json({ error: 'Cannot block yourself' });
    return;
  }

  try {
    await pgPool.query(
      `DELETE FROM friendships
       WHERE (requester_id = $1 AND addressee_id = $2)
          OR (requester_id = $2 AND addressee_id = $1)`,
      [me, targetId],
    );
    await pgPool.query(
      `INSERT INTO friendships (requester_id, addressee_id, status)
       VALUES ($1, $2, 'blocked')`,
      [me, targetId],
    );
    res.json({ status: 'blocked', targetId });
  } catch (err) {
    console.error('Block user error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});
