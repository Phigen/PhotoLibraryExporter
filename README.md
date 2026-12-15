# PhotoSuite

<img width="2110" height="1466" alt="PS1" src="https://github.com/user-attachments/assets/d6f54003-3bae-4d79-8264-a84bf80308ee" />

<img width="2110" height="1466" alt="PS2" src="https://github.com/user-attachments/assets/3a86e667-c5f3-4ced-9e73-acf6f68a51d9" />


**PhotoSuite** est une application native macOS (Swift / SwiftUI) dédiée à l'organisation chronologique et à la sauvegarde externe de votre photothèque **Apple Photos**.

Née de la fusion de **ChronoPhotos** et **PhotoLibraryExporter**, elle réunit dans une interface unique deux étapes complémentaires : la préparation des métadonnées (dates et titres) et l'exportation structurée de vos albums vers le Finder.

---

## ✨ Fonctionnalités principales

### 1. Onglet « Dates & Titres » *(ex-ChronoPhotos)*
Idéal pour remettre en ordre des photos numérisées (diapositives, négatifs) ou des séries issues d'appareils mal réglés :
* **Décalage chronologique séquentiel :** Applique un incrément personnalisé (secondes, minutes, heures ou jours) à partir d'une date/heure de départ précise (à la seconde près) ou de la date de la première photo sélectionnée.
* **Inversion d'ordre :** Permet d'inverser instantanément l'ordre de la sélection avant le calcul.
* **Renommage standardisé :** Génère automatiquement des titres chronologiques triables au format `AAAA-MM-JJ_HHhMMmSS_01`.
* **Aperçu en direct :** Vérifiez toutes les modifications (date actuelle, nouvelle date, nouveau titre) dans un tableau avant d'appliquer les changements dans Apple Photos.

### 2. Onglet « Exportation » *(ex-PhotoLibraryExporter)*
Sauvegardez vos souvenirs hors d'iCloud et d'Apple Photos dans une arborescence de dossiers claire :
* **Sélection flexible :** Choisissez précisément les albums à exporter (avec filtre de recherche) et incluez si besoin les photos hors albums ou uniquement les éléments retouchés.
* **Formats multiples :** Exportez au format d'origine, ou convertissez à la volée en **JPEG**, **HEIC**, **TIFF** (avec compression sans perte optionnelle) ou **PNG**.
* **Sauvegarde incrémentale & Synchronisation miroir :** Ignorez les fichiers déjà exportés grâce au registre intelligent (`export_names.json`), mettez à jour les fichiers dont la date a été modifiée et supprimez optionnellement les fichiers retirés de vos albums.
* **Sécurité disque :** Estimation du poids total avant lancement et vérification de l'espace libre disponible (2 Go minimum requis).

---

## 🖥️ Prérequis

* **macOS 14.0 (Sonoma)** ou ultérieur.
* **Apple Photos** installé sur le Mac.

---

## 🔒 Autorisations macOS requises

Lors de la première utilisation, macOS vous demandera d'accorder deux autorisations indispensables :
1. **Accès à Apple Photos (`NSPhotoLibraryUsageDescription`) :** Nécessaire pour lire vos albums, médias et métadonnées lors de l'exportation.
2. **Automatisation / AppleEvents (`NSAppleEventsUsageDescription`) :** Nécessaire pour lire la sélection active dans Apple Photos et y appliquer les nouvelles dates et titres depuis l'onglet *Dates & Titres*.

*(Note : Si vous compilez le projet depuis Xcode, l'option **App Sandbox** doit rester désactivée afin d'autoriser la communication AppleScript avec Apple Photos).*

---

## 🚀 Compilation depuis les sources

1. Clonez le dépôt.
2. Ouvrez `PhotoLibraryExporter.xcodeproj` dans **Xcode** (version 15 ou supérieure).
3. Vérifiez que votre équipe de développement (*Signing & Capabilities*) est sélectionnée.
4. Compilez et lancez avec **Cmd + R** (ou archivez via *Product → Archive* pour générer `PhotoSuite.app`).

---

## 📝 Historique des versions

* **v3.0.0 — PhotoSuite :** Fusion de *ChronoPhotos* et *PhotoLibraryExporter* au sein d'une interface unifiée à deux onglets, nouveau sélecteur de date complet à la seconde près, liste d'albums filtrable en direct et conservation de l'état entre les onglets.
* **v2.5.0 — PhotoLibraryExporter :** Gestion avancée des exportations incrémentales, estimation de taille et notifications système.

---

## 📄 Licence

Ce projet est distribué gratuitement sous licence MIT. Vous êtes libre de l'utiliser, le modifier et le partager librement pour la communauté macOS.

---

## 🤝 Crédits

Application conçue et développée avec l'assistance de **Gemini** (Google).
