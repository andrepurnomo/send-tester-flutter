# Flutter Auto Build Script

One-click build & distribute Flutter APK to testers via Telegram.

## Features

- 🔢 **Auto build number** - Format `YYMMDD` + sequence (e.g., `25113001`, `25113002`)
- 📝 **Auto changelog** - Generated from git commits since last build
- 📦 **Consistent naming** - `appname-v1.0.0-b25113001.apk`
- 📋 **Build history** - Logged to `BUILDS.md`
- 🧹 **Auto cleanup** - Keeps only last N builds
- 📤 **Telegram upload** - Send APK directly to tester group

## Quick Start

```bash
# Run build
./scripts/build.sh
```

That's it. APK will be in `releases/` folder.

## Configuration

Create `scripts/.env`:

```bash
# App name (default: folder name)
APP_NAME=MyApp

# Keep last N builds (default: 5)
KEEP_BUILDS=5

# Keep last N entries in BUILDS.md (default: 20)
KEEP_BUILD_LOGS=20

# Telegram (optional)
TELEGRAM_BOT_TOKEN=your_bot_token
TELEGRAM_CHAT_ID=your_chat_id
```

## Telegram Setup

1. Create bot via [@BotFather](https://t.me/BotFather)
2. Get your chat ID private or group
3. Add bot to your tester group
4. Set `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` in `.env`

## Build Output

```
releases/
├── myapp-v1.0.0-b25113001.apk
├── myapp-v1.0.0-b25113002.apk
└── myapp-v1.1.0-b25120101.apk
```

## Build History

Automatically logged to `BUILDS.md`:

| Date | Version | Build | Commit | Changelog |
|------|---------|-------|--------|-----------|
| 2025-11-30 10:30:00 | 1.0.0 | 25113001 | abc123 | • feat: add dark mode • fix: login error |

## Requirements

- Flutter SDK
- Git
- Bash
- curl (for Telegram upload)

## License

MIT
