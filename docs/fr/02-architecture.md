# Architecture

## Vue d'ensemble

```
 App Flutter (Android, Windows, Linux ; iOS et macOS ensuite)
   base locale SQLite, aperçus, LibRaw
        │ HTTPS
        ▼
 Serveur Laravel ───────── PostgreSQL
   API, administration,      données + file de tâches
   galeries partagées
        │
        ├── Worker Laravel : métadonnées, aperçus, XMP, retouche, exports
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
| JPEG dans l'app | Décodeur de Flutter, stb_image_write pour encoder | Rien de plus à compiler sur chaque plateforme |
| Métadonnées et XMP | ExifTool | Modifie un XMP existant sans perdre les autres champs |
| Analyse d'image | Python et OpenCV, qui exécute aussi les modèles | Outils mûrs ; conteneur isolé, sans accès à la base |

## Fonctions selon le matériel

L'objectif est de tourner sur le plus petit matériel possible : 2 cœurs 64 bits (x86-64 ou ARM64) et 2 Go de mémoire. Les fonctions légères marchent partout. Chaque fonction lourde a son propre test et son propre interrupteur.

**Toujours actives :** envoi, tri, rafales, comparaison, XMP, corbeille, galeries, Immich, IA de l'app.

**Testées une par une** (les seuils sont une première estimation) :

| Fonction | Ce que le test mesure | Recommandée si |
|---|---|---|
| Retouche et export JPEG | Développer un RAW de référence | Moins de 20 s et mémoire suffisante |
| Analyse des visages | Analyser un aperçu | Moins de 2 s |
| Yeux fermés, meilleure photo d'une rafale | Analyser un visage | Moins de 1 s, et visages actifs |
| Tâches en parallèle | Cœurs et mémoire libres | Nombre calculé, 1 au minimum |

Pour une bibliothèque externe, le test ne bloque rien : il estime la durée de la première indexation.

Chaque interrupteur a trois positions :

| Position | Effet |
|---|---|
| Automatique (par défaut) | Suit le résultat du test |
| Activée | Forcée, avec la durée mesurée affichée |
| Désactivée | Coupée, même si la machine suffit |

- Le test tourne au premier démarrage, et à la demande après un changement de matériel.
- Une fonction coupée reste visible dans l'app, avec la raison.
- Forcer une fonction ne doit pas faire tomber le reste : les tâches lourdes ont une limite de mémoire et passent après l'envoi et le tri.

Un petit serveur est réaliste parce que l'app prépare elle-même les aperçus. Le serveur ne les calcule que pour les bibliothèques externes.

## Pages web

Des pages servies par Laravel. Aucune ne permet de trier.

**Mon compte**, pour chaque utilisateur : mot de passe, appareils connectés, QR code pour ajouter un appareil.

**Administration**, réservée aux administrateurs :

- Première installation et création du compte administrateur
- Comptes et invitations
- Bibliothèques et leurs droits d'écriture
- Interrupteurs des fonctions et test de performances
- État du serveur : espace disque, tâches en attente, dernière sauvegarde, échecs avec bouton « Réessayer »

## Connecter un appareil

- **Téléphone :** scanner le QR code de la page « Mon compte ». Il est lu sur l'appareil, sans les services Google Play. Il contient l'adresse du serveur et un code valable une seule fois, pendant 5 minutes. L'app l'échange contre son propre jeton.
- **Ordinateur :** saisir l'adresse du serveur, l'email et le mot de passe.
- Une invitation est un lien qui ouvre « Mon compte » : la personne choisit un mot de passe, puis connecte ses appareils.
- Les échecs répétés sont ralentis, pour les mots de passe comme pour les codes.

## Envoi des photos

1. L'app lit les fichiers, en extrait les aperçus et calcule leur empreinte SHA-256. **Le tri peut commencer.**
2. Elle annonce les photos au serveur, qui répond lesquelles il possède déjà.
3. Elle envoie d'abord les aperçus, légers. Les autres appareils peuvent alors trier aussi.
4. Elle envoie ensuite les RAW, chacun dans **une seule requête**, plusieurs en parallèle.
5. Le serveur vérifie l'empreinte, puis déplace le fichier à sa place définitive d'un coup.

**Que faut-il envoyer ?** C'est un réglage, modifiable à chaque import :

| Mode | Comportement |
|---|---|
| Tout envoyer (par défaut) | Les RAW partent tout de suite, même les rejets |
| Seulement les photos gardées | Un RAW part dès que la photo est gardée ; les rejets restent sur la carte |

Avec le second mode, une photo rejetée ou non triée **n'existe que sur la carte**. L'app affiche donc leur nombre à la fin et prévient de ne pas formater la carte trop tôt. Marawder n'efface jamais rien sur une carte.

**Pourquoi pas d'envoi découpé (tus) ?** Un RAW pèse 25 à 60 Mo : une coupure fait perdre au pire un fichier par envoi en cours, pas la séance. Plus tard, sur iOS, un envoi découpé pourrait en plus se mettre en pause quand l'app passe en arrière-plan ([retour d'un développeur](https://github.com/tus/TUSKit/issues/193)). La reprise se fait donc au niveau du lot.

**Arrière-plan :** l'app envoie elle-même les fichiers, en les lisant directement sur la carte. Sur Android, une notification permanente lui permet de continuer écran éteint ; Android 15 limite cela à six heures par jour, et fermer l'app arrête l'envoi. Chaque étape est notée dans la base locale, donc l'app reprend où elle s'était arrêtée. Le paquet [background_downloader](https://pub.dev/documentation/background_downloader/latest/), envisagé au départ, aurait demandé une copie de chaque fichier.

**Carte SD sur téléphone :** une carte débranchée devient illisible. L'app propose donc deux modes, avec l'espace nécessaire affiché :
- **Direct :** la carte reste branchée jusqu'à la fin.
- **Copier d'abord :** copie sur le téléphone, puis envoi en arrière-plan.

## Formats de photo

L'app accepte tout ce que LibRaw sait lire. Cinq formats sont **garantis**, donc testés à chaque version avec des fichiers réels : CR2, CR3, NEF, ARW et DNG de téléphone. Les autres marques fonctionnent sans garantie, et rejoignent la liste quand quelqu'un fournit des fichiers de test.

- Un DNG de téléphone peut contenir un aperçu trop petit, ou aucun. L'app doit alors décoder le RAW, ce qui est plus lent.
- Les NEF « haute efficacité » des Nikon récents sont à vérifier : l'aperçu peut être lisible sans que le RAW le soit.

**Les photos sans RAW** (JPEG ou HEIC) suivent le même chemin : tri, rafales, envoi, retouche et partage. Un JPEG enregistré en même temps qu'un RAW n'est pas trié à part. La lecture du HEIC varie entre Android, Windows et Linux : à vérifier à l'étape 0.

## Aperçus

| Taille | Usage |
|---|---|
| Environ 400 px | Grille |
| Environ 2 048 px | Tri plein écran |
| Taille réelle | Zoom 100 %, chargé à la demande |

L'app, ou le serveur pour une bibliothèque externe, utilise le JPEG intégré au RAW. S'il est absent ou trop petit, LibRaw décode le fichier. L'app charge à l'avance les 20 photos suivantes.

## Tri hors ligne et synchronisation

- Chaque décision est enregistrée sur l'appareil, puis envoyée dès que possible.
- L'app demande au serveur « tout ce qui a changé depuis ma dernière version ».
- Si deux appareils ont décidé pour la même photo, la décision la plus récente l'emporte. Une heure située dans le futur est ramenée à celle du serveur.

Ce choix simple est acceptable, car aucune décision ne supprime de fichier.

## IA

| Où | Quoi | Quand |
|---|---|---|
| App | Flou, avec un très petit réseau de neurones ; exposition, par calcul simple | Dès la lecture de la carte |
| Serveur, si la fonction est active | Visages, netteté des visages, yeux fermés, meilleure photo d'une rafale | Dès l'arrivée des aperçus, en tâche de fond |

- Si les deux résultats existent, celui du serveur est affiché.
- Une suggestion ne modifie jamais une décision.
- Chaque résultat garde la version du modèle, pour pouvoir relancer l'analyse après une mise à jour.
- Flou : 19 mesures de l'aperçu et un réseau de 505 nombres, entraîné pour ce projet. Il dit « floue » quand il est sûr, et « peut-être floue » quand un second regard vaut la peine. Ce qu'il trouve et ce qu'il manque est [mesuré](../../vision/models/README.md) (en anglais). L'app et le serveur ont le même.
- Détection des visages : [YuNet](https://huggingface.co/opencv/face_detection_yunet), petit modèle sous licence MIT qui tourne sur processeur.
- Yeux fermés : [open-closed-eye-0001](https://github.com/openvinotoolkit/open_model_zoo/tree/master/models/public/open-closed-eye-0001), un très petit modèle sous licence Apache 2.0. Il n'a été vérifié que sur trois visages.

Les photos ne quittent jamais le serveur de l'utilisateur pour être analysées.

## Retouche

Trois réglages : exposition, balance des blancs, recadrage (avec redressement).

- Le RAW n'est jamais modifié. Les réglages sont enregistrés à part et réversibles.
- L'app montre un rendu approché sur l'aperçu, donc immédiat.
- Le serveur développe le RAW avec LibRaw pour l'export JPEG, une photo à la fois. Le RAW doit donc avoir été envoyé.
- Le résultat final peut différer légèrement du rendu approché. Les galeries montrent l'aperçu avec les retouches ; le JPEG exporté peut être enregistré sur l'appareil.
- Les réglages ne sont pas écrits dans le XMP : chaque logiciel les interprète à sa façon.

## Stockage

Les quatre options demandées se ramènent à deux types de bibliothèque et une sortie. Un serveur peut avoir plusieurs bibliothèques, donc « les deux » ne demande rien de plus.

| Option | Dans Marawder |
|---|---|
| Dossiers rangés | Bibliothèque **gérée** : `2026/2026-12-29 Mariage/IMG_1234.CR3` |
| Dossiers existants | Bibliothèque **externe** : indexée sur place, jamais réorganisée |
| Les deux | Une bibliothèque de chaque type |
| Immich | Une **sortie** : les photos gardées partent vers Immich |

Une bibliothèque externe est en lecture seule par défaut. Écrire des XMP et supprimer des fichiers sont deux autorisations distinctes.

## Sorties

**XMP.** Écrit étoiles, couleur et rejet à côté du RAW. Les logiciels ne suivent pas tous les mêmes règles :
- Le nom du fichier varie : `IMG_1234.xmp` (Adobe) ou `IMG_1234.CR3.xmp` (darktable). C'est un réglage de la bibliothèque.
- Beaucoup de logiciels lisent la note `-1` comme un rejet, mais [pas Capture One ni DxO](https://forum.dxo.com/t/like-unlike-flags-in-dxo-pl-are-they-written-to-xmp-files/35353).
- Lightroom Classic a des champs de drapeau dans le XMP [depuis la version 13.2](https://exiftool.org/forum/index.php?msg=85176).
- La couleur est enregistrée sous forme de texte (« Red », « Rouge »), selon la langue du logiciel. Le texte écrit est un réglage de la bibliothèque. darktable ne connaît que les noms anglais, donc il les reçoit toujours.
- Un DNG, dont le ProRAW, contient souvent ses propres métadonnées. La prise en compte d'un XMP séparé est à tester.

Un XMP existant est complété, jamais remplacé.

**Nettoyage.** Les rejets vont à la corbeille, puis sont effacés après un délai réglable. L'app affiche le nombre de fichiers et la place libérée avant de confirmer.

**Galerie partagée.** Page web en lecture seule, avec lien secret, date d'expiration et mot de passe facultatif. Elle montre des JPEG, jamais les RAW.

**Immich.** Envoi par l'API avec le XMP. Cette API a déjà changé entre versions. Testé avec Immich 4.0.1.

## Notifications

| Notification | Envoyée quand | Détectée par |
|---|---|---|
| Carte sûre à formater | Tous les RAW de la carte sont sur le serveur et leur empreinte est vérifiée | L'app |
| Envoi bloqué | Plus de réseau, disque du serveur plein ou carte débranchée depuis un moment | L'app |
| Analyse IA terminée | Les suggestions sont prêtes pour toute la séance | Le serveur |
| Export ou partage prêt | Les JPEG, l'envoi vers Immich ou la galerie sont terminés | Le serveur |

- **« Carte sûre à formater » est une promesse.** En mode « seulement les photos gardées », l'app ne le dit jamais tant que des photos n'existent que sur la carte. Elle dit à la place : « 120 photos sont en sécurité, 80 n'existent que sur la carte ».
- Chaque notification se désactive, appareil par appareil.
- **Aucun service Google.** Une notification instantanée sur Android obligerait à passer par un relais externe. L'app interroge plutôt le serveur, environ une fois par minute, tant qu'elle est ouverte ou qu'elle envoie. Fermée, elle ne dit rien : les deux notifications détectées par le serveur attendent alors l'ouverture suivante, sans notification du système.

## Sauvegardes

- Chaque nuit, le serveur enregistre une copie de sa base dans un dossier `backups/`, à côté des photos. Les 14 dernières copies sont conservées.
- L'utilisateur sauvegarde les photos et ce dossier avec son outil habituel. La documentation donne des exemples et la procédure complète de restauration.
- Une sauvegarde échouée ou absente est signalée sur la page « État du serveur ».
- La restauration est testée automatiquement : une sauvegarde jamais restaurée ne prouve rien. La procédure est dans le [guide d'installation](07-installation.md#restaurer).
- Les XMP sont une seconde sécurité : une fois exporté, le tri survit même sans la base.

## Connexions sortantes

Le serveur ne contacte l'extérieur que dans deux cas :

- **Mises à jour :** une fois par jour, il demande à GitHub le numéro de la dernière version. Il n'envoie aucune information sur l'installation, mais GitHub voit l'adresse IP du serveur, comme pour toute visite. Cette vérification se désactive. Rien ne s'installe tout seul : un message apparaît dans l'administration.
- **Immich :** seulement si l'utilisateur l'a configuré.

Il n'y a aucune statistique, même anonyme.

## Accès et sécurité

- Le premier compte créé est administrateur. Il invite les autres, sans inscription publique.
- Chaque appareil a son propre jeton, révocable (Laravel Sanctum). Les pages web utilisent une session classique.
- Rôles par bibliothèque : **propriétaire** (réglages, suppression), **trieur** (envoi, décisions), **lecteur**.
- Chaque accès à une photo, un aperçu ou un export vérifie l'appartenance à la bibliothèque.
- Les chemins de fichiers sont toujours calculés par le serveur, jamais repris de l'app.
- Un RAW est un fichier non fiable : les décodeurs tournent sans droits élevés, avec limites de temps et de mémoire.
- HTTPS est obligatoire hors réseau local : l'app refuse tout le reste.
- Un lien d'appairage ouvert depuis une autre app demande toujours confirmation, en affichant l'adresse du serveur.
- Le jeton de l'appareil est gardé dans la base locale de l'app. Sur ordinateur, seul son utilisateur peut lire ce dossier.

## Quand ça se passe mal

| Situation | Comportement |
|---|---|
| Coupure pendant l'envoi | Le fichier incomplet est jeté, puis renvoyé |
| Même fichier envoyé deux fois | Même identifiant et même empreinte : le serveur répond « déjà reçu » |
| Fichier corrompu | Refus avec un message clair ; l'app le signale et continue |
| Fichier effacé à la main sur le serveur | Redemandé si un autre appareil importe la carte |
| RAW non reconnu | Conservé et marqué « aperçu impossible », jamais perdu |
| Disque presque plein | Les envois sont refusés avant de saturer le disque |
| Tâche exécutée deux fois | Même résultat ; une seule tâche par photo et par type |
| Export interrompu | Reprise photo par photo |
| Fichier modifié hors de Marawder | Détecté au scan suivant ; un fichier absent est signalé, sa décision conservée |
| Vision arrêté | Tri normal, sans suggestions du serveur |

## Suivi

- Page « État du serveur » dans l'administration.
- Journaux en JSON, avec un identifiant qui relie la requête à ses tâches.
- `/health` vérifie la base, l'écriture sur le disque, l'âge de la plus vieille tâche en attente et la date de la dernière sauvegarde.
