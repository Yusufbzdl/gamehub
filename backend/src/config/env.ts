import dotenv from 'dotenv';

dotenv.config();

export const env = {
  port: Number(process.env.PORT ?? 4010),
  nodeEnv: process.env.NODE_ENV ?? 'development',
  databaseUrl:
    process.env.DATABASE_URL ??
    'postgres://gamehub:gamehub_dev_password@localhost:5432/gamehub',
  redisUrl: process.env.REDIS_URL ?? 'redis://localhost:6379',
  jwtSecret: process.env.JWT_SECRET ?? 'dev-only-secret-change-in-production',
  locationBlurMeters: Number(process.env.LOCATION_BLUR_METERS ?? 600),
  sessionTtlSeconds: Number(process.env.SESSION_TTL_SECONDS ?? 300),
};
