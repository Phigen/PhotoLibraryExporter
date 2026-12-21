import SwiftUI
import Photos
import AppKit
import UniformTypeIdentifiers
import ImageIO

// MARK: - Modèles d'importation
enum ImportDestinationMode: String, CaseIterable, Identifiable {
    case libraryOnly = "Photothèque générale"
    case existingAlbum = "Album existant"
    case newAlbum = "Nouvel album"
    
    var id: String { rawValue }
}

enum ImportFormat: String, CaseIterable, Identifiable {
    case original = "Format d'origine"
    case jpeg = "JPEG"
    case tiff = "TIFF"
    case png = "PNG"
    
    var id: String { rawValue }
    
    var fileExtension: String? {
        switch self {
        case .original: return nil
        case .jpeg: return "jpg"
        case .tiff: return "tiff"
        case .png: return "png"
        }
    }
    
    var utType: UTType? {
        switch self {
        case .original: return nil
        case .jpeg: return .jpeg
        case .tiff: return .tiff
        case .png: return .png
        }
    }
}

struct ImportCandidateItem: Identifiable {
    let id = UUID()
    let url: URL
    let originalName: String
    let fileSize: Int64
    let captureDate: Date
    let isVideo: Bool
    var targetFilename: String = ""
}

// MARK: - Vue d'importation
struct ImportContentView: View {
    // Destination
    @State private var destinationMode: ImportDestinationMode = .existingAlbum
    @State private var availableAlbums: [AlbumItem] = []
    @State private var selectedAlbumID: String = ""
    @State private var newAlbumName: String = ""
    
    // Format & Nommage
    @State private var selectedFormat: ImportFormat = .original
    @State private var jpegQuality: Double = 0.95
    @State private var renameChronologically: Bool = true
    @State private var moveOriginalsToTrash: Bool = false
    
    // Liste des fichiers déposés
    @State private var items: [ImportCandidateItem] = []
    @State private var isDropTargeted: Bool = false
    
    // État d'importation
    @State private var isImporting: Bool = false
    @State private var progress: Double = 0
    @State private var statusText: String = "Déposez des photos ou des dossiers à droite pour commencer."
    @State private var isError: Bool = false
    
    private let supportedImageExtensions: Set<String> = ["jpg", "jpeg", "heic", "heif", "png", "tif", "tiff", "webp", "raw", "cr2", "nef", "arw", "dng"]
    private let supportedVideoExtensions: Set<String> = ["mov", "mp4", "m4v"]
    
    private let displayDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "dd/MM/yyyy HH:mm:ss"
        return df
    }()
    
    private let filenameDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd_HH'h'mm'm'ss"
        return df
    }()
    
    private var canStartImport: Bool {
        guard !items.isEmpty && !isImporting else { return false }
        switch destinationMode {
        case .libraryOnly: return true
        case .existingAlbum: return !selectedAlbumID.isEmpty
        case .newAlbum: return !newAlbumName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Contenu principal en 2 colonnes
            HStack(spacing: 0) {
                // COLONNE DE GAUCHE : Réglages d'importation
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Label("Paramètres d'importation", systemImage: "slider.horizontal.3")
                            .font(.headline)
                        
                        // Carte 1 : Destination dans Apple Photos
                        GroupBox {
                            VStack(alignment: .leading, spacing: 10) {
                                // Option 1 : Photothèque générale
                                radioRow(mode: .libraryOnly)
                                
                                // Option 2 : Album existant + menu déroulant sur la même ligne
                                HStack(spacing: 8) {
                                    radioRow(mode: .existingAlbum)
                                    
                                    Spacer()
                                    
                                    if availableAlbums.isEmpty {
                                        Text("Aucun")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Picker("", selection: $selectedAlbumID) {
                                            ForEach(availableAlbums) { album in
                                                Text("\(album.title) (\(album.count))").tag(album.id)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(maxWidth: 145)
                                        .disabled(destinationMode != .existingAlbum)
                                        .onChange(of: selectedAlbumID) { _, _ in
                                            destinationMode = .existingAlbum
                                        }
                                    }
                                }
                                
                                // Option 3 : Nouvel album
                                radioRow(mode: .newAlbum)
                                
                                if destinationMode == .newAlbum {
                                    TextField("Nom du nouvel album...", text: $newAlbumName)
                                        .textFieldStyle(.roundedBorder)
                                        .padding(.leading, 22)
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } label: {
                            Label("Destination", systemImage: "rectangle.stack.badge.plus")
                                .font(.headline)
                        }
                        
                        // Carte 2 : Format & Nommage
                        GroupBox {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("Format :")
                                        .font(.subheadline)
                                    Spacer()
                                    Picker("", selection: $selectedFormat) {
                                        ForEach(ImportFormat.allCases) { format in
                                            Text(format.rawValue).tag(format)
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(width: 155)
                                    .onChange(of: selectedFormat) { _, _ in recalculateTargetNames() }
                                }
                                
                                if selectedFormat == .jpeg {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("Qualité JPEG :")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Text(jpegQuality, format: .percent.precision(.fractionLength(0)))
                                                .font(.caption.monospacedDigit())
                                        }
                                        Slider(value: $jpegQuality, in: 0.6...1.0, step: 0.05)
                                    }
                                }
                                
                                Divider()
                                
                                Toggle(isOn: $renameChronologically) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Nommer chronologiquement")
                                        Text("(AAAA-MM-JJ_HHhMMmSS_01)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .onChange(of: renameChronologically) { _, _ in recalculateTargetNames() }
                                
                                Divider()
                                
                                Toggle(isOn: $moveOriginalsToTrash) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Placer les originaux dans la Corbeille")
                                        Text("Uniquement après import réussi")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } label: {
                            Label("Format & Fichiers", systemImage: "photo.badge.arrow.down")
                                .font(.headline)
                        }
                        
                        Spacer()
                    }
                    .padding(18)
                }
                .frame(width: 340)
                .background(.ultraThinMaterial)
                .disabled(isImporting)
                
                Divider()
                
                // COLONNE DE DROITE : Zone de dépôt & Liste des fichiers
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Fichiers à importer (\(items.count) élément\(items.count > 1 ? "s" : ""))")
                            .font(.headline)
                        
                        Spacer()
                        
                        if !items.isEmpty {
                            Button("Vider la liste") {
                                items.removeAll()
                                statusText = "Liste vidée."
                                isError = false
                            }
                            .controlSize(.small)
                            .disabled(isImporting)
                            
                            Button {
                                selectFilesOrFolders()
                            } label: {
                                Label("Ajouter...", systemImage: "plus")
                            }
                            .controlSize(.small)
                            .disabled(isImporting)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 18)

                    // Zone de dépôt interactive ou tableau de prévisualisation
                    ZStack {
                        if items.isEmpty {
                            VStack(spacing: 14) {
                                Image(systemName: "arrow.down.doc.fill")
                                    .font(.system(size: 42))
                                    .foregroundStyle(isDropTargeted ? Color.accentColor : .secondary)
                                Text("Glissez-déposez vos fichiers ou dossiers ici")
                                    .font(.title3.weight(.medium))
                                Text("Formats acceptés : JPEG, HEIC, TIFF, PNG, RAW, MOV, MP4")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Button("Parcourir le Finder...") {
                                    selectFilesOrFolders()
                                }
                                .buttonStyle(.bordered)
                                .padding(.top, 4)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(
                                        isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                                        style: StrokeStyle(lineWidth: 2, dash: Array(arrayLiteral: 8))
                                    )
                                    .background(isDropTargeted ? Color.accentColor.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                            )
                            .padding(.horizontal, 18)
                            .padding(.bottom, 14)
                        } else {
                            Table(items) {
                                TableColumn("Fichier source") { item in
                                    Text(item.originalName)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                TableColumn("Date détectée") { item in
                                    Text(displayDateFormatter.string(from: item.captureDate))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                .width(140)
                                TableColumn("Nom dans Photos") { item in
                                    Text(item.targetFilename)
                                        .monospacedDigit()
                                        .fontWeight(.medium)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                .width(220)
                                TableColumn("Taille") { item in
                                    Text(ByteCountFormatter.string(fromByteCount: item.fileSize, countStyle: .file))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                .width(75)
                            }
                            .tableStyle(.inset(alternatesRowBackgrounds: true))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.accentColor, lineWidth: isDropTargeted ? 2 : 0)
                            )
                            .padding(.horizontal, 18)
                            .padding(.bottom, 14)
                        }
                    }
                    .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                        handleDrop(providers: providers)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            // BARRE DU BAS : Progression + Bouton d'importation
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(isError ? .red : .secondary)
                        .lineLimit(1)
                    if isImporting || progress > 0 {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .frame(maxWidth: 320)
                    }
                }
                Spacer()
                Button {
                    startImport()
                } label: {
                    Label("Importer dans Photos", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canStartImport)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .task {
            await loadAlbums()
        }
    }
    
    private func radioRow(mode: ImportDestinationMode) -> some View {
        Button {
            destinationMode = mode
        } label: {
            HStack(spacing: 6) {
                Image(systemName: destinationMode == mode ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(destinationMode == mode ? Color.accentColor : .secondary)
                Text(mode.rawValue)
                    .foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Chargement des albums existants
    private func loadAlbums() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { return }
        var fetched: [AlbumItem] = []
        let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        userAlbums.enumerateObjects { collection, _, _ in
            let assets = PHAsset.fetchAssets(in: collection, options: nil)
            fetched.append(AlbumItem(
                id: collection.localIdentifier,
                title: collection.localizedTitle ?? "Sans titre",
                count: assets.count,
                collection: collection
            ))
        }
        fetched.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        await MainActor.run {
            self.availableAlbums = fetched
            if self.selectedAlbumID.isEmpty, let first = fetched.first {
                self.selectedAlbumID = first.id
            }
        }
    }
    // MARK: - Sélection & Glisser-Déposer
    private func selectFilesOrFolders() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "Sélectionnez des fichiers médias ou des dossiers à importer"
        if panel.runModal() == .OK {
            ingestURLs(panel.urls)
        }
    }
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var urls: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        urls.append(url)
                    } else if let url = item as? URL {
                        urls.append(url)
                    }
                }
            }
        }
        group.notify(queue: .main) {
            ingestURLs(urls)
        }
        return true
    }
    private func ingestURLs(_ inputURLs: [URL]) {
        let fm = FileManager.default
        var discoveredFiles: [URL] = []
        for url in inputURLs {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir) {
                if isDir.boolValue {
                    if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                        for case let fileURL as URL in enumerator {
                            if isSupportedMedia(fileURL) {
                                discoveredFiles.append(fileURL)
                            }
                        }
                    }
                } else if isSupportedMedia(url) {
                    discoveredFiles.append(url)
                }
            }
        }
        // Éviter les doublons déjà présents dans la liste
        let existingPaths = Set(items.map { $0.url.path })
        let uniqueNewURLs = discoveredFiles
            .filter { !existingPaths.contains($0.path) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        for fileURL in uniqueNewURLs {
            let ext = fileURL.pathExtension.lowercased()
            let isVideo = supportedVideoExtensions.contains(ext)
            let attrs = try? fm.attributesOfItem(atPath: fileURL.path)
            let fileSize = (attrs?[.size] as? Int64) ?? 0
            let captureDate = extractCaptureDate(from: fileURL, fallbackAttributes: attrs)
            items.append(ImportCandidateItem(
                url: fileURL,
                originalName: fileURL.lastPathComponent,
                fileSize: fileSize,
                captureDate: captureDate,
                isVideo: isVideo
            ))
        }
        recalculateTargetNames()
        statusText = "\(items.count) fichier(s) prêt(s) pour l'importation."
        isError = false
    }
    private func isSupportedMedia(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return supportedImageExtensions.contains(ext) || supportedVideoExtensions.contains(ext)
    }
    private func extractCaptureDate(from url: URL, fallbackAttributes: [FileAttributeKey: Any]?) -> Date {
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
            let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            if let dateStr = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String)
                ?? (exif?[kCGImagePropertyExifDateTimeDigitized] as? String)
                ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String) {
                let exifFormatter = DateFormatter()
                exifFormatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
                if let parsed = exifFormatter.date(from: dateStr) {
                    return parsed
                }
            }
        }
        return (fallbackAttributes?[.creationDate] as? Date) ?? Date()
    }
    // MARK: - Calcul des noms chronologiques (AAAA-MM-JJ_HHhMMmSS_01)
    private func recalculateTargetNames() {
        var usedBaseNames: [String: Int] = [:]

        for index in items.indices {
            let item = items[index]
            let ext: String
            if item.isVideo || selectedFormat == .original {
                ext = item.url.pathExtension.lowercased()
            } else {
                ext = selectedFormat.fileExtension ?? item.url.pathExtension.lowercased()
            }

            if renameChronologically {
                let baseDate = filenameDateFormatter.string(from: item.captureDate)
                let count = (usedBaseNames[baseDate] ?? 0) + 1
                usedBaseNames[baseDate] = count
                let suffix = String(format: "%02d", count)
                items[index].targetFilename = "\(baseDate)_\(suffix).\(ext)"
            } else {
                let baseName = item.url.deletingPathExtension().lastPathComponent
                items[index].targetFilename = "\(baseName).\(ext)"
            }
        }
    }

    // MARK: - Exécution de l'importation dans Apple Photos
    private func startImport() {
        isImporting = true
        progress = 0
        isError = false
        statusText = "Préparation de l'importation..."
        let itemsToImport = items
        let mode = destinationMode
        let albumID = selectedAlbumID
        let newAlbumTitle = newAlbumName.trimmingCharacters(in: .whitespacesAndNewlines)
        let format = selectedFormat
        let quality = jpegQuality
        let trashOriginals = moveOriginalsToTrash
        Task.detached(priority: .userInitiated) {
            let total = Double(itemsToImport.count)
            var importedURLs: [URL] = []
            var createdAssetPlaceholders: [PHObjectPlaceholder] = []
            var failures = 0
            // 1. Créer les PHAsset dans la photothèque
            for (idx, item) in itemsToImport.enumerated() {
                await MainActor.run {
                    self.statusText = "Importation (\(idx + 1)/\(itemsToImport.count)) : \(item.targetFilename)"
                    self.progress = Double(idx) / total
                }
                do {
                    let placeholder = try await importSingleAsset(item: item, format: format, jpegQuality: quality)
                    if let placeholder {
                        createdAssetPlaceholders.append(placeholder)
                        importedURLs.append(item.url)
                    }
                } catch {
                    failures += 1
                }
            }
            // 2. Associer à l'album cible si demandé
            if !createdAssetPlaceholders.isEmpty && mode != .libraryOnly {
                do {
                    try await PHPhotoLibrary.shared().performChanges {
                        let assetIDs = createdAssetPlaceholders.map(\.localIdentifier)
                        let assetsFetch = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
                        if mode == .existingAlbum,
                           let targetAlbum = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject,
                           let albumChangeRequest = PHAssetCollectionChangeRequest(for: targetAlbum) {
                            albumChangeRequest.addAssets(assetsFetch)
                        } else if mode == .newAlbum && !newAlbumTitle.isEmpty {
                            let newAlbumRequest = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: newAlbumTitle)
                            newAlbumRequest.addAssets(assetsFetch)
                        }
                    }
                } catch {
                    failures += 1
                }
            }
            // 3. Déplacer les originaux vers la Corbeille si l'option est activée
            if trashOriginals && !importedURLs.isEmpty {
                for url in importedURLs {
                    try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
                }
            }
            let finalFailures = failures
            let finalImportedCount = importedURLs.count
            
            await MainActor.run {
                self.isImporting = false
                self.progress = 1.0
                if finalFailures == 0 {
                    self.statusText = "✅ \(finalImportedCount) élément(s) importé(s) avec succès."
                    self.items.removeAll()
                    self.newAlbumName = ""
                } else {
                    self.isError = true
                    self.statusText = "Importation terminée avec \(finalFailures) erreur(s) (\(finalImportedCount) réussi(s))."
                }
            }
            await loadAlbums()
        }
    }
    private func importSingleAsset(item: ImportCandidateItem, format: ImportFormat, jpegQuality: Double) async throws -> PHObjectPlaceholder? {
        var placeholder: PHObjectPlaceholder?
        if item.isVideo {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = item.targetFilename
                let request = PHAssetCreationRequest.forAsset()
                request.creationDate = item.captureDate
                request.addResource(with: .video, fileURL: item.url, options: options)
                placeholder = request.placeholderForCreatedAsset
            }
            return placeholder
        }
        // Image : format d'origine ou conversion avec conservation des métadonnées EXIF
        if format == .original {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = item.targetFilename
                let request = PHAssetCreationRequest.forAsset()
                request.creationDate = item.captureDate
                request.addResource(with: .photo, fileURL: item.url, options: options)
                placeholder = request.placeholderForCreatedAsset
            }
        } else if let convertedData = convertImageData(from: item.url, to: format, quality: jpegQuality) {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = item.targetFilename
                let request = PHAssetCreationRequest.forAsset()
                request.creationDate = item.captureDate
                request.addResource(with: .photo, data: convertedData, options: options)
                placeholder = request.placeholderForCreatedAsset
            }
        }
        return placeholder
    }
    private func convertImageData(from url: URL, to format: ImportFormat, quality: Double) -> Data? {
        guard let utType = format.utType,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        var destinationProperties = metadata
        if format == .jpeg {
            destinationProperties[kCGImageDestinationLossyCompressionQuality] = quality
        }
        let outputData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(outputData, utType.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, cgImage, destinationProperties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return outputData as Data
    }
}
