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

## Licence

Ce projet est distribué gratuitement sous licence MIT. Vous êtes libre de l'utiliser, le modifier et le partager.
