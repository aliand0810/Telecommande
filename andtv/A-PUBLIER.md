# AND TV 15.9 : à compiler, signer et publier

Base : 15.8 (commit 3a339b7). Seul `assets/index.html` change. Le code Java et les ressources sont inchangés.

## Contenu
1. Sport : images des sportifs. Elles sont demandées pendant l'utilisation à ESPN, TheSportsDB puis Wikipédia FR/EN, sinon silhouette. Le code ne contient aucune photo ni aucun lien direct vers une photo, mais l'appli affiche bien de vrais portraits renvoyés par ces services. Repères : `AP`, `AP_OFF`, `athPh2`.
2. Directs, vue liste : l'aperçu vidéo ne recouvre plus le titre et l'horaire ; la colonne de droite est sélectionnable à la télécommande. Repère : « 15.9 Directs, vue liste ».

## Étapes
1. `git pull` du dépôt Telecommande.
2. Vérifier que `onda/assets/index.html` est identique à la 15.8 publiée. S'il a changé depuis, fusionner au lieu d'écraser.
3. Copier `andtv/index-apk.html` vers `onda/assets/index.html` (sha256 b285bdf66b95fa49d4b32c196aac8cc493ab7e14c41738a8fb39eccbd024381f).
4. `versionCode` 157, `versionName` 15.9.
5. Compiler et signer avec la clé habituelle. Empreinte SHA-256 attendue du certificat : E5:19:BB:4F:1F:19:E1:D4:B8:DF:D4:75:E4:23:8F:87:80:58:6F:86:A9:8A:D0:78:90:F3:A1:DA:58:57:1C:9B
6. Supprimer du dépôt `andtv/index-apk.html`, `andtv/ANDTV-15.9-non-signe.apk` et ce fichier.
7. Publier avec `publier_andtv.sh`.

## Testé / non testé
Testé dans Chromium avec le catalogue de démonstration. Non testé sur la télé, ni avec une vraie vidéo dans l'aperçu.
