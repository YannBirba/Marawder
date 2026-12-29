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

### Pourquoi pas Blood

[Blood](https://github.com/anomalyco/blood) est un langage publié en décembre 2026. Il se dit « early pre-alpha », sans compatibilité garantie avant la version 1.0, avec un chiffrement TLS non audité à ne pas utiliser en production. [Blood Native](https://github.com/erkamyaman/blood-native) ne vise qu'iOS et Android, et [Laravel Blood](https://laravelblood.com/) n'est pas encore installable. Aucun décodeur RAW n'a été trouvé.

**À réexaminer** à la sortie de Blood 1.0.

## Proposées, à valider

Ces choix sont inscrits dans le plan, mais viennent de la rédaction et non d'une demande explicite.

| Sujet | Proposition |
|---|---|
| Base de données | PostgreSQL seul, sans Redis |
| Envoi | Une requête par fichier, sans découpage |
| Décision | Une par photo, commune à la bibliothèque |
| Conflit entre appareils | La décision la plus récente l'emporte |
| Bibliothèque externe | Lecture seule par défaut |
| Conteneur Vision | En Python, optionnel |

## Risques

| Risque | Effet | Réponse |
|---|---|---|
| V1 très large | Sortie tardive | Étapes utilisables une par une |
| Envoi en arrière-plan limité par iOS | Envois lents ou interrompus | Prototype à l'étape 0, mode « app ouverte » en repli |
| Carte plus grosse que l'espace libre du téléphone | Copie préalable impossible | Mode direct, carte branchée |
| LibRaw à compiler pour 5 plateformes | Pas de contrôle avant envoi | Repli : aperçus extraits par le serveur seulement |
| Aucun bon modèle « yeux fermés » libre | Fonction absente | Entraîner un petit modèle ou reporter |
| XMP lus différemment selon les logiciels | Tri perdu à l'export | Tests réels et réglage par logiciel |
| Boîtier trop récent pour LibRaw | Pas d'aperçu | Fichier conservé, mise à jour de LibRaw |
| Limite de taille d'un proxy ou d'un tunnel | Gros RAW refusés | Limites courantes à vérifier et à documenter |
| Suggestions d'IA peu fiables | Perte de confiance | Mesure des erreurs, désactivation simple |

## Questions ouvertes

1. **Retouche dans l'app :** incluse dans la V1 ? Jusqu'où ?
2. **Licence :** AGPL, MIT ou autre ? À vérifier avec LibRaw et l'App Store.
3. **Version navigateur :** nécessaire en plus des apps ?
4. **Matériel minimum :** Raspberry Pi, NAS d'entrée de gamme ou mini-PC ?
5. **Rejets avant envoi :** peut-on trier sur le téléphone et ne pas envoyer les rejets ?
6. **Nom :** un éditeur RAW pour Mac s'appelle déjà [RevelRaw](https://alternativeto.net/software/revelraw/about/). Garde-t-on Revelio ?
7. **Langues :** documentation et interface en français, en anglais ou les deux ?

## À vérifier

- Une recherche rapide n'a trouvé aucun outil de tri RAW open source et auto-hébergé. Une recherche plus poussée reste à faire avant de l'affirmer publiquement.
