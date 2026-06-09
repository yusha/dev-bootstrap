<div align="center">

# dev-bootstrap

### One idempotent script that turns a fresh machine into a full native-iOS + Android + web/backend dev box.

[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![Bash](https://img.shields.io/badge/Bash-3.2%2B-4EAA25.svg?logo=gnubash&logoColor=white)](#-quick-start)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B%20%7C%207-5391FE.svg?logo=powershell&logoColor=white)](#-quick-start)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20WSL2%20%7C%20Windows-lightgrey.svg)](#-platform-support)
[![Release](https://img.shields.io/github/v/release/yusha/dev-bootstrap?color=blue)](https://github.com/yusha/dev-bootstrap/releases)
[![Re-runnable](https://img.shields.io/badge/re--runnable-idempotent-brightgreen.svg)](#-idempotent--safe)

**Clone it, run one script, get the whole toolchain** — languages, mobile + web tooling, services, containers, CLI and media utilities, plus git/SSH/HTTPS config. It detects your OS and **only installs what's missing**, so it's safe to run again any time.

</div>

> [!NOTE]
> Not affiliated with Apple, Homebrew, Microsoft, or any vendor named here. Provided under the [MIT License](LICENSE) with no warranty — see the [Disclaimer](#-disclaimer). It installs software and edits your shell config; skim `bootstrap.sh` / `bootstrap.ps1` before running, and prefer a fresh machine.

---

## Contents

- [Highlights](#-highlights)
- [Quick start](#-quick-start)
- [Platform support](#-platform-support)
- [What's installed](#-whats-installed)
- [Idempotent & safe](#-idempotent--safe)
- [Fixes baked in](#-fixes-baked-in)
- [Options](#-options)
- [Manual steps](#-manual-steps)
- [Deliberately not installed](#-deliberately-not-installed)
- [Disclaimer](#-disclaimer)
- [Roadmap & contributing](#-roadmap--contributing)
- [License](#license)

---

## ✨ Highlights

| | |
|---|---|
| **One command per OS** | `./bootstrap.sh` (macOS / Linux / WSL2) or `.\bootstrap.ps1` (Windows). Each detects the OS and skips what doesn't apply. |
| **Truly idempotent** | Every step checks before acting — re-running only fills gaps, never duplicates config or re-downloads what's present. |
| **Native iOS + Android + web** | Full Apple toolchain on macOS (Xcode tools, CocoaPods, fastlane, Apple `container`), Android + web/backend everywhere it can run. |
| **Batteries included** | Languages, services, containers, ~40 CLI/media tools, and GUI apps — one curated, opinionated stack. |
| **Real fixes baked in** | The non-obvious breakage (corepack/pnpm collision, php@8.4 linking, Apple-container plugin path) is handled for you. |
| **Privacy-clean** | Configures git as a name-only identity with a GitHub no-reply email — no personal address committed anywhere. |
| **Bash 3.2 safe** | Runs on the stock macOS shell on a brand-new Mac; no prerequisites beyond `git`. |

---

## 🚀 Quick start

### macOS / Linux / WSL2

```sh
git clone https://github.com/yusha/dev-bootstrap.git
cd dev-bootstrap
./bootstrap.sh
```

> [!TIP]
> A fresh Mac may pop the **Xcode Command Line Tools** installer — click through it, then re-run. You'll be asked for your password once (Homebrew, the system JDK link, mkcert).

### Windows

```powershell
git clone https://github.com/yusha/dev-bootstrap.git
cd dev-bootstrap
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
.\bootstrap.ps1

# add WSL2 (Ubuntu) for Docker / Linux containers, then run ./bootstrap.sh inside it:
.\bootstrap.ps1 -SetupWSL
```

> [!TIP]
> The recommended way to do a new computer: install **Claude** + **git**, clone this repo, and ask Claude to run the script for your OS.

---

## 🧭 Platform support

| OS | Script | Coverage |
|---|---|---|
| **macOS** (Apple Silicon / Intel) | `bootstrap.sh` | **Everything** — incl. iOS tooling, GUI casks, Apple `container` (macOS 26+) |
| **Linux** (apt / dnf / pacman / zypper) | `bootstrap.sh` | Languages, CLI, services, containers, media — via Homebrew; **no iOS / casks** |
| **Windows** (native) | `bootstrap.ps1` | Languages, CLI, GUI, Android, media via winget + scoop; **no iOS** (impossible on Windows) |
| **Windows** (WSL2) | `bootstrap.ps1 -SetupWSL` → `bootstrap.sh` | The Linux subset, ideal for Docker / Linux containers |

`bootstrap.sh` refuses to run in a Windows shell and points you to `bootstrap.ps1` (and vice-versa). iOS development genuinely requires macOS — Xcode, the Simulator, and code-signing exist nowhere else.

---

## 📦 What's installed

| Area | Tools |
|---|---|
| **Package managers** | Homebrew (macOS/Linux) · winget + scoop (Windows) |
| **Languages** | Node LTS (fnm) + pnpm/yarn/bun/corepack · Python (latest) + 3.12 · Ruby (rbenv 3.3.5) · PHP 8.4 + Composer · Go · Rust (rustup) · OpenJDK 17 |
| **iOS** *(macOS)* | CocoaPods, SwiftLint, SwiftFormat, xcbeautify, Periphery, fastlane |
| **Android** | Android Studio, command-line tools, Gradle |
| **Services** *(macOS/Linux)* | httpd, redis, mariadb, postgresql@16, memcached, php-fpm 8.4 |
| **Containers** | macOS: OrbStack, Colima, docker CLI/compose/buildx, kubectl, helm, k9s, Apple `container` · Windows: via WSL2 |
| **CLI utilities** | git, gh, git-lfs, ripgrep, fd, fzf, bat, eza, jq, yq, tmux, httpie, wget, mkcert, nss, tree, htop, tldr, lazygit, ngrok, cloudflared, age |
| **Media / image / PDF** | ffmpeg, ImageMagick, libvips, tesseract (OCR), exiftool, pngquant, oxipng, jpegoptim, gifsicle, webp, svgo, poppler, ghostscript, qpdf, pandoc, yt-dlp, gnupg, Playwright (+ headless Chromium for HTML→PDF & screenshots) |
| **GUI apps** | iTerm2 · Rectangle · TablePlus (macOS) · VS Code · Cursor · Postman · Windows Terminal (Windows) |
| **Config** | shell rc files · `~/.docker/config.json` · system JDK link · git identity + ed25519 SSH key + `~/.ssh/config` · mkcert local CA |

---

## 🔁 Idempotent & safe

Every step checks before it acts:

- **Packages** — brew formulae/casks, winget, and scoop install only what's missing; casks use `--adopt` to take over a pre-existing app (e.g. a hand-installed VS Code) instead of erroring.
- **Runtimes** — Node / Ruby / Rust / fastlane are skipped when already present.
- **Shell config** — blocks are marker-guarded (`# >>> dev-bootstrap >>>`) and never duplicated on re-run.
- **Identity & services** — SSH key, git config, and background services are created or started only if needed.
- **Sudo** — primed once and kept alive for the run; passwordless sudo is **opt-in** (`SETUP_NOPASSWD_SUDO=1`), never silent.

Each run ends with a summary of anything that failed, the new machine's SSH public key, and the remaining manual steps.

---

## 🩹 Fixes baked in

Things that bit during the original setup, so they don't bite you:

- **corepack vs. pnpm/yarn** — forces the standalone `pnpm`/`yarn` to win the global-bin collision and silences corepack's download prompt.
- **PHP 8.4** — `brew link --overwrite --force php@8.4` so the shivammathur build wins over the core `php` that Composer drags in.
- **Apple `container`** — Homebrew links the binaries but not `libexec`, so the apiserver can't find its network plugin and *hangs*. The script creates the missing `$(brew --prefix)/libexec/container-plugins` symlink and installs the recommended Linux kernel (`container system kernel set --recommended`).

---

## ⚙️ Options

**`bootstrap.sh`** — environment variables:

| Variable | Effect |
|---|---|
| `SETUP_NOPASSWD_SUDO=1` | Configure passwordless sudo for your user (**off** by default). |
| `SKIP_CASKS=1` | Skip GUI apps / casks. |
| `SKIP_SERVICES=1` | Don't start background services. |
| `NONINTERACTIVE=1` | Assume safe defaults, don't prompt. |
| `GIT_USER_NAME` / `GIT_USER_EMAIL` | Override the git identity. |
| `RUBY_VERSION` | rbenv Ruby version (default `3.3.5`). |

**`bootstrap.ps1`** — parameters: `-SetupWSL`, `-SkipGui`, `-NonInteractive`, `-GitUserName`, `-GitUserEmail`.

---

## 📋 Manual steps

Printed at the end of every run — the few things that can't be automated:

1. Add the printed **SSH public key** to GitHub (`https://github.com/settings/ssh/new`), or `gh ssh-key add`.
2. `gh auth login` (browser flow). To let `gh` upload the key: `gh auth refresh -h github.com -s admin:public_key`.
3. macOS/iOS: install **Xcode** from the App Store, then `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.
4. Open **Android Studio** once (SDK wizard); on macOS open **OrbStack** once (Docker engine).
5. Open a **new terminal** so `~/.zprofile` / `~/.zshrc` take effect.

---

## 🚫 Deliberately not installed

Docker Desktop · React Native · Expo · Flutter · Ionic · nginx · caddy · valkey · the Temurin JDK.

> Containers use **OrbStack** (macOS) or **WSL2** (Windows). Java is the keg-only **OpenJDK 17** (Microsoft build on Windows), not Temurin.

---

## ⚠️ Disclaimer

<div align="center">

[![Use at your own risk](https://img.shields.io/badge/%E2%9A%A0%20USE%20AT%20YOUR%20OWN%20RISK-NO%20WARRANTY%20%C2%B7%20NO%20LIABILITY-F4C20D?style=for-the-badge&labelColor=B8860B)](#-disclaimer)

</div>

> The binding legal terms are in the **[MIT License](LICENSE)**. The plain-language summary below supplements, and does not replace, that license.

**No warranty.** This software is provided free of charge, **"AS IS"** and **"AS AVAILABLE"**, without warranty of any kind, express, implied, or statutory, including the implied warranties of merchantability, fitness for a particular purpose, and non-infringement.

**It changes your system.** These scripts install software, modify shell configuration, generate SSH keys, install a local certificate authority, can start system services, and — only when you opt in — configure passwordless sudo. You are solely responsible for understanding what they do and for any consequences of running them. Review the source first and prefer a machine you can re-image.

**Limitation of liability.** To the maximum extent permitted by law, in no event shall the author or any contributor be liable for any claim, damages, or other liability — including data loss, broken configuration, or service disruption — arising from or in connection with the software or its use, even if advised of the possibility of such damage.

**Acknowledgement.** By downloading, running, or using this software you agree you have read and accepted this disclaimer and the [MIT License](LICENSE).

---

## 🗺️ Roadmap & contributing

Issues and pull requests welcome. Useful contributions: a hardened/tested native-package-manager Linux path, a `Brewfile` export, optional dotfiles/editor-extension provisioning, and a CI lint workflow (`shellcheck` + PSScriptAnalyzer).

## License

[MIT](LICENSE). Copyright (c) 2026 Yusha.
