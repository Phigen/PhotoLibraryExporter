# PhotoLibraryExporter

Sauvegardez et classez vos albums et médias Apple Photos en dossiers indépendants sur macOS.

<img width="1624" height="1368" alt="PLE" src="https://github.com/user-attachments/assets/fc3a3d4b-0420-446a-8bfb-77962afa0d2c" />

## À propos de ce projet

Je ne suis pas programmeur. J'ai conçu cette application pour répondre à un besoin personnel précis : sauvegarder et classer proprement ma photothèque Apple Photos hors de l'application, sans perdre mes retouches ni la qualité d'origine.

L'intégralité du code Swift et SwiftUI a été générée, ajustée et mise au point pas à pas grâce à l'assistance de l'intelligence artificielle de Google (Gemini), à partir de mes besoins et de mes tests réels. Je partage cet outil gratuitement en espérant qu'il puisse être tout aussi utile à d'autres utilisateurs Mac.

## Fonctionnalités principales

* **Classement automatique par dossiers** : Reproduit la structure de vos albums Apple Photos et classe les photos hors albums dans un dossier `Hors_Albums/Année`.
* **Choix du format d'exportation** :
  * **Format d'origine** : Exporte le fichier natif exact (RAW, ProRAW, HEIC, JPEG, PNG) sans aucune reconversion.
  * **JPEG** : Exportation universelle avec curseur de qualité réglable (50 % à 100 %).
  * **HEIC** : Format moderne et léger avec qualité réglable (50 % à 100 %).
  * **TIFF** : Format sans perte idéal pour la retouche externe (LightCraft, Photoshop, Affinity), avec option de compression sans perte LZW intégrée.
  * **PNG** : Format sans perte.
* **Préservation des retouches et des métadonnées** : Exporte la version retouchée de vos photos et vidéos (`.mp4` haute qualité) en conservant toutes les données EXIF et GPS.
* **Filtrage intelligent** : Option permettant de n'exporter que les photos et vidéos ayant reçu des retouches dans Apple Photos.
* **Synchronisation miroir sécurisée** : Option permettant de déplacer automatiquement vers la Corbeille macOS les fichiers du dossier de destination qui ont été retirés d'Apple Photos.
* **Sécurité disque, anti-veille et reprise** : Empêche la mise en veille du Mac pendant le transfert, vérifie l'espace libre avant et pendant l'exportation (arrêt automatique sous 500 Mo), ignore les fichiers déjà exportés et permet la mise en pause/reprise.
* **Notifications macOS et journal d'erreurs** : Affiche une bannière système à la fin de l'exportation avec un bouton pour ouvrir directement le dossier dans le Finder, et génère un fichier `erreurs_export.txt` en cas d'élément inaccessible.

---

## Nouveautés de la version 2.5.0

### ✨ Nouvelles fonctionnalités et améliorations
* **Conservation des lieux ajoutés manuellement dans Apple Photos :** Si vous avez renseigné ou modifié la localisation d'une photo (par exemple un ancien scan) directement dans Apple Photos, les coordonnées GPS (`Latitude`, `Longitude`, `Altitude`) sont désormais automatiquement injectées dans les métadonnées EXIF du fichier exporté (compatible disques externes ExFAT et partages réseau SMB).
* **Copie directe ultra-rapide et sans perte :** Lorsque vous exportez en **JPEG**, **HEIC** ou **PNG** et que la photo d'origine (non retouchée) est déjà dans ce format, l'application copie directement le fichier par flux (`PHAssetResourceManager`) à la vitesse du disque, sans décodage ni recompression.
* **Mise à jour automatique lors d'un changement de date :** Si vous modifiez a posteriori la date d'une photo dans Apple Photos, le registre permanent détecte le changement lors de l'exportation suivante, attribue un nouveau nom chronologique et nettoie l'ancien fichier si la *Synchronisation miroir* est activée.
* **Interface simplifiée et dossiers propres :** Suppression de l'option redondante *« Reprendre après une interruption »* et du fichier caché `.export_progress.json`. L'option **« Ignorer les fichiers déjà exportés »** gère désormais à elle seule la reprise après une mise en pause ou une interruption.

## Nouveautés de la version 2.4.0

### ✨ Nouvelles fonctionnalités
* **Nommage chronologique séquentiel (`_01`, `_02`...) :** Les fichiers suivent désormais le format lisible `AAAA-MM-JJ_HHhMMmSS_01` (en heure locale de prise de vue) pour garantir un tri chronologique naturel dans le Finder, y compris pour les rafales prises dans la même seconde.
* **Registre permanent sécurisé :** Ajout d'un carnet d'indexation stocké dans `~/Library/Application Support/PhotoLibraryExporter/export_names.json` avec cache mémoire par dossier, assurant que chaque photo conserve son numéro à vie lors des synchronisations ultérieures.
* **Estimation dynamique et hybride du poids :** L'interface affiche le nombre total de médias sélectionnés et calcule l'espace disque requis en temps réel selon le format choisi, le curseur de qualité (JPEG/HEIC), la compression LZW (TIFF) ou la taille exacte des fichiers sources (Format d'origine, RAW/DNG et Live Photos inclus).

## Nouveautés de la version 2.3.0

### ✨ Nouvelles fonctionnalités
* **Estimation du poids et compteur de médias avant l'exportation :** L'interface affiche désormais le nombre exact d'albums et de médias sélectionnés ainsi qu'une estimation précise de l'espace disque requis avant de lancer la copie.
* **Calcul hybride haute précision :** En mode *Format d'origine*, l'application lit la taille exacte des fichiers sources et des Live Photos (y compris DNG/RAW). Pour les formats convertis (JPEG, HEIC, TIFF, PNG), une estimation instantanée calibrée évalue le poids final selon la résolution et la compression choisie.
* **Gestion fine des versions retouchées en Format d'origine :** Ajout d'une option *« Inclure également la version retouchée »* permettant de choisir entre la sauvegarde complète (`_originale` + `_modifiee`) ou l'exportation uniquement du fichier brut non retouché.

### 🚀 Améliorations et corrections
* **Nommage chronologique clair :** Les fichiers exportés suivent désormais le format `AAAA-MM-JJ_HHhMMmSS_hash` pour un tri chronologique naturel dans le Finder tout en évitant tout conflit de doublons.
* **Synchronisation miroir ciblée et fluide :** Le nettoyage des fichiers obsolètes s'exécute désormais en arrière-plan (sans bloquer l'interface) et se limite strictement aux dossiers des albums sélectionnés.
* **Compatibilité vidéo étendue :** Bascule automatique vers la copie du fichier brut d'origine lorsqu'une vidéo ancienne (comme certains fichiers `.AVI`) ne peut pas être réencodée par macOS.
* **Détection intelligente des doublons :** Si l'option d'inclusion des versions retouchées est activée lors d'une seconde passe, l'application complète automatiquement les fichiers manquants sans réexporter toute la photothèque.

---

## Prérequis

* **Système** : macOS 13.0 (Ventura) ou supérieur.
* **Autorisations** : L'application demandera l'accès à votre photothèque **Apple Photos** lors de la première utilisation.

## Installation

### Option 1 : Télécharger l'application prête à l'emploi (Recommandé)
1. Rendez-vous dans la section **[Releases](../../releases)** à droite de cette page.
2. Téléchargez la dernière version du fichier `.zip`.
3. Glissez l'application dans votre dossier **Applications**.
4. Premier lancement : Comme l'application n'est pas signée via un compte développeur Apple payant, macOS peut afficher une alerte de sécurité lors de la première ouverture :
   -  Faites un **clic droit** sur `PhotoLibraryExporter.app` et choisissez **Ouvrir**, puis cliquez à nouveau sur **Ouvrir** dans la fenêtre de confirmation.
   -  Sur *macOS Sequoia 15 et versions ultérieures* : Si l'option **Ouvrir** n'apparaît pas dans la fenêtre d'alerte, cliquez sur **OK**, ouvrez **Réglages Système > Confidentialité et sécurité**, descendez jusqu'à la section *Sécurité* et cliquez sur **Ouvrir quand même**.


### Option 2 : Compiler le projet depuis Xcode
1. Clonez ou téléchargez ce dépôt sur votre Mac.
2. Ouvrez le fichier `.xcodeproj` avec **Xcode**.
3. Sélectionnez votre Mac comme destination en haut de la fenêtre et appuyez sur `Cmd + R` pour compiler et lancer l'application.

## Utilisation rapide

1. Lancez l'application et accordez l'accès à votre photothèque Apple Photos.
2. Sélectionnez vos **albums** (et cochez éventuellement les photos hors albums).
3. Choisissez le **format d'exportation** et vos options de sauvegarde.
4. Sélectionnez votre **dossier de destination** (disque externe ou dossier local).
5. Cliquez sur **Lancer l'exportation** et attendez la notification de fin.

---

## Licence

Ce projet est distribué gratuitement sous licence MIT. Vous êtes libre de l'utiliser, le modifier et le partager.
