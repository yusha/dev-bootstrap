#!/usr/bin/env bash
#
# dev-bootstrap — idempotent developer-machine bootstrap (macOS / Linux / WSL2)
# ---------------------------------------------------------------------------
# Provisions a machine for native-iOS (macOS only) + native-Android + web/backend
# development. Safe to re-run: every step checks before acting.
#
#   macOS / Linux / WSL2 :  ./bootstrap.sh
#   Windows (native)     :  use bootstrap.ps1 in PowerShell instead
#
# Optional env toggles:
#   NONINTERACTIVE=1        Don't prompt; assume safe defaults.
#   SETUP_NOPASSWD_SUDO=1   Configure passwordless sudo for this user (OFF by default).
#   SKIP_CASKS=1            Skip GUI apps / casks (macOS).
#   SKIP_SERVICES=1         Don't start background services.
#   GIT_USER_NAME=...       Override git author name.
#   GIT_USER_EMAIL=...      Override git author email.
#   RUBY_VERSION=3.3.5      rbenv Ruby version.
#
# Written to be Bash 3.2 compatible (the macOS system bash).
# ---------------------------------------------------------------------------

set -uo pipefail

# ----------------------------------------------------------------- config ---
# Defaults publish as "Yusha" with the GitHub no-reply address (keeps the real
# email out of any commit). Override via env vars above for a different user.
GIT_USER_NAME="${GIT_USER_NAME:-Yusha}"
GIT_USER_EMAIL="${GIT_USER_EMAIL:-473559+yusha@users.noreply.github.com}"
RUBY_VERSION="${RUBY_VERSION:-3.3.5}"
: "${NONINTERACTIVE:=0}"
: "${SETUP_NOPASSWD_SUDO:=0}"
: "${SKIP_CASKS:=0}"
: "${SKIP_SERVICES:=0}"

# ------------------------------------------------------------- ui helpers ---
if [ -t 1 ]; then
  C_BLUE=$'\033[1;34m'; C_GRN=$'\033[1;32m'; C_YEL=$'\033[1;33m'
  C_RED=$'\033[1;31m';  C_DIM=$'\033[2m';   C_RST=$'\033[0m'
else
  C_BLUE=; C_GRN=; C_YEL=; C_RED=; C_DIM=; C_RST=
fi
section(){ printf '\n%s==>%s %s\n' "$C_BLUE" "$C_RST" "$*"; }
note(){    printf '   %s%s%s\n'    "$C_DIM"  "$*" "$C_RST"; }
ok(){      printf '   %s✓%s %s\n'  "$C_GRN"  "$C_RST" "$*"; }
skip(){    printf '   %s•%s %s\n'  "$C_DIM"  "$C_RST" "$*"; }
warn(){    printf '   %s!%s %s\n'  "$C_YEL"  "$C_RST" "$*" >&2; }
fail(){    printf '   %s✗%s %s\n'  "$C_RED"  "$C_RST" "$*" >&2; }
have(){ command -v "$1" >/dev/null 2>&1; }

RESULT_FAIL=()
add_fail(){ RESULT_FAIL+=("$1"); }

# ------------------------------------------------------------- os / arch ----
OS="$(uname -s)"; ARCH="$(uname -m)"
IS_MAC=0; IS_WSL=0
case "$OS" in
  Darwin) IS_MAC=1 ;;
  Linux)  IS_MAC=0 ;;
  MINGW*|MSYS*|CYGWIN*)
    fail "Detected a Windows shell ($OS)."
    echo  "   Run the Windows bootstrap in PowerShell instead:  ./bootstrap.ps1"
    exit 2 ;;
  *) fail "Unsupported OS: $OS"; exit 1 ;;
esac
is_mac(){ [ "$IS_MAC" = 1 ]; }
macos_major(){ sw_vers -productVersion 2>/dev/null | cut -d. -f1; }
# WSL?
if [ "$IS_MAC" = 0 ] && grep -qiE 'microsoft|wsl' /proc/sys/kernel/osrelease 2>/dev/null; then IS_WSL=1; fi

if is_mac; then
  if [ "$ARCH" = "arm64" ]; then BREW_PREFIX="/opt/homebrew"; else BREW_PREFIX="/usr/local"; fi
else
  BREW_PREFIX="/home/linuxbrew/.linuxbrew"
fi

# --------------------------------------------------------------- sudo -------
SUDO_KEEPALIVE_PID=""
cleanup(){ [ -n "$SUDO_KEEPALIVE_PID" ] && kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; }
trap cleanup EXIT

prime_sudo(){
  if sudo -n true 2>/dev/null; then return 0; fi
  if [ "$NONINTERACTIVE" = 1 ]; then
    warn "sudo needs a password but NONINTERACTIVE=1 — privileged steps may fail"; return 0
  fi
  echo "Some steps need administrator access; you may be prompted for your password once."
  sudo -v || { fail "sudo authentication failed"; return 1; }
  ( while true; do sudo -n true 2>/dev/null; sleep 50; kill -0 "$$" 2>/dev/null || exit 0; done ) &
  SUDO_KEEPALIVE_PID=$!
}

setup_nopasswd_sudo(){
  [ "$SETUP_NOPASSWD_SUDO" = 1 ] || { skip "passwordless sudo (set SETUP_NOPASSWD_SUDO=1 to enable)"; return 0; }
  is_mac || { skip "passwordless sudo step is macOS-specific here"; return 0; }
  local u f tmp; u="$(whoami)"; f="/etc/sudoers.d/${u}-nopasswd"
  if sudo -n test -f "$f" 2>/dev/null; then ok "passwordless sudo already configured"; return 0; fi
  tmp="$(mktemp)"; printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$u" > "$tmp"
  if /usr/sbin/visudo -cf "$tmp" >/dev/null 2>&1; then
    sudo install -m 0440 -o root -g wheel "$tmp" "$f" \
      && ok "passwordless sudo configured ($f)" \
      || { fail "could not install sudoers file"; add_fail "passwordless-sudo"; }
  else
    fail "sudoers syntax validation failed; not installing"; add_fail "passwordless-sudo"
  fi
  rm -f "$tmp"
}

# ----------------------------------------------------- linux prerequisites --
LINUX_PKG=""
detect_linux_pkg(){
  if   have apt-get; then LINUX_PKG=apt
  elif have dnf;     then LINUX_PKG=dnf
  elif have pacman;  then LINUX_PKG=pacman
  elif have zypper;  then LINUX_PKG=zypper
  else LINUX_PKG=""; fi
}
install_linux_prereqs(){
  is_mac && return 0
  detect_linux_pkg
  [ -n "$LINUX_PKG" ] || { warn "no apt/dnf/pacman/zypper found; install Homebrew prerequisites manually"; return 0; }
  note "installing base build prerequisites via $LINUX_PKG…"
  case "$LINUX_PKG" in
    apt)    sudo apt-get update -y >/dev/null 2>&1
            sudo apt-get install -y build-essential procps curl file git ca-certificates >/dev/null 2>&1 ;;
    dnf)    sudo dnf groupinstall -y 'Development Tools' >/dev/null 2>&1
            sudo dnf install -y procps-ng curl file git ca-certificates >/dev/null 2>&1 ;;
    pacman) sudo pacman -Sy --noconfirm base-devel procps-ng curl file git ca-certificates >/dev/null 2>&1 ;;
    zypper) sudo zypper -n install -t pattern devel_basis >/dev/null 2>&1
            sudo zypper -n install procps curl file git ca-certificates >/dev/null 2>&1 ;;
  esac
  ok "Linux build prerequisites installed ($LINUX_PKG)"
}

# --------------------------------------------------------- brew helpers -----
install_homebrew(){
  if have brew; then
    ok "Homebrew present ($(brew --version 2>/dev/null | head -1))"
  else
    note "Installing Homebrew…"
    NONINTERACTIVE=1 /bin/bash -c \
      "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" \
      || { fail "Homebrew install failed"; exit 1; }
  fi
  local cand
  for cand in "$BREW_PREFIX/bin/brew" /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew" /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$cand" ]; then eval "$("$cand" shellenv)"; break; fi
  done
  have brew || { fail "brew not found after install"; exit 1; }
  BREW_PREFIX="$(brew --prefix)"
  export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1
}

ensure_formulae(){
  local missing=() f
  for f in "$@"; do
    brew list --formula --versions "$f" >/dev/null 2>&1 || missing+=("$f")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    note "installing formulae: ${missing[*]}"
    if brew install "${missing[@]}"; then ok "installed: ${missing[*]}"
    else fail "issues installing: ${missing[*]}"; add_fail "formulae: ${missing[*]}"; fi
  else
    skip "formulae already present: $*"
  fi
}

ensure_casks(){
  is_mac || { skip "casks (macOS only): $*"; return 0; }
  [ "$SKIP_CASKS" = 1 ] && { skip "casks (SKIP_CASKS=1): $*"; return 0; }
  local missing=() c
  for c in "$@"; do
    brew list --cask --versions "$c" >/dev/null 2>&1 || missing+=("$c")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    note "installing casks: ${missing[*]}"
    if brew install --cask --adopt "${missing[@]}"; then ok "installed casks: ${missing[*]}"
    else warn "some casks had issues: ${missing[*]}"; add_fail "casks: ${missing[*]}"; fi
  else
    skip "casks already present: $*"
  fi
}

# -------------------------------------------------------- shell config ------
write_shell_config(){
  local zprofile="$HOME/.zprofile" zshrc="$HOME/.zshrc" marker="# >>> dev-bootstrap >>>"

  if [ -f "$zprofile" ] && grep -qF "$marker" "$zprofile"; then
    skip "~/.zprofile already configured"
  else
    {
      printf '\n%s\n' "$marker"
      printf '# Homebrew\neval "$(%s/bin/brew shellenv)"\n' "$BREW_PREFIX"
      printf '# Rust / cargo\n[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"\n'
      if is_mac; then
        cat <<EOF
# Java — openjdk@17 (keg-only)
if [ -d "$BREW_PREFIX/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home" ]; then
  export JAVA_HOME="$BREW_PREFIX/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
  export PATH="\$JAVA_HOME/bin:\$PATH"
fi
# Android SDK
export ANDROID_HOME="\$HOME/Library/Android/sdk"
export ANDROID_SDK_ROOT="\$ANDROID_HOME"
export PATH="\$ANDROID_HOME/platform-tools:\$ANDROID_HOME/emulator:\$ANDROID_HOME/cmdline-tools/latest/bin:\$PATH"
if [ -d "$BREW_PREFIX/share/android-commandlinetools/cmdline-tools/latest/bin" ]; then
  export PATH="$BREW_PREFIX/share/android-commandlinetools/cmdline-tools/latest/bin:\$PATH"
fi
EOF
      else
        cat <<EOF
# Java — openjdk@17 (keg-only)
if [ -d "$BREW_PREFIX/opt/openjdk@17" ]; then
  export JAVA_HOME="$BREW_PREFIX/opt/openjdk@17"
  export PATH="\$JAVA_HOME/bin:\$PATH"
fi
# Android SDK
export ANDROID_HOME="\$HOME/Android/Sdk"
export ANDROID_SDK_ROOT="\$ANDROID_HOME"
export PATH="\$ANDROID_HOME/platform-tools:\$ANDROID_HOME/emulator:\$ANDROID_HOME/cmdline-tools/latest/bin:\$PATH"
EOF
      fi
      printf '# <<< dev-bootstrap <<<\n'
    } >> "$zprofile"
    ok "configured ~/.zprofile"
  fi

  if [ -f "$zshrc" ] && grep -qF "$marker" "$zshrc"; then
    skip "~/.zshrc already configured"
  else
    cat >> "$zshrc" <<'EOF'

# >>> dev-bootstrap >>>
export PATH="$HOME/.local/bin:$PATH"
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
command -v fnm   >/dev/null 2>&1 && eval "$(fnm env --use-on-cd)"
command -v rbenv >/dev/null 2>&1 && eval "$(rbenv init - zsh)"
# <<< dev-bootstrap <<<
EOF
    ok "configured ~/.zshrc"
  fi
}

# ---------------------------------------------------------- languages -------
setup_node(){
  ensure_formulae fnm
  eval "$(fnm env)" 2>/dev/null || true
  if ! fnm ls 2>/dev/null | grep -Eq 'v[0-9]+\.[0-9]+\.[0-9]+'; then
    note "installing Node LTS via fnm…"
    fnm install --lts || { fail "fnm install --lts"; add_fail "node"; return; }
  fi
  local v; v="$(fnm ls 2>/dev/null | grep -Eo 'v[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -1)"
  if [ -n "$v" ]; then fnm default "$v" >/dev/null 2>&1 || true; fnm use "$v" >/dev/null 2>&1 || true; fi
  have node && ok "node $(node -v 2>/dev/null) / npm $(npm -v 2>/dev/null)"
  npm install -g pnpm yarn bun corepack playwright svgo >/dev/null 2>&1 || warn "some npm globals failed"
  npm install -g pnpm yarn >/dev/null 2>&1 || true   # standalone pnpm/yarn must win the corepack bin collision
  if have playwright; then
    playwright install chromium >/dev/null 2>&1 \
      && ok "playwright + headless chromium" \
      || warn "playwright chromium download failed (run 'playwright install chromium')"
  fi
}

setup_ruby(){
  ensure_formulae rbenv ruby-build
  eval "$(rbenv init - bash)" 2>/dev/null || true
  if ! rbenv versions --bare 2>/dev/null | grep -qx "$RUBY_VERSION"; then
    note "compiling Ruby $RUBY_VERSION (a few minutes)…"
    rbenv install -s "$RUBY_VERSION" || { fail "ruby $RUBY_VERSION build"; add_fail "ruby"; return; }
  fi
  [ "$(rbenv global 2>/dev/null)" = "$RUBY_VERSION" ] || rbenv global "$RUBY_VERSION"
  rbenv rehash 2>/dev/null || true
  ok "ruby $(rbenv exec ruby -v 2>/dev/null | awk '{print $2}') (rbenv global)"
}

setup_rust(){
  if have rustc && [ -f "$HOME/.cargo/env" ]; then
    skip "rust already installed ($(rustc --version 2>/dev/null | awk '{print $2}'))"; return
  fi
  note "installing Rust via rustup…"
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y >/dev/null 2>&1 \
    || { fail "rustup install"; add_fail "rust"; return; }
  # shellcheck disable=SC1091
  [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
  have rustc && ok "rust $(rustc --version 2>/dev/null | awk '{print $2}')"
}

setup_java(){
  ensure_formulae openjdk@17
  if is_mac; then
    local jdk="$BREW_PREFIX/opt/openjdk@17/libexec/openjdk.jdk" target="/Library/Java/JavaVirtualMachines/openjdk-17.jdk"
    if [ -d "$jdk" ] && [ ! -e "$target" ]; then
      sudo ln -sfn "$jdk" "$target" 2>/dev/null \
        && ok "registered openjdk@17 as a system JDK" \
        || warn "could not create system JDK symlink"
    else
      skip "openjdk@17 system JDK link"
    fi
  fi
}

setup_php(){
  brew tap shivammathur/php >/dev/null 2>&1 || true
  if ! brew list --formula --versions php@8.4 >/dev/null 2>&1; then
    note "installing php@8.4 from shivammathur/php…"
    brew install shivammathur/php/php@8.4 || { fail "php@8.4"; add_fail "php@8.4"; }
  else
    skip "php@8.4 already present"
  fi
  ensure_formulae composer
  brew link --overwrite --force php@8.4 >/dev/null 2>&1 || true   # composer pulls core php; make @8.4 active
  have php && ok "php $(php -v 2>/dev/null | head -1 | awk '{print $2}')"
}

setup_fastlane(){
  is_mac || { skip "fastlane (iOS/macOS only)"; return; }
  eval "$(rbenv init - bash)" 2>/dev/null || true
  if rbenv exec gem list -i fastlane >/dev/null 2>&1; then skip "fastlane already installed"; return; fi
  note "installing fastlane gem into rbenv Ruby…"
  if rbenv exec gem install fastlane >/dev/null 2>&1; then rbenv rehash 2>/dev/null || true; ok "fastlane installed"
  else fail "fastlane gem install"; add_fail "fastlane"; fi
}

# ----------------------------------------------------------- services -------
start_services(){
  [ "$SKIP_SERVICES" = 1 ] && { skip "services (SKIP_SERVICES=1)"; return; }
  local s
  for s in "$@"; do
    brew services start "$s" >/dev/null 2>&1 && ok "service started: $s" || warn "could not start service: $s"
  done
}

# ----------------------------------------------------------- containers -----
setup_docker_config(){
  local cfg="$HOME/.docker/config.json" dir="$BREW_PREFIX/lib/docker/cli-plugins"
  mkdir -p "$HOME/.docker"
  if [ ! -f "$cfg" ]; then
    printf '{\n  "cliPluginsExtraDirs": [\n    "%s"\n  ]\n}\n' "$dir" > "$cfg"
    ok "wrote ~/.docker/config.json (cliPluginsExtraDirs)"
  elif have jq && ! grep -q cliPluginsExtraDirs "$cfg"; then
    if jq --arg d "$dir" '. + {cliPluginsExtraDirs: ((.cliPluginsExtraDirs // []) + [$d] | unique)}' "$cfg" > "$cfg.tmp" 2>/dev/null; then
      mv "$cfg.tmp" "$cfg"; ok "merged cliPluginsExtraDirs into ~/.docker/config.json"
    else
      rm -f "$cfg.tmp"; warn "could not merge docker config (edit ~/.docker/config.json manually)"
    fi
  else
    skip "docker cliPluginsExtraDirs already configured"
  fi
}

setup_apple_container(){
  is_mac || { skip "Apple container (macOS only)"; return; }
  local maj; maj="$(macos_major)"
  if [ -z "$maj" ] || [ "$maj" -lt 26 ]; then skip "Apple container needs macOS 26+ (have ${maj:-unknown})"; return; fi
  ensure_formulae container
  # Homebrew links the binaries but NOT libexec, while the apiserver looks for its
  # plugins under $CONTAINER_INSTALL_ROOT(=brew prefix)/libexec/container-plugins.
  # Without this symlink the apiserver dies ("cannot find any plugins with type
  # network") and every `container` command hangs. The opt/ path survives upgrades.
  if [ ! -e "$BREW_PREFIX/libexec/container-plugins" ] && [ -d "$BREW_PREFIX/opt/container/libexec/container-plugins" ]; then
    mkdir -p "$BREW_PREFIX/libexec"
    ln -sfn "$BREW_PREFIX/opt/container/libexec/container-plugins" "$BREW_PREFIX/libexec/container-plugins" \
      && ok "linked container plugins into prefix"
  fi
  container system start >/dev/null 2>&1 \
    || launchctl kickstart -k "gui/$(id -u)/com.apple.container.apiserver" >/dev/null 2>&1 || true
  local sentinel="${XDG_CACHE_HOME:-$HOME/.cache}/dev-bootstrap"; mkdir -p "$sentinel"
  if [ -f "$sentinel/container-kernel.done" ]; then
    skip "container kernel already configured"
  elif container system kernel set --recommended >/dev/null 2>&1; then
    touch "$sentinel/container-kernel.done"; ok "installed recommended container kernel"
  else
    warn "could not set container kernel (run 'container system kernel set --recommended')"
  fi
}

# ----------------------------------------------------------- git / ssh ------
setup_git_ssh(){
  git config --global user.name  "$GIT_USER_NAME"
  git config --global user.email "$GIT_USER_EMAIL"
  have git-lfs && git lfs install >/dev/null 2>&1 || true
  ok "git identity: $GIT_USER_NAME <$GIT_USER_EMAIL>"

  mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"
  if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
    ssh-keygen -t ed25519 -C "$GIT_USER_EMAIL" -f "$HOME/.ssh/id_ed25519" -N "" -q && ok "generated ed25519 SSH key"
  else
    skip "SSH key already exists"
  fi

  if [ ! -f "$HOME/.ssh/config" ] || ! grep -q "Host github.com" "$HOME/.ssh/config"; then
    {
      printf '\nHost github.com\n  HostName github.com\n  User git\n'
      is_mac && printf '  UseKeychain yes\n'
      printf '  AddKeysToAgent yes\n  IdentityFile ~/.ssh/id_ed25519\n'
    } >> "$HOME/.ssh/config"
    chmod 600 "$HOME/.ssh/config"
    ok "added github.com block to ~/.ssh/config"
  else
    skip "github.com SSH config already present"
  fi

  if is_mac; then ssh-add --apple-use-keychain "$HOME/.ssh/id_ed25519" >/dev/null 2>&1 || true
  else ssh-add "$HOME/.ssh/id_ed25519" >/dev/null 2>&1 || true; fi
}

setup_mkcert(){
  have mkcert || { skip "mkcert not installed"; return; }
  mkcert -install >/dev/null 2>&1 && ok "mkcert local CA installed" || warn "mkcert -install failed (needs sudo / nss)"
}

setup_xcode_clt(){
  is_mac || return 0
  if xcode-select -p >/dev/null 2>&1; then
    ok "Xcode command line tools present ($(xcode-select -p))"
  else
    warn "Triggering Xcode Command Line Tools install — finish the GUI prompt, then re-run."
    xcode-select --install >/dev/null 2>&1 || true
  fi
}

# ------------------------------------------------------------- summary ------
print_summary(){
  section "Summary"
  if [ "${#RESULT_FAIL[@]}" -gt 0 ]; then
    fail "${#RESULT_FAIL[@]} item(s) had issues:"
    local x; for x in "${RESULT_FAIL[@]}"; do printf '      - %s\n' "$x"; done
  else
    ok "All steps completed without errors."
  fi

  if [ -f "$HOME/.ssh/id_ed25519.pub" ]; then
    section "SSH public key — add to GitHub: https://github.com/settings/ssh/new"
    cat "$HOME/.ssh/id_ed25519.pub"
  fi

  section "Manual steps that can't be automated"
  cat <<'EOF'
   1. Add the SSH key above to GitHub (or: gh auth login; then
      gh auth refresh -h github.com -s admin:public_key && gh ssh-key add ~/.ssh/id_ed25519.pub --title "$(hostname)")
   2. gh auth login  — browser/device auth flow.
   3. macOS/iOS: install Xcode from the App Store, then:
        sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   4. Open Android Studio once (SDK wizard) and (macOS) OrbStack once (Docker engine).
   5. Open a NEW terminal so ~/.zprofile and ~/.zshrc load everything onto PATH.
EOF
}

# --------------------------------------------------------------- main -------
main(){
  local host_label="${OS}/${ARCH}"; [ "$IS_WSL" = 1 ] && host_label="$host_label (WSL2)"
  section "dev-bootstrap  —  ${host_label}  (Homebrew prefix: ${BREW_PREFIX})"
  if ! is_mac; then
    warn "Non-macOS host: macOS-only sections (Xcode, iOS tooling, GUI casks, Apple container) are skipped."
    [ "$IS_WSL" = 1 ] && note "WSL2 detected — great for the Linux/containers side of Windows."
  fi

  prime_sudo
  setup_nopasswd_sudo
  install_linux_prereqs
  setup_xcode_clt
  install_homebrew

  section "Shell configuration"
  write_shell_config

  section "CLI utilities"
  ensure_formulae git gh git-lfs ripgrep fd fzf bat eza jq yq tmux httpie wget \
                  mkcert nss tree htop tldr lazygit cloudflared age

  section "Languages & runtimes"
  ensure_formulae fnm python python@3.12 pipx go
  setup_node
  setup_ruby
  setup_rust
  setup_java
  setup_php

  if is_mac; then
    section "iOS tooling"
    ensure_formulae cocoapods swiftlint swiftformat xcbeautify periphery
    setup_fastlane
  fi

  section "Web / backend services"
  ensure_formulae httpd redis mariadb postgresql@16 memcached
  start_services httpd redis mariadb postgresql@16 memcached php@8.4

  section "Containers"
  ensure_formulae colima docker docker-compose docker-buildx kubernetes-cli helm k9s
  setup_docker_config
  ensure_casks orbstack
  setup_apple_container

  section "Android tooling"
  ensure_formulae gradle
  ensure_casks android-studio android-commandlinetools

  section "Media / image / PDF tools"
  ensure_formulae ffmpeg pngquant oxipng jpegoptim gifsicle webp imagemagick vips \
                  tesseract exiftool poppler ghostscript qpdf pandoc yt-dlp gnupg

  section "GUI applications"
  ensure_casks iterm2 visual-studio-code cursor rectangle postman tableplus ngrok

  section "Git & SSH"
  setup_git_ssh

  section "Local HTTPS (mkcert)"
  setup_mkcert

  print_summary
}

main "$@"
