# Marawder

**Trier ses photos RAW facilement, depuis n'importe quel appareil, sur son propre serveur.**

🇬🇧 [Read in English](../../README.md) (la version anglaise fait foi en cas d'écart)

> **État : première version complète, à essayer.** Tout ce qui est prévu pour la V1 est écrit et passe ses tests automatiques sous Linux, mais n'a encore servi ni sur un vrai téléphone, ni avec tous les types de boîtier. Gardez une autre copie de vos photos. Voir [ce qui reste à essayer](04-roadmap.md#à-essayer-sur-de-vrais-appareils).

Une séance photo, c'est des centaines de RAW très lourds, et les trier demande en général un ordinateur et beaucoup de patience. Avec Marawder, on branche sa carte, on trie tout de suite au doigt, et on finit sur un autre appareil pendant que les fichiers partent vers le serveur.

![Marawder sur téléphone : accueil, carte des séances, grille, tri, détails, rafale, comparaison et bilan](../images/phone.jpg)

## Comment ça marche

1. **Brancher** une carte SD ou un boîtier, ou choisir un dossier. Marawder propose un découpage en séances.
2. **Trier** au swipe ou au clavier : garder, rejeter, étoiles, couleurs. Inutile d'attendre la fin de l'envoi.
3. **Envoyer** en arrière-plan, soit tout, soit seulement les photos gardées.
4. **Choisir la suite :** Lightroom, nettoyage, retouche rapide, galerie partagée ou Immich.

**Pas encore de serveur ?** Au premier écran, l'app propose une démo avec des photos d'exemple. On peut aussi y trier ses propres photos. Rien n'est envoyé, et ce qui demande un serveur (XMP, export JPEG, galeries) est désactivé.

## Fonctions

- **Des apps** pour Android, Windows et Linux ; iOS et macOS suivront
- **Le tri hors ligne**, synchronisé entre tous les appareils
- **Les rafales** regroupées, avec comparaison côte à côte
- **Des suggestions d'IA** pour les photos floues et les yeux fermés, calculées sur vos appareils et votre serveur
- **Tous les formats RAW lus par LibRaw**, avec l'objectif de tester Canon, Nikon, Sony et DNG de téléphone à chaque version
- **Vos dossiers, vos fichiers :** dossiers lisibles et XMP standards, utilisables sans Marawder
- **Les petits serveurs sont bienvenus :** l'objectif est de 2 cœurs et 2 Go de mémoire, et les fonctions lourdes ne s'activent que si la machine suit
- **Aucun pistage :** pas de statistiques, et les photos ne sortent jamais pour être analysées

Rejeter une photo ne la supprime jamais. La suppression est une étape séparée, à confirmer, avec une corbeille.

## Technologies

Flutter pour les apps, Laravel et PostgreSQL pour le serveur, LibRaw pour lire les RAW, et un conteneur Python optionnel pour l'analyse d'image. Côté serveur, tout s'installe avec Docker Compose.

![L'écran de tri sur ordinateur](../images/desktop.jpg)

Photos des captures : NASA, raw.pixls.us et Unsplash.

## Documentation

| Document | Contenu |
|---|---|
| [Vision](01-vision.md) | Pour qui, pourquoi, ce que contient la V1 |
| [Architecture](02-architecture.md) | Serveur, app, envoi, IA, stockage |
| [Données](03-data.md) | Entités, règles, cycle de vie d'une photo |
| [Plan](04-roadmap.md) | Étapes jusqu'à la V1 |
| [Décisions](05-decisions.md) | Choix faits, risques, questions ouvertes |
| [Installation](07-installation.md) | Installer, mettre à jour, sauvegarder, restaurer |
| [Publication](08-releasing.md) | Publier une version |
| [Résultats de l'étape 0](06-step0-results.md) | Ce que les premiers prototypes ont montré |

## Contribuer

Le plus utile pour l'instant : commenter les [choix à valider](05-decisions.md#proposées-à-valider), ou proposer des fichiers RAW de test que l'on peut publier.

Le code, les tickets et les commits sont en anglais. L'interface et la documentation existent aussi en français.

## Licence

Le [serveur](../../server/LICENSE) et [Vision](../../vision/LICENSE) sont sous AGPL-3.0, l'[app](../../app/LICENSE) sous MIT.
