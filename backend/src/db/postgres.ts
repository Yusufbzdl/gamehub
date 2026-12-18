import { Pool } from 'pg';
import { env } from '../config/env';

export const pgPool = new Pool({
  connectionString: env.databaseUrl,
});

pgPool.on('error', (err) => {
  console.error('Unexpected PostgreSQL pool error:', err);
});
