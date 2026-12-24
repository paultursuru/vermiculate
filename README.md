# Vermiculate

Vermiculate est une application macOS qui génère des motifs vermiculés inspirés des motifs de Turing. Les formes sont calculées en millimètres, puis exportées en vectoriel pour l’impression ou la retouche dans Illustrator.

![Aperçu de Vermiculate](docs/capture.png)

## Télécharger

La dernière version, signée et notarisée, est disponible sur [vermiculate.paul-lahana.com](https://vermiculate.paul-lahana.com). Elle nécessite macOS 14 ou une version ultérieure.

Pour compiler l’application soi-même, voir [Installation depuis les sources](#installation-depuis-les-sources).

## Fonctionnalités

- formats A4, A3, A2 et A1, ou dimensions personnalisées en millimètres, qu’on peut enregistrer sous un nom (à renommer ou supprimer) ;
- orientation portrait ou paysage ;
- réglage de la densité du motif et de la proportion de noir ;
- dégradé d’épaisseur dans la page, linéaire (avec une direction) ou radial (avec un centre) ;
- aperçu pleine page et aperçu détaillé sur 10 cm ;
- motif répétable, avec prévisualisation de quatre tuiles raccordées ;
- fond perdu de 0 à 50 mm pour les exports destinés à l’impression ;
- export en SVG, PDF ou PNG à 150 ou 300 dpi ;
- encre du PDF au choix : noir seul, ou un ton direct avec un nom libre, une couleur d’aperçu et la surimpression ;
- traits de coupe facultatifs dans le PDF, hors du fond perdu ;
- alerte sur les traits noirs et les blancs plus fins qu’une épaisseur choisie, repérés dans l’aperçu ;
- inversion du noir et du blanc et, si nécessaire, ajout d’un fond blanc dans le fichier exporté ;
- code du motif complet, visible, modifiable et copiable, dans les réglages avancés : avec les réglages, il redessine exactement le même motif ; enregistrement et chargement d’un fichier réglages et code motif (`.json`), également intégrés aux fichiers SVG, PDF et PNG ;
- préréglages de style (Fine, Bold, Labyrinth, Quiet, Tile, A2 poster) qui changent les réglages sans toucher au code du motif, et préréglages personnels à enregistrer, renommer et supprimer ;
- historique des 100 derniers codes de motif et favoris (étoile), chacun rouvrable avec ses réglages ;
- séries de variations autour du motif actuel (autres codes de motif, du clair au foncé, du serré au large, tuiles répétables), exportées d’un coup dans un dossier, un fichier par motif nommé avec ses dimensions, son espacement, son noir et son code complet ;
- planche contact d’une série (PDF paginé ou PNG, avec les réglages sous chaque motif), sélection des motifs à exporter, et PDF multipage avec un motif par page à sa taille réelle ;
- copie du motif avec `⌘C` et glisser depuis l’aperçu, vers Illustrator, InDesign ou le Finder ;
- tirage aléatoire d’un nouveau motif avec `⌘R` et enregistrement avec `⌘S`.

Le fond perdu prolonge le motif autour de la page, et agrandir la page en révèle davantage, à partir du centre : le dessin déjà visible ne change pas. Cela vaut à densité égale, et pas pour les tuiles répétables, dessinées à leurs dimensions exactes. Un dégradé d’épaisseur s’adapte aux dimensions de la page : l’agrandir garde le dessin, mais change l’épaisseur des traits.

La densité correspond à la distance moyenne entre deux vers du motif. L’épaisseur modifie la quantité de noir, mais pas le dessin sous-jacent. Les réglages sont mémorisés entre les lancements ; le motif aléatoire courant, lui, ne l’est pas tant qu’il n’a pas été enregistré.

## Installation depuis les sources

### Prérequis

- macOS 14 ou version ultérieure ;
- Xcode 26 ou version ultérieure ;
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) :

  ```sh
  brew install xcodegen
  ```

ImageMagick n’est nécessaire que pour régénérer l’icône :

```sh
brew install imagemagick
```

### Compiler et lancer

Depuis la racine du dépôt :

```sh
make run
```

Cette commande régénère le projet Xcode, compile l’application en configuration Release et l’ouvre. Pour l’installer dans `/Applications` :

```sh
make install
```

Par défaut, l’application est signée localement (signature ad hoc) : aucun compte développeur Apple n’est requis. Pour la partager, voir [Distribution](#distribution).

## Commandes disponibles

| Commande | Effet |
| --- | --- |
| `make build` | Régénère le projet Xcode et compile l’application |
| `make run` | Compile puis ouvre l’application |
| `make install` | Compile puis copie `Vermiculate.app` dans `/Applications` |
| `make dmg` | Compile puis crée `mac/Vermiculate-<version>.dmg` (signature ad hoc) |
| `make release` | Compile avec la signature Developer ID, crée le `.dmg`, le fait notariser par Apple et l’agrafe |
| `make icon` | Régénère l’icône depuis `mac/logo.png` |
| `make clean` | Supprime les artefacts de compilation et les fichiers générés |

`make install INSTALL_DIR=/chemin/vers/un/dossier` permet de choisir un autre dossier d’installation.

## Distribution

Les versions officielles sont signées par l’auteur et publiées sur [vermiculate.paul-lahana.com](https://vermiculate.paul-lahana.com). Les commandes ci-dessous permettent de produire sa propre version, signée avec son propre compte.

### Avec un compte Apple Developer

La première fois :

1. créer le certificat « Developer ID Application » dans Xcode (Réglages → Comptes → Gérer les certificats) ;
2. noter le Team ID (developer.apple.com → Membership) ;
3. enregistrer les identifiants de notarisation dans le trousseau (mot de passe d’app généré sur appleid.apple.com) :

   ```sh
   xcrun notarytool store-credentials vermiculate-notary \
     --apple-id "adresse@exemple.com" --team-id TEAMID
   ```

Puis, à chaque version (après avoir mis à jour `MARKETING_VERSION` dans `mac/project.yml`) :

```sh
make release \
  DEVELOPER_ID="Developer ID Application: Prénom Nom (TEAMID)" \
  TEAM_ID=TEAMID
```

Le `.dmg` obtenu est signé, notarisé et agrafé : il s’ouvre sans avertissement de Gatekeeper, même hors ligne. `NOTARY_PROFILE=nom` permet d’utiliser un autre profil que `vermiculate-notary`.

### Sans compte Apple Developer

`make dmg` produit un `.dmg` signé en ad hoc. Au premier lancement, macOS refuse d’ouvrir l’application : il faut aller dans Réglages Système → Confidentialité et sécurité, puis cliquer sur **Ouvrir quand même**.

## Utilisation

1. Choisir un format ou saisir une largeur et une hauteur personnalisées.
2. Régler la densité et la proportion de noir.
3. Activer au besoin le motif répétable ou les réglages avancés.
4. Cliquer sur **Enregistrer**, choisir le format et l’emplacement, puis enregistrer le fichier.

Les dimensions et le fond perdu sont exprimés en millimètres. Le fond perdu est ajouté autour des dimensions finales et est ignoré lorsqu’un motif répétable est activé. Le SVG reste transparent par défaut ; l’option **Fond blanc dans le fichier** ajoute un fond opaque.

Dans le SVG et le PDF, chaque forme est un tracé séparé, avec ses trous ; dans le SVG, elles sont réunies dans un groupe « Vermiculate ». Illustrator n’affiche pas les contours trop longs : les plus grandes formes sont donc coupées en morceaux qui se chevauchent de 1 mm, sans différence visible.

Le ton direct n’existe que dans le PDF : c’est le format conseillé pour l’impression. Il s’applique aussi aux tuiles et aux séries exportées en PDF, et il est enregistré dans le fichier de réglages. Les préréglages ne le changent pas. Le SVG, le PNG et la planche contact restent en noir.

Les traits de coupe agrandissent la page du PDF de 9 mm de chaque côté du fond perdu, sans changer les cadres de coupe et de fond perdu. Ils sont en noir seul, ou sur toutes les plaques (« All ») avec un ton direct. Comme l’encre, l’option vaut pour les tuiles et les séries, est enregistrée dans le fichier de réglages et n’est pas changée par les préréglages.

### Faire varier l’épaisseur dans la page

Sous **Remplissage**, choisir **Linéaire** ou **Radial**, puis l’épaisseur à l’arrivée, entre 20 et 80 % de noir comme celle de départ. Le dessin ne change pas, seulement l’épaisseur des traits. En dessous de 30 %, des traits noirs se coupent par endroits ; au-dessus de 70 %, ce sont les blancs.

- **Linéaire** : le dégradé traverse toute la page selon la direction choisie. Les angles sont ceux d’Illustrator : 0° vers la droite, 90° vers le haut, -90° vers le bas.
- **Radial** : il part du centre choisi et se termine au coin de la page le plus éloigné.

Le dégradé est calé sur la page finale : ajouter un fond perdu ne le décale pas. Il est enregistré dans le fichier de réglages et dans les préréglages personnels ; les préréglages fournis remettent une épaisseur uniforme. Les séries le conservent, sauf « Épaisseur, du clair au foncé » (de 35 à 65 % de noir) et les tuiles. Il est désactivé pour les tuiles, qui ne se raccorderaient plus, et n’existe pas en ligne de commande.

### Copier ou glisser le motif

**Copier le motif** (`⌘C`) place un PDF vectoriel dans le presse-papiers, à la taille du motif et sans traits de coupe, quel que soit le format choisi. Dans un champ de texte, `⌘C` copie le texte, comme d’habitude.

Glisser l’aperçu vers une autre application y dépose un fichier au format choisi (SVG, PDF ou PNG), avec les mêmes options que l’enregistrement. Le motif entier est déposé, même depuis l’aperçu détaillé. Illustrator ouvre un SVG déposé dans un nouveau document : pour placer le motif dans le document ouvert, choisir PDF ou utiliser `⌘C`.

InDesign garde un lien vers le fichier déposé. Vermiculate conserve ces fichiers 30 jours dans `~/Library/Caches/com.paultursuru.vermiculate` : pour une maquette à garder, incorporer le lien ou utiliser **Enregistrer**.

### Utiliser une tuile dans le nuancier d’Illustrator

1. Activer **Motif répétable (tuile)**, puis enregistrer en SVG ou en PDF, sans traits de coupe.
2. Ouvrir le fichier dans Illustrator, tout sélectionner (`⌘A`) et glisser la sélection dans le panneau Nuancier.
3. Appliquer la nuance à un objet : le motif se répète aux dimensions exactes de la tuile.

Le fichier contient pour cela, derrière le motif, un rectangle sans fond ni contour aux dimensions de la tuile. Il ne s’imprime pas.

### Vérifier les épaisseurs

Dans les réglages avancés, saisir une épaisseur minimale en millimètres pour le noir, le blanc ou les deux (vide : pas de vérification). L’aperçu entoure en rouge les traits noirs trop fins et en bleu les blancs trop fins ; l’export reste possible. Un trait coupé par le bord de la page n’est pas signalé, ni ce qui se trouve dans le fond perdu.

La vérification porte sur le motif affiché, tuiles comprises, et pas sur les séries ni la ligne de commande. Les valeurs sont mémorisées dans l’application, mais pas dans le fichier de réglages ni les préréglages, car elles ne changent pas le motif.

## Moteur en ligne de commande

Le moteur Swift se trouve dans `core/` et peut être utilisé sans l’interface macOS :

```sh
cd core
swift build -c release
./.build/release/vermiculate \
  --width 420 \
  --height 594 \
  --spacing 6 \
  --black 0.5 \
  --seed 1 \
  --out motif.svg
```

Options disponibles :

| Option | Description |
| --- | --- |
| `--width mm` | Largeur du document |
| `--height mm` | Hauteur du document |
| `--spacing mm` | Densité, c’est-à-dire l’espacement demandé |
| `--black 0.2-0.8` | Proportion de noir |
| `--seed n` | Code du motif (graine aléatoire) ; permet de reproduire exactement un motif |
| `--out fichier.svg` | Fichier SVG de sortie ; par défaut `vermiculate-<seed>.svg` |

Pour générer une série d’exemples A2 dans `core/out/` :

```sh
cd core
./examples.sh
```

Le CLI exporte du SVG. L’application macOS ajoute les exports PDF (avec ton direct) et PNG, ainsi que les options de fond blanc et d’inversion.

## Organisation du dépôt

```text
core/
├── Sources/VermiculateCore/   moteur de simulation, contours et exports
├── Sources/vermiculate/       interface en ligne de commande
└── examples.sh                génération d’exemples
mac/
├── Sources/                   application SwiftUI et modèle d’interface
├── project.yml                définition XcodeGen
└── make-icon.sh               génération de l’icône
docs/capture.png               capture présentée dans ce README
Makefile                       commandes de build, d’installation et de distribution
```

Le moteur sépare la simulation du rendu : modifier l’épaisseur peut donc réutiliser le motif calculé, tandis qu’un changement de dimensions, de densité ou de code du motif déclenche une nouvelle simulation.

## Licence

[MIT](LICENSE)
