# Vermiculate

Application Mac qui génère des motifs « vermiculés » (motifs de Turing) en noir et blanc,
directement aux dimensions voulues, pour l'impression et Illustrator.

![L'application](docs/capture.png)

## Prérequis

- macOS 14 ou plus récent
- Xcode 26 ou plus récent (format d'icône)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) : `brew install xcodegen`
- ImageMagick, uniquement pour refaire l'icône : `brew install imagemagick`

## Installation

    make install   # compile puis copie l'app dans /Applications

Autres commandes : `make run` (compiler et ouvrir), `make build`, `make icon`, `make clean`.

L'app est signée localement : elle est prévue pour la machine qui la compile.

## Utilisation

- **Format** : A4 à A1 ou dimensions libres en mm, en portrait ou paysage.
- **Densité** : distance en mm d'un ver au suivant.
- **Épaisseur** : part de noir, de 35 à 65 %. Elle ne change pas le dessin.
- **Motif répétable** : les bords opposés se raccordent (le fond perdu est alors ignoré).
- **Réglages avancés** : SVG, PDF ou PNG (150 ou 300 dpi), fond perdu, inversion, fond blanc.
- **Random** (⌘R) tire un nouveau motif, **Save** (⌘S) l'enregistre.

Les réglages sont mémorisés, pas le tirage : un motif non enregistré ne se retrouve pas.

## Organisation

- `core/` : le moteur de génération et d'export (Swift)
- `mac/` : l'application SwiftUI

## Licence

[MIT](LICENSE)
