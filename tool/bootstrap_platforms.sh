#!/usr/bin/env bash
# 补齐 Flutter 平台工程文件（Android gradle wrapper 与 iOS 工程），不覆盖已有文件。
# 用法：bash tool/bootstrap_platforms.sh [--skip-ios]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PLATFORMS="android,ios"
if [[ "${1:-}" == "--skip-ios" ]]; then
  PLATFORMS="android"
fi

SCAFFOLD="$(mktemp -d)/njit_pocket_scaffold"
mkdir -p "$(dirname "$SCAFFOLD")"

echo "-> 生成临时工程：$SCAFFOLD"
flutter create --no-pub --platforms="$PLATFORMS" --org cn.edu.njit --project-name njit_pocket "$SCAFFOLD"

mkdir -p android/gradle/wrapper
for f in gradlew gradlew.bat gradle/wrapper/gradle-wrapper.jar; do
  if [[ ! -f "android/$f" ]]; then
    cp "$SCAFFOLD/android/$f" "android/$f"
    echo "-> 已补齐 android/$f"
  fi
done
chmod +x android/gradlew || true

if [[ "$PLATFORMS" == *ios* && ! -d ios ]]; then
  cp -R "$SCAFFOLD/ios" ios
  echo "-> 已生成 ios/ 工程"
fi

rm -rf "$(dirname "$SCAFFOLD")"
echo "完成。接下来执行：flutter pub get"
