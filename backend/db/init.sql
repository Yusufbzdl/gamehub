-- GameHub & Location-Based Social Gaming Platform
-- PostgreSQL + PostGIS Schema (Faz 1: MVP)

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;

-- Privacy visibility layers (Section 2 & 5)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'privacy_mode_enum') THEN
    CREATE TYPE privacy_mode_enum AS ENUM ('public', 'friends', 'ghost');
  END IF;
END$$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'friendship_status_enum') THEN
    CREATE TYPE friendship_status_enum AS ENUM ('pending', 'accepted', 'blocked');
  END IF;
END$$;

-- 1. Users Table
CREATE TABLE IF NOT EXISTS users (
  user_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  username      VARCHAR(32) NOT NULL UNIQUE,
  email         VARCHAR(255) NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  avatar_url    TEXT,
  privacy_mode  privacy_mode_enum NOT NULL DEFAULT 'friends',
  is_available  BOOLEAN NOT NULL DEFAULT FALSE,
  birth_year    SMALLINT NOT NULL CHECK (birth_year >= 1900 AND birth_year <= 2026),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Games Catalog Table
CREATE TABLE IF NOT EXISTS games (
  game_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  package_name  VARCHAR(255) NOT NULL UNIQUE,
  title         VARCHAR(120) NOT NULL,
  genre         VARCHAR(64) NOT NULL DEFAULT 'Action',
  icon_url      TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_games_genre ON games (genre);

-- 3. UserLibrary Table (Installed games & playtime stats)
CREATE TABLE IF NOT EXISTS user_library (
  user_id         UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  game_id         UUID NOT NULL REFERENCES games(game_id) ON DELETE CASCADE,
  total_playtime  INTEGER NOT NULL DEFAULT 0 CHECK (total_playtime >= 0),
  last_played_at  TIMESTAMPTZ,
  is_installed    BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, game_id)
);

CREATE INDEX IF NOT EXISTS idx_user_library_last_played ON user_library (user_id, last_played_at DESC);

-- 4. Friendships & Blocking Table (Faz 1: Friend adding & fast blocking)
CREATE TABLE IF NOT EXISTS friendships (
  requester_id  UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  addressee_id  UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  status        friendship_status_enum NOT NULL DEFAULT 'pending',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (requester_id, addressee_id),
  CHECK (requester_id <> addressee_id)
);

CREATE INDEX IF NOT EXISTS idx_friendships_addressee ON friendships (addressee_id, status);

-- 5. Safe Zones Table (Faz 2: Geofencing - Ev/Okul gizli bölgeleri)
CREATE TABLE IF NOT EXISTS safe_zones (
  zone_id        UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  label          VARCHAR(64) NOT NULL,
  lat            DOUBLE PRECISION NOT NULL,
  lng            DOUBLE PRECISION NOT NULL,
  radius_meters  INTEGER NOT NULL DEFAULT 300 CHECK (radius_meters >= 100 AND radius_meters <= 5000),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_safe_zones_user ON safe_zones (user_id);

-- Seed sample games for MVP testing
INSERT INTO games (package_name, title, genre, icon_url)
VALUES
  ('com.riotgames.league.wildrift', 'League of Legends: Wild Rift', 'MOBA', NULL),
  ('com.supercell.brawlstars', 'Brawl Stars', 'Action', NULL),
  ('com.tencent.ig', 'PUBG MOBILE', 'Battle Royale', NULL),
  ('com.innersloth.spacemafia', 'Among Us', 'Party', NULL),
  ('com.ea.gp.fifamobile', 'EA SPORTS FC Mobile', 'Sports', NULL)
ON CONFLICT (package_name) DO NOTHING;
