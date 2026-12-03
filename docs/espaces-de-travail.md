# Les espaces de travail

Un espace de travail = un projet. Chaque espace a ses panneaux (yazi | yazi | Claude), et WezTerm n'affiche que l'espace courant. Les autres continuent de tourner en arrière-plan. Tout se gère depuis **Alt+W**. Le code : `wezterm/espaces.lua`.

## Le vocabulaire

| Mot               | Ce que c'est                                                |
| ----------------- | ----------------------------------------------------------- |
| Espace de travail | un projet : ses panneaux, ses programmes, son nom           |
| Onglet (Alt+O)    | une page de plus **dans** l'espace courant ; rarement utile |
| Panneau           | un morceau d'écran : yazi, nvim, Claude                     |

## Au lancement

Le sélecteur Alt+W s'ouvre tout seul. Échap le ferme et laisse un simple shell, qui disparaît dès qu'on va dans un espace.

## Le sélecteur Alt+W

Taper quelques lettres filtre la liste ; Ctrl+J / Ctrl+K pour descendre / monter.

| Ligne                  | La choisir…                                                       |
| ---------------------- | ----------------------------------------------------------------- |
| ✎ Renommer un espace…  | choisir l'espace, taper le nouveau nom, Entrée                    |
| ✗ Supprimer un espace… | choisir l'espace : il est fermé                                   |
| ● 1 nom                | aller à cet espace                                                |
| un dossier             | créer un espace nommé comme le dossier (ou y aller s'il existe) |

Taper `ren` ou `sup` fait remonter les deux actions.

Un dossier absent de la liste : va d'abord dedans une fois dans un shell (`cd`), zoxide le retiendra.

## La disposition

```
| yazi 15 %, sans aperçu | yazi (travail) | Claude |
```

- Milieu et Claude ont la même largeur.
- Les largeurs sont rétablies dès que la fenêtre change de taille (agrandir, plein écran, autre écran, taille de police).
- Après avoir déplacé une séparation à la main (Alt+Shift+H/L), **Alt+=** rétablit les largeurs.
- Un onglet où l'on a ajouté des colonnes (Alt+S) n'est plus recalé.
- Claude reprend la dernière conversation du dossier (`claude --continue`), ou en commence une s'il n'y en a pas.

## Passer d'un espace à l'autre

- **Alt+1..9** : l'espace qui porte ce numéro dans la barre du haut (le courant est en violet).
- Les numéros suivent l'ordre d'ouverture : ouvrir un espace ne décale pas les autres ; en fermer un décale seulement ceux qui le suivent.

## Renommer

Alt+W, **✎ Renommer un espace…**, choisir l'espace, taper le nom, Entrée. Échap annule à chaque étape. Un nom déjà pris est refusé (une notification le dit).

## Fermer et supprimer

- **Alt+Q** : ferme le panneau courant.
- **Alt+Shift+Q** : ferme l'espace courant et passe au précédent dans la barre. Fermer le dernier ferme WezTerm.
- Alt+W, **✗ Supprimer un espace…** : pareil pour n'importe quel espace.
- Si nvim a des modifications non enregistrées, il le demande d'abord ; répondre, puis refaire la commande.

Rien n'est sauvegardé : un espace fermé (ou WezTerm fermé) se rouvre par son dossier dans Alt+W.

## Pièges

- Alt+1..9 change d'espace, pas d'onglet.
- Pendant qu'on recale les largeurs, le focus passe une fraction de seconde sur les panneaux concernés.
