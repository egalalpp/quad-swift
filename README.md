# Quad Swift — macOS 26 & iOS 26 Liquid Glass

Нативный порт [egalalpp/quad](https://github.com/egalalpp/quad) на **Swift 6 + SwiftUI** с дизайном **Liquid Glass** для Mac и iPhone (SideStore).

## Структура

- `Sources/QuadCore` — общее кросс-платформенное ядро (`macOS 26` + `iOS 26`):
  - `YandexMusicProvider` (поиск, лайки, медиатека, похожие, MP3 с MD5, тексты с HMAC-SHA256)
  - `SoundCloudProvider` (API v2, поиск, медиатека, лайки, progressive + HLS потоки)
  - `LyricsService` (парсер LRC + запасной источник LRCLIB)
  - `WaveAlgorithm` и `WaveService` (полный перенос алгоритма «Моей волны» Quad)
  - `KeychainTokenStore`, `PlaylistsStore`, `DownloadsStore`
- `Sources/QuadMac` — нативное macOS-приложение (`dist/Quad.app`, 1 в 1 с оригинальной 3×3 сеткой и 4 линиями).
- `QuadIOS` — нативное iOS 26 Liquid Glass приложение для iPhone (установка через **SideStore**):
  - Фоновое воспроизведение (`AVAudioSession` `.playback` + `UIBackgroundModes: audio` + экран блокировки + AirPods + AirPlay)
  - Нативный `TabView` с `.tabBarMinimizeBehavior(.onScrollDown)` и адаптивным мини-плеером `.tabViewBottomAccessory`
  - Главная со стеной обложек, «Моя волна» с 4 вращающимися струнами, живой Поиск, Медиатека с мозаикой 2×2, полноэкранный плеер с текстом/очередью
  - Скачанные MP3 видны в приложении **«Файлы» → «На iPhone» → «Quad»**

## Сборка для Mac

```bash
./scripts/package-mac.sh
open dist/Quad.app
```

## Сборка `.ipa` для iPhone (SideStore)

### Способ 1: Без Xcode (через GitHub Actions — бесплатно за 2 минуты)
1. Залей папку `QuadSwift` в свой репозиторий на GitHub (приватный или публичный).
2. Открой вкладку **Actions** → **Build iOS IPA (SideStore)** → нажми **Run workflow** (или запушь тег `v0.4.0`).
3. Скачай готовый неподписанный `Quad.ipa` из артефактов (или Releases).
4. Перекинь `Quad.ipa` на iPhone и открой в **SideStore** — SideStore сам подпишет его твоим бесплатным Apple ID.

### Способ 2: Локально на Mac (если установлен Xcode 26)
```bash
./scripts/build-ipa.sh
```
Готовый `dist/Quad.ipa` появится в папке `dist/`.
