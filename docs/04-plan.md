# Plan

Toutes les fonctions choisies sont dans la V1. L'ordre suit deux règles : lever d'abord ce qui peut faire échouer le projet, puis garder un produit utilisable à chaque étape.

## Étape 0 : lever les risques

De petits prototypes jetables, à tester sur de vrais appareils.

- [ ] Envoyer 200 RAW en arrière-plan, écran éteint, sur iOS et Android
- [ ] Lire une carte SD en USB-C sur iOS et Android
- [ ] Extraire l'aperçu d'un RAW dans l'app avec LibRaw sur les 5 plateformes
- [ ] Faire défiler 500 aperçus au swipe sans saccade sur un téléphone moyen
- [ ] Relire nos XMP dans Lightroom Classic, Capture One et darktable, y compris pour un DNG
- [ ] Trouver un modèle « yeux fermés » sous licence compatible

**Fini quand :** chaque point est validé, ou une solution de repli est notée dans les [décisions](05-decisions.md).

## Étape 1 : la boucle de base

- [ ] Docker Compose, premier compte, connexion d'un appareil
- [ ] Bibliothèque gérée, envoi depuis téléphone et ordinateur
- [ ] Aperçus et métadonnées
- [ ] Tri au swipe et au clavier, notes, annulation
- [ ] Tri hors ligne et synchronisation

**Fini quand :** une séance de 500 photos est envoyée depuis un téléphone et triée moitié sur téléphone, moitié sur ordinateur, sans perte.

## Étape 2 : les premières sorties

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
- [ ] Raisons affichées et suggestions désactivables
- [ ] Jeu de photos de test annotées, pour mesurer les erreurs

**Fini quand :** le taux d'erreur est mesuré et publié, et le tri marche aussi bien sans Vision.

## Étape 5 : les autres stockages

- [ ] Bibliothèque externe, scan et fichiers modifiés ailleurs
- [ ] Envoi vers Immich

**Fini quand :** une photothèque de 50 000 photos est indexée sans qu'aucun fichier soit modifié.

## Étape 6 : partage et comptes

- [ ] Galerie partagée
- [ ] Invitations et rôles
- [ ] Retouche de base, si elle est confirmée

**Fini quand :** un proche ouvre une galerie sans compte et ne peut accéder à rien d'autre.

## Étape 7 : publication

- [ ] Installation, mise à jour et sauvegarde documentées
- [ ] Revue de sécurité
- [ ] Paquets Windows, macOS et Linux, App Store, Google Play
- [ ] Test par quelques personnes extérieures

**Fini quand :** quelqu'un qui ne connaît pas le projet l'installe seul avec la documentation.
