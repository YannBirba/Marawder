# Plan

Toutes les fonctions choisies sont dans la V1. L'ordre suit deux règles : lever d'abord ce qui peut faire échouer le projet, puis garder un produit utilisable à chaque étape.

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
- [ ] Trouver un modèle « yeux fermés » sous licence compatible

**Fini quand :** chaque point est validé, ou une solution de repli est notée dans les [décisions](05-decisions.md).

## Étape 1 : la boucle de base

- [ ] Docker Compose, administration web minimale, premier compte, connexion d'un appareil par QR code ou mot de passe
- [ ] Lecture d'une carte, d'un dossier et de la photothèque du téléphone, aperçus dans l'app
- [ ] Séances proposées à l'import, à renommer, fusionner ou couper
- [ ] Bibliothèque gérée, envoi des aperçus puis des RAW
- [ ] Choix « tout envoyer » ou « seulement les photos gardées »
- [ ] Tri au swipe et au clavier, étoiles, couleurs, annulation
- [ ] Interface en anglais et en français
- [ ] Tri hors ligne et synchronisation
- [ ] Notifications « Carte sûre à formater » et « Envoi bloqué »
- [ ] Sauvegarde de la base chaque nuit, avec restauration testée

**Fini quand :** une séance de 500 photos est triée depuis la carte, moitié sur téléphone, moitié sur ordinateur, et arrive sans perte sur un serveur de 2 cœurs et 2 Go.

## Étape 2 : les premières sorties

- [ ] Écran de bilan à la fin d'une séance
- [ ] Export XMP
- [ ] Corbeille, restauration, effacement

**Fini quand :** le tri se retrouve dans Lightroom et darktable, et une photo mise à la corbeille se restaure intacte.

## Étape 3 : le tri rapide

- [ ] Rafales regroupées
- [ ] Comparaison de 2 à 4 photos avec zoom synchronisé

**Fini quand :** une rafale de 20 photos se règle en quelques gestes.

## Étape 4 : l'IA

- [ ] Netteté et exposition dans l'app
- [ ] Conteneur Vision : visages, yeux fermés, meilleure photo d'une rafale
- [ ] Test de performances et interrupteurs par fonction
- [ ] Raisons affichées et suggestions désactivables
- [ ] Notification « Analyse IA terminée »
- [ ] Jeu de photos de test annotées, pour mesurer les erreurs

**Fini quand :** le taux d'erreur est mesuré et publié, et le tri marche aussi bien sans Vision.

## Étape 5 : les autres stockages

- [ ] Bibliothèque externe, scan et fichiers modifiés ailleurs
- [ ] Envoi vers Immich

**Fini quand :** une photothèque de 50 000 photos est indexée sans qu'aucun fichier soit modifié.

## Étape 6 : la retouche

- [ ] Exposition, balance des blancs, recadrage
- [ ] Rendu immédiat dans l'app, développement sur le serveur, export JPEG
- [ ] Notification « Export prêt »

**Fini quand :** le JPEG final est assez proche du rendu dans l'app pour ne pas surprendre, sur un jeu de photos de plusieurs marques.

## Étape 7 : partage et comptes

- [ ] Galerie partagée
- [ ] Invitations et rôles

**Fini quand :** un proche ouvre une galerie sans compte et ne peut accéder à rien d'autre.

## Étape 8 : publication

- [ ] Installation, mise à jour et sauvegarde documentées
- [ ] Revue de sécurité
- [ ] Vérification quotidienne des nouvelles versions, désactivable
- [ ] Paquets Windows et Linux, Google Play, APK Android
- [ ] Documentation en anglais et en français
- [ ] Test par quelques personnes extérieures

**Fini quand :** quelqu'un qui ne connaît pas le projet l'installe seul avec la documentation.

## Après la V1 : iOS et macOS

- [ ] Compiler l'app pour iOS et macOS à chaque changement, dès que l'intégration continue le permet
- [ ] Refaire les prototypes de l'étape 0 sur iPhone et Mac
- [ ] Paquet macOS et App Store

**Commence quand :** un testeur équipé ou du matériel est disponible, avec un compte développeur Apple.
