# Données

## Entités

```
utilisateur ──< membre >── bibliothèque ──< séance ──< photo ──< fichier
                                              │          ├── décision, retouche
                                              └─< rafale ├──< analyse
                                                         └──< export, partage
```

| Table | Rôle | Champs clés |
|---|---|---|
| `users` | Comptes | email, admin |
| `pairing_codes` | QR codes pour connecter un appareil | utilisateur, empreinte du code, expiration, utilisé le |
| `libraries` | Bibliothèque | type (`managed`, `external`), racine, style XMP, délai de corbeille, droits d'écriture |
| `library_members` | Accès | utilisateur, rôle (`owner`, `sorter`, `viewer`) |
| `shoots` | Séance | nom, date |
| `photos` | Une prise de vue | séance, rafale, date de prise, boîtier, état |
| `photo_files` | Fichiers d'une prise | rôle (`raw`, `jpeg`, `heic`, `xmp`), chemin, taille, SHA-256 |
| `decisions` | Résultat du tri | verdict, étoiles, couleur, auteur, date, révision |
| `edits` | Retouche | exposition, température, teinte, cadre, angle |
| `stacks` | Rafale | séance, photo choisie |
| `analyses` | Résultat de l'IA | source (`app`, `server`), version du modèle, scores, raisons |
| `exports`, `export_items` | Sorties et leur avancement | type, état par photo |
| `shares`, `share_items` | Galeries partagées | empreinte du jeton, expiration |
| `server_features` | Fonctions lourdes | nom, position (`auto`, `on`, `off`), durée mesurée, date du test |

Une photo peut avoir plusieurs fichiers : beaucoup de boîtiers enregistrent un RAW **et** un JPEG. On trie la prise de vue, pas chaque fichier.

Il y a **une décision par photo**, partagée par les membres de la bibliothèque. Un XMP ne contient qu'un jugement : des avis séparés par personne ne pourraient pas être exportés.

## Règles garanties par la base

| Règle | Moyen |
|---|---|
| Un chemin n'apparaît qu'une fois par bibliothèque | `UNIQUE (library_id, path)` |
| Une seule décision par photo | `photo_id` comme clé primaire de `decisions` |
| Une seule retouche par photo | `photo_id` comme clé primaire de `edits` |
| Les étoiles vont de 0 à 5 | `CHECK` |
| Couleur parmi `none`, `red`, `yellow`, `green`, `blue`, `purple` | `CHECK` |
| Un recadrage reste dans l'image | `CHECK` |
| Verdict parmi `undecided`, `keep`, `reject` | `CHECK` |
| Une photo est exportée une fois par export | `UNIQUE (export_id, photo_id)` |
| Une analyse par source et version de modèle | `UNIQUE (photo_id, source, model_version)` |
| Une taille de fichier est positive | `CHECK` |

- Identifiants en UUIDv7. Ceux des photos et fichiers sont créés par l'app, donc un envoi rejoué ne crée pas de doublon.
- Dates en `timestamptz`, en UTC. L'heure du boîtier n'a pas toujours de fuseau : la valeur d'origine est conservée à part.
- Le rejet est un `verdict`, pas une note `-1`. La conversion se fait à l'écriture du XMP.
- L'empreinte n'est pas unique en base : une photothèque existante peut contenir deux copies d'un fichier. Les doublons sont écartés à l'import.

## Cycle de vie d'une photo

| État | Signification | États suivants |
|---|---|---|
| Annoncée | Déclarée par l'app, triable, RAW pas encore reçu | Reçue, non envoyée |
| Non envoyée | L'import est terminé et l'utilisateur a choisi de ne pas envoyer ce RAW | Reçue, si elle est finalement gardée |
| Reçue | RAW vérifié et rangé | Corbeille |
| Corbeille | En attente d'effacement | État d'avant (restauration), effacée |
| Effacée | Fichiers et ligne supprimés | Aucun |

- **Le tri ne dépend pas de l'état.** Une photo se trie dès qu'un aperçu existe, même si son RAW n'est pas arrivé.
- **Un aperçu impossible à lire n'est pas un état.** L'échec est noté à part, le RAW est conservé et l'opération peut être relancée.
- **Rejetée n'est pas en corbeille.** Rejeter est une décision ; mettre à la corbeille est une action confirmée.
- L'effacement supprime les fichiers, puis la ligne en base. Interrompu, il reprend sans dommage.
