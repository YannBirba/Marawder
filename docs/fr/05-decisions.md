# Décisions

## Prises

| Date | Décision | Raison |
|---|---|---|
| 2026-12-29 | Open source et auto-hébergé | Choix du projet |
| 2026-12-29 | Tri sur toutes les plateformes | Choix du projet |
| 2026-12-29 | Serveur en Laravel | Choix du projet |
| 2026-12-29 | App en Flutter | Une base de code pour les 5 plateformes |
| 2026-12-29 | Pas de Blood pour l'instant | Voir ci-dessous |
| 2026-12-29 | Toutes les fonctions dans la V1 | Choix du projet ; livrées par étapes |
| 2026-12-29 | IA dans l'app et sur le serveur | Contrôle rapide d'un côté, analyse fine de l'autre |
| 2026-12-29 | Retouche de base dans la V1 | Exposition, balance des blancs, recadrage, export JPEG |
| 2026-12-29 | Tri possible avant l'envoi | Gain de temps ; envoi des seules photos gardées en option |
| 2026-12-29 | Serveur AGPL-3.0, app MIT | Serveur protégé d'une reprise fermée, app simple à publier sur les stores |
| 2026-12-29 | Viser le plus petit serveur possible | Toucher un maximum d'auto-hébergeurs |
| 2026-12-29 | Fonctions gourmandes activées une par une | Plus précis que des niveaux ; chaque fonction a son test et son interrupteur |
| 2026-12-29 | Web limité à l'administration et aux galeries | Le tri reste dans les apps |
| 2026-12-29 | V1 sur Android, Windows et Linux | Les seules plateformes testables aujourd'hui ; iOS et macOS ensuite |
| 2026-12-29 | Tous les formats RAW, cinq garantis | CR2, CR3, NEF, ARW et DNG de téléphone testés à chaque version |
| 2026-12-29 | Verdict, étoiles et couleurs toujours disponibles | Choix du projet, comme dans Lightroom |
| 2026-12-29 | Dépôt en anglais | Interface et documentation aussi en français |
| 2026-12-29 | Une étoile garde une photo non triée | Personne ne note une photo à jeter |
| 2026-12-29 | Séances proposées par l'app | Moins de gestes à l'import, et tout reste corrigeable |
| 2026-12-29 | Écran de bilan à la fin du tri | L'utilisateur choisit la suite ; rien ne part tout seul |
| 2026-12-29 | Un seul tri commun par séance | Chacun voit et modifie les mêmes décisions ; la plus récente l'emporte |
| 2026-12-29 | Fichiers Canon testés en premier | Boîtier du porteur du projet ; les autres marques partent d'exemples publics |
| 2026-12-29 | Le projet s'appelle Marawder | Voir ci-dessous |
| 2026-12-29 | Connexion par QR code ou mot de passe | Rapide sur téléphone, simple sur ordinateur ; pas de connexion unique dans la V1 |
| 2026-12-29 | Quatre notifications | Carte sûre à formater, envoi bloqué, IA terminée, export ou partage prêt |
| 2026-12-29 | Sauvegarde automatique de la base, documentée pour les photos | Protège le tri sans réécrire un outil de sauvegarde |
| 2026-12-29 | Style visuel magique | Choix du projet : parchemin, encre, vieille carte |
| 2026-12-30 | Écran de tri simple, détails à la demande | Tout montrer d'un coup a été jugé laid et chargé |
| 2026-12-30 | Étoiles et couleurs toujours visibles au tri | Ouvrir un panneau pour elles n'était pas pratique |
| 2026-12-30 | Très petit modèle maison pour le flou, « peut-être floue » en cas de doute | Des seuils fixes manquaient quatre photos floues sur cinq |
| 2026-12-30 | Réglage de contraste élevé | L'ambiance de carte ne doit exclure personne |
| 2026-12-29 | Les photos sans RAW se trient aussi | L'app trie déjà des aperçus JPEG, donc peu de travail en plus |
| 2026-12-29 | Vérification des mises à jour seulement, aucune statistique | Les correctifs de sécurité sont signalés sans rien envoyer |

### Le nom

« Marauder » avec RAW au milieu, clin d'œil à la carte du Maraudeur, qui montre tout. Il remplace Revelio, trop proche de [RevelRaw](https://alternativeto.net/software/revelraw/about/) et déjà utilisé par plusieurs apps.

Le 2026-12-29, une recherche rapide n'a trouvé aucun produit de ce nom, ni d'enregistrement pour les domaines .com et .app ou sur npm, PyPI et pub.dev. Les stores et les registres de marques n'ont pas été vérifiés.

### Ce que la double licence implique

- Un seul dépôt, avec `server/` et `vision/` sous AGPL-3.0, et `app/` sous MIT. Chaque dossier a son fichier `LICENSE`.
- Aucun code du serveur ne doit être copié dans l'app. Les deux ne partagent que la description de l'API, placée sous MIT.
- LibRaw est inclus dans l'app. Ses deux licences, LGPL 2.1 et CDDL 1.0, sont au choix : à examiner pour l'App Store avant le passage à iOS.

### Pourquoi pas Blood

[Blood](https://github.com/anomalyco/blood) est un langage publié en décembre 2026. Il se dit « early pre-alpha », sans compatibilité garantie avant la version 1.0, avec un chiffrement TLS non audité à ne pas utiliser en production. [Blood Native](https://github.com/erkamyaman/blood-native) ne vise qu'iOS et Android, et [Laravel Blood](https://laravelblood.com/) n'est pas encore installable. Aucun décodeur RAW n'a été trouvé.

**À réexaminer** à la sortie de Blood 1.0.

### Langues

Code, commits, tickets et documentation de référence sont en anglais. `docs/fr/` contient la version française, mise à jour dans le même changement. En cas d'écart, l'anglais fait foi.

## Proposées, à valider

Ces choix sont inscrits dans le plan, mais viennent de la rédaction et non d'une demande explicite.

| Sujet | Proposition |
|---|---|
| Base de données | PostgreSQL seul, sans Redis |
| Envoi | Une requête par fichier, sans découpage |
| Bibliothèque externe | Lecture seule par défaut |
| Conteneur Vision | En Python, optionnel |
| Seuils des fonctions lourdes | Retouche 20 s, visages 2 s, yeux 1 s : pas encore mesurés sur un petit serveur |
| Mode d'envoi par défaut | Tout envoyer |
| Avancer automatiquement | Après garder ou rejeter, pas après étoiles ou couleur |
| Pause qui ouvre une nouvelle séance | 3 heures, réglable |
| Retouches et XMP | Réglages non écrits dans le XMP |
| Notifications détectées par le serveur | Vérification en arrière-plan, sans service Google |
| Page « Mon compte » | Ouverte à chaque utilisateur, séparée de l'administration |
| Sauvegardes de la base conservées | Les 14 dernières |
| Licence de LibRaw | CDDL 1.0, parmi les deux proposées |
| Aperçus dans l'app | Décodés par Flutter, écrits avec stb_image_write, au lieu de compiler libjpeg-turbo |
| Rafales | Un identifiant commun aux photos plutôt qu'une table : il n'y avait rien d'autre à enregistrer |
| Envoi | Fait par l'app elle-même avec un service Android au premier plan, au lieu de background_downloader |
| QR codes | Lus par ZXing, sans service Google |
| Renommer une séance | Le dossier du serveur garde son premier nom, pour que les autres logiciels ne perdent pas les fichiers |
| Version d'Android la plus ancienne | Android 10 |
| JPEG exporté | Luminosité calée sur l'aperçu du boîtier |
| Fond de l'écran de tri | Encre sombre et unie autour de la photo, parchemin ailleurs |

## Risques

| Risque | Effet | Réponse |
|---|---|---|
| V1 très large | Sortie tardive | Étapes utilisables une par une |
| Envoi en arrière-plan limité par Android | Envois lents ou interrompus | Prototype à l'étape 0, mode « app ouverte » en repli |
| Carte plus grosse que l'espace libre du téléphone | Copie préalable impossible | Mode direct, carte branchée |
| LibRaw à compiler pour chaque plateforme | Pas de tri avant envoi, serveur plus sollicité | Premier prototype de l'étape 0. Repli : aperçus extraits par le serveur |
| Photos rejetées restées sur la carte seulement | Perte si la carte est formatée | Tout envoyer par défaut, compte affiché et avertissement |
| Rendu final différent du rendu dans l'app | Mauvaise surprise au partage | Même calcul des deux côtés, luminosité calée, et avertissement sur l'écran de retouche |
| Minimum de 2 cœurs et 2 Go trop optimiste | Serveur lent ou saturé | Mesures à l'étape 0 avant toute annonce |
| Pas de matériel Apple pendant la V1 | Mauvaises surprises lors du passage à iOS et macOS | Éviter le code propre à une plateforme, compiler tôt pour Apple |
| NEF « haute efficacité » non décodés | Pas de retouche pour certains Nikon récents | À vérifier à l'étape 0 ; tri possible avec l'aperçu |
| Le décor distrait des photos | Teintes mal jugées, tri ralenti | Zone neutre autour de la photo, aucune animation entre deux photos, essai dans la maquette |
| HEIC illisible sur certaines plateformes | Photos d'iPhone absentes sur certains ordinateurs | À vérifier à l'étape 0 ; le serveur peut convertir l'aperçu |
| Écran de tri trop chargé | Le tri n'est plus « super facile » | Maquette à essayer sur téléphone avant l'étape 1 |
| Modèle « yeux fermés » vérifié sur très peu de visages | Suggestions fausses | Mesurer sur des photos annotées ; désactivable |
| XMP lus différemment selon les logiciels | Tri perdu à l'export | Tests réels et réglage par logiciel |
| Boîtier trop récent pour LibRaw | Pas d'aperçu | Fichier conservé, mise à jour de LibRaw |
| Limite de taille d'un proxy ou d'un tunnel | Gros RAW refusés | Limites courantes à vérifier et à documenter |
| Nom tiré de Harry Potter | Litige de marque, changement de nom forcé | Aucune image ni citation des films, vérifier marques et stores avant la publication |
| Suggestions d'IA peu fiables | Perte de confiance | Mesure des erreurs, désactivation simple |

## Questions ouvertes

1. **Fichiers de test :** le Canon du porteur du projet enregistre-t-il du CR2 ou du CR3 ?

## À vérifier

- Une recherche rapide n'a trouvé aucun outil de tri RAW open source et auto-hébergé. Une recherche plus poussée reste à faire avant de l'affirmer publiquement. Des éditeurs RAW open source existent, comme RapidRAW et RAWmakase : vérifier s'ils proposent le tri.
