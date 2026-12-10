# Beam Scan – Aide

Beam Scan numérise les cartes d’identité, passeports, anciennes photos et documents de plusieurs pages avec un scanner AirScan (eSCL) sur le réseau. L’app détecte et redresse automatiquement les cartes, puis les enregistre ou les imprime à taille réelle dans un PDF A4. Tout se fait sur votre Mac ; aucune donnée n’est envoyée à l’extérieur.

## Premiers pas

- Votre Mac et votre scanner doivent être sur le même réseau. La plupart des modèles réseau de Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh et Lexmark prennent en charge AirScan.
- Au premier lancement, macOS demande l’accès au **Réseau local**. Choisissez **Autoriser**. Vous pouvez activer cet accès plus tard dans Réglages Système › Confidentialité et sécurité › Réseau local.
- Le scanner est détecté automatiquement ; son nom et son état s’affichent en haut à gauche. Sinon, utilisez **Par adresse IP…** dans Réglages › Scanner › Appareil. Sans port indiqué, les ports habituels (80, 443, 8080) sont essayés. Pour une connexion chiffrée, ajoutez `https://` au début de l’adresse.

### Sur iPhone

- Autorisez l’accès au **Réseau local** lorsque cela vous est demandé. Vous pouvez l’activer plus tard dans Réglages › Confidentialité et sécurité › Réseau local.
- **Réglages** et **Aide de Beam Scan** se trouvent dans le menu **Plus** en haut à droite, avec **Partager…**. La langue de l’app se choisit dans l’app Réglages, sur la page de Beam Scan.
- Changez de type avec les onglets en haut ou en balayant le milieu de l’écran. Les raccourcis clavier de cette aide concernent le Mac.
- La reconnaissance et la création des PDF ont lieu sur l’iPhone. Si vous quittez l’app pendant une numérisation, celle-ci est annulée ; relancez-la à votre retour.

### Scanner de démonstration

Pas de scanner sous la main ? Choisissez **Scanner de démonstration** comme appareil dans le panneau du scanner. Il renvoie des cartes d’exemple intégrées à l’app, ce qui permet d’essayer chaque étape sans matériel. Si aucun scanner n’est trouvé après une dizaine de secondes, **Essayer le scanner de démonstration** apparaît dans le panneau du scanner et sur l’écran vide.

## Modes de numérisation

Choisissez un mode dans la barre du haut ou le menu **Numérisation**.

### Simple (⌘1)

Numérise les cartes une par une, avec un guidage pas à pas.

1. Placez la carte sur la vitre, à 3–5 mm des bords.
2. Cliquez sur **Numériser la suivante** (⌘T). Un aperçu rapide repère d’abord la carte, puis seule sa zone est numérisée à la résolution choisie.
3. Si la carte a un verso, retournez-la et appuyez à nouveau sur ⌘T.
4. Ajoutez la carte suivante avec **Nouvelle carte** (⌘N).

Si plusieurs cartes sont détectées sur la vitre, l’app propose le mode **Multiple**.

### Multiple (⌘2)

Numérise plusieurs cartes en un seul passage.

1. Placez les cartes sur la vitre en laissant au moins 1 cm entre elles, puis cliquez sur **Numériser les rectos**.
2. Retournez les cartes ayant un verso sans changer leur position, puis cliquez sur **Numériser les versos**. Les versos sont associés aux rectos selon leur position sur la vitre.
3. Choisissez le mode d’enregistrement : **Un seul PDF** (toutes les cartes sur des pages A4) ou **Pages séparées** (un fichier par carte). Vous pouvez changer ce choix plus tard avec **Comment enregistrer ?**.

### Photos (⌘3)

Pour archiver d’anciennes photos à la résolution maximale (1200 dpi sur ce scanner).

1. Placez une ou plusieurs photos sur la vitre en laissant de l’espace entre elles.
2. Cliquez sur **Numériser les photos**. Chaque photo est détectée dans l’aperçu, puis numérisée séparément en couleur, en mode photo.
3. Les photos sont automatiquement redressées et recadrées. Si nécessaire, vous pouvez les faire pivoter de 90° ou les retirer de la liste.
4. Choisissez un dossier avec **Enregistrer les photos…**. Chaque photo est enregistrée à pleine résolution en JPEG (qualité 95 %) ou TIFF, sous le nom `Photo_date_n`. Les fichiers existants du dossier ne sont pas écrasés.

Si aucune photo n’est détectée, toute la vitre est numérisée à 600 dpi. Une numérisation haute résolution peut prendre plusieurs minutes.

### Documents (⌘4)

Numérise des documents A4 de plusieurs pages avec un scanner doté d’un chargeur automatique de documents (ADF).

1. Placez les feuilles dans le chargeur, face à numériser vers le haut, puis cliquez sur **Numériser les documents**.
2. Vous pouvez réorganiser, faire pivoter ou supprimer les pages. **Ajouter des pages** lance un nouveau passage dans le chargeur ; **Numériser une page sur la vitre** ajoute une page depuis la vitre.
3. **Enregistrer le PDF** rassemble toutes les pages à taille réelle dans un seul PDF.

L’app signale un chargeur vide, un bourrage papier ou un capot de chargeur ouvert. Ne passez pas les cartes d’identité dans le chargeur ; numérisez-les sur la vitre.

## Cartes et recadrage

- Les cartes sont automatiquement redressées, même si elles sont légèrement inclinées sur la vitre. Si elles sont à l’envers, elles sont orientées d’après le texte.
- La liste à gauche indique le nom, le type de document et les faces numérisées de chaque carte. Faites un clic droit sur une carte pour changer son type ou la retirer.
- Utilisez ⌘+ / ⌘− pour zoomer, et ⌘0 pour ajuster l’image ou l’afficher à taille réelle.
- Pour recadrer manuellement, maintenez ⌥ et faites glisser sur la carte. La zone de recadrage peut aussi être ajustée au clavier et avec VoiceOver. Return applique le recadrage, Escape l’annule. La zone recadrée manuellement est considérée comme la carte elle-même ; sa taille d’impression est calculée en conséquence.
- **Faire pivoter** permet de faire pivoter chaque face séparément de 90°.
- Pincez ou faites défiler en maintenant ⌘ pour zoomer ; double-cliquez pour agrandir.

## Reconnaissance des documents (Apple Intelligence)

L’app identifie chaque carte sur votre Mac ; rien n’est envoyé à l’extérieur.

- Elle lit les zones de lecture automatique (MRZ) des passeports, cartes d’identité et titres de séjour. Les formats TD1, TD2 et TD3 ainsi que les numéros de document longs sont pris en charge. Les chiffres de contrôle sont vérifiés.
- En l’absence de MRZ (par exemple sur un permis de conduire), le modèle de langage local estime le type de document et le pays si Apple Intelligence est activé.
- Le type de document apparaît à côté de chaque carte, et un nom de fichier tel que **2026-10-09_Carte-d-identite** est proposé lors de l’enregistrement. Vous pouvez le modifier dans la fenêtre d’enregistrement.
- En mode multiple, un avertissement apparaît si le verso est identifié comme un type de document différent du recto.
- Le texte reconnu n’est pas conservé. Seuls le type de document et le pays restent en mémoire tant que l’app est ouverte.

## Apple Intelligence

Dans Réglages › **Intelligence**, la ligne de disponibilité indique si Apple Intelligence est prêt, désactivé dans les Réglages Système, indisponible sur ce Mac ou si son modèle est encore en cours de téléchargement. S’il est désactivé, **Ouvrir les Réglages Système** ouvre les réglages système.

- **Reconnaître les documents :** Identifie les types de documents et vérifie les faces associées avec l’OCR et des règles sur l’appareil. Désactiver cette option arrête aussi le modèle, les suggestions de noms, les modèles automatiques et les avertissements d’expiration.
- **Utiliser Apple Intelligence :** Vérifie d’abord les règles de MRZ et de titres de documents, puis utilise le modèle sur l’appareil uniquement si ces règles ne peuvent pas identifier le type, avec une limite de 4 secondes. Ce commutateur est désactivé lorsque la reconnaissance est désactivée.
- **Suggérer des noms de fichiers :** Suggère des noms à partir du type reconnu avec des règles sur l’appareil.
- **Sélectionner les modèles automatiquement :** Applique un modèle correspondant avec des règles sur l’appareil jusqu’à ce que vous en choisissiez un vous-même.
- **Avertir pour les documents expirés :** Vérifie la date d’expiration de la MRZ avec des règles sur l’appareil et avertit si le document est expiré.

Les cinq options sont activées par défaut. Tout reste sur ce Mac ; le texte reconnu n’est jamais enregistré.

## Réglages de page et d’enregistrement

Le panneau de droite (⌥⌘I) affiche l’aperçu A4 et les réglages de sortie.

- **Disposition:** Automatique (selon la taille), Empilées (deux colonnes) ou Côte à côte (verso à droite). La disposition empilée permet de placer quatre cartes avec recto et verso sur une page A4.
- **Taille:** Taille réelle (numérisée) ou Carte d'identité (85,6 mm). La seconde option imprime toujours la carte à ses dimensions officielles.
- **Cartes en trop:** Continuer sur la page suivante ou Réduire (une seule page).
- **Fichier:** Limite de taille du PDF : 1, 2 ou 5 Mo, ou Illimitée (qualité maximale). Utile pour les e-mails ou les formulaires web.
- **Enregistrer en PDF…** (⌘S) et **Imprimer…** (⌘P) utilisent toujours une échelle de 100 %. La carte imprimée doit mesurer 85,6 mm de long.

## Réglages (⌘,)

- **Général:** Langue de l’app (turc, anglais, allemand, français, espagnol, italien, néerlandais, polonais). Le changement prend effet après un redémarrage.
- **Scanner:**
  - Choix de l’appareil et adresse IP.
  - Résolution et couleur.
  - **Mode de numérisation:** Automatique, Photo ou Texte et graphiques. Le mode photo préserve au mieux le portrait et les couleurs d’origine.
  - **Luminosité** et **Contraste**, si le scanner les prend en charge, ainsi qu’un bouton de réinitialisation.
- **Sortie:** Les réglages de page et de fichier décrits ci-dessus.
- **Modèles:** Types de documents prédéfinis pour le **Pays des documents** choisi (par exemple Carte d’identité, Passeport, Permis de conduire, Titre de séjour, Carte Vitale) et modèles personnels. Le modèle détermine si le document a un verso. Une confirmation est demandée avant de supprimer vos modèles.

## État du scanner

La barre du haut affiche l’état du scanner : Prêt, Occupé, Injoignable ou Problème. Cliquez sur cet état pour voir les détails.

- Niveaux d’encre ou de toner.
- État de veille. Un scanner en veille se réveille au lancement d’une numérisation.
- Situations nécessitant votre attention : encre faible, cartouche manquante, manque de papier ou bourrage, capot du chargeur ouvert, etc.
- Réglages d’alimentation des imprimantes HP. L’app indique si l’imprimante s’éteint après une période d’inactivité. Réglez Auto-Off sur **Never** dans la page de réglages de l’imprimante pour que le scanner reste joignable.
- Le bouton **Ouvrir la page web** ouvre la page de réglages du scanner.

Si le scanner enregistré est en veille ou éteint, il reste dans la liste sous **Scanner enregistré (hors ligne)**. L’app se reconnecte automatiquement lorsqu’il se rallume. S’il redevient prêt après au moins 30 secondes d’indisponibilité, l’app le signale dans la ligne d’état et, si elle est en arrière-plan, par une notification macOS.

## Raccourcis clavier

| Raccourci | Action |
|---|---|
| ⌘T | Lancer la numérisation suivante |
| ⌘. | Annuler la numérisation |
| ⌘N | Nouvelle carte |
| ⌘S | Enregistrer en PDF |
| ⌘P | Imprimer |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Simple / Multiple / Photos / Documents |
| ⌥⌘I | Afficher/masquer le panneau d’aperçu |
| ⌘+ / ⌘− / ⌘0 | Zoom avant / Zoom arrière / Ajuster |
| ⌘, | Réglages |

## Confidentialité et sécurité

- La numérisation, la reconnaissance et la création de PDF se font entièrement sur votre Mac. L’app n’envoie aucune donnée sur Internet.
- Les fichiers temporaires sont conservés dans un dossier propre à l’app et supprimés automatiquement.
- Avant utilisation, l’adresse du scanner enregistré est vérifiée à l’aide de son identité (UUID et modèle). Un autre appareil du réseau ne peut pas prendre sa place.
- Pour les scanners chiffrés (HTTPS), le certificat est enregistré à la première connexion. S’il change par la suite, la connexion est refusée.

## Dépannage

- **"Injoignable":** Le scanner est peut-être éteint ou en veille (appuyez sur son bouton d’alimentation), ou sa connexion Wi-Fi est interrompue. Vérifiez que l’accès au réseau local est autorisé.
- **Aucune carte détectée:** Placez la carte à 3–5 mm des bords et fermez le couvercle. Des bords sombres dans l’aperçu indiquent que le couvercle est ouvert.
- **La carte touche le bord de la vitre:** Décalez-la légèrement vers l’intérieur et relancez la numérisation, sinon son bord risque d’être coupé.
- **Taille incorrecte à l’impression:** Dans la fenêtre d’impression, vérifiez que l’échelle est de 100 % et que l’option « Adapter à la page » est désactivée.
- **Numérisation lente:** Les photos et les numérisations haute résolution peuvent prendre plusieurs minutes. Si la numérisation ne progresse pas, l’app l’arrête après un certain temps ; vous pouvez aussi l’annuler avec ⌘..
- **Aucune notification:** Autorisez les notifications dans Réglages Système › Notifications › Beam Scan.
