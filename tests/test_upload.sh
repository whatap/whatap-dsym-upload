#!/bin/bash
#
# tests/test_upload.sh - whatap-dsym-upload.sh 통합 테스트
#
# - 임시 .dSYM 디렉토리를 생성하여 실제 서버로 업로드 시도
# - WHATAP_API_URL / WHATAP_PCODE / WHATAP_API_TOKEN 환경변수 필수
#
# Usage:
#   WHATAP_API_URL=https://service.whatap.io \
#   WHATAP_PCODE=1234 \
#   WHATAP_API_TOKEN=YOUR_TOKEN \
#   ./tests/test_upload.sh
#

set -u
cd "$(dirname "$0")/.."

: "${WHATAP_API_URL:?WHATAP_API_URL 환경변수를 설정하세요}"
: "${WHATAP_PCODE:?WHATAP_PCODE 환경변수를 설정하세요}"
: "${WHATAP_API_TOKEN:?WHATAP_API_TOKEN 환경변수를 설정하세요}"

API_URL="$WHATAP_API_URL"
PCODE="$WHATAP_PCODE"
API_TOKEN="$WHATAP_API_TOKEN"
APP_VERSION="${WHATAP_APP_VERSION:-1.0.0-test}"

WORK=$(mktemp -d -t whatap-dsym-test)
trap 'rm -rf "$WORK"' EXIT

echo "=== WhatAp dSYM Upload Test ==="
echo "API_URL     : $API_URL"
echo "PCODE       : $PCODE"
echo "APP_VERSION : $APP_VERSION"
echo "WORK DIR    : $WORK"
echo

# 1. 가짜 .dSYM 생성
DSYM="$WORK/TestApp.app.dSYM"
mkdir -p "$DSYM/Contents/Resources/DWARF"
cat > "$DSYM/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>English</string>
  <key>CFBundleIdentifier</key><string>com.apple.xcode.dsym.io.whatap.TestApp</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundlePackageType</key><string>dSYM</string>
  <key>CFBundleSignature</key><string>????</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
</dict>
</plist>
EOF

# 작은 더미 DWARF (실제 Mach-O 아님 - 서버 검증에 따라 실패 가능)
dd if=/dev/urandom of="$DSYM/Contents/Resources/DWARF/TestApp" bs=1024 count=8 2>/dev/null

echo "-- dSYM 생성: $DSYM"
ls -la "$DSYM/Contents/Resources/DWARF/"
echo

# 2. 스크립트 실행
echo "-- 스크립트 실행"
./whatap-dsym-upload.sh \
  --api-url "$API_URL" \
  --pcode "$PCODE" \
  --api-token "$API_TOKEN" \
  --app-version "$APP_VERSION" \
  --dsym-path "$DSYM" \
  --force \
  --verbose
STATUS=$?
echo
echo "-- exit status: $STATUS"
echo "=== done ==="
