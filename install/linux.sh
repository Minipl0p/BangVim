#!/usr/bin/env bash
# Installation BangVim sous Linux : ./install/linux.sh
# Installe les outils, sauvegarde l'ancienne config, crée les liens, règle Claude Code.
# On peut le relancer sans risque.
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
stamp="$(date +%Y%m%d-%H%M)"

# 1. Outils ---------------------------------------------------------------------
if command -v pacman >/dev/null; then
	sudo pacman -S --needed --noconfirm git nodejs npm ripgrep fd fzf zoxide yazi lazygit unzip curl
elif command -v dnf >/dev/null; then
	sudo dnf install -y git nodejs npm ripgrep fd-find fzf zoxide unzip curl
elif command -v apt-get >/dev/null; then
	sudo apt-get update && sudo apt-get install -y git nodejs npm ripgrep fd-find fzf zoxide unzip curl build-essential
	mkdir -p ~/.local/bin && ln -sf "$(command -v fdfind)" ~/.local/bin/fd
fi
export PATH="$HOME/.local/bin:$PATH"

# Neovim >= 0.12 : la version des dépôts est souvent trop vieille, on prend l'officielle.
if ! nvim --headless -c 'lua if vim.pack then vim.cmd("qa") else vim.cmd("cq") end' 2>/dev/null; then
	echo "Installation de Neovim (officiel) dans ~/.local"
	curl -fL https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz | tar xz -C /tmp
	cp -r /tmp/nvim-linux-x86_64/* ~/.local/
fi

# Paquets absents de certaines distributions : on prévient au lieu de deviner.
for tool in yazi lazygit wezterm; do
	command -v "$tool" >/dev/null || echo "À installer à la main : $tool (voir README)"
done

# Police
if ! fc-list | grep -qi "JetBrainsMono Nerd"; then
	mkdir -p ~/.local/share/fonts
	curl -fL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip -o /tmp/jbm.zip
	unzip -oq /tmp/jbm.zip -d ~/.local/share/fonts/JetBrainsMono && fc-cache -f
fi

# 2. Liens (l'ancienne config est renommée en .bak-<date>) ----------------------
link() { # link <chemin> <cible>
	if [ -L "$1" ] && [ "$(readlink "$1")" = "$2" ]; then return; fi
	if [ -e "$1" ] || [ -L "$1" ]; then mv "$1" "$1.bak-$stamp" && echo "Sauvegarde : $1.bak-$stamp"; fi
	mkdir -p "$(dirname "$1")"
	ln -s "$2" "$1" && echo "Lien : $1 -> $2"
}
link ~/.config/nvim "$repo/nvim"
link ~/.config/wezterm "$repo/wezterm"
link ~/.claude/keybindings.json "$repo/claude/keybindings.json"
# ~/.wezterm.lua passe avant ~/.config/wezterm : on l'écarte.
[ -e ~/.wezterm.lua ] && mv ~/.wezterm.lua ~/.wezterm.lua.bak-"$stamp" && echo "Sauvegarde : ~/.wezterm.lua.bak-$stamp"

# 3. Claude Code : hooks et EDITOR ----------------------------------------------
nvim -l "$repo/install/claude-settings.lua" "$repo"

# 4. zoxide dans le shell (le sélecteur Alt+W s'en sert) -------------------------
for rc in ~/.bashrc ~/.zshrc; do
	[ -f "$rc" ] || continue
	shell="$(basename "$rc" | tr -d '.' | sed 's/rc$//')"
	grep -q "zoxide init" "$rc" || { printf '\n# zoxide\neval "$(zoxide init %s)"\n' "$shell" >> "$rc" && echo "zoxide ajouté à $rc"; }
done

echo
echo "Terminé. Lance WezTerm puis nvim : les plugins et outils s'installent au premier lancement (relance nvim une fois)."
