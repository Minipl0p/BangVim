# Cahier des charges : espaces de travail WezTerm

Refonte complète de la gestion des espaces de `wezterm/wezterm.lua`, et correction définitive de la taille des yazi. Ce document décrit le résultat attendu, pas le code. Il remplace, une fois validé et réalisé, [espaces-de-travail.md](espaces-de-travail.md).

## 1. Constat : ce qui ne va pas aujourd'hui

| #   | Problème                                                                          | Preuve / cause                                                                                                                                                                                                  |
| --- | --------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| P1  | Le yazi de gauche n'est pas étroit : il grossit à la création et à chaque reprise | Sauvegarde `bangbang.json` : yazi gauche 160 colonnes, yazi milieu 150, Claude écrasé à 30. La fenêtre naît dans un autre espace puis est agrandie, et WezTerm donne toute la place gagnée au panneau de gauche. |
| P2  | Les largeurs ne sont jamais rétablies                                             | Rien ne recalcule la disposition après un redimensionnement de fenêtre, un plein écran ou un changement d'écran.                                                                                               |
| P3  | La sauvegarde et la reprise (plugin resurrect) sont peu fiables                   | Seul l'espace courant est sauvé ; `ClaudeWork.json` contient le serveur Copilot comme « programme » ; `claude --resume` répond « No conversation found » ; l'ancien texte des shells est réinjecté.            |
| P4  | Les numéros des espaces bougent                                                   | Alt+1..9 suit l'ordre alphabétique : ouvrir ou fermer un espace décale les numéros.                                                                                                                            |
| P5  | L'espace `default` traîne partout                                                 | Il est compté, affiché dans la barre, et cas particulier dans chaque fonction.                                                                                                                                 |
| P6  | Renommer et supprimer sont éparpillés                                             | Alt+E, Alt+D, Alt+W : trois touches et trois listes pour gérer les espaces.                                                                                                                                    |

## 2. Principe de la refonte

- **Un espace = un dossier de projet + une disposition fixe**, recréée toujours par la même fonction : une seule taille possible pour les yazi.
- **Plus de sauvegarde ni de reprise.** Le plugin resurrect et son hook Claude sont retirés. Un espace fermé, ou WezTerm fermé, ne laisse rien derrière lui ; on rouvre le projet par son dossier, et Claude reprend sa dernière conversation de ce dossier (`claude --continue`).
- **Tout se gère depuis le sélecteur Alt+W** : aller, créer, renommer, supprimer.

```mermaid
flowchart LR
    W[Alt+W] --> A[Espace ouvert : y aller]
    W --> B[Dossier zoxide : créer l'espace]
    W --> R[Renommer…] --> L1[Liste des espaces] --> N[Nouveau nom]
    W --> S[Supprimer…] --> L2[Liste des espaces] --> X[Fermer l'espace]
    B --> D[Appliquer la disposition]
    F[Fenêtre redimensionnée] --> D
    G[Alt+=] --> D
```

## 3. Visuels

### 3.1 Un espace ouvert

```
┌ 1 BangVim ┬ 2 ClaudeGame ┬ 3 Regolith ┐                         [ _ □ X ]
├───────────┴──────────────┴────────────┴─────────────────────────────────────┤
│ yazi       │ yazi (travail)                 │ Claude                        │
│ étroit     │ ou nvim quand un fichier       │                               │
│ sans       │ est ouvert                     │                               │
│ aperçu     │                                │                               │
│            │                                │                               │
│ 15 %       │        moitié du reste         │        moitié du reste        │
└────────────┴────────────────────────────────┴───────────────────────────────┘
```

- Gauche : 15 % de la largeur de la fenêtre.
- Milieu et droite : se partagent le reste à parts égales.
- La barre du haut : les espaces ouverts, numérotés dans l'ordre d'ouverture, le courant en violet.

### 3.2 Le sélecteur Alt+W

```
┌ Espaces de travail ──────────────────────────────┐
│ >                                                │
│ ✎ Renommer un espace…                            │
│ ✗ Supprimer un espace…                           │
│ ● 1 BangVim                                      │
│ ● 2 ClaudeGame                                   │
│     C:/Users/paulc/bangbang      dossier zoxide  │
│     C:/ClaudeWork                dossier zoxide  │
└──────────────────────────────────────────────────┘
```

La recherche floue marche aussi sur les deux actions : taper `ren` ou `sup` les met en tête.

| Ligne      | Le choisir…                                               |
| ---------- | --------------------------------------------------------- |
| ✎ Renommer | une 2e liste des espaces ouverts, puis le nouveau nom     |
| ✗ Supprimer | une 2e liste des espaces ouverts, puis l'espace est fermé |
| ● nom      | y aller                                                   |
| dossier    | créer un espace pour ce dossier (ou y aller s'il existe)  |

### 3.3 Renommer en deux étapes

```
┌ Renommer quel espace ? ─┐      ┌ Nouveau nom de « ClaudeGame » ┐
│ > clau                  │  →   │ > Jeu_                        │
│ ● 2 ClaudeGame          │      └───────────────────────────────┘
└─────────────────────────┘
```

### 3.4 Supprimer en deux étapes

```
┌ Supprimer quel espace ? ┐      nvim a des modifications ?
│ > reg                   │  →     oui : nvim demande d'enregistrer, refaire la commande
│ ● 3 Regolith            │        non : l'espace et ses panneaux sont fermés
└─────────────────────────┘
```

## 4. Exigences

### Disposition et taille des yazi

- **E1.** Le yazi de gauche fait 15 % de la largeur de la fenêtre, à une colonne près, quelle que soit sa taille.
- **E2.** Les panneaux du milieu et de droite ont la même largeur, à une colonne près.
- **E3.** La disposition est réappliquée : à la création, quand la fenêtre change de taille (agrandir, plein écran, autre écran), quand la police change de taille, et à la demande par **Alt+=**.
- **E4.** Si l'utilisateur a ajouté des panneaux à la main (Alt+S, Alt+-), la disposition n'est pas forcée sur cet onglet : seuls les onglets à 3 colonnes BangVim sont recalés.
- **E5.** Le yazi de gauche garde ses colonnes parent + courant, sans aperçu (`ratio = [1, 3, 0]`).
- **E6.** Le yazi de gauche est reconnu par un marqueur fiable (variable d'environnement ou titre du panneau), pas par sa position.

### Sélecteur Alt+W

- **E7.** Le sélecteur liste, dans cet ordre : les deux actions (Renommer, Supprimer), les espaces ouverts avec leur numéro, les dossiers zoxide. Recherche floue sur tout.
- **E8.** Un espace ouvert : y aller.
- **E9.** Un dossier zoxide : créer un espace nommé comme le dossier, avec yazi | yazi | Claude (`claude --continue`) dans ce dossier ; s'il existe déjà, y aller sans doublon.
- **E10.** Renommer : choisir un espace ouvert, taper le nom, Entrée. Échap à n'importe quelle étape annule sans rien changer. Un nom vide ou déjà pris est refusé.
- **E11.** Supprimer : choisir un espace ouvert ; il est fermé (règle E15). Si c'est l'espace courant, on passe au précédent dans la barre ; si c'était le dernier, WezTerm se ferme.
- **E12.** Les touches Alt+E et Alt+D disparaissent (tout passe par Alt+W).

### Démarrage et navigation

- **E13.** Au lancement de WezTerm, le sélecteur Alt+W s'affiche directement. Il n'y a plus d'espace `default` visible dans la barre ni dans le sélecteur.
- **E14.** Alt+1..9 va au n-ième espace de la barre ; les numéros suivent l'ordre d'ouverture et ne changent pas quand un autre espace s'ouvre ; fermer un espace renumérote seulement ceux qui le suivent.

### Fermer

- **E15.** Avant toute fermeture (Alt+Q, Alt+Shift+Q, Supprimer), nvim est consulté s'il a des modifications non enregistrées ; rien n'est fermé tant qu'il n'a pas répondu (comportement actuel, à garder).
- **E16.** Alt+Shift+Q ferme l'espace courant, comme Supprimer sur lui-même.

### Technique

- **E17.** Plugin resurrect retiré de `wezterm.lua`, son hook retiré de `install/claude-settings.lua`, son dossier `~/.local/share/wezterm/resurrect/` signalé comme supprimable.
- **E18.** Le code des espaces sort de `wezterm.lua` dans un module `wezterm/espaces.lua` ; `wezterm.lua` ne garde que l'apparence, les touches et l'appel au module.
- **E19.** Windows et Linux.

## 5. Hors périmètre

- Sauvegarde et reprise des espaces après fermeture de WezTerm.
- Restaurer les fichiers ouverts dans nvim, le contenu des shells.
- Plusieurs dispositions au choix.

## 6. Recette

| Test | Étapes                                                    | Attendu                                                  | Exig.     |
| ---- | --------------------------------------------------------- | -------------------------------------------------------- | --------- |
| T1   | Lancer WezTerm                                            | le sélecteur s'affiche, pas d'espace `default`           | E13       |
| T2   | Fenêtre petite, Alt+W, un dossier                         | gauche = 15 %, milieu = droite, Claude reprend sa conversation | E1 E2 E9 |
| T3   | Agrandir la fenêtre, puis plein écran, puis la rétrécir   | à chaque fois : gauche = 15 %, milieu = droite           | E3        |
| T4   | Alt+Shift+L pour déformer, puis Alt+=                     | disposition rétablie                                     | E3        |
| T5   | Fermer et rouvrir le même dossier dix fois                | gauche toujours = 15 %                                   | E1 (P1)   |
| T6   | Alt+W sur un dossier déjà ouvert                          | on y va, pas de doublon                                  | E9        |
| T7   | Alt+W, `ren`, choisir B, taper C2                         | la barre affiche C2 à la place de B, même numéro         | E10       |
| T8   | Renommer, puis Échap au nom                               | rien ne change                                           | E10       |
| T9   | Renommer B avec le nom d'un espace existant               | refusé                                                   | E10       |
| T10  | Ouvrir A, B, C ; Alt+W, `sup`, choisir B                  | barre : `1 A  2 C` ; Alt+2 va à C                        | E11 E14   |
| T11  | nvim modifié dans A, supprimer A                          | nvim demande ; rien ne se ferme avant la réponse         | E15       |
| T12  | Un seul espace ouvert, le supprimer                       | WezTerm se ferme                                         | E11       |
| T13  | Alt+E, Alt+D                                              | sans effet                                               | E12       |
