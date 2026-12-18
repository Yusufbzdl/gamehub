# GameHub ve Konum Tabanlı Sosyal Oyun Uygulaması

Merkezi oyun başlatıcı (**GameHub**), gerçek zamanlı konum tabanlı oyuncu keşfi (**Canlı Harita**) ve gizlilik odaklı sosyal oyun platformu (**Faz 1: MVP**).

## Proje Yapısı

- `docker-compose.yml` — PostgreSQL (PostGIS) ve Redis servisleri
- `backend/` — Node.js + TypeScript + Express + WebSocket (`ws`) sunucusu
- `backend/db/init.sql` — Temel veritabanı şeması (`users`, `games`, `user_library`, `friendships`)
- `mobile/` — Flutter mobil istemcisi (GameHub, Harita, Sosyal, Gizlilik/Hayalet Modu)

## Hızlı Başlangıç

### 1. Veritabanı ve Redis (Docker)
```bash
docker compose up -d
```

### 2. Backend
```bash
cd backend
cp .env.example .env
npm install
npm run dev
```

### 3. Mobil (Flutter)
```bash
cd mobile
flutter pub get
flutter run
```
