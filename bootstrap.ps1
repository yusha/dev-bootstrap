<#
.SYNOPSIS
  dev-bootstrap for Windows — idempotent developer-machine setup (winget + scoop).

.DESCRIPTION
  Native-Windows counterpart to bootstrap.sh. Installs the cross-platform stack
  (languages, CLI tools, GUI apps, Android tooling, media tools) and configures
  git/SSH/mkcert. iOS tooling is impossible on Windows and is skipped.

  For Linux-style containers/services, use WSL2: run with -SetupWSL (or install
  WSL2 yourself), then run ./bootstrap.sh inside the Linux distro.

  Safe to re-run: every step checks before acting.

.EXAMPLE
  # In PowerShell:
  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
  .\bootstrap.ps1

.EXAMPLE
  .\bootstrap.ps1 -SetupWSL          # also install WSL2 (Ubuntu) for the Linux side
  .\bootstrap.ps1 -SkipGui           # skip desktop apps
#>
[CmdletBinding()]
param(
  [switch]$SetupWSL,
  [switch]$SkipGui,
  [switch]$NonInteractive,
  [string]$GitUserName  = 'Yusha',
  [string]$GitUserEmail = '473559+yusha@users.noreply.github.com'
)

$ErrorActionPreference = 'Continue'
$script:Failures = @()

# ----------------------------------------------------------------- ui -------
function Section($m){ Write-Host "`n==> $m" -ForegroundColor Cyan }
function Note($m){ Write-Host "   $m" -ForegroundColor DarkGray }
function Ok($m){ Write-Host "   [ok]   $m" -ForegroundColor Green }
function Skip($m){ Write-Host "   [skip] $m" -ForegroundColor DarkGray }
function Warn($m){ Write-Host "   [warn] $m" -ForegroundColor Yellow }
function Fail($m){ Write-Host "   [fail] $m" -ForegroundColor Red }

# -------------------------------------------------------------- os check ----
$onWindows = if ($null -eq $IsWindows) { $true } else { $IsWindows }   # 5.1 has no $IsWindows
if (-not $onWindows) {
  Fail "This script is for Windows. On macOS/Linux/WSL run ./bootstrap.sh instead."
  exit 1
}

# ------------------------------------------------------------ pkg helpers ---
function Has-Cmd($name){ [bool](Get-Command $name -ErrorAction SilentlyContinue) }
function Has-WinGet { Has-Cmd winget }

function Install-WinGet {
  param([Parameter(Mandatory)][string]$Id, [string]$Name)
  if (-not $Name) { $Name = $Id }
  if (-not (Has-WinGet)) { Skip "$Name (winget unavailable)"; return }
  $listed = winget list --id $Id -e --accept-source-agreements 2>$null | Select-String -SimpleMatch $Id
  if ($listed) { Skip "$Name already installed"; return }
  Note "installing $Name…"
  winget install -e --id $Id --silent --accept-package-agreements --accept-source-agreements 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) { Ok $Name } else { Warn "winget failed for $Name (exit $LASTEXITCODE)"; $script:Failures += $Name }
}

function Ensure-Scoop {
  if (Has-Cmd scoop) { return $true }
  if ($NonInteractive) { Skip "scoop not installed (skipping scoop-only tools)"; return $false }
  Note "installing scoop (user-scoped)…"
  try {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression | Out-Null
    scoop bucket add main   2>$null | Out-Null
    scoop bucket add extras 2>$null | Out-Null
    return (Has-Cmd scoop)
  } catch { Warn "scoop install failed: $_"; return $false }
}

function Install-Scoop {
  param([Parameter(Mandatory)][string]$Pkg)
  if (-not (Has-Cmd scoop)) { return }
  $listed = scoop list $Pkg 2>$null | Select-String -SimpleMatch $Pkg
  if ($listed) { Skip "$Pkg (scoop) already installed"; return }
  scoop install $Pkg 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) { Ok "$Pkg (scoop)" } else { Warn "scoop failed for $Pkg"; $script:Failures += "scoop:$Pkg" }
}

# --------------------------------------------------------------- start ------
Section "dev-bootstrap (Windows)  —  PowerShell $($PSVersionTable.PSVersion)"
if (-not (Has-WinGet)) {
  Warn "winget (App Installer) was not found."
  Note "Install 'App Installer' from the Microsoft Store (or https://aka.ms/getwinget), then re-run."
  Note "Continuing — scoop-based tools may still install."
}

# ------------------------------------------------------- languages/CLI ------
Section "Languages & runtimes"
Install-WinGet Schniz.fnm                     "fnm (Node version manager)"
Install-WinGet Python.Python.3.12             "Python 3.12"
Install-WinGet GoLang.Go                       "Go"
Install-WinGet Rustlang.Rustup                 "Rust (rustup)"
Install-WinGet Microsoft.OpenJDK.17            "OpenJDK 17 (Microsoft build, not Temurin)"
Install-WinGet RubyInstallerTeam.RubyWithDevKit.3.3 "Ruby 3.3 (+DevKit)"

Section "CLI utilities"
Install-WinGet Git.Git                         "git"
Install-WinGet GitHub.cli                      "gh"
Install-WinGet Git.GitLFS                       "git-lfs"
Install-WinGet BurntSushi.ripgrep.MSVC         "ripgrep"
Install-WinGet sharkdp.fd                       "fd"
Install-WinGet sharkdp.bat                      "bat"
Install-WinGet junegunn.fzf                     "fzf"
Install-WinGet jqlang.jq                        "jq"
Install-WinGet MikeFarah.yq                     "yq"
Install-WinGet JesseDuffield.lazygit            "lazygit"
Install-WinGet JernejSimoncic.Wget              "wget"
Install-WinGet FiloSottile.mkcert               "mkcert"
Install-WinGet FiloSottile.age                  "age"
Install-WinGet Cloudflare.cloudflared           "cloudflared"
Install-WinGet Ngrok.Ngrok                      "ngrok"
Install-WinGet GnuPG.GnuPG                      "gnupg"

# scoop fills the gaps winget doesn't cover well
if (Ensure-Scoop) {
  Install-Scoop eza
  Install-Scoop tlrc        # tldr client
  Install-Scoop php
  Install-Scoop composer
}

# ------------------------------------------------------------- node ---------
Section "Node.js (fnm) + global tooling"
if (Has-Cmd fnm) {
  try {
    fnm install --lts 2>$null | Out-Null
    $v = (fnm ls 2>$null | Select-String -Pattern 'v\d+\.\d+\.\d+' -AllMatches |
          ForEach-Object { $_.Matches.Value } | Sort-Object {[version]($_.TrimStart('v'))} | Select-Object -Last 1)
    if ($v) { fnm default $v 2>$null | Out-Null }
    fnm env --use-on-cd | Out-String | Invoke-Expression
  } catch { Warn "fnm setup: $_" }
  if (Has-Cmd npm) {
    npm install -g pnpm yarn bun corepack playwright svgo 2>$null | Out-Null
    npm install -g pnpm yarn 2>$null | Out-Null
    if (Has-Cmd playwright) { playwright install chromium 2>$null | Out-Null; Ok "playwright + headless chromium" }
    Ok "node globals: pnpm yarn bun corepack playwright svgo"
  }
} else { Warn "fnm not on PATH yet — open a new terminal and re-run to finish Node setup." }

# -------------------------------------------------------------- android -----
Section "Android tooling"
Install-WinGet Gradle.Gradle                    "Gradle"
if (-not $SkipGui) { Install-WinGet Google.AndroidStudio "Android Studio" }

# ----------------------------------------------------------- media/img ------
Section "Media / image / PDF tools"
Install-WinGet Gyan.FFmpeg                       "ffmpeg"
Install-WinGet ImageMagick.ImageMagick           "ImageMagick"
Install-WinGet UB-Mannheim.TesseractOCR          "tesseract (OCR)"
Install-WinGet OliverBetz.ExifTool               "exiftool"
Install-WinGet ArtifexSoftware.GhostScript        "ghostscript"
Install-WinGet JohnMacFarlane.Pandoc             "pandoc"
Install-WinGet yt-dlp.yt-dlp                      "yt-dlp"
if (Has-Cmd scoop) {
  Install-Scoop pngquant; Install-Scoop oxipng; Install-Scoop jpegoptim
  Install-Scoop gifsicle;  Install-Scoop libwebp; Install-Scoop poppler
}

# -------------------------------------------------------------- gui ---------
if (-not $SkipGui) {
  Section "GUI applications"
  Install-WinGet Microsoft.VisualStudioCode      "Visual Studio Code"
  Install-WinGet Anysphere.Cursor                "Cursor"
  Install-WinGet Postman.Postman                 "Postman"
  Install-WinGet TablePlus.TablePlus             "TablePlus"
  Install-WinGet Microsoft.WindowsTerminal       "Windows Terminal"
}

# ------------------------------------------------------------- git/ssh ------
Section "Git & SSH"
if (Has-Cmd git) {
  git config --global user.name  $GitUserName  | Out-Null
  git config --global user.email $GitUserEmail | Out-Null
  if (Has-Cmd git-lfs) { git lfs install 2>$null | Out-Null }
  Ok "git identity: $GitUserName <$GitUserEmail>"
}
$sshDir = Join-Path $HOME ".ssh"
if (-not (Test-Path $sshDir)) { New-Item -ItemType Directory -Path $sshDir | Out-Null }
$key = Join-Path $sshDir "id_ed25519"
if (-not (Test-Path $key)) {
  ssh-keygen -t ed25519 -C $GitUserEmail -f $key -N '""' -q 2>$null
  if (Test-Path $key) { Ok "generated ed25519 SSH key" } else { Warn "ssh-keygen failed (is OpenSSH client installed?)" }
} else { Skip "SSH key already exists" }
$sshCfg = Join-Path $sshDir "config"
if (-not (Test-Path $sshCfg) -or -not (Select-String -Path $sshCfg -SimpleMatch "Host github.com" -Quiet)) {
  @"

Host github.com
  HostName github.com
  User git
  AddKeysToAgent yes
  IdentityFile ~/.ssh/id_ed25519
"@ | Add-Content -Path $sshCfg
  Ok "added github.com block to ~/.ssh/config"
} else { Skip "github.com SSH config already present" }
try {
  Set-Service ssh-agent -StartupType Automatic -ErrorAction SilentlyContinue
  Start-Service ssh-agent -ErrorAction SilentlyContinue
  ssh-add $key 2>$null | Out-Null
} catch { Warn "could not start ssh-agent: $_" }

# ------------------------------------------------------------ mkcert --------
Section "Local HTTPS (mkcert)"
if (Has-Cmd mkcert) { mkcert -install 2>$null | Out-Null; Ok "mkcert local CA installed" }
else { Skip "mkcert not on PATH yet (re-run in a new terminal)" }

# -------------------------------------------------------------- wsl2 --------
Section "WSL2 (Linux side / containers)"
$wslInstalled = $false
try { wsl -l -q 2>$null | Out-Null; if ($LASTEXITCODE -eq 0) { $wslInstalled = $true } } catch {}
if ($SetupWSL) {
  Note "installing WSL2 (Ubuntu) — a reboot may be required…"
  wsl --install -d Ubuntu
  Note "After reboot, open Ubuntu and run:  curl -fsSL <repo-raw>/bootstrap.sh | bash   (or clone + ./bootstrap.sh)"
} elseif ($wslInstalled) {
  Ok "WSL detected — for Linux tooling/containers, run ./bootstrap.sh inside your distro."
} else {
  Skip "WSL not installed. Re-run with -SetupWSL to add it (recommended for Docker/Linux containers)."
}

# ------------------------------------------------------------ summary -------
Section "Summary"
if ($script:Failures.Count -gt 0) {
  Fail "$($script:Failures.Count) item(s) had issues:"
  $script:Failures | ForEach-Object { Write-Host "      - $_" }
  Note "winget IDs occasionally change; check 'winget search <name>' for any that failed."
} else { Ok "All steps completed without errors." }

if (Test-Path "$key.pub") {
  Section "SSH public key — add to GitHub: https://github.com/settings/ssh/new"
  Get-Content "$key.pub"
}

Section "Manual steps"
@"
   1. Add the SSH key above to GitHub (or use: gh auth login; gh ssh-key add `$HOME\.ssh\id_ed25519.pub).
   2. gh auth login  — browser/device auth flow.
   3. iOS development is NOT possible on Windows (requires macOS/Xcode).
   4. Containers: install Docker inside WSL2 (run with -SetupWSL), or use Podman/Rancher Desktop.
      (Docker Desktop is intentionally not installed.)
   5. Open a NEW terminal so freshly-installed tools are on PATH.
   6. Some installs may need a reboot (WSL2) or a UAC prompt.
"@ | Write-Host
