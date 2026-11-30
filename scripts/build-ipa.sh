#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$ROOT/QuadIOS"
OUT_IPA="$ROOT/dist/Quad.ipa"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "❌ Для локальной сборки .ipa нужен Xcode 26 (App Store -> Xcode)."
  echo "💡 Или просто залей репозиторий на GitHub: .github/workflows/build-ipa.yml соберёт Quad.ipa в облаке бесплатно!"
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "📦 Устанавливаю xcodegen через Homebrew..."
  brew install xcodegen
fi

echo "🛠 Генерирую Quad.xcodeproj..."
(cd "$IOS_DIR" && xcodegen generate)

echo "🔨 Собираю неподписанный Quad.app (Release, iOS 26 Liquid Glass)..."
xcodebuild \
  -project "$IOS_DIR/Quad.xcodeproj" \
  -scheme QuadIOS \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$IOS_DIR/build" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""

echo "📦 Упаковываю $OUT_IPA для SideStore..."
mkdir -p "$ROOT/dist"
rm -rf "$IOS_DIR/Payload" "$OUT_IPA"
mkdir -p "$IOS_DIR/Payload"
cp -R "$IOS_DIR/build/Build/Products/Release-iphoneos/Quad.app" "$IOS_DIR/Payload/"
(cd "$IOS_DIR" && zip -qry "$OUT_IPA" Payload)
rm -rf "$IOS_DIR/Payload"

echo "✅ Готово! Перекинь файл на iPhone и установи через SideStore:"
ls -lh "$OUT_IPA"
