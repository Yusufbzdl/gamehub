import { Router, Response } from 'express';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { z } from 'zod';
import { pgPool } from '../db/postgres';
import { redis } from '../db/redis';
import { env } from '../config/env';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth';
import { PrivacyMode, sanitizePrivacyMode } from '../utils/privacy';

export const authRouter = Router();

const registerSchema = z.object({
  username: z.string().min(3).max(32).regex(/^[a-zA-Z0-9_]+$/),
  email: z.string().email(),
  password: z.string().min(6).max(128),
  birthYear: z.number().int().min(1900).max(new Date().getFullYear()),
  privacyMode: z.enum(['public', 'friends', 'ghost']).optional(),
});

const loginSchema = z.object({
  email: z.string().email(),
  password: z.string().min(1),
});

const privacySchema = z.object({
  privacyMode: z.enum(['public', 'friends', 'ghost']),
});

authRouter.post('/register', async (req, res: Response) => {
  const parsed = registerSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid input', details: parsed.error.flatten() });
    return;
  }

  const { username, email, password, birthYear } = parsed.data;
  const effectivePrivacy = sanitizePrivacyMode(
    (parsed.data.privacyMode ?? 'friends') as PrivacyMode,
    birthYear,
  );

  try {
    const passwordHash = await bcrypt.hash(password, 10);
    const result = await pgPool.query(
      `INSERT INTO users (username, email, password_hash, privacy_mode, birth_year)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING user_id, username, email, privacy_mode, birth_year, created_at`,
      [username, email.toLowerCase(), passwordHash, effectivePrivacy, birthYear],
    );

    const user = result.rows[0];
    const token = jwt.sign(
      { userId: user.user_id, username: user.username },
      env.jwtSecret,
      { expiresIn: '7d' },
    );

    res.status(201).json({ token, user });
  } catch (err: unknown) {
    const pgErr = err as { code?: string };
    if (pgErr.code === '23505') {
      res.status(409).json({ error: 'Username or email already exists' });
      return;
    }
    console.error('Register error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

authRouter.post('/login', async (req, res: Response) => {
  const parsed = loginSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid credentials payload' });
    return;
  }

  try {
    const result = await pgPool.query(
      `SELECT user_id, username, email, password_hash, privacy_mode, is_available, birth_year, avatar_url
       FROM users WHERE email = $1`,
      [parsed.data.email.toLowerCase()],
    );

    if (result.rowCount === 0) {
      res.status(401).json({ error: 'Invalid email or password' });
      return;
    }

    const row = result.rows[0];
    const valid = await bcrypt.compare(parsed.data.password, row.password_hash);
    if (!valid) {
      res.status(401).json({ error: 'Invalid email or password' });
      return;
    }

    const token = jwt.sign(
      { userId: row.user_id, username: row.username },
      env.jwtSecret,
      { expiresIn: '7d' },
    );

    res.json({
      token,
      user: {
        user_id: row.user_id,
        username: row.username,
        email: row.email,
        privacy_mode: row.privacy_mode,
        is_available: row.is_available,
        birth_year: row.birth_year,
        avatar_url: row.avatar_url,
      },
    });
  } catch (err) {
    console.error('Login error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

authRouter.get('/me', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  try {
    const result = await pgPool.query(
      `SELECT user_id, username, email, privacy_mode, is_available, birth_year, avatar_url, created_at
       FROM users WHERE user_id = $1`,
      [req.user!.userId],
    );
    if (result.rowCount === 0) {
      res.status(404).json({ error: 'User not found' });
      return;
    }
    res.json({ user: result.rows[0] });
  } catch (err) {
    console.error('Get me error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

authRouter.patch('/privacy', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = privacySchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid privacyMode' });
    return;
  }

  try {
    const userRes = await pgPool.query(
      `SELECT birth_year FROM users WHERE user_id = $1`,
      [req.user!.userId],
    );
    if (userRes.rowCount === 0) {
      res.status(404).json({ error: 'User not found' });
      return;
    }

    const effective = sanitizePrivacyMode(
      parsed.data.privacyMode,
      userRes.rows[0].birth_year,
    );

    const updated = await pgPool.query(
      `UPDATE users SET privacy_mode = $1, updated_at = NOW()
       WHERE user_id = $2
       RETURNING user_id, username, privacy_mode`,
      [effective, req.user!.userId],
    );

    if (effective === 'ghost') {
      await redis.zrem('radar:geo', req.user!.userId);
      await redis.del(`session:${req.user!.userId}`);
    }

    res.json({ user: updated.rows[0] });
  } catch (err) {
    console.error('Privacy update error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

authRouter.patch('/availability', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = z.object({ isAvailable: z.boolean() }).safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid isAvailable boolean' });
    return;
  }

  try {
    const updated = await pgPool.query(
      `UPDATE users SET is_available = $1, updated_at = NOW()
       WHERE user_id = $2
       RETURNING user_id, username, is_available`,
      [parsed.data.isAvailable, req.user!.userId],
    );
    res.json({ user: updated.rows[0] });
  } catch (err) {
    console.error('Availability update error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

authRouter.delete('/me', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  try {
    await redis.zrem('radar:geo', req.user!.userId);
    await redis.del(`session:${req.user!.userId}`);
    await pgPool.query(`DELETE FROM users WHERE user_id = $1`, [req.user!.userId]);
    res.status(204).send();
  } catch (err) {
    console.error('Account delete error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});
