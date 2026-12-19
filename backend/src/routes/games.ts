import { Router, Response } from 'express';
import { z } from 'zod';
import { pgPool } from '../db/postgres';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth';

export const gamesRouter = Router();

const syncLibrarySchema = z.object({
  games: z
    .array(
      z.object({
        packageName: z.string().min(2).max(255),
        title: z.string().min(1).max(120).optional(),
        genre: z.string().min(1).max(64).optional(),
      }),
    )
    .max(500),
});

const launchSchema = z.object({
  gameId: z.string().uuid(),
  playtimeDeltaSeconds: z.number().int().min(0).max(86400).optional(),
});

gamesRouter.get('/', async (req, res: Response) => {
  const genre = typeof req.query.genre === 'string' ? req.query.genre : undefined;
  try {
    const result = genre
      ? await pgPool.query(
          `SELECT game_id, package_name, title, genre, icon_url FROM games WHERE genre = $1 ORDER BY title`,
          [genre],
        )
      : await pgPool.query(
          `SELECT game_id, package_name, title, genre, icon_url FROM games ORDER BY title`,
        );
    res.json({ games: result.rows });
  } catch (err) {
    console.error('List games error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

gamesRouter.get('/library', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  try {
    const result = await pgPool.query(
      `SELECT g.game_id, g.package_name, g.title, g.genre, g.icon_url,
              ul.total_playtime, ul.last_played_at, ul.is_installed
       FROM user_library ul
       JOIN games g ON g.game_id = ul.game_id
       WHERE ul.user_id = $1 AND ul.is_installed = TRUE
       ORDER BY ul.last_played_at DESC NULLS LAST, g.title ASC`,
      [req.user!.userId],
    );
    res.json({ library: result.rows });
  } catch (err) {
    console.error('Get library error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

gamesRouter.post('/library/sync', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = syncLibrarySchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid library payload', details: parsed.error.flatten() });
    return;
  }

  const client = await pgPool.connect();
  try {
    await client.query('BEGIN');

    await client.query(
      `UPDATE user_library SET is_installed = FALSE WHERE user_id = $1`,
      [req.user!.userId],
    );

    for (const item of parsed.data.games) {
      const gameRes = await client.query(
        `INSERT INTO games (package_name, title, genre)
         VALUES ($1, $2, $3)
         ON CONFLICT (package_name) DO UPDATE SET package_name = EXCLUDED.package_name
         RETURNING game_id`,
        [item.packageName, item.title ?? item.packageName, item.genre ?? 'Other'],
      );
      const gameId = gameRes.rows[0].game_id;

      await client.query(
        `INSERT INTO user_library (user_id, game_id, is_installed)
         VALUES ($1, $2, TRUE)
         ON CONFLICT (user_id, game_id) DO UPDATE SET is_installed = TRUE`,
        [req.user!.userId, gameId],
      );
    }

    await client.query('COMMIT');
    res.json({ syncedCount: parsed.data.games.length });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('Sync library error:', err);
    res.status(500).json({ error: 'Internal server error' });
  } finally {
    client.release();
  }
});

gamesRouter.post('/library/launch', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = launchSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid launch payload' });
    return;
  }

  const delta = parsed.data.playtimeDeltaSeconds ?? 0;
  try {
    const gameCheck = await pgPool.query(
      `SELECT game_id FROM games WHERE game_id = $1`,
      [parsed.data.gameId],
    );
    if (gameCheck.rowCount === 0) {
      res.status(404).json({ error: 'Game not found' });
      return;
    }

    const result = await pgPool.query(
      `INSERT INTO user_library (user_id, game_id, total_playtime, last_played_at, is_installed)
       VALUES ($1, $2, $3, NOW(), TRUE)
       ON CONFLICT (user_id, game_id) DO UPDATE
       SET total_playtime = user_library.total_playtime + $3,
           last_played_at = NOW()
       RETURNING game_id, total_playtime, last_played_at`,
      [req.user!.userId, parsed.data.gameId, delta],
    );
    res.json({ entry: result.rows[0] });
  } catch (err) {
    console.error('Launch record error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

gamesRouter.get('/stats', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const userId = req.user!.userId;
  try {
    const libraryRes = await pgPool.query(
      `SELECT g.game_id, g.title, g.genre, ul.total_playtime, ul.last_played_at
       FROM user_library ul
       JOIN games g ON g.game_id = ul.game_id
       WHERE ul.user_id = $1 AND ul.is_installed = TRUE
       ORDER BY ul.total_playtime DESC, g.title ASC`,
      [userId],
    );

    const rows = libraryRes.rows;
    let totalPlaytimeSeconds = 0;
    const genreTotals = new Map<string, { totalPlaytimeSeconds: number; gameCount: number }>();

    for (const row of rows) {
      const playtime = Number(row.total_playtime ?? 0);
      const genre = (row.genre as string) || 'Other';
      totalPlaytimeSeconds += playtime;

      const existing = genreTotals.get(genre) ?? { totalPlaytimeSeconds: 0, gameCount: 0 };
      existing.totalPlaytimeSeconds += playtime;
      existing.gameCount += 1;
      genreTotals.set(genre, existing);
    }

    const genreBreakdown = Array.from(genreTotals.entries())
      .map(([genre, data]) => ({ genre, ...data }))
      .sort((a, b) => b.totalPlaytimeSeconds - a.totalPlaytimeSeconds);

    res.json({
      totalPlaytimeSeconds,
      totalGamesCount: rows.length,
      mostPlayedGame: rows.length > 0 ? rows[0] : null,
      genreBreakdown,
      games: rows,
    });
  } catch (err) {
    console.error('Game stats error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});
