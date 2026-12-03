# Installation BangVim sous Windows : pwsh -ExecutionPolicy Bypass -File install\windows.ps1
# (PowerShell 7 : Windows PowerShell 5 lit mal l'UTF-8 et a un autre profil)
# Installe les outils, sauvegarde l'ancienne config, crée les liens, règle Claude Code.
# On peut le relancer sans risque.
$ErrorActionPreference = "Stop"
$repo = (Resolve-Path "$PSScriptRoot\..").Path
$stamp = Get-Date -Format "yyyyMMdd-HHmm"

# 1. Outils ---------------------------------------------------------------------
$packages = @(
    "Microsoft.PowerShell", "Git.Git", "Neovim.Neovim", "OpenJS.NodeJS.LTS",
    "BurntSushi.ripgrep.MSVC", "sharkdp.fd", "junegunn.fzf", "ajeetdsouza.zoxide",
    "sxyazi.yazi", "JesseDuffield.lazygit", "DEVCOM.JetBrainsMonoNerdFont"
)
foreach ($id in $packages) {
    # Node.js installé autrement (nvm…) : winget ne le voit pas, on ne double pas.
    if ($id -eq "OpenJS.NodeJS.LTS" -and (Get-Command node -ErrorAction SilentlyContinue)) { continue }
    winget list --id $id -e --accept-source-agreements *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Installation de $id"
        winget install --id $id -e --accept-source-agreements --accept-package-agreements
    }
}

# WezTerm nightly : téléchargé directement (l'empreinte du paquet winget est souvent périmée).
$wez = Get-Command wezterm -ErrorAction SilentlyContinue
if (-not $wez -or (& wezterm --version) -match " 2024") {
    Write-Host "Installation de WezTerm nightly"
    $setup = "$env:TEMP\WezTerm-nightly-setup.exe"
    Invoke-WebRequest "https://github.com/wezterm/wezterm/releases/download/nightly/WezTerm-nightly-setup.exe" -OutFile $setup
    Start-Process $setup -ArgumentList "/VERYSILENT", "/NORESTART" -Wait
}

# 2. Liens (l'ancienne config est renommée en .bak-<date>) ----------------------
function Set-Link($path, $target, [switch]$File) {
    $item = Get-Item $path -Force -ErrorAction SilentlyContinue
    if ($item) {
        if ($item.Target -and ((@($item.Target)[0]) -eq $target)) { return }
        Rename-Item $path "$path.bak-$stamp"
        Write-Host "Sauvegarde : $path.bak-$stamp"
    }
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    # Lien dur pour un fichier : un lien symbolique demanderait les droits admin.
    # shortcut: un lien dur casse si un programme remplace le fichier au lieu de l'écrire ; relancer ce script le recrée.
    $type = if ($File) { "HardLink" } else { "Junction" }
    New-Item -ItemType $type -Path $path -Target $target | Out-Null
    Write-Host "Lien : $path -> $target"
}

Set-Link "$env:LOCALAPPDATA\nvim" "$repo\nvim"
Set-Link "$HOME\.config\wezterm" "$repo\wezterm"
Set-Link "$HOME\.claude\keybindings.json" "$repo\claude\keybindings.json" -File
# ~/.wezterm.lua passe avant ~/.config/wezterm : on l'écarte.
if (Test-Path "$HOME\.wezterm.lua") {
    Rename-Item "$HOME\.wezterm.lua" "$HOME\.wezterm.lua.bak-$stamp"
    Write-Host "Sauvegarde : $HOME\.wezterm.lua.bak-$stamp"
}

# 3. Claude Code : hooks et EDITOR ----------------------------------------------
$env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
nvim -l "$repo\install\claude-settings.lua" "$repo"

# 4. zoxide dans PowerShell 7 (le sélecteur Alt+W s'en sert) ---------------------
$pwshProfile = "$([Environment]::GetFolderPath('MyDocuments'))\PowerShell\Microsoft.PowerShell_profile.ps1"
if (-not (Test-Path $pwshProfile) -or -not (Select-String -Path $pwshProfile -Pattern "zoxide init" -Quiet)) {
    New-Item -ItemType File -Force $pwshProfile | Out-Null
    Add-Content $pwshProfile "`n# zoxide`nInvoke-Expression (& { (zoxide init powershell | Out-String) })"
    Write-Host "zoxide ajouté à $pwshProfile"
}

Write-Host "`nTerminé. Lance WezTerm puis nvim : les plugins et outils s'installent au premier lancement (relance nvim une fois)."
