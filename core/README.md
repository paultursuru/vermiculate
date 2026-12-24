# Moteur

`Sources/VermiculateCore` génère le motif et les exports ; il est utilisé par l'app Mac (`../mac`).

Il s'utilise aussi en ligne de commande, depuis ce dossier :

    swift build -c release
    ./.build/release/vermiculate --width 420 --height 594 --spacing 6 --black 0.5 --out motif.svg

- `--spacing` : densité, distance en mm d'un ver noir au suivant.
- `--black` : épaisseur, part de noir (0.35 à 0.65).
- `--seed` : facultatif. Sans lui, chaque lancement donne un motif différent.

`./examples.sh` génère quelques exemples A2 dans `out/`.

Tests, en version optimisée (sans elle, les simulations prennent plusieurs minutes) :

    swift test -c release -Xswiftc -enable-testing
