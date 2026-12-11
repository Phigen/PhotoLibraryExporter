PhotoLibraryExporter


<img width="1814" height="1286" alt="PhotoLibraryExporter" src="https://github.com/user-attachments/assets/acdc3030-c2c9-41ee-987b-1adc8b2139af" />



Une application native macOS écrite en Swift et SwiftUI permettant d'extraire et d'organiser l'intégralité de votre photothèque Apple Photos vers des dossiers indépendants sur votre disque dur ou un disque externe, tout en conservant vos retouches et vos métadonnées (EXIF, date de prise de vue, géolocalisation).

À propos de ce projet

Je ne suis pas programmeur. J'ai conçu cette application pour répondre à un besoin personnel précis : sauvegarder et classer proprement ma photothèque Apple Photos hors de l'application, sans perdre mes retouches ni la qualité d'origine.
L'intégralité du code Swift et SwiftUI a été générée, ajustée et mise au point pas à pas grâce à l'assistance de l'intelligence artificielle de Google (Gemini), à partir de mes besoins et de mes tests réels. Je partage cet outil gratuitement en espérant qu'il puisse être tout aussi utile à d'autres utilisateurs Mac.

Fonctionnalités principales

• Classement automatique par dossiers : Reproduit la structure de vos albums Apple Photos et classe les photos hors albums dans un dossier Hors_Albums/Année.
• Choix du format d'exportation :
	• Format d'origine : Exporte le fichier natif exact (RAW, ProRAW, HEIC, JPEG, PNG) sans aucune reconversion.
	• JPEG : Exportation universelle avec curseur de qualité réglable (50 % à 100 %).
	• HEIC : Format moderne et léger avec qualité réglable (50 % à 100 %).
	• TIFF : Format sans perte idéal pour la retouche externe (LightCraft, Photoshop, Affinity), avec option de compression sans perte LZW intégrée.
	• PNG : Format sans perte.
• Préservation des retouches et des métadonnées : Exporte la version retouchée de vos photos et vidéos (.mp4 haute qualité) en conservant toutes les données EXIF et GPS.
• Filtrage intelligent : Option permettant de n'exporter que les photos et vidéos ayant reçu des retouches dans Apple Photos.
• Sécurité disque et reprise : Vérifie l'espace libre disponible avant et pendant l'exportation (arrêt automatique sous 500 Mo) et ignore les fichiers déjà exportés.
• Journal d'erreurs : Génère un fichier erreurs_export.txt à la racine du dossier de destination si un élément n'a pas pu être récupéré (ex. fichier iCloud indisponible).

Installation


Option 1 : Télécharger l'application prête à l'emploi

1. Rendez-vous dans la section Releases à droite de cette page.
2. Téléchargez la dernière archive .zip et décompressez-la.
3. Glissez PhotoLibraryExporter.app dans votre dossier Applications.
Note importante concernant la sécurité macOS (Gatekeeper) : Cette application étant distribuée gratuitement sans signature payante Apple Developer, macOS affichera une alerte de sécurité lors de la première ouverture.
Pour l'autoriser :
1. Faites un clic droit sur l'application et choisissez Ouvrir (ou double-cliquez dessus une première fois).
2. Ouvrez Réglages Système > Confidentialité et sécurité.
3. Faites défiler tout en bas jusqu'à la section Sécurité et cliquez sur Ouvrir quand même.

Option 2 : Compiler depuis le code source (Xcode)

1. Clonez ou téléchargez ce dépôt sur votre Mac.
2. Ouvrez PhotoLibraryExporter.xcodeproj dans Xcode (macOS 13.0 ou ultérieur recommandé).
3. Appuyez sur Cmd + R pour compiler et lancer l'application directement sur votre Mac.

Autorisations requises

Lors du premier lancement, macOS vous demandera l'autorisation d'accéder à votre photothèque. Sélectionnez "Autoriser l'accès à toutes les photos" afin que l'application puisse lire vos albums et exporter vos fichiers.

Licence

Ce projet est distribué sous licence MIT. Vous êtes libre de l'utiliser, de le modifier et de le partager.
