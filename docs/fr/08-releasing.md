# Publier une version

1. Changer la version dans `app/pubspec.yaml` (`0.1.0+1` : le nombre après le `+` doit augmenter à chaque fois) et dans `server/config/marawder.php`, puis fusionner.
2. Pousser une étiquette : `git tag v0.1.0 && git push origin v0.1.0`.
3. GitHub construit les images du serveur pour amd64 et arm64, les apps Android, Windows et Linux, puis prépare un **brouillon** de version. Le relire, puis le publier.

## Une seule fois, avant la première version

**La clé de signature Android.** Android n'accepte une mise à jour que si elle est signée avec la même clé. La perdre oblige tout le monde à désinstaller l'app : en garder deux copies, hors du dépôt.

```
keytool -genkeypair -keystore marawder.jks -alias marawder -keyalg RSA -keysize 4096 -validity 10000
base64 -w0 marawder.jks
```

Dans les réglages du dépôt, rubrique « Secrets and variables » puis « Actions », ajouter `ANDROID_KEYSTORE_BASE64` avec le texte de la dernière commande, et `ANDROID_KEYSTORE_PASSWORD`. Sans eux, la publication s'arrête.

**Les images.** Après la première étiquette, rendre publics les deux paquets `marawder-server` et `marawder-vision` sur GitHub.
