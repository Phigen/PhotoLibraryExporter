# PhotoSuite

<img width="958" height="968" alt="Capture d’écran 2026-12-16 à 18 02 41" src="https://github.com/user-attachments/assets/35e64d3a-26b6-4708-acba-5f184834aa66" />

**PhotoSuite** est une application native macOS (Swift / SwiftUI) dédiée au cycle complet de gestion de votre photothèque **Apple Photos** : importation, organisation chronologique, sauvegarde externe et audit de santé.

Née de la fusion de **ChronoPhotos** et **PhotoLibraryExporter**, elle réunit dans une interface unique quatre outils complémentaires et totalement indépendants.

---

## ✨ Fonctionnalités principales

### 1. Onglet « Importation »

<img width="2220" height="1480" alt="Capture d’écran 2026-12-16 à 14 26 39" src="https://github.com/user-attachments/assets/a10db053-6f09-4bb6-a394-e5b003488188" />


Ajoutez facilement vos nouveaux médias (scans, exports d'appareils photo) dans Apple Photos :
* **Glisser-déposer intelligent :** Déposez des fichiers individuels ou des dossiers complets (parcours automatique des sous-dossiers pour les formats JPEG, HEIC, TIFF, PNG, RAW, MOV et MP4).
* **Destination flexible :** Importez au choix dans la **photothèque générale**, dans un **album existant** ou en créant un **nouvel album** à la volée.
* **Conversion à l'import :** Conservez le format d'origine ou convertissez vers **JPEG** (qualité ajustable), **TIFF** ou **PNG** tout en préservant les métadonnées EXIF/GPS d'origine.
* **Nommage chronologique & nettoyage :** Renomme automatiquement les fichiers importés au format `AAAA-MM-JJ_HHhMMmSS_01` selon leur date de prise de vue, avec option de mise à la Corbeille des originaux une fois l'importation confirmée.

### 2. Onglet « Dates & Titres »

<img width="2220" height="1480" alt="Capture d’écran 2026-12-16 à 14 26 51" src="https://github.com/user-attachments/assets/7e44a7ea-09ab-4e6a-b271-a221f3bf753d" />

Idéal pour remettre en ordre des photos numérisées (diapositives, négatifs) ou des séries issues d'appareils mal réglés :
* **Accès rapide :** Raccourci intégré pour ouvrir ou ramener Apple Photos au premier plan.
* **Décalage chronologique séquentiel :** Applique un incrément personnalisé (secondes, minutes, heures ou jours) à partir d'une date/heure de départ précise (à la seconde près) ou de la date de la première photo sélectionnée.
* **Inversion d'ordre :** Permet d'inverser instantanément l'ordre de la sélection avant le calcul.
* **Renommage standardisé :** Génère automatiquement des titres chronologiques triables au format `AAAA-MM-JJ_HHhMMmSS_01`.
* **Aperçu en direct :** Vérifiez toutes les modifications (date actuelle, nouvelle date, nouveau titre) dans un tableau avant d'appliquer les changements dans Apple Photos.

### 3. Onglet « Exportation »

<img width="2220" height="1480" alt="Capture d’écran 2026-12-16 à 14 27 00" src="https://github.com/user-attachments/assets/1829407c-7dac-4f9d-bc84-11eedce812be" />

Sauvegardez vos souvenirs hors d'Apple Photos dans une arborescence de dossiers claire :
* **Sélection flexible :** Choisissez précisément les albums à exporter (avec filtre de recherche) et incluez si besoin les photos hors albums ou uniquement les éléments retouchés.
* **Formats multiples :** Exportez au format d'origine, ou convertissez à la volée en **JPEG**, **HEIC**, **TIFF** (avec compression sans perte optionnelle) ou **PNG**.
* **Sauvegarde incrémentale & Synchronisation miroir :** Ignorez les fichiers déjà exportés grâce au registre intelligent (`export_names.json`), mettez à jour les fichiers dont la date a été modifiée et supprimez optionnellement les fichiers retirés de vos albums.
* **Sécurité disque :** Estimation du poids total avant lancement et vérification de l'espace libre disponible (2 Go minimum requis).

### 4. Onglet « Diagnostic »

<img width="2220" height="1480" alt="Capture d’écran 2026-12-16 à 14 27 11" src="https://github.com/user-attachments/assets/17c285d5-ec15-4c28-9de5-71fa61bccc4c" />

Auditez et nettoyez votre photothèque en toute sécurité :
* **Détection des albums vides :** Repère et supprime en un clic les albums sans contenu.
* **Classement des photos orphelines :** Liste tous les médias qui ne sont rangés dans aucun album, avec **filtre par année**, classement vers un album existant ou créé à la volée, et **renommage chronologique optionnel** du titre.
* **Détection des doublons par empreinte SHA-256 :** Identifie les copies strictement identiques au bit près sans faux positifs sur les fichiers RAW/TIFF. Conserve automatiquement en priorité les versions marquées **Favorites**, **retouchées** ou déjà **rangées dans un album**.
* **Corbeille sécurisée :** Tout média supprimé est déplacé dans l'album *Supprimés récemment* d'Apple Photos (récupérable pendant 30 jours).

---

## 🖥️ Prérequis

* **macOS 14.0 (Sonoma)** ou ultérieur (testé uniquement sur **Tahoe**).
* **Apple Photos** installé sur le Mac.

---

## 🔒 Autorisations macOS requises

Lors de la première utilisation, macOS vous demandera d'accorder deux autorisations indispensables :
1. **Accès à Apple Photos (`NSPhotoLibraryUsageDescription`) :** Nécessaire pour lire vos albums, médias et métadonnées lors de l'exportation.
2. **Automatisation / AppleEvents (`NSAppleEventsUsageDescription`) :** Nécessaire pour lire la sélection active dans Apple Photos et y appliquer les nouvelles dates et titres depuis l'onglet *Dates & Titres*.

*(Note : Si vous compilez le projet depuis Xcode, l'option **App Sandbox** doit rester désactivée afin d'autoriser la communication AppleScript avec Apple Photos).*

---

## 🚀 Installation

### Option 1 : Télécharger l'application prête à l'emploi

1. Rendez-vous dans la section **[Releases](../../releases)** de ce dépôt.
2. Téléchargez la dernière archive **`PhotoSuite.zip`**.
3. Décompressez l'archive et glissez **`PhotoSuite.app`** dans votre dossier **Applications**.
4. *(Note Gatekeeper)* Si l'application n'est pas signée avec un certificat Apple Developer, faites un **clic droit > Ouvrir** sur `PhotoSuite.app` lors du tout premier lancement (ou autorisez-la dans **Réglages Système > Confidentialité et sécurité**).

### Option 2 : Compiler depuis les sources (Xcode)

1. Cloner le dépôt.
2. Ouvrez **`PhotoLibraryExporter.xcodeproj`** dans **Xcode** (version 15 ou supérieure).
3. Vérifiez que votre équipe de développement (*Signing & Capabilities*) est sélectionnée.
4. Compilez et lancez avec **Cmd + R** (ou archivez via *Product → Archive* pour générer `PhotoSuite.app`).

---


## 📝 Historique des versions

* **v3.3.0 — PhotoSuite  :** Accueil & Permissions : Fenêtre modale au premier lancement vérifiant en direct les accès **Photothèque Apple Photos** et **Automatisation (AppleScript)**, réouvrable à tout moment depuis la barre d'outils ou le menu de l'application. Export du rapport d'audit CSV : Export complet des anomalies détectées au format `.csv`. Barre de menus macOS dédiée : Menus **Navigation** et **Actions** avec raccourcis clavier pour basculer entre les onglets. Localisation système : Adaptation automatique des menus système et du formatage des pourcentages à la langue de macOS.
* **v3.2.0 — PhotoSuite :** Ajout du 4e onglet **Diagnostic** (détection des albums vides, classement par année des photos hors albums avec création d'album et renommage chronologique optionnel, détection des doublons par empreinte SHA-256 avec protection des favoris/retouches), bouton d'ouverture rapide d'Apple Photos dans *Dates & Titres* et barre de progression par paquets.
* **v3.1.0 — PhotoSuite :** Ajout du 3e onglet **Importation** (glisser-déposer de fichiers/dossiers, création d'album à la volée, conversion de format à l'import, renommage chronologique et suppression optionnelle des originaux).
* **v3.0.0 — PhotoSuite :** Fusion de *ChronoPhotos* et *PhotoLibraryExporter* au sein d'une interface unifiée, nouveau sélecteur de date complet à la seconde près, liste d'albums filtrable en direct et conservation de l'état entre les onglets.
* **v2.5.0 — PhotoLibraryExporter :** Gestion avancée des exportations incrémentales, estimation de taille et notifications système.

---

## 📄 Licence

Ce projet est distribué gratuitement sous licence MIT. Vous êtes libre de l'utiliser, le modifier et le partager librement pour la communauté macOS.

---

## 🤝 Crédits

Application conçue et développée avec l'assistance de **Gemini** (Google).

![Visiteurs](https://komarev.com/ghpvc/?username=phigen&label=VISITEURS+:)
