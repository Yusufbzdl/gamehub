<div align="center">

# 🎮 GameHub — Konum Tabanlı Sosyal Oyun Merkezi ve Oyuncu Radarı

**Merkezi oyun kütüphanesi yönetimi, gerçek zamanlı konum tabanlı oyuncu keşfi (Canlı Harita), oyun süresi/istatistik analitiği ve gizlilik odaklı sosyal oyun platformu.**

![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B?style=flat-square&logo=flutter&logoColor=white)
![TypeScript](https://img.shields.io/badge/TypeScript-Node.js-3178C6?style=flat-square&logo=typescript&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostGIS-PostgreSQL-4169E1?style=flat-square&logo=postgresql&logoColor=white)
![Redis](https://img.shields.io/badge/Redis-Realtime-DC382D?style=flat-square&logo=redis&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?style=flat-square&logo=docker&logoColor=white)

</div>

---

## ✨ Öne Çıkan Özellikler

- **🕹️ Merkezi Oyun Kütüphanesi & İstatistikler:** Yüklü ve favori oyunları tek merkezden başlatma, oynama süresi (playtime) takibi ve kişisel oyun istatistikleri ekranı.
- **🗺️ Canlı Oyuncu Radarı (PostGIS & WebSocket):** Coğrafi sorgularla yakın çevrede aynı oyunları oynayan oyuncuları gerçek zamanlı keşfetme.
- **🕵️ Gizlilik & Hayalet Modu:** Tam konum yerine yaklaşık mesafe gösterimi ve tek dokunuşla çevrimdışı/hayalet moda geçiş.
- **🤝 Sosyal Bağlantı:** Arkadaşlık istekleri, ortak oyun eşleşmeleri ve anlık durum senkronizasyonu.

---

## 🗂️ Proje Yapısı

- `docker-compose.yml` — **PostgreSQL (PostGIS)** ve **Redis** servisleri
- `backend/` — **Node.js + TypeScript + Express + WebSocket (`ws`)** sunucusu
- `backend/db/init.sql` — İlişkisel ve mekansal veritabanı şeması (`users`, `games`, `user_library`, `friendships`)
- `mobile/` — **Flutter** mobil istemcisi (GameHub, Canlı Harita, İstatistikler, Sosyal, Gizlilik)

---

## 🚀 Hızlı Başlangıç

### 1. Veritabanı ve Redis (Docker)
```bash
docker compose up -d
```

### 2. Backend Sunucusu
```bash
cd backend
cp .env.example .env
npm install
npm run dev
```

### 3. Flutter Mobil Uygulama
```bash
cd mobile
flutter pub get
flutter run
```
