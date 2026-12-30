# Plan

Toutes les fonctions choisies sont dans la V1. L'ordre suit deux règles : lever d'abord ce qui peut faire échouer le projet, puis garder un produit utilisable à chaque étape.

**Où on en est le 30/12/2026 :** un point coché est écrit et passe des tests automatiques. Un test parcourt toute l'app, de l'import au bilan, sous Linux et sur des téléphones Android 10 et 15 émulés. Les critères « Fini quand » demandent plus, de vrais appareils et un vrai usage : aucun n'est encore validé.

### À essayer sur de vrais appareils

- Toute l'app sur un téléphone Android : carte en USB-C, QR code, envoi écran éteint, fluidité du swipe
- L'app Windows, seulement compilée jusqu'ici
- Des RAW lus directement sur la carte d'un appareil récent, et des fichiers HEIC. Les aperçus de 29 fichiers d'exemple sont lus à chaque changement, dont Canon EOS R3 et R8 (CR3), Sony A7 IV (ARW) et un téléphone (DNG)
- Les XMP dans Lightroom Classic et Capture One. darktable 4.6 et Immich 4.0.1 ont été essayés et fonctionnent
- Une vraie machine de 2 cœurs et 2 Go, et une bibliothèque externe de vraies photos
- Les suggestions d'IA sur plus de photos d'appareils récents : le flou a été mesuré sur 1 000 photos, surtout d'appareils compacts

### Mesuré avec 50 000 photos

Le 30/12/2026, avec des conteneurs limités à 2 cœurs et 2 Go en tout, et une bibliothèque externe de 50 001 petits JPEG (1200 × 800) sur un disque en lecture seule :

| Étape | Résultat |
|---|---|
| Première indexation | 11 minutes |
| Indexation sans nouveauté | Moins d'une seconde |
| Aperçus et analyse des visages | Environ 2 photos par seconde, soit une nuit, en arrière-plan |
| Liste des photos envoyée à un nouvel appareil | 10 secondes |
| Mémoire du conteneur serveur | Moins de 300 Mo |

Les gros fichiers prennent plus de temps : réduire un JPEG de 24 mégapixels demande environ 0,8 seconde, contre 0,2 pour ceux-ci.

## Étape 0 : lever les risques

De petits prototypes jetables, à tester sur de vrais appareils Android, Windows et Linux.

- [ ] Envoyer 200 RAW en arrière-plan, écran éteint, sur Android
- [ ] Lire une carte SD en USB-C sur Android
- [ ] Réunir des fichiers de test CR2, CR3, NEF, ARW et DNG de téléphone, avec le droit de les publier, en commençant par Canon
- [ ] Extraire les aperçus de 500 RAW dans l'app avec LibRaw, sur Android, Windows et Linux, directement depuis une carte. **Point le plus important :** le tri avant envoi et les petits serveurs en dépendent
- [ ] Mesurer le serveur sur plusieurs machines pour fixer les seuils : mémoire au repos, développement d'un RAW, analyse d'un aperçu
- [ ] Faire défiler 500 aperçus au swipe sans saccade sur un téléphone moyen
- [ ] Relire nos XMP dans Lightroom Classic, Capture One et darktable, y compris pour un DNG
- [ ] Lire un fichier HEIC sur Android, Windows et Linux
- [x] Trouver un modèle « yeux fermés » sous licence compatible

**Fini quand :** chaque point est validé, ou une solution de repli est notée dans les [décisions](05-decisions.md).

## Étape 1 : la boucle de base

- [x] Docker Compose, administration web minimale, premier compte, connexion d'un appareil par QR code ou mot de passe
- [x] Lecture d'une carte, d'un dossier et de la photothèque du téléphone, aperçus dans l'app
- [x] Séances proposées à l'import, à renommer, fusionner ou couper
- [x] Bibliothèque gérée, envoi des aperçus puis des RAW
- [x] Choix « tout envoyer » ou « seulement les photos gardées »
- [x] Tri au swipe et au clavier, étoiles, couleurs, annulation
- [x] Interface en anglais et en français
- [x] Tri hors ligne et synchronisation
- [x] Notifications « Carte sûre à formater » et « Envoi bloqué »
- [x] Sauvegarde de la base chaque nuit, avec restauration testée

**Fini quand :** une séance de 500 photos est triée depuis la carte, moitié sur téléphone, moitié sur ordinateur, et arrive sans perte sur un serveur de 2 cœurs et 2 Go.

## Étape 2 : les premières sorties

- [x] Écran de bilan à la fin d'une séance
- [x] Export XMP
- [x] Corbeille, restauration, effacement

**Fini quand :** le tri se retrouve dans Lightroom et darktable, et une photo mise à la corbeille se restaure intacte.

## Étape 3 : le tri rapide

- [x] Rafales regroupées
- [x] Comparaison de 2 à 4 photos avec zoom synchronisé

**Fini quand :** une rafale de 20 photos se règle en quelques gestes.

## Étape 4 : l'IA

- [x] Netteté et exposition dans l'app
- [x] Conteneur Vision : visages, yeux fermés, meilleure photo d'une rafale
- [x] Test de performances et interrupteurs par fonction
- [x] Raisons affichées et suggestions désactivables
- [x] Notification « Analyse IA terminée »
- [x] Flou mesuré sur des photos annotées
- [ ] Portraits annotés, pour mesurer les yeux fermés

**Fini quand :** le taux d'erreur est mesuré et publié, et le tri marche aussi bien sans Vision.

## Étape 5 : les autres stockages

- [x] Bibliothèque externe, scan et fichiers modifiés ailleurs
- [x] Envoi vers Immich

**Fini quand :** une photothèque de 50 000 photos est indexée sans qu'aucun fichier soit modifié.

## Étape 6 : la retouche

- [x] Exposition, balance des blancs, recadrage
- [x] Rendu immédiat dans l'app, développement sur le serveur, export JPEG
- [x] Notification « Export prêt »

**Fini quand :** le JPEG final est assez proche du rendu dans l'app pour ne pas surprendre, sur un jeu de photos de plusieurs marques.

## Étape 7 : partage et comptes

- [x] Galerie partagée
- [x] Invitations et rôles

**Fini quand :** un proche ouvre une galerie sans compte et ne peut accéder à rien d'autre.

## Étape 8 : publication

- [x] Installation, mise à jour et sauvegarde documentées
- [ ] Revue de sécurité par quelqu'un qui n'a pas écrit le code. Une première relecture n'a pas trouvé de faille
- [x] Vérification quotidienne des nouvelles versions, désactivable
- [ ] Paquets Windows et Linux, Google Play, APK Android
- [x] Documentation en anglais et en français
- [ ] Test par quelques personnes extérieures

**Fini quand :** quelqu'un qui ne connaît pas le projet l'installe seul avec la documentation.

## Après la V1 : iOS et macOS

- [ ] Compiler l'app pour iOS et macOS à chaque changement, dès que l'intégration continue le permet
- [ ] Refaire les prototypes de l'étape 0 sur iPhone et Mac
- [ ] Paquet macOS et App Store

**Commence quand :** un testeur équipé ou du matériel est disponible, avec un compte développeur Apple.
