# Architecture

## Vue d'ensemble

```
 App Flutter (iOS, Android, Windows, macOS, Linux)
   base locale SQLite + aperçus en cache
        │ HTTPS
        ▼
 Serveur Laravel ───────── PostgreSQL
   API, comptes, partage     données + file de tâches
        │
        ├── Worker Laravel : métadonnées, aperçus, XMP, exports
        │
        ├── Vision (Python, optionnel) : analyse des aperçus
        │
        └── Disque : originaux, XMP, aperçus
```

Tout s'installe avec un seul fichier Docker Compose. Sans le conteneur Vision, le reste fonctionne normalement.

**Charge visée :** 1 à 10 utilisateurs, des séances de 500 à 3 000 photos, soit 12 à 180 Go par séance. Le point sensible est le débit disque et réseau, pas le nombre de requêtes.

## Choix techniques

| Brique | Choix | Raison |
|---|---|---|
| App | Flutter | Une base de code pour les 5 plateformes, gestes et images fluides |
| Serveur | Laravel | Choix du porteur du projet : API, files de tâches et comptes déjà fournis |
| Base | PostgreSQL | Contraintes solides et écritures simultanées des workers |
| File de tâches | Pilote base de données de Laravel | Évite Redis ; largement suffisant pour cette charge |
| Lecture des RAW | LibRaw | Aperçus intégrés et décodage, sous licence LGPL 2.1 ou CDDL 1.0 |
| Métadonnées et XMP | ExifTool | Modifie un XMP existant sans perdre les autres champs |
| Analyse d'image | Python, OpenCV, ONNX Runtime | Outils mûrs ; conteneur isolé, sans accès à la base |

## Envoi des photos

1. L'app liste les fichiers et envoie au serveur nom, taille et empreinte SHA-256.
2. Le serveur répond lesquels il possède déjà. Ils ne sont pas renvoyés.
3. L'app envoie chaque fichier dans **une seule requête**, plusieurs en parallèle.
4. Le serveur vérifie l'empreinte, puis déplace le fichier à sa place définitive d'un coup.
5. Un worker extrait métadonnées et aperçus. La photo devient triable.

**Pourquoi pas d'envoi découpé (tus) ?** Un RAW pèse 25 à 60 Mo : une coupure fait perdre au pire un fichier par envoi en cours, pas la séance. Sur iOS, un envoi découpé peut en plus se mettre en pause quand l'app passe en arrière-plan ([retour d'un développeur](https://github.com/tus/TUSKit/issues/193)). La reprise se fait donc au niveau du lot.

**Arrière-plan :** le paquet [background_downloader](https://pub.dev/documentation/background_downloader/latest/) confie l'envoi au système et couvre les 5 plateformes. Le système peut l'interrompre sans prévenir, donc l'app compare sa liste à celle du serveur à chaque ouverture.

**Carte SD sur téléphone :** une carte débranchée devient illisible. L'app propose donc deux modes, avec l'espace nécessaire affiché :
- **Direct :** la carte reste branchée et l'app ouverte.
- **Copier d'abord :** copie sur le téléphone, puis envoi en arrière-plan.

## Aperçus

| Taille | Usage |
|---|---|
| Environ 400 px | Grille |
| Environ 2 048 px | Tri plein écran |
| Taille réelle | Zoom 100 %, chargé à la demande |

Le serveur utilise le JPEG intégré au RAW. S'il est absent ou trop petit, LibRaw décode le fichier. L'app télécharge à l'avance les 20 photos suivantes.

## Tri hors ligne et synchronisation

- Chaque décision est enregistrée sur l'appareil, puis envoyée dès que possible.
- L'app demande au serveur « tout ce qui a changé depuis ma dernière version ».
- Si deux appareils ont décidé pour la même photo, la décision la plus récente l'emporte. Une heure située dans le futur est ramenée à celle du serveur.

Ce choix simple est acceptable, car aucune décision ne supprime de fichier.

## IA

| Où | Quoi | Quand |
|---|---|---|
| App | Netteté et exposition, par calcul simple sur l'aperçu | Avant ou pendant l'envoi |
| Serveur | Visages, netteté des visages, yeux fermés, meilleure photo d'une rafale | Après l'envoi, en tâche de fond |

- Si les deux résultats existent, celui du serveur est affiché.
- Une suggestion ne modifie jamais une décision.
- Chaque résultat garde la version du modèle, pour pouvoir relancer l'analyse après une mise à jour.
- Détection des visages : [YuNet](https://huggingface.co/opencv/face_detection_yunet), petit modèle sous licence MIT qui tourne sur processeur.
- Yeux fermés : **modèle à trouver**. Aucun candidat sous licence libre n'est encore validé.

Les photos ne quittent jamais le serveur de l'utilisateur pour être analysées.

## Stockage

Les quatre options demandées se ramènent à deux types de bibliothèque et une sortie. Un serveur peut avoir plusieurs bibliothèques, donc « les deux » ne demande rien de plus.

| Option | Dans Revelio |
|---|---|
| Dossiers rangés | Bibliothèque **gérée** : `2026/2026-12-29 Mariage/IMG_1234.CR3` |
| Dossiers existants | Bibliothèque **externe** : indexée sur place, jamais réorganisée |
| Les deux | Une bibliothèque de chaque type |
| Immich | Une **sortie** : les photos gardées partent vers Immich |

Une bibliothèque externe est en lecture seule par défaut. Écrire des XMP et supprimer des fichiers sont deux autorisations distinctes.

## Sorties

**XMP.** Écrit note, libellé et rejet à côté du RAW. Les logiciels ne suivent pas tous les mêmes règles :
- Le nom du fichier varie : `IMG_1234.xmp` (Adobe) ou `IMG_1234.CR3.xmp` (darktable). C'est un réglage de la bibliothèque.
- Beaucoup de logiciels lisent la note `-1` comme un rejet, mais [pas Capture One ni DxO](https://forum.dxo.com/t/like-unlike-flags-in-dxo-pl-are-they-written-to-xmp-files/35353).
- Lightroom Classic a des champs de drapeau dans le XMP [depuis la version 13.2](https://exiftool.org/forum/index.php?msg=85176).
- Un DNG, dont le ProRAW, contient souvent ses propres métadonnées. La prise en compte d'un XMP séparé est à tester.

Un XMP existant est complété, jamais remplacé.

**Nettoyage.** Les rejets vont à la corbeille, puis sont effacés après un délai réglable. L'app affiche le nombre de fichiers et la place libérée avant de confirmer.

**Galerie partagée.** Page web en lecture seule, avec lien secret, date d'expiration et mot de passe facultatif. Elle montre des JPEG, jamais les RAW.

**Immich.** Envoi par l'API avec le XMP. Cette API a déjà changé entre versions : les versions testées seront indiquées.

## Accès et sécurité

- Le premier compte créé est administrateur. Il invite les autres, sans inscription publique.
- Chaque appareil a son propre jeton, révocable (Laravel Sanctum).
- Rôles par bibliothèque : **propriétaire** (réglages, suppression), **trieur** (envoi, décisions), **lecteur**.
- Chaque accès à une photo, un aperçu ou un export vérifie l'appartenance à la bibliothèque.
- Les chemins de fichiers sont toujours calculés par le serveur, jamais repris de l'app.
- Un RAW est un fichier non fiable : les décodeurs tournent sans droits élevés, avec limites de temps et de mémoire.
- HTTPS est obligatoire hors réseau local.

## Quand ça se passe mal

| Situation | Comportement |
|---|---|
| Coupure pendant l'envoi | Le fichier incomplet est jeté, puis renvoyé |
| Même fichier envoyé deux fois | Même identifiant et même empreinte : le serveur répond « déjà reçu » |
| Fichier corrompu | Refus avec un message clair ; l'app le signale et continue |
| RAW non reconnu | Conservé et marqué « aperçu impossible », jamais perdu |
| Disque presque plein | Les envois sont refusés avant de saturer le disque |
| Tâche exécutée deux fois | Même résultat ; une seule tâche par photo et par type |
| Export interrompu | Reprise photo par photo |
| Fichier modifié hors de Revelio | Détecté au scan suivant ; un fichier absent est signalé, sa décision conservée |
| Vision arrêté | Tri normal, sans suggestions du serveur |

## Suivi

- Page « État du serveur » dans l'app : espace disque, tâches en attente, échecs avec bouton « Réessayer ».
- Journaux en JSON, avec un identifiant qui relie la requête à ses tâches.
- `/health` vérifie la base, l'écriture sur le disque et l'âge de la plus vieille tâche en attente.
