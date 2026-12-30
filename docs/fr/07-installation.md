# Installation

Il faut une machine toujours allumée, avec Docker et Docker Compose. L'objectif est de 2 cœurs et 2 Go de mémoire ; Marawder n'a pas encore été mesuré sur une machine aussi petite.

## Installer

```
git clone https://github.com/YannBirba/Marawder.git && cd Marawder
cp .env.example .env
mkdir data && sudo chown 1000:1000 data
```

Dans `.env`, mettre un long mot de passe aléatoire dans `DB_PASSWORD` et l'adresse du serveur sur le réseau dans `MARAWDER_URL`, par exemple `http://192.168.1.10:8080`. Puis :

```
docker compose up -d --build
```

La première construction prend plusieurs minutes. Ouvrir l'adresse dans un navigateur : la première personne à le faire crée le compte administrateur, donc autant le faire tout de suite.

Dans l'app, scanner le QR code de la page « Mon compte », ou saisir l'adresse, l'e-mail et le mot de passe.

| Réglage dans `.env` | Usage |
|---|---|
| `MARAWDER_PHOTOS` | Dossier des photos, des aperçus et des sauvegardes de la base. Doit appartenir à l'utilisateur 1000 |
| `MARAWDER_PORT` | Port, 8080 par défaut |
| `MARAWDER_EXTERNAL_ROOTS` | Dossiers de photos existants qui peuvent devenir des bibliothèques externes |
| `MARAWDER_TRUSTED_PROXIES` | Adresse du reverse proxy |
| `MARAWDER_CHECK_UPDATES` | `false` pour ne jamais demander la dernière version à GitHub |

### Suggestions sur les visages et les yeux fermés

Elles tournent dans un conteneur à part, qui utilise environ 100 Mo de mémoire. Mettre `MARAWDER_VISION_URL=http://vision:8900` dans `.env`, puis :

```
docker compose --profile vision up -d --build
```

### Un dossier de photos existant

Le monter en décommentant la ligne d'exemple de `compose.yaml`, mettre `MARAWDER_EXTERNAL_ROOTS=/photos`, redémarrer, puis ajouter une bibliothèque externe dans l'administration. Marawder la lit sans rien modifier, sauf si on l'autorise à écrire des XMP ou à supprimer des photos. Dans ce cas, retirer `:ro` de la ligne.

### Lightroom, darktable et Immich

Dans l'administration, chaque bibliothèque a ses réglages :

- **Noms des fichiers XMP :** choisir le style darktable si on utilise darktable. Avec l'autre, il ne voit pas les photos rejetées.
- **Immich :** donner l'adresse de son serveur et une clé d'API, dont la seule autorisation peut être `asset.upload`.

## Depuis l'extérieur

L'app refuse le simple `http://` hors d'un réseau local ou privé comme Tailscale. Pour joindre le serveur depuis Internet, le placer derrière un reverse proxy qui fournit HTTPS, mettre l'adresse en `https://` dans `MARAWDER_URL` et l'adresse du proxy dans `MARAWDER_TRUSTED_PROXIES`.

Chaque RAW part dans une seule requête : il faut autoriser les grosses. Avec nginx, par exemple :

```
client_max_body_size 0;
proxy_request_buffering off;
proxy_read_timeout 10m;
```

Certains services imposent une limite. L'offre gratuite de Cloudflare refuse les requêtes de plus de 100 Mo.

## Mettre à jour

```
git pull
docker compose up -d --build
```

Ajouter `--profile vision` si on l'utilise. La base est mise à jour au démarrage.

## Sauvegarder

Chaque nuit, la base est copiée dans `data/backups`, et les 14 dernières copies sont gardées. **Les photos, elles, ne sont copiées nulle part : c'est à vous de le faire.** Sauvegarder tout le dossier `data` avec son outil habituel, sur un autre disque ou à un autre endroit. Par exemple :

```
sudo rsync -a --delete --exclude previews data/ /mnt/backup/marawder/
```

Les aperçus peuvent être laissés de côté : ce n'est qu'un cache. Garder `app.key`, qui protège la clé Immich enregistrée dans la base.

## Restaurer

Sur une nouvelle machine, installer comme ci-dessus mais mettre d'abord en place le dossier `data` sauvegardé, toujours au nom de l'utilisateur 1000. Puis, depuis le dossier de `compose.yaml`, avec le fichier le plus récent de `data/backups` :

```
docker compose stop server
docker compose exec -T database dropdb -U marawder marawder
docker compose exec -T database createdb -U marawder marawder
sudo cat data/backups/FICHIER.dump | docker compose exec -T database pg_restore -U marawder -d marawder --no-owner
docker compose start server
```

Les tests automatiques suivent cette procédure à chaque changement du serveur.

## Mot de passe perdu

Marawder n'envoie pas d'e-mail. La personne qui gère le serveur peut donner un nouveau mot de passe à un compte :

```
docker compose exec server php artisan marawder:reset-password quelqu.un@example.com
```

Tous les appareils de ce compte sont déconnectés.

## En cas de problème

- L'administration affiche l'espace libre, les tâches en attente, la dernière sauvegarde et les échecs, avec un bouton « Réessayer ».
- `/health` répond `200` si tout va bien et `503` sinon, pour un outil de surveillance.
- `docker compose logs server` affiche les journaux.
