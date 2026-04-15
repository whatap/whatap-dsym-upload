#!/bin/bash
#
# whatap-dsym-upload.sh
# Xcode Archive 빌드 후 dSYM 파일을 WhatAp 서버에 업로드
#
# Usage (Xcode Build Phase "Run Script"):
#   "${SRCROOT}/scripts/whatap-dsym-upload.sh" \
#       --api-url "https://api.whatap.io" \
#       --pcode "1234" \
#       --api-token "YOUR_TOKEN"
#
# Or via environment variables:
#   WHATAP_API_URL, WHATAP_PCODE, WHATAP_API_TOKEN
#

set -u

# ---------- Defaults ----------
API_URL="${WHATAP_API_URL:-}"
PCODE="${WHATAP_PCODE:-}"
API_TOKEN="${WHATAP_API_TOKEN:-}"
APP_VERSION="${WHATAP_APP_VERSION:-}"
DSYM_PATH=""
FORCE_UPLOAD=false
VERBOSE=false

# ---------- Logging ----------
log_info()  { echo "[WhatAp dSYM] ℹ $*"; }
log_warn()  { echo "[WhatAp dSYM] ⚠ $*" >&2; }
log_error() { echo "[WhatAp dSYM] ✗ $*" >&2; }
log_ok()    { echo "[WhatAp dSYM] ✓ $*"; }
log_skip()  { echo "[WhatAp dSYM] ⊘ skip: $*"; }

usage() {
  cat <<EOF
Usage: $0 [options]

Options:
  --api-url URL         WhatAp API base URL (default: \$WHATAP_API_URL)
  --pcode CODE          WhatAp project code (default: \$WHATAP_PCODE)
  --api-token TOKEN     WhatAp API token (default: \$WHATAP_API_TOKEN)
  --app-version VER     App version (default: \$MARKETING_VERSION or Info.plist)
  --dsym-path PATH      Path to .dSYM (default: \$DWARF_DSYM_FOLDER_PATH/\$DWARF_DSYM_FILE_NAME)
  --force               Upload regardless of \$CONFIGURATION
  --verbose             Verbose curl output
  -h, --help            Show this help

Environment variables:
  WHATAP_API_URL, WHATAP_PCODE, WHATAP_API_TOKEN, WHATAP_APP_VERSION

Build-script usage:
  Runs only when CONFIGURATION=Release (unless --force).
  Upload failures do not fail the build.
EOF
}

# ---------- Parse args ----------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --api-url)     API_URL="$2"; shift 2 ;;
    --pcode)       PCODE="$2"; shift 2 ;;
    --api-token)   API_TOKEN="$2"; shift 2 ;;
    --app-version) APP_VERSION="$2"; shift 2 ;;
    --dsym-path)   DSYM_PATH="$2"; shift 2 ;;
    --force)       FORCE_UPLOAD=true; shift ;;
    --verbose)     VERBOSE=true; shift ;;
    -h|--help)     usage; exit 0 ;;
    *) log_error "Unknown option: $1"; usage; exit 0 ;;
  esac
done

# ---------- Config check (skip on Debug) ----------
CONFIG="${CONFIGURATION:-}"
if [[ "$FORCE_UPLOAD" != "true" && -n "$CONFIG" && "$CONFIG" != "Release" ]]; then
  log_skip "CONFIGURATION=$CONFIG (Release 빌드만 업로드)"
  exit 0
fi

# ---------- Required params ----------
if [[ -z "$API_URL" ]]; then
  log_skip "API_URL 미설정 (--api-url 또는 WHATAP_API_URL 환경변수 필요)"
  exit 0
fi
if [[ -z "$PCODE" ]]; then
  log_skip "PCODE 미설정 (--pcode 또는 WHATAP_PCODE 환경변수 필요)"
  exit 0
fi
if [[ -z "$API_TOKEN" ]]; then
  log_skip "API_TOKEN 미설정 (--api-token 또는 WHATAP_API_TOKEN 환경변수 필요)"
  exit 0
fi

# ---------- Resolve dSYM path ----------
if [[ -z "$DSYM_PATH" ]]; then
  if [[ -n "${DWARF_DSYM_FOLDER_PATH:-}" && -n "${DWARF_DSYM_FILE_NAME:-}" ]]; then
    DSYM_PATH="$DWARF_DSYM_FOLDER_PATH/$DWARF_DSYM_FILE_NAME"
  else
    log_skip "dSYM 경로를 찾을 수 없음 (--dsym-path 지정 또는 Xcode Build Phase에서 실행 필요)"
    exit 0
  fi
fi

if [[ ! -d "$DSYM_PATH" ]]; then
  log_error "dSYM 경로가 디렉토리가 아님: $DSYM_PATH"
  exit 0
fi

log_info "dSYM path: $DSYM_PATH"

# ---------- Resolve app version ----------
if [[ -z "$APP_VERSION" ]]; then
  APP_VERSION="${MARKETING_VERSION:-}"
fi
if [[ -z "$APP_VERSION" ]]; then
  # Try to read from Info.plist inside dSYM or product
  PLIST=""
  if [[ -n "${INFOPLIST_FILE:-}" && -f "${SRCROOT:-.}/$INFOPLIST_FILE" ]]; then
    PLIST="${SRCROOT:-.}/$INFOPLIST_FILE"
  fi
  if [[ -n "$PLIST" ]] && command -v /usr/libexec/PlistBuddy >/dev/null 2>&1; then
    APP_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST" 2>/dev/null || echo "")
  fi
fi
if [[ -z "$APP_VERSION" ]]; then
  APP_VERSION="unknown"
  log_warn "appVersion을 찾지 못해 'unknown'으로 설정"
fi
log_info "appVersion: $APP_VERSION"

# ---------- Extract UUID(s) ----------
UUID=""
if command -v dwarfdump >/dev/null 2>&1; then
  # First UUID line, first token after "UUID:"
  UUID_LINE=$(dwarfdump --uuid "$DSYM_PATH" 2>/dev/null | head -n 1)
  UUID=$(echo "$UUID_LINE" | awk '{print $2}')
fi
if [[ -z "$UUID" ]]; then
  UUID="$(basename "$DSYM_PATH" .dSYM)"
  log_warn "UUID 추출 실패 - 파일명 사용: $UUID"
else
  log_info "UUID: $UUID"
fi

# ---------- Zip ----------
TMP_DIR=$(mktemp -d -t whatap-dsym)
trap 'rm -rf "$TMP_DIR"' EXIT

ZIP_NAME="${UUID}.dSYM.zip"
ZIP_PATH="$TMP_DIR/$ZIP_NAME"

DSYM_DIR=$(dirname "$DSYM_PATH")
DSYM_BASE=$(basename "$DSYM_PATH")

log_info "zip 생성: $ZIP_PATH"
( cd "$DSYM_DIR" && zip -qr "$ZIP_PATH" "$DSYM_BASE" ) || {
  log_error "zip 생성 실패"
  exit 0
}

ZIP_SIZE=$(stat -f%z "$ZIP_PATH" 2>/dev/null || stat -c%s "$ZIP_PATH" 2>/dev/null || echo "?")
log_info "zip 크기: ${ZIP_SIZE} bytes"

# ---------- Upload ----------
UPLOAD_URL="${API_URL%/}/open/api/pcode/${PCODE}/dsym/upload?appVersion=$(printf '%s' "$APP_VERSION" | sed 's/ /%20/g')"
log_info "업로드: $UPLOAD_URL"

CURL_OPTS=(-sS -X POST
  -H "x-whatap-token: $API_TOKEN"
  -F "file=@${ZIP_PATH};type=application/zip"
  -w "\nHTTP_STATUS:%{http_code}\n"
  --max-time 300)

[[ "$VERBOSE" == "true" ]] && CURL_OPTS+=(-v)

RESPONSE=$(curl "${CURL_OPTS[@]}" "$UPLOAD_URL" 2>&1) || {
  log_error "curl 실패: $RESPONSE"
  exit 0
}

HTTP_CODE=$(echo "$RESPONSE" | grep -oE 'HTTP_STATUS:[0-9]+' | tail -n1 | cut -d: -f2)
BODY=$(echo "$RESPONSE" | sed '/HTTP_STATUS:/d')

if [[ "$HTTP_CODE" =~ ^2 ]]; then
  log_ok "업로드 성공 (HTTP $HTTP_CODE)"
  [[ -n "$BODY" ]] && log_info "응답: $BODY"
  exit 0
else
  log_error "업로드 실패 (HTTP ${HTTP_CODE:-?})"
  [[ -n "$BODY" ]] && log_error "응답: $BODY"
  exit 0
fi
