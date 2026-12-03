# BangVim

Config Neovim + WezTerm + Claude Code, pensée pour un travail où Claude écrit l'essentiel du code : nvim sert à lire, chercher et retoucher ; WezTerm range un projet par espace de travail ; les trois couches partagent une seule carte de touches sans conflit. Windows et Linux.

## Sommaire

- [Installation](#installation)
- [Disposition](#disposition)
- [Touches](#touches)
- [Ce qui se fait tout seul](#ce-qui-se-fait-tout-seul)
- [Unreal : clangd](#unreal--clangd)
- [Fichiers](#fichiers)
- [Ajouter un langage](#ajouter-un-langage)
- [Plugins](#plugins)

## Installation

**Windows** (PowerShell, depuis la racine du dépôt) :

```powershell
pwsh -ExecutionPolicy Bypass -File install\windows.ps1
```

**Linux** :

```bash
./install/linux.sh
```

Le script :

1. installe les outils manquants : Neovim ≥ 0.12, WezTerm nightly, Git, Node.js, ripgrep, fd, fzf, zoxide, yazi, lazygit, la police JetBrainsMono Nerd Font ;
2. renomme l'ancienne config en `.bak-<date>`, puis crée les liens :

   | Lien                         | Cible                        |
   | ---------------------------- | ---------------------------- |
   | config nvim                  | `nvim/`                      |
   | `~/.config/wezterm`          | `wezterm/`                   |
   | `~/.claude/keybindings.json` | `claude/keybindings.json`    |

3. ajoute à `~/.claude/settings.json` les hooks de BangVim et `EDITOR` (Ctrl+G ouvre nvim dans un panneau WezTerm sous Claude), sans toucher au reste (version d'origine dans `settings.json.bak`) ;
4. branche zoxide sur le shell si ce n'est pas déjà fait.

**Premier lancement de nvim** : les plugins s'installent, puis Mason installe les serveurs LSP et les formateurs. Relance nvim une fois pour que les parseurs Treesitter se compilent. Pour les suggestions IA : `:LspCopilotSignIn` (compte GitHub, offre gratuite).

Sous Linux, yazi, lazygit et WezTerm ne sont pas dans toutes les distributions : le script le signale, voir leurs sites.

## Disposition

Un **espace de travail** par projet (Alt+W), nommé d'après son dossier. Les espaces ouverts sont listés et numérotés à gauche de la barre, le courant en couleur ; Alt+1..9 passe de l'un à l'autre. Un nouvel espace s'ouvre sur trois panneaux :

| yazi (15 %, sans aperçu) | yazi (travail) | Claude |
| ------------------------ | -------------- | ------ |

Les largeurs sont rétablies dès que la fenêtre change de taille, et à la demande par Alt+=.

Ouvrir un fichier depuis un yazi lance nvim à sa place ; quitter nvim ramène à yazi. La config yazi est dans [wezterm/yazi](wezterm/yazi) (WezTerm la désigne par `YAZI_CONFIG_HOME`).

Fermer un panneau (Alt+Q) ou un espace (Alt+Shift+Q) ne demande rien, sauf si nvim y a des modifications non enregistrées : il propose de les enregistrer, puis on refait la touche. Fermer le dernier espace ferme WezTerm.

Tout se gère depuis Alt+W, qui s'ouvre aussi au lancement de WezTerm : aller à un espace, en créer un depuis un dossier, renommer, supprimer. Rien n'est sauvegardé : un espace fermé se rouvre par son dossier, et Claude y reprend sa dernière conversation (`claude --continue`). Le détail : [docs/espaces-de-travail.md](docs/espaces-de-travail.md).

## Touches

La fiche complète s'affiche avec **Alt+A** : [wezterm/favoris.md](wezterm/favoris.md).

| Couche      | Zone                                                        |
| ----------- | ----------------------------------------------------------- |
| WezTerm     | Alt + une touche, partout ; Alt+Shift+H/J/K/L/Q            |
| nvim        | Espace (leader), Shift+H/L/Q/S, Ctrl+Q                      |
| Claude Code | ses touches par défaut ; Alt+O, Alt+W, Alt+J désactivés     |
| yazi        | ses touches par défaut                                      |

Depuis yazi : `;` ouvre un shell à la place de yazi (`exit` pour revenir), `:` lance une commande.

## Ce qui se fait tout seul

- **Changements de Claude surlignés.** Avant chaque modification, un hook garde une copie du fichier ; nvim surligne les lignes ajoutées ou modifiées depuis. Shift+S / Shift+Q pour aller de l'une à l'autre, Espace v pour marquer tout le fichier comme vu.
- **Formatage** après chaque modification de Claude et à chaque enregistrement dans nvim, **seulement si le projet a une config de formateur** :

  | Langage            | Formateur    | Fichier de config attendu                     |
  | ------------------ | ------------ | --------------------------------------------- |
  | C, C++             | clang-format | `.clang-format`                               |
  | C#                 | csharpier    | `.csharpierrc*`                               |
  | Python             | ruff         | `ruff.toml`, `.ruff.toml`                     |
  | Rust               | rustfmt      | `rustfmt.toml`, `.rustfmt.toml`               |
  | Lua                | stylua       | `stylua.toml`, `.stylua.toml`                 |
  | JS, TS, HTML, CSS  | prettier     | `.prettierrc*`, `prettier.config.*`           |

- **Perforce** : modifier un fichier en lecture seule d'un projet Perforce (`C:/Perforce`, `B:/Perforce`, ou un `.p4config` plus haut) lance `p4 edit` en silence. Les projets git ne sont pas concernés.
- **Rechargement** des fichiers que Claude modifie.
- **Complétion** LSP qui s'ouvre toute seule ; suggestions Copilot en grisé, Tab pour accepter.
- **todo.txt** de SimplyClaudeWorkflow (`.work/todo.txt`) coloré : sections, marqueurs `- ~ x`, liens `> nom`, compteurs `3/7`.

## Unreal : clangd

clangd a besoin d'un `compile_commands.json`. Pour ne rien écrire dans le dépôt Perforce, on le génère ailleurs :

```powershell
& "<moteur>\Engine\Build\BatchFiles\RunUBT.bat" <Projet>Editor Win64 Development `
  -Project="<chemin>\<Projet>.uproject" -mode=GenerateClangDatabase `
  -OutputDir="C:\ClaudeWork\clangd\<Projet>"
```

Puis on indique à clangd où le trouver, dans sa config utilisateur (`%LOCALAPPDATA%\clangd\config.yaml`, ou `~/.config/clangd/config.yaml` sous Linux) :

```yaml
If:
  PathMatch: C:/Perforce/<Projet>/.*
CompileFlags:
  CompilationDatabase: C:/ClaudeWork/clangd/<Projet>
```

La première indexation du moteur est longue ; elle est gardée ensuite.

## Fichiers

```
nvim/
  init.lua                 options, plugins, LSP, touches
  lua/bangvim/shared.lua   copie « avant » et formatage (partagés avec le hook)
  lua/bangvim/changes.lua  surlignage des changements de Claude
  lua/bangvim/claude.lua   Espace c (référence) et Espace a (chat temporaire)
  lua/bangvim/perforce.lua extraction automatique
  syntax/worktodo.vim      couleurs de .work/todo.txt
wezterm/
  wezterm.lua              apparence, touches, liens fichier:ligne
  espaces.lua              espaces de travail, sélecteur Alt+W, largeurs des panneaux
  favoris.md               fiche Alt+A
claude/
  keybindings.json         touches de Claude Code
  hook.lua                 hook avant/après modification
  editor.lua               Ctrl+G : nvim dans un panneau WezTerm
install/
  windows.ps1, linux.sh    installation
  claude-settings.lua      fusion dans ~/.claude/settings.json
```

## Ajouter un langage

Dans `nvim/init.lua` :

1. le serveur LSP (nom Mason) dans `tools` ;
2. son nom lspconfig dans `vim.lsp.enable({ … })` ;
3. le parseur dans `ts.install({ … })`.

Pour son formateur : une ligne dans `formatters` de `nvim/lua/bangvim/shared.lua`.

## Plugins

| Plugin               | Rôle                                                    |
| -------------------- | ------------------------------------------------------- |
| catppuccin           | thème, transparent sur le dégradé de WezTerm            |
| snacks.nvim          | recherche (fichiers, grep), guides d'indentation, notifications, terminal flottant |
| bufferline.nvim      | onglets inclinés des buffers                            |
| lualine.nvim         | statusline                                              |
| noice.nvim           | ligne de commande et messages flottants                 |
| colorful-winsep.nvim | bordure du split actif                                  |
| smear-cursor.nvim    | traînée du curseur                                      |
| flash.nvim           | saut rapide (s, et étiquettes pendant / et ?)           |
| neo-tree.nvim        | arbre flottant (Espace e)                               |
| nvim-treesitter      | coloration                                              |
| mason.nvim           | installe serveurs LSP, formateurs, Copilot              |
| nvim-lspconfig       | réglages de départ des serveurs LSP                     |
| roslyn.nvim          | C#                                                      |

Côté WezTerm : aucun plugin.
