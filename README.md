# dev-bootstrap

Idempotent, cross-platform scripts that provision a fresh machine for **native iOS (macOS) + native Android + web/backend** development. Re-runnable any time — they only install what's missing.

| OS | Script | Notes |
|---|---|---|
| **macOS** (Apple Silicon / Intel) | `./bootstrap.sh` | Full stack incl. iOS tooling, casks, Apple `container` |
| **Linux** (apt/dnf/pacman/zypper) | `./bootstrap.sh` | Portable subset via Homebrew; no iOS/casks |
| **Windows** (native) | `bootstrap.ps1` | winget + scoop; no iOS (impossible on Windows) |
| **Windows** (WSL2) | `bootstrap.ps1 -SetupWSL` → then `./bootstrap.sh` in the distro | Best for Docker/Linux containers |

The scripts **detect the OS automatically** and skip what doesn't apply (e.g. `bootstrap.sh` refuses to run in a Windows shell and points you to `bootstrap.ps1`, and vice-versa).

## Quick start

### macOS / Linux / WSL2
```sh
git clone https://github.com/yusha/dev-bootstrap.git
cd dev-bootstrap
./bootstrap.sh
```
> A fresh Mac may pop the **Xcode Command Line Tools** installer — click through it, then re-run. You'll be asked for your password once (Homebrew / system JDK / mkcert).

### Windows
```powershell
git clone https://github.com/yusha/dev-bootstrap.git
cd dev-bootstrap
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
.\bootstrap.ps1
# add WSL2 (Ubuntu) for Linux containers:
.\bootstrap.ps1 -SetupWSL
```

## What it installs

| Area | Tools |
|---|---|
| **Package mgr** | Homebrew (macOS/Linux) · winget + scoop (Windows) |
| **Languages** | Node LTS (fnm) + pnpm/yarn/bun/corepack · Python (latest) + 3.12 · Ruby (rbenv 3.3.5) · PHP 8.4 + Composer · Go · Rust (rustup) · OpenJDK 17 |
| **iOS** *(macOS only)* | CocoaPods, SwiftLint, SwiftFormat, xcbeautify, Periphery, fastlane |
| **Android** | Android Studio, command-line tools, Gradle |
| **Services** *(macOS/Linux)* | httpd, redis, mariadb, postgresql@16, memcached, php-fpm 8.4 |
| **Containers** | macOS: OrbStack, Colima, docker CLI/compose/buildx, kubectl, helm, k9s, Apple `container` · Windows: via WSL2 |
| **CLI utils** | git, gh, git-lfs, ripgrep, fd, fzf, bat, eza, jq, yq, tmux, httpie, wget, mkcert, nss, tree, htop, tldr, lazygit, ngrok, cloudflared, age |
| **Media/image/PDF** | ffmpeg, ImageMagick, libvips, tesseract (OCR), exiftool, pngquant, oxipng, jpegoptim, gifsicle, webp, svgo, poppler, ghostscript, qpdf, pandoc, yt-dlp, gnupg, Playwright (+ headless Chromium for HTML→PDF & screenshots) |
| **GUI apps** | iTerm2/Rectangle/TablePlus (mac) · VS Code, Cursor, Postman, Windows Terminal, TablePlus (win) |
| **Config** | shell rc files, `~/.docker/config.json`, system JDK link, **git identity (name only) + GitHub no-reply email**, ed25519 SSH key + `~/.ssh/config`, mkcert local CA |

## Idempotent & safe

Every step checks before acting:
- brew formulae/casks, winget, scoop: only missing ones install (casks use `--adopt` to take over a pre-existing app like a manually-installed VS Code).
- Node/Ruby/Rust/fastlane: skipped if present.
- Shell-config blocks are marker-guarded (`# >>> dev-bootstrap >>>`) — never duplicated.
- SSH key / git config / services: created or started only if needed.

Fixes baked in from real-world breakage:
- forces standalone `pnpm`/`yarn` to win the corepack bin collision (+ silences the corepack prompt);
- links `php@8.4` over the core `php` Composer drags in;
- **Apple `container`**: creates the missing `libexec/container-plugins` symlink (Homebrew doesn't link `libexec`, so the apiserver can't find its network plugin and hangs) and installs the recommended Linux kernel.

## Options

**bootstrap.sh** (env vars):
```sh
SETUP_NOPASSWD_SUDO=1 ./bootstrap.sh   # passwordless sudo for your user (OFF by default)
SKIP_CASKS=1          ./bootstrap.sh   # skip GUI apps / casks
SKIP_SERVICES=1       ./bootstrap.sh   # don't start background services
NONINTERACTIVE=1      ./bootstrap.sh
GIT_USER_NAME="…" GIT_USER_EMAIL="…" ./bootstrap.sh
RUBY_VERSION=3.3.6    ./bootstrap.sh
```

**bootstrap.ps1** (params): `-SetupWSL`, `-SkipGui`, `-NonInteractive`, `-GitUserName`, `-GitUserEmail`.

## Manual steps the scripts can't do

Printed at the end of every run:
1. Add the printed SSH public key to GitHub (`https://github.com/settings/ssh/new`), or `gh ssh-key add`.
2. `gh auth login` (browser flow). For SSH-key upload via `gh`: `gh auth refresh -h github.com -s admin:public_key`.
3. macOS/iOS: install **Xcode** from the App Store, then `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.
4. Open **Android Studio** once (SDK wizard); on macOS open **OrbStack** once (Docker engine).
5. Open a **new terminal** so the config takes effect.

## Notes / scope

- **iOS dev requires macOS** — Xcode, Simulators, and code-signing don't exist on Windows/Linux. Those machines get the Android + web/backend subset.
- Does **not** install: Docker Desktop, React Native, Expo, Flutter, Ionic, nginx, caddy, valkey, the Temurin JDK.
- Windows containers: use **WSL2** (`-SetupWSL`) or Podman/Rancher Desktop.
- Windows tooling is winget/scoop-based; if an ID has drifted, the script logs it — check `winget search <name>`.
- Android SDK (macOS): brew's `sdkmanager` defaults its root to `$(brew --prefix)/share/android-commandlinetools`, but `ANDROID_HOME=~/Library/Android/sdk`. Pass `--sdk_root="$ANDROID_HOME"` when installing components from the CLI.
