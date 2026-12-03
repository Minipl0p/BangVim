# Les espaces de travail

Un espace de travail = un projet. Chaque espace a ses panneaux (yazi | yazi | Claude), et WezTerm n'affiche que l'espace courant. Les autres continuent de tourner en arrière-plan.

## Le vocabulaire

| Mot               | Ce que c'est                                              |
| ----------------- | --------------------------------------------------------- |
| Espace de travail | un projet : ses panneaux, ses programmes, son nom         |
| Onglet (Alt+O)    | une page de plus **dans** l'espace courant ; rarement utile |
| Panneau           | un morceau d'écran : yazi, nvim, Claude                   |
| `default`         | l'espace vide du démarrage de WezTerm ; pas un projet     |

## Ouvrir un projet

1. **Alt+W** : le sélecteur s'ouvre ; tape quelques lettres pour filtrer, Ctrl+J / Ctrl+K pour descendre / monter.
2. Choisis le dossier du projet (les lignes sans ● ni ○ : les dossiers que zoxide connaît).
3. Un espace nommé comme le dossier s'ouvre : yazi étroit sans aperçu | yazi | Claude.

Un dossier absent de la liste : va d'abord dedans une fois dans un shell (`cd`), zoxide le retiendra.

## Lire la barre du haut

Les espaces ouverts sont à gauche, numérotés : `1 BangVim  2 ClaudeGame`. Le courant est en violet.

## Passer d'un espace à l'autre

- **Alt+1..9** : l'espace qui porte ce numéro dans la barre.
- **Alt+W** puis un nom marqué **●** : pareil, en cherchant par le nom.

Les numéros suivent l'ordre alphabétique : ouvrir ou fermer un espace peut les décaler.

## Renommer

**Alt+E**, tape le nouveau nom, Entrée. L'espace est sauvegardé tout de suite sous ce nom, et l'ancienne sauvegarde est supprimée.

## Fermer

- **Alt+Q** : ferme le panneau courant.
- **Alt+Shift+Q** : ferme l'espace courant et passe à un autre. Fermer le dernier ferme WezTerm.
- Si nvim a des modifications non enregistrées, il le demande d'abord ; répondre, puis refaire la touche.

Fermer un espace ne supprime pas sa sauvegarde : il se rouvre plus tard.

## Sauvegarde et reprise

- La sauvegarde est automatique : toutes les 5 minutes, à chaque panneau ouvert ou fermé, et à chaque Alt+E. Seul l'espace **courant** est sauvegardé à ce moment-là : avant de fermer WezTerm, passer une seconde sur chaque espace modifié.
- Au lancement de WezTerm, rien ne se rouvre tout seul : on arrive sur `default`.
- **Alt+W** : les espaces sauvegardés mais fermés sont marqués **○**. En choisir un le rouvre avec sa disposition, et relance yazi, nvim et la conversation Claude (`claude --resume`) quelques secondes après.
- Une session Claude déjà ouverte ailleurs n'est pas reprise une deuxième fois : son panneau reste un simple shell.

## Les symboles d'Alt+W

| Symbole | Sens              | Le choisir…            |
| ------- | ----------------- | ---------------------- |
| ●       | ouvert            | y aller                |
| ○       | sauvegardé, fermé | le rouvrir             |
| (rien)  | dossier zoxide    | créer un nouvel espace |

## Supprimer un espace

**Alt+D**, puis choisis l'espace (● ouvert, ○ sauvegardé). Il est fermé s'il est ouvert (nvim propose d'abord d'enregistrer, comme pour Alt+Shift+Q), puis sa sauvegarde est effacée : il disparaît d'Alt+W.

Les sauvegardes sont dans `~/.local/share/wezterm/resurrect/workspace/`, un fichier `<nom>.json` par espace.

## Pièges

- Ouvrir deux fois le même projet par son dossier ne crée pas de doublon : on retombe sur l'espace ouvert.
- Un espace rouvert garde les largeurs de panneaux sauvegardées ; ajuster avec Alt+Shift+H/L, c'est sauvegardé ensuite.
- Alt+1..9 change d'espace, pas d'onglet.
