# Vision

## Le problème

Une séance photo produit des centaines, parfois des milliers de RAW de 25 à 60 Mo. Les trier demande aujourd'hui un ordinateur, un logiciel lourd et du temps. Sur téléphone, c'est quasiment impossible.

## La promesse

Brancher sa carte, trier tout de suite au pouce, finir au clavier sur grand écran. L'envoi se fait pendant ce temps. Le tri est le même partout.

## Pour qui

Des photographes amateurs ou professionnels qui hébergent leurs outils eux-mêmes (NAS, mini-PC, serveur loué). Le projet est open source et chacun installe son serveur.

## Principes

1. **Une photo, un geste.** Garder ou rejeter fait passer aussitôt à la suivante.
2. **Tout s'annule.** Rejeter ne supprime jamais un fichier. La suppression est une étape séparée, avec corbeille.
3. **L'IA suggère, l'humain décide.** Chaque suggestion donne sa raison : « visage flou », « yeux fermés ».
4. **Les photos restent à l'utilisateur.** Dossiers lisibles et fichiers XMP standards : tout reste utilisable sans Marawder.
5. **On trie des aperçus, pas des RAW.** L'app n'attend jamais le chargement d'un fichier de 60 Mo.

## Contenu de la V1

| Domaine | Inclus |
|---|---|
| Plateformes | Android, Windows, Linux |
| Formats RAW | Tous ceux que LibRaw sait lire ; Canon, Nikon, Sony et DNG de téléphone testés à chaque version |
| Photos sans RAW | JPEG et HEIC se trient de la même façon |
| Sources | Carte SD ou boîtier en USB-C, RAW du téléphone, dossier d'un ordinateur |
| Tri | Avant, pendant ou après l'envoi. Swipe, clavier, étoiles, couleurs, annulation, rafales regroupées, comparaison de 2 à 4 photos |
| Retouche | Exposition, balance des blancs, recadrage, puis export JPEG |
| IA | Contrôle rapide dans l'app, analyse plus fine sur le serveur (optionnelle) |
| Stockage | Dossiers rangés par Marawder, dossiers existants, ou les deux |
| Sorties | XMP pour Lightroom et autres, nettoyage, galerie partagée, envoi vers Immich |
| Serveur | Du petit serveur au mini-PC, chaque fonction lourde étant activée selon les performances |
| Web | Compte, administration du serveur et galeries partagées ; le tri reste dans les apps |
| Notifications | Carte sûre à formater, envoi bloqué, IA terminée, export prêt |
| Sauvegardes | Copie automatique de la base chaque nuit ; photos avec l'outil de l'utilisateur |

## Hors V1

- **iOS et macOS.** Ils suivent dès que des testeurs ou du matériel sont disponibles. Le code reste compatible.
- Transfert par le Wi-Fi du boîtier : chaque marque a son protocole.
- Remplacer Lightroom ou Immich. La retouche se limite à trois réglages, pour partager vite.
- Tri dans le navigateur.
- Vidéo.

## Import : des séances proposées par l'app

Quand une carte est branchée, l'app découpe les photos en séances à chaque longue pause entre deux prises. L'utilisateur peut les renommer, les fusionner ou les couper avant d'importer. La durée de pause qui ouvre une nouvelle séance est réglable, 3 heures par défaut.

## L'écran de tri

| Action | Tactile | Clavier |
|---|---|---|
| Garder | Glisser à droite | `P` |
| Rejeter | Glisser à gauche | `X` |
| Passer sans décider | Glisser vers le haut | `→` |
| Revenir | Glisser vers le bas | `←` |
| Étoiles | Toujours là, entre les deux verdicts : toucher, ou glisser dessus | `0` à `5` |
| Couleur | Toujours là, sous les étoiles | `6` à `9` |
| Zoom 100 % | Double appui | `Z` |
| Comparer | Bouton dans une rafale | `C` |
| Annuler | Bouton toujours visible | `Ctrl` ou `Cmd` + `Z` |

`P`, `X` et les chiffres reprennent les habitudes de Lightroom.

Tous les jugements sont disponibles en permanence, sans mode à changer :

- **Garder et rejeter font avancer.** Étoiles et couleurs ne font pas avancer, pour pouvoir les combiner avant le geste final.
- **Mettre une étoile à une photo non triée la garde.** L'annulation revient sur les deux.
- **Tout est sous le pouce :** rejeter, étoiles, couleurs, garder, sur une bande qui ne bouge pas et ne se cache jamais. Toucher le texte au-dessus montre le nom et l'heure de la photo.

Dans une rafale, choisir la meilleure photo propose de rejeter toutes les autres en une fois.

## Style visuel

Un univers magique : parchemin, encre et animations inspirées d'une vieille carte qui se dessine toute seule.

- **L'accueil est une carte.** Les séances sont des lieux reliés par un sentier ; les empreintes montrent où en est le tri, et un sceau de cire ferme les séances terminées.
- **Chaque séance a sa palette.** Deux encres et un paysage (mer, étoiles, montagnes, dunes, forêt) sont choisis d'après les couleurs de sa photo de couverture. Chacune est un souvenir : une pile de tirages dans des coins en papier, un instantané daté, une carte postale avec son timbre et son enveloppe, ou un tirage attaché à ses négatifs. La carte s'arrête toujours sur un lieu, qui étale alors sa pile.
- **Les miniatures sont de vrais tirages.** Bord de papier déchiré, coins relevés, lumière qui suit le doigt. Le relief dit la décision : les photos gardées se soulèvent, les rejetées s'enfoncent et brunissent, un ruban relie une rafale.
- **Juger est un geste physique.** Une goutte de cire grossit pendant qu'on tire la photo et reçoit le sceau quand elle est allée assez loin ; rejeter raye la photo à l'encre et la fait brunir. Une photo lancée trop court revient comme un ressort.
- **La main le sent aussi.** Chaque geste a sa vibration : la photo résiste, la cire cède, la plume raye deux fois, une petite tape par étoile, un cran à chaque lieu d'une liste. Un réglage les coupe.
- **Une même lumière pour tout.** Cire, tirages, négatifs et boutons reçoivent la même bougie, et ses reflets bougent quand on incline le téléphone. Chaque tirage a ses propres rayures et son coin déchiré, corné ou plié. La photo en cours de tri n'a rien de tout cela.
- **De petits bruits de papier, de cire et de plume,** créés pour l'app. Ils suivent le mode silencieux du téléphone, et un réglage les coupe.
- **Tout est fait des mêmes matières.** Les boutons sont des bouts de papier, les menus se déroulent comme des parchemins, les interrupteurs sont en cire, les curseurs sont des règles. Les titres sont écrits à la main : deux lettres ne se tiennent jamais tout à fait pareil.
- **Une action principale par écran,** toujours celle au sceau de cire. Le reste attend derrière « détails » ou un menu.

- **Les photos d'abord.** Sur l'écran de tri, le tour de la photo est d'une encre sombre et unie, car un fond coloré fausse le jugement de l'exposition et des teintes. Le parchemin habille les barres, l'accueil, l'import et le bilan.
- **Les animations ne ralentissent jamais le tri.** La photo suivante est là tout de suite et peut être jugée pendant que la précédente s'envole. Elles respectent le réglage « réduire les animations » de l'appareil.
- **Un univers original.** À part le clin d'œil du nom, rien ne vient des films ou des livres Harry Potter : ni image, ni personnage, ni police, ni citation.
- Le texte sur parchemin garde un contraste lisible (WCAG AA). Un réglage de contraste élevé, actif de lui-même quand l'appareil le demande, va plus loin : fond uni, texte plus grand et plus foncé, lettres droites, aucun ornement.

## L'écran de bilan

À la fin d'une séance, l'app affiche le nombre de photos gardées, rejetées et non triées, puis propose les suites possibles : XMP, nettoyage, retouche, partage, Immich. Rien ne part sans confirmation.

On peut aussi l'ouvrir avant la fin, par exemple pour partager les photos déjà gardées.

## Rapidité

**Objectif à mesurer :** la photo suivante s'affiche en moins de 100 ms quand son aperçu est déjà sur l'appareil.
