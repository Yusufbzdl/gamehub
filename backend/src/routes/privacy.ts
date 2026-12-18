import { Router, Response } from 'express';
import { z } from 'zod';
import { pgPool } from '../db/postgres';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth';

export const privacyRouter = Router();

const createZoneSchema = z.object({
  label: z.string().min(1).max(64),
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
  radiusMeters: z.number().int().min(100).max(5000).default(300),
});

privacyRouter.get('/safe-zones', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  try {
    const result = await pgPool.query(
      `SELECT zone_id, label, lat, lng, radius_meters, created_at
       FROM safe_zones WHERE user_id = $1 ORDER BY created_at DESC`,
      [req.user!.userId],
    );
    res.json({ safeZones: result.rows });
  } catch (err) {
    console.error('List safe zones error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

privacyRouter.post('/safe-zones', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const parsed = createZoneSchema.safeParse(req.body);
  if (!parsed.success) {
    res.status(400).json({ error: 'Invalid safe zone payload', details: parsed.error.flatten() });
    return;
  }

  try {
    const result = await pgPool.query(
      `INSERT INTO safe_zones (user_id, label, lat, lng, radius_meters)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING zone_id, label, lat, lng, radius_meters, created_at`,
      [
        req.user!.userId,
        parsed.data.label,
        parsed.data.lat,
        parsed.data.lng,
        parsed.data.radiusMeters,
      ],
    );
    res.status(201).json({ safeZone: result.rows[0] });
  } catch (err) {
    console.error('Create safe zone error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

privacyRouter.delete('/safe-zones/:zoneId', requireAuth, async (req: AuthenticatedRequest, res: Response) => {
  const zoneId = String(req.params.zoneId);
  try {
    const result = await pgPool.query(
      `DELETE FROM safe_zones WHERE zone_id = $1 AND user_id = $2`,
      [zoneId, req.user!.userId],
    );
    if (result.rowCount === 0) {
      res.status(404).json({ error: 'Safe zone not found' });
      return;
    }
    res.status(204).send();
  } catch (err) {
    console.error('Delete safe zone error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});
