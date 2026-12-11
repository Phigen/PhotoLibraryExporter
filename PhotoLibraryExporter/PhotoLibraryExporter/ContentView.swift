import SwiftUI
import Photos
import AVFoundation
import AppKit
import UniformTypeIdentifiers
import ImageIO

enum ImageExportFormat: String, CaseIterable, Identifiable {
    case original = "Format d'origine (sans perte de génération)"
    case jpeg = "JPEG (Compatibilité maximale)"
    case heic = "HEIC (Léger et moderne)"
    case tiff = "TIFF (Sans perte, idéal retouche)"
    case png = "PNG (Sans perte)"
    
    var id: String { rawValue }
    
    var fileExtension: String? {
        switch self {
        case .original: return nil
        case .jpeg: return "jpg"
        case .heic: return "heic"
        case .tiff: return "tiff"
        case .png: return "png"
        }
    }
    
    var utType: UTType? {
        switch self {
        case .original: return nil
        case .jpeg: return .jpeg
        case .heic: return .heic
        case .tiff: return .tiff
        case .png: return .png
        }
    }
    
    var supportsQualitySlider: Bool {
        self == .jpeg || self == .heic
    }
}

struct AlbumItem: Identifiable {
    let id: String
    let title: String
    let count: Int
    let collection: PHAssetCollection
}

struct ContentView: View {
    @State private var destinationURL: URL?
    @State private var freeSpaceText = ""
    @State private var freeSpaceColor: Color = .blue
    @State private var onlyEdited = true
    @State private var selectedFormat: ImageExportFormat = .jpeg
    @State private var includeUnassigned = true
    @State private var exportTask: Task<Void, Never>?
    @State private var statusText = "Prêt à exporter vos photos."
    @State private var progress: Double = 0
    @State private var exportedCount = 0
    @State private var errorCount = 0
    @State private var compressionQuality: Double = 0.95
    @State private var compressTIFF = true
    @State private var skipExistingFiles = true
    @State private var availableAlbums: [AlbumItem] = []
    @State private var selectedAlbumIDs: Set<String> = []
    @State private var showingAlbumPicker = false
    @State private var resumeFromLastInterruption = true

    private var isExporting: Bool {
        exportTask != nil
    }
    
    private var hasEnoughDiskSpace: Bool {
        guard let url = destinationURL,
              let freeBytes = availableDiskSpace(for: url) else {
            return false
        }
        return freeBytes >= 2_000_000_000
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            
            // 1. En-tête moderne avec icône
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.gradient)
                        .frame(width: 46, height: 46)
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Exportateur de photothèque")
                        .font(.title2.bold())
                    Text("Extrayez vos photos et vidéos vers des dossiers indépendants")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            
            // 2. Carte des options d'exportation
            VStack(alignment: .leading, spacing: 12) {
                Label("Options d'exportation", systemImage: "slider.horizontal.3")
                    .font(.headline)
                    .foregroundStyle(.primary)
                
                Divider()
                
                Toggle(isOn: $onlyEdited) {
                    Label("Exporter uniquement les photos et vidéos retouchées", systemImage: "wand.and.stars")
                }
                
                Toggle(isOn: $includeUnassigned) {
                    Label("Inclure les photos hors albums (classées dans Hors_Albums/Année)", systemImage: "folder.badge.plus")
                }
                Toggle(isOn: $skipExistingFiles) {
                    Label("Ignorer les fichiers déjà existants sur le disque", systemImage: "arrow.triangle.2.circlepath")
                }
                .toggleStyle(.checkbox)
                Toggle(isOn: $resumeFromLastInterruption) {
                    Label("Reprendre automatiquement après une interruption", systemImage: "play.circle")
                }
                .toggleStyle(.checkbox)
                // ➡️ Insérez le nouveau sélecteur d'albums juste ici :
                HStack {
                    Label("Albums à exporter : \(selectedAlbumIDs.count) / \(availableAlbums.count)", systemImage: "rectangle.stack")
                    Spacer()
                    Button("Choisir...") {
                        showingAlbumPicker = true
                    }
                    .disabled(isExporting || availableAlbums.isEmpty)
                }
                .sheet(isPresented: $showingAlbumPicker) {
                    AlbumSelectionSheet(albums: availableAlbums, selectedIDs: $selectedAlbumIDs)
                }
                HStack {
                    Label("Format des images", systemImage: "photo.badge.checkmark")
                    Spacer()
                    Picker("", selection: $selectedFormat) {
                        ForEach(ImageExportFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 290)
                }
                
                if selectedFormat.supportsQualitySlider {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Qualité de compression (\(selectedFormat == .jpeg ? "JPEG" : "HEIC"))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(round(compressionQuality * 100))) %")
                                .font(.subheadline.monospacedDigit().bold())
                                .foregroundStyle(.tint)
                        }
                        
                        Slider(value: $compressionQuality, in: 0.50...1.0, step: 0.01)
                    }
                    .padding(.leading, 26)
                    .padding(.top, 2)
                } else if selectedFormat == .tiff {
                    Toggle(isOn: $compressTIFF) {
                        Text("Activer la compression sans perte LZW (fichiers ~40 % plus légers)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 26)
                    .padding(.top, 2)
                }
            }
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .disabled(isExporting)
            
            // 3. Carte du dossier de destination
            VStack(alignment: .leading, spacing: 12) {
                Label("Destination", systemImage: "externaldrive.fill")
                    .font(.headline)
                
                Divider()
                
                HStack(spacing: 12) {
                    Button {
                        selectFolder()
                    } label: {
                        Label("Choisir le dossier...", systemImage: "folder")
                    }
                    .controlSize(.large)
                    .disabled(isExporting)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(destinationURL?.path ?? "Aucun dossier sélectionné")
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(destinationURL == nil ? .secondary : .primary)
                        
                        if !freeSpaceText.isEmpty {
                            Label(freeSpaceText, systemImage: "internaldrive")
                                .font(.caption)
                                .foregroundStyle(freeSpaceColor)
                            
                            // Nouveau message d'avertissement si l'espace est inférieur à 2 Go
                            if !hasEnoughDiskSpace {
                                Label("Espace insuffisant : minimum 2 Go requis pour lancer l'exportation.", systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            
            Spacer(minLength: 4)
            
            // 4. Zone de progression et compteurs en direct
            VStack(alignment: .leading, spacing: 8) {
                if isExporting || progress > 0 {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                }
                
                HStack {
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    if exportedCount > 0 || errorCount > 0 {
                        HStack(spacing: 10) {
                            Label("\(exportedCount)", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            if errorCount > 0 {
                                Label("\(errorCount)", systemImage: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                            }
                        }
                        .font(.caption.bold())
                    }
                }
            }
            .padding(12)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            
            // 5. Boutons d'action (Annuler / Quitter / Lancer)
            HStack(spacing: 12) {
                Spacer()
                
                if isExporting {
                    Button(role: .destructive) {
                        exportTask?.cancel()
                        exportTask = nil
                        statusText = "Exportation annulée."
                    } label: {
                        Label("Annuler", systemImage: "xmark.circle")
                    }
                    .controlSize(.large)
                } else {
                    Button {
                        NSApplication.shared.terminate(nil)
                    } label: {
                        Label("Quitter", systemImage: "power")
                    }
                    .controlSize(.large)
                }
                
                Button {
                    exportTask = Task {
                        await startExport()
                    }
                } label: {
                    Label(isExporting ? "Exportation en cours..." : "Lancer l'exportation", systemImage: "arrow.up.forward.app.fill")
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(destinationURL == nil || isExporting || !hasEnoughDiskSpace)
            }
        }
        .padding(24)
        .frame(minWidth: 580, minHeight: 470)
        .task {
            await loadAlbums()
        }
    }
    
    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            destinationURL = url
            updateFreeSpaceLabel(for: url)
        }
    }
    
    private func availableDiskSpace(for url: URL) -> Int64? {
        var availableBytes: Int64?
        
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let importantCapacity = values.volumeAvailableCapacityForImportantUsage,
           importantCapacity > 0 {
            availableBytes = importantCapacity
        } else if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
                  let standardCapacity = values.volumeAvailableCapacity,
                  standardCapacity > 0 {
            availableBytes = Int64(standardCapacity)
        } else if let attributes = try? FileManager.default.attributesOfFileSystem(forPath: url.path),
                  let freeSize = attributes[.systemFreeSize] as? Int64 {
            availableBytes = freeSize
        }
        
        // Met automatiquement à jour l'interface à chaque vérification du disque
        if let capacity = availableBytes {
            Task { @MainActor in
                self.applyFreeSpaceUI(capacity: capacity)
            }
        }
        
        return availableBytes
    }

    private func updateFreeSpaceLabel(for url: URL) {
        guard let capacity = availableDiskSpace(for: url) else {
            freeSpaceText = ""
            return
        }
        applyFreeSpaceUI(capacity: capacity)
    }

    private func applyFreeSpaceUI(capacity: Int64) {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useTB]
        formatter.countStyle = .file
        freeSpaceText = "Espace disponible sur le disque : \(formatter.string(fromByteCount: capacity))"
        
        let oneGB: Int64 = 1_000_000_000
        
        if capacity < oneGB {
            freeSpaceColor = .red
        } else if capacity < (5 * oneGB) {
            freeSpaceColor = .orange
        } else {
            freeSpaceColor = .blue
        }
    }
    
    private func startExport() async {
        guard let rootURL = destinationURL else { return }
        if let freeBytes = availableDiskSpace(for: rootURL), freeBytes < 2_000_000_000 {
            statusText = "Espace insuffisant au démarrage (moins de 2 Go disponibles sur le disque)."
            return
        }
        // 1. Empêche la mise en veille du Mac et le ralentissement de l'app en arrière-plan
        let sleepActivity = ProcessInfo.processInfo.beginActivity(
            options: [.idleSystemSleepDisabled, .suddenTerminationDisabled],
            reason: "Exportation de la photothèque en cours"
        )
        
        defer {
            // 2. Autorise de nouveau la mise en veille dès que la fonction se termine (succès, erreur ou annulation)
            ProcessInfo.processInfo.endActivity(sleepActivity)
            exportTask = nil
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            statusText = "Accès à la photothèque refusé dans Réglages Système."
            return
        }
        exportedCount = 0
        errorCount = 0
        var errorLogs: [String] = []
        progress = 0
        var stoppedForDiskFull = false
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        let allAssets = includeUnassigned ? PHAsset.fetchAssets(with: nil) : PHFetchResult()
        var totalSteps = allAssets.count
        albums.enumerateObjects { collection, _, _ in
            if selectedAlbumIDs.contains(collection.localIdentifier) {
                totalSteps += PHAsset.fetchAssets(in: collection, options: nil).count
            }
        }
        var processed = 0
        var assetsInAlbums = Set<String>()
        let imageManager = PHImageManager.default()
        // 1. Exportation des albums
        for i in 0..<albums.count {
            if Task.isCancelled || stoppedForDiskFull { break }
            let album = albums.object(at: i)
            let assets = PHAsset.fetchAssets(in: album, options: nil)
            
            // On mémorise toujours les photos présentes dans un album (pour ne pas les exporter dans Hors_Albums)
            for k in 0..<assets.count {
                assetsInAlbums.insert(assets.object(at: k).localIdentifier)
            }
            
            // Si cet album n'est pas sélectionné, on passe directement au suivant
            if !selectedAlbumIDs.contains(album.localIdentifier) {
                continue
            }
            
            let safeAlbumName = (album.localizedTitle ?? "Sans_titre")
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let albumFolder = rootURL.appendingPathComponent(safeAlbumName, isDirectory: true)
            var indexInAlbum = 1
            for j in 0..<assets.count {
                if Task.isCancelled { break }
                if let freeBytes = availableDiskSpace(for: rootURL), freeBytes < 500_000_000 {
                    stoppedForDiskFull = true
                    break
                }
                let asset = assets.object(at: j)
                assetsInAlbums.insert(asset.localIdentifier)
                processed += 1
                progress = totalSteps > 0 ? Double(processed) / Double(totalSteps) : 0
                if onlyEdited && !asset.hasAdjustments {
                    continue
                }
                statusText = "Album \(safeAlbumName) (\(indexInAlbum)) — Exportés : \(exportedCount)"
                if await exportSingleAsset(asset: asset, manager: imageManager, folder: albumFolder, index: indexInAlbum) {
                    exportedCount += 1
                    indexInAlbum += 1
                } else {
                    errorCount += 1
                    let albumName = albums.object(at: i).localizedTitle ?? "Sans nom"
                    let dateStr = asset.creationDate?.formatted() ?? "Date inconnue"
                    let filename = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? asset.localIdentifier
                    errorLogs.append("[Album : \(albumName)] Fichier : \(filename) | Date : \(dateStr)")
                }
            }
        }
        
        // 2. Exportation des photos hors albums
        if includeUnassigned && !Task.isCancelled && !stoppedForDiskFull {
            var indexByYear: [Int: Int] = [:]
            for k in 0..<allAssets.count {
                if Task.isCancelled { break }
                if let freeBytes = availableDiskSpace(for: rootURL), freeBytes < 500_000_000 {
                    stoppedForDiskFull = true
                    break
                }
                let asset = allAssets.object(at: k)
                processed += 1
                progress = totalSteps > 0 ? Double(processed) / Double(totalSteps) : 0
                if assetsInAlbums.contains(asset.localIdentifier) {
                    continue
                }
                if onlyEdited && !asset.hasAdjustments {
                    continue
                }
                let year = asset.creationDate.map { Calendar.current.component(.year, from: $0) } ?? 0
                let yearFolderName = year > 0 ? "\(year)" : "Date_inconnue"
                let targetFolder = rootURL
                    .appendingPathComponent("Hors_Albums", isDirectory: true)
                    .appendingPathComponent(yearFolderName, isDirectory: true)
                let nextIndex = (indexByYear[year] ?? 0) + 1
                indexByYear[year] = nextIndex
                statusText = "Hors albums (\(yearFolderName)) — Exportés : \(exportedCount)"
                if await exportSingleAsset(asset: asset, manager: imageManager, folder: targetFolder, index: nextIndex) {
                    exportedCount += 1
                } else {
                    errorCount += 1
                    let dateStr = asset.creationDate?.formatted() ?? "Date inconnue"
                    let filename = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? asset.localIdentifier
                    errorLogs.append("[Hors album] Fichier : \(filename) | Date : \(dateStr)")
                }
            }
        }
        if !errorLogs.isEmpty {
            let logURL = rootURL.appendingPathComponent("erreurs_export.txt")
            let report = errorLogs.joined(separator: "\n")
            try? report.write(to: logURL, atomically: true, encoding: .utf8)
        }
        updateFreeSpaceLabel(for: rootURL)
        if stoppedForDiskFull {
            statusText = "Arrêt d'urgence : disque presque plein (< 500 Mo). \(exportedCount) fichiers sauvegardés."
        } else if Task.isCancelled {
            statusText = "Exportation arrêtée : \(exportedCount) fichiers exportés (\(errorCount) erreurs)."
        } else {
            statusText = "Terminé : \(exportedCount) fichiers exportés (\(errorCount) erreurs)."
        }
    }
    
    private func exportSingleAsset(asset: PHAsset, manager: PHImageManager, folder: URL, index: Int) async -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let year = asset.creationDate.map { Calendar.current.component(.year, from: $0) } ?? 0
            let baseName = String(format: "%04d_%04d", year, index)
            
            if let existingFiles = try? FileManager.default.contentsOfDirectory(atPath: folder.path) {
                let matchingFiles = existingFiles.filter { $0.hasPrefix(baseName + ".") }
                
                if !matchingFiles.isEmpty {
                    // Si l'option est cochée, on ignore le fichier existant
                    if skipExistingFiles {
                        return true
                    }
                    // Si l'option est décochée, on supprime l'ancien fichier avant de le remplacer
                    for file in matchingFiles {
                        try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
                    }
                }
            }
            
            if asset.mediaType == .image {
                try await exportEditedImage(asset: asset, manager: manager, folder: folder, baseName: baseName)
                applyCreationDate(of: asset, in: folder, baseName: baseName)
                return true
            } else if asset.mediaType == .video {
                try await exportEditedVideo(asset: asset, manager: manager, folder: folder, baseName: baseName)
                applyCreationDate(of: asset, in: folder, baseName: baseName)
                return true
            }
            return false
        } catch {
            return false
        }
    }
    
    private func exportEditedImage(asset: PHAsset, manager: PHImageManager, folder: URL, baseName: String) async throws {
        let options = PHImageRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        let currentFormat = selectedFormat
        let currentQuality = CGFloat(compressionQuality)
        let useTIFFCompression = compressTIFF
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            manager.requestImageDataAndOrientation(for: asset, options: options) { data, dataUTI, _, info in
                if let error = info?[PHImageErrorKey] as? Error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let imageData = data else {
                    continuation.resume(throwing: NSError(domain: "ExportError", code: 1))
                    return
                }
                do {
                    if let targetType = currentFormat.utType,
                       let targetExt = currentFormat.fileExtension,
                       let convertedData = convertImagePreservingMetadata(
                        from: imageData,
                        to: targetType,
                        quality: currentFormat.supportsQualitySlider ? currentQuality : nil,
                        compressTIFF: useTIFFCompression
                       ) {
                        let fileURL = uniqueURL(in: folder, baseName: baseName, ext: targetExt)
                        try convertedData.write(to: fileURL)
                    } else {
                        let ext = UTType(dataUTI ?? "")?.preferredFilenameExtension ?? "jpg"
                        let fileURL = uniqueURL(in: folder, baseName: baseName, ext: ext)
                        try imageData.write(to: fileURL)
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    private func exportEditedVideo(asset: PHAsset, manager: PHImageManager, folder: URL, baseName: String) async throws {
        let options = PHVideoRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        let exportSession = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<AVAssetExportSession, Error>) in
            manager.requestExportSession(forVideo: asset, options: options, exportPreset: AVAssetExportPresetHighestQuality) { session, info in
                if let error = info?[PHImageErrorKey] as? Error {
                    continuation.resume(throwing: error)
                } else if let session = session {
                    continuation.resume(returning: session)
                } else {
                    continuation.resume(throwing: NSError(domain: "ExportError", code: 2))
                }
            }
        }
        let fileURL = uniqueURL(in: folder, baseName: baseName, ext: "mp4")
        if #available(macOS 15.0, *) {
            try await exportSession.export(to: fileURL, as: .mp4)
        } else {
            exportSession.outputURL = fileURL
            exportSession.outputFileType = .mp4
            await exportSession.export()
            if exportSession.status != .completed {
                throw exportSession.error ?? NSError(domain: "ExportError", code: 3)
            }
        }
    }
    
    private func convertImagePreservingMetadata(from imageData: Data, to targetType: UTType, quality: CGFloat?, compressTIFF: Bool) -> Data? {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            targetType.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        
        var metadata = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
        if let quality = quality {
            metadata[kCGImageDestinationLossyCompressionQuality] = quality
        } else {
            metadata.removeValue(forKey: kCGImageDestinationLossyCompressionQuality)
        }
        
        if targetType == .tiff {
            var tiffDict = (metadata[kCGImagePropertyTIFFDictionary] as? [CFString: Any]) ?? [:]
            tiffDict[kCGImagePropertyTIFFCompression] = compressTIFF ? 5 : 1
            metadata[kCGImagePropertyTIFFDictionary] = tiffDict
        }
        
        CGImageDestinationAddImage(destination, cgImage, metadata as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        
        return mutableData as Data
    }
    
    private func uniqueURL(in folder: URL, baseName: String, ext: String) -> URL {
        var candidate = folder.appendingPathComponent("\(baseName).\(ext)")
        var counter = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(baseName)_\(counter).\(ext)")
            counter += 1
        }
        return candidate
    }
    
    private func applyCreationDate(of asset: PHAsset, in folder: URL, baseName: String) {
        guard let creationDate = asset.creationDate,
              let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path),
              let exportedFileName = files.first(where: { $0.hasPrefix(baseName + ".") }) else {
            return
        }
        
        let fileURL = folder.appendingPathComponent(exportedFileName)
        let attributes: [FileAttributeKey: Any] = [
            .creationDate: creationDate,
            .modificationDate: creationDate
        ]
        
        try? FileManager.default.setAttributes(attributes, ofItemAtPath: fileURL.path)
    }
    
    private func loadAlbums() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { return }
        
        let collections = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        var loaded: [AlbumItem] = []
        
        collections.enumerateObjects { collection, _, _ in
            let count = PHAsset.fetchAssets(in: collection, options: nil).count
            if count > 0 {
                loaded.append(AlbumItem(
                    id: collection.localIdentifier,
                    title: collection.localizedTitle ?? "Sans titre",
                    count: count,
                    collection: collection
                ))
            }
        }
        
        // Trie les albums par ordre alphabétique
        loaded.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        
        await MainActor.run {
            self.availableAlbums = loaded
            // Par défaut, tous les albums sont sélectionnés
            if self.selectedAlbumIDs.isEmpty {
                self.selectedAlbumIDs = Set(loaded.map(\.id))
            }
        }
    }
    
    private func loadCompletedIdentifiers(from rootURL: URL) -> Set<String> {
        let progressFile = rootURL.appendingPathComponent(".export_progress.json")
        guard resumeFromLastInterruption,
              let data = try? Data(contentsOf: progressFile),
              let savedArray = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(savedArray)
    }

    private func saveCompletedIdentifiers(_ identifiers: Set<String>, to rootURL: URL) {
        let progressFile = rootURL.appendingPathComponent(".export_progress.json")
        if let data = try? JSONEncoder().encode(Array(identifiers)) {
            try? data.write(to: progressFile, options: .atomic)
        }
    }

}

struct AlbumSelectionSheet: View {
    let albums: [AlbumItem]
    @Binding var selectedIDs: Set<String>
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    
    private var filteredAlbums: [AlbumItem] {
        if searchText.isEmpty { return albums }
        return albums.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }
    
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Sélection des albums")
                    .font(.headline)
                Spacer()
                Button("Tout cocher") {
                    selectedIDs = Set(albums.map(\.id))
                }
                Button("Tout décocher") {
                    selectedIDs.removeAll()
                }
            }
            
            TextField("Rechercher un album...", text: $searchText)
                .textFieldStyle(.roundedBorder)
            
            List(filteredAlbums) { album in
                Toggle(isOn: Binding(
                    get: { selectedIDs.contains(album.id) },
                    set: { isSelected in
                        if isSelected { selectedIDs.insert(album.id) }
                        else { selectedIDs.remove(album.id) }
                    }
                )) {
                    HStack {
                        Text(album.title)
                        Spacer()
                        Text("\(album.count)")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                }
                .toggleStyle(.checkbox)
            }
            .frame(minWidth: 380, minHeight: 300)
            
            HStack {
                Text("\(selectedIDs.count) album(s) sélectionné(s)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Terminé") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }
}
