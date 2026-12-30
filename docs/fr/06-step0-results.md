# Résultats de l'étape 0

Ce que les [prototypes de l'étape 0](04-roadmap.md#étape-0--lever-les-risques) ont montré jusqu'ici. Seul le modèle « yeux fermés » est trouvé ; les autres points ne sont pas encore terminés.

## Lire les aperçus RAW avec LibRaw

Code : [`app/packages/raw_preview`](../../app/packages/raw_preview), LibRaw 0.22.3.

| Plateforme | Compile | Tests | Essayé sur de vrais fichiers |
|---|---|---|---|
| Linux | oui | oui | oui, 4 fichiers |
| Windows | oui (intégration continue) | oui (intégration continue) | non |
| Android (arm64) | oui | non | non |

Sur quatre exemples publics (CR2 de Canon 40D et 5D Mark II, NEF de Nikon D3S et D4), chaque fichier contenait un JPEG d'au moins 1 600 px, lu en moins de 20 ms sur un serveur Linux, fichier déjà en cache disque. Cela ne dit encore rien d'une carte SD sur un téléphone.

**Non testés :** CR3, ARW, DNG de téléphone, NEF haute efficacité.

### Ce que cela change

- **Les aperçus intégrés sont souvent en pleine taille** (5 616 × 3 744 et 2,3 Mo sur le 5D Mark II). L'app doit les réduire à 2 048 px avant l'envoi, et Flutter ne sait pas écrire de JPEG. Il faudra ajouter au paquet une bibliothèque comme libjpeg-turbo.
- **Certains sont plus petits que la taille de tri** : le Nikon D4 intègre 1 632 × 1 080.
- **Certains DNG ne peuvent pas être décodés** tant que LibRaw est compilé sans libjpeg ni zlib (compression avec perte ou deflate). Les aperçus intégrés ne sont pas concernés.

## Mesures serveur

Limitées à 2 cœurs d'un Xeon à 2,3 GHz. **Un NAS est plus lent** : ce ne sont donc pas encore les seuils.

| Tâche | Durée | Mémoire au pic | Seuil du plan |
|---|---|---|---|
| Développer un RAW (6 à 21 Mpx) | 0,3 à 2,1 s | 44 à 215 Mo | 20 s |
| Détecter les visages (YuNet, image à 1 024 px) | 32 à 46 ms, chargement du fichier exclu | non mesurée | 2 s |

Les prototypes ont été retirés depuis : l'app les remplace, et l'historique les conserve.

## Reste à faire

- Essayer l'app sur un téléphone Android : lecture de la carte, vitesse d'extraction, fluidité du défilement, HEIC
- Obtenir des CR3 du porteur du projet, puis des ARW et des DNG de téléphone
- Envoi de 200 fichiers en arrière-plan
- XMP relus par Lightroom, Capture One et darktable
- HEIC sous Windows et Linux
- Mesures sur un NAS ou un autre petit serveur
