#!/bin/bash
set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

# ============================================================================
# CONFIG
# ============================================================================
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

# Load env file if exists
if [[ -f "$ENV_FILE" ]]; then
  source "$ENV_FILE"
fi

# Defaults (can be overridden in .env)
APP_NAME=${APP_NAME:-$(basename "$PROJECT_DIR")}  # Auto-detect from folder name
KEEP_BUILDS=${KEEP_BUILDS:-5}                      # Keep last N APK files
KEEP_BUILD_LOGS=${KEEP_BUILD_LOGS:-20}             # Keep last N entries in BUILDS.md

# Convert app name to lowercase for filenames
APP_NAME_LOWER=$(echo "$APP_NAME" | tr '[:upper:]' '[:lower:]')

# ============================================================================
# AUTO BUILD NUMBER: YYMMDD + sequence (e.g., 25113001, 25113002)
# ============================================================================
cd "$PROJECT_DIR"

TODAY=$(date +%y%m%d)
BUILD_LOG=".build_log"

# Read last build info
if [[ -f "$BUILD_LOG" ]]; then
  LAST_DATE=$(cat "$BUILD_LOG" | cut -d',' -f1)
  LAST_SEQ=$(cat "$BUILD_LOG" | cut -d',' -f2)
  LAST_COMMIT=$(cat "$BUILD_LOG" | cut -d',' -f3)
else
  LAST_DATE=""
  LAST_SEQ=0
  LAST_COMMIT=""
fi

# Calculate sequence
if [[ "$TODAY" == "$LAST_DATE" ]]; then
  SEQ=$((LAST_SEQ + 1))
else
  SEQ=1
fi

# Format: YYMMDD + 2-digit sequence
BUILD_NUMBER="${TODAY}$(printf '%02d' $SEQ)"
CURRENT_COMMIT=$(git rev-parse --short HEAD 2>/dev/null || echo "")

# ============================================================================
# VERSION
# ============================================================================
VERSION_NAME=$(grep 'version:' pubspec.yaml | cut -d' ' -f2 | cut -d'+' -f1)
VERSION="${VERSION_NAME}+${BUILD_NUMBER}"
APK_NAME="${APP_NAME_LOWER}-v${VERSION_NAME}-b${BUILD_NUMBER}.apk"
APK_PATH="build/app/outputs/flutter-apk/app-release.apk"
BUILD_DATE=$(date '+%Y-%m-%d %H:%M:%S')

echo -e "${CYAN}══════════════════════════════════════${NC}"
echo -e "${CYAN}  ${APP_NAME} Build System${NC}"
echo -e "${CYAN}══════════════════════════════════════${NC}"
echo -e "${YELLOW}📦 Version: ${VERSION_NAME}${NC}"
echo -e "${YELLOW}🔢 Build:   ${BUILD_NUMBER}${NC}"
echo ""

# ============================================================================
# CHANGELOG - Auto from git commits
# ============================================================================
CHANGELOG_FILE=$(mktemp)

echo -e "${YELLOW}📝 Generating changelog...${NC}"

if [[ -n "$LAST_COMMIT" ]]; then
  # Get commits since last build
  COMMITS=$(git log --oneline ${LAST_COMMIT}..HEAD 2>/dev/null | head -10)
else
  # First build, get last 5 commits
  COMMITS=$(git log --oneline -5 2>/dev/null)
fi

if [[ -n "$COMMITS" ]]; then
  echo "$COMMITS" | while read -r line; do
    # Remove commit hash, add bullet
    MSG=$(echo "$line" | cut -d' ' -f2-)
    echo "• $MSG" >> "$CHANGELOG_FILE"
  done
else
  echo "• No changelog" > "$CHANGELOG_FILE"
fi

echo ""
echo -e "${CYAN}── Changelog ──${NC}"
cat "$CHANGELOG_FILE"
echo -e "${CYAN}───────────────${NC}"
echo ""

# Ask to edit (skip if non-interactive)
if [[ -t 0 ]]; then
  read -p "Edit changelog? (y/N): " EDIT_CHOICE
  if [[ "$EDIT_CHOICE" =~ ^[Yy]$ ]]; then
    ${EDITOR:-nano} "$CHANGELOG_FILE"
  fi
fi

CHANGELOG=$(cat "$CHANGELOG_FILE")
rm "$CHANGELOG_FILE"

# ============================================================================
# BUILD
# ============================================================================
echo ""
run_cmd() {
  local label=$1
  shift
  echo -e "${YELLOW}${label}${NC}"
  OUTPUT=$("$@" 2>&1) || { echo -e "${RED}❌ Error:${NC}\n$OUTPUT"; exit 1; }
}

run_cmd "🧹 Cleaning build..." flutter clean
run_cmd "📥 Getting dependencies..." flutter pub get
run_cmd "🔍 Analyzing code..." flutter analyze --no-fatal-infos
run_cmd "🔨 Building APK..." flutter build apk --release --target-platform android-arm64 --build-name="${VERSION_NAME}" --build-number="${BUILD_NUMBER}"

# Copy with descriptive name
mkdir -p releases
cp "$APK_PATH" "releases/${APK_NAME}"

# Save build info for next build
echo "${TODAY},${SEQ},${CURRENT_COMMIT}" > "$BUILD_LOG"

echo ""
echo -e "${GREEN}✅ Build complete!${NC}"
echo -e "${GREEN}📦 APK: releases/${APK_NAME}${NC}"

# ============================================================================
# BUILD HISTORY - Append to BUILDS.md
# ============================================================================
BUILDS_FILE="BUILDS.md"

if [[ ! -f "$BUILDS_FILE" ]]; then
  cat > "$BUILDS_FILE" << 'EOF'
# Build History

| Date | Version | Build | Commit | Changelog |
|------|---------|-------|--------|-----------|
EOF
fi

# Format changelog for table (replace newlines with <br>)
CHANGELOG_ONELINE=$(echo "$CHANGELOG" | tr '\n' ' ' | sed 's/  */ /g')

# Append new build
echo "| ${BUILD_DATE} | ${VERSION_NAME} | ${BUILD_NUMBER} | ${CURRENT_COMMIT} | ${CHANGELOG_ONELINE} |" >> "$BUILDS_FILE"

echo -e "${GREEN}📋 Build logged to BUILDS.md${NC}"

# Keep only last N entries
HEADER_LINES=4  # "# Build History" + empty + table header + separator
TOTAL_LINES=$(wc -l < "$BUILDS_FILE")
DATA_LINES=$((TOTAL_LINES - HEADER_LINES))

if [[ $DATA_LINES -gt $KEEP_BUILD_LOGS ]]; then
  # Keep header + last N entries
  head -n $HEADER_LINES "$BUILDS_FILE" > "${BUILDS_FILE}.tmp"
  tail -n $KEEP_BUILD_LOGS "$BUILDS_FILE" >> "${BUILDS_FILE}.tmp"
  mv "${BUILDS_FILE}.tmp" "$BUILDS_FILE"
  echo -e "${YELLOW}📋 Trimmed BUILDS.md to last ${KEEP_BUILD_LOGS} entries${NC}"
fi

# ============================================================================
# CLEAN OLD BUILDS - Keep only last N builds
# ============================================================================
BUILD_COUNT=$(ls -1 releases/${APP_NAME_LOWER}-*.apk 2>/dev/null | wc -l)

if [[ $BUILD_COUNT -gt $KEEP_BUILDS ]]; then
  echo ""
  echo -e "${YELLOW}🧹 Cleaning old builds (keeping last ${KEEP_BUILDS})...${NC}"
  
  # Delete oldest builds, keep newest N
  ls -1t releases/${APP_NAME_LOWER}-*.apk | tail -n +$((KEEP_BUILDS + 1)) | while read -r old_apk; do
    rm "$old_apk"
    echo -e "${RED}   Deleted: $(basename $old_apk)${NC}"
  done
fi

# ============================================================================
# TELEGRAM UPLOAD (Optional)
# ============================================================================
if [[ -n "$TELEGRAM_BOT_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]]; then
  echo ""
  echo -e "${YELLOW}📤 Uploading to Telegram...${NC}"
  
  # Escape markdown special chars in changelog
  CHANGELOG_ESCAPED=$(echo "$CHANGELOG" | sed 's/[_*`\[]/\\&/g')
  
  CAPTION="🚀 *${APP_NAME} v${VERSION_NAME}* (Build ${BUILD_NUMBER})

📝 *Changelog:*
${CHANGELOG_ESCAPED}

📲 _Tap file to install_"
  
  RESPONSE=$(curl -s -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendDocument" \
    -F chat_id="${TELEGRAM_CHAT_ID}" \
    -F document=@"releases/${APK_NAME}" \
    -F caption="${CAPTION}" \
    -F parse_mode="Markdown")
  
  if echo "$RESPONSE" | grep -q '"ok":true'; then
    echo -e "${GREEN}✅ Uploaded to Telegram!${NC}"
  else
    echo -e "${RED}❌ Telegram error:${NC} $RESPONSE"
  fi
else
  echo ""
  echo -e "${YELLOW}💡 Tip: Set TELEGRAM_BOT_TOKEN & TELEGRAM_CHAT_ID in .env for auto-upload${NC}"
fi

echo ""
echo -e "${GREEN}🎉 Done!${NC}"
