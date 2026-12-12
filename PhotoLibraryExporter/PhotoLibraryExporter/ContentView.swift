import SwiftUI
import Photos
import AVFoundation
import AppKit
import UniformTypeIdentifiers
import ImageIO

// MARK: - Modèles
enum ImageExportFormat: String, CaseIterable, Identifiable {
    case original = "Format d'origine (sans perte)"
    case jpeg = "JPEG (Compatibilité maximale)"
    case heic = "HEIC (Léger et moderne)"
    case tiff = "TIFF (Sans perte, retouche)"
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

// MARK: - Vue Principale
struct ContentView: View {
    // Destination & Espace disque
    @State private var destinationURL: URL?
    @State private var freeSpaceText = ""
    @State private var freeSpaceColor: Color = .secondary
    
    // Source & Filtres
    @State private var availableAlbums: [AlbumItem] = []
    @State private var selectedAlbumIDs: Set<String> = []
    @State private var showingAlbumPicker = false
    @State private var includeUnassigned = false
    @State private var onlyEdited = false
    
    // Format & Comportement
    @State private var selectedFormat: ImageExportFormat = .jpeg
    @State private var compressionQuality: Double = 0.95
    @State private var compressTIFF = true
    @State private var skipExistingFiles = true
    @State private var resumeFromLastInterruption = true
    
    // État d'exécution
    @State private var exportTask: Task<Void, Never>?
    @State private var statusText = "Prêt à exporter vos photos."
    @State private var progress: Double = 0
    @State private var exportedCount = 0
    @State private var errorCount = 0
    @State private var mirrorSyncEnabled = false
    @State private var validFileKeys = Set<String>()
    
    private var isExporting: Bool { exportTask != nil }
    
    private var hasEnoughDiskSpace: Bool {
        guard let url = destinationURL,
              let freeBytes = availableDiskSpace(for: url) else { return false }
        return freeBytes >= 2_000_000_000
    }
    
    private var hasNothingSelected: Bool {
        selectedAlbumIDs.isEmpty && !includeUnassigned
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            
            // 1. En-tête
            headerView
            
            // 2. Grille à 2 colonnes pour aérer l'interface
            HStack(alignment: .top, spacing: 16) {
                sourceCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                formatCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .fixedSize(horizontal: false, vertical: true)
            .disabled(isExporting)
            
            // 3. Carte Destination
            destinationCard
            
            // 4. Barre de statut et progression
            progressCard
            
            // 5. Barre d'actions
            actionButtons
        }
        .padding(24)
        .frame(width: 760)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            await loadAlbums()
        }
    }
    
    // MARK: - Sous-vues de l'interface
    
    private var headerView: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.gradient)
                    .frame(width: 44, height: 44)
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Exportateur de photothèque")
                    .font(.title2.bold())
                Text("Sauvegardez vos albums et médias Apple Photos en dossiers indépendants")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    private var sourceCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Albums sélectionnés")
                        .font(.callout.weight(.medium))
                    Spacer()
                    Text("\(selectedAlbumIDs.count) / \(availableAlbums.count)")
                        .font(.caption.monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(.tint)
                }
                
                Button {
                    showingAlbumPicker = true
                } label: {
                    Label("Sélectionner les albums...", systemImage: "rectangle.stack")
                        .frame(maxWidth: .infinity)
                }
                .disabled(availableAlbums.isEmpty)
                .sheet(isPresented: $showingAlbumPicker) {
                    AlbumSelectionSheet(albums: availableAlbums, selectedIDs: $selectedAlbumIDs)
                }
                
                Divider()
                
                Toggle("Inclure les photos hors albums", isOn: $includeUnassigned)
                    .toggleStyle(.checkbox)
                Text("Classées automatiquement dans Hors_Albums/Année")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 20)
                
                Toggle("Uniquement les éléments retouchés", isOn: $onlyEdited)
                    .toggleStyle(.checkbox)
                
                Spacer(minLength: 0)
            }
            .padding(8)
        } label: {
            Label("1. Source", systemImage: "photo.stack")
                .font(.headline)
        }
    }
    
    private var formatCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Format d'image")
                        .font(.callout.weight(.medium))
                    Picker("", selection: $selectedFormat) {
                        ForEach(ImageExportFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }
                
                if selectedFormat.supportsQualitySlider {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Qualité")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(round(compressionQuality * 100))) %")
                                .font(.caption.monospacedDigit().bold())
                                .foregroundStyle(.tint)
                        }
                        Slider(value: $compressionQuality, in: 0.50...1.0, step: 0.01)
                            .controlSize(.small)
                    }
                } else if selectedFormat == .tiff {
                    Toggle("Compression sans perte LZW (-40 %)", isOn: $compressTIFF)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                }
                
                Divider()
                
                Toggle("Ignorer les fichiers déjà exportés", isOn: $skipExistingFiles)
                    .toggleStyle(.checkbox)
                
                Toggle("Reprendre après une interruption", isOn: $resumeFromLastInterruption)
                    .toggleStyle(.checkbox)
                
                Toggle("Synchronisation miroir", isOn: $mirrorSyncEnabled)
                Text("Place les fichiers retirés d'Apple Photos dans la Corbeille")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.leading, 20)
                
                Spacer(minLength: 0)
            }
            .padding(8)
        } label: {
            Label("2. Format & Fichiers", systemImage: "slider.horizontal.3")
                .font(.headline)
        }
    }
    
    private var destinationCard: some View {
        GroupBox {
            HStack(spacing: 14) {
                Button {
                    selectFolder()
                } label: {
                    Label("Parcourir...", systemImage: "folder")
                }
                .controlSize(.large)
                .disabled(isExporting)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(destinationURL?.path ?? "Aucun dossier de destination sélectionné")
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(destinationURL == nil ? .secondary : .primary)
                    
                    if !freeSpaceText.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "internaldrive")
                            Text(freeSpaceText)
                            
                            if !hasEnoughDiskSpace {
                                Text("• Minimum 2 Go requis")
                                    .bold()
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(hasEnoughDiskSpace ? freeSpaceColor : .red)
                    }
                }
                Spacer()
            }
            .padding(8)
        } label: {
            
            Label("3. Destination", systemImage: "externaldrive.fill")
                .font(.headline)
        }
    }
    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .tint(errorCount > 0 ? .orange : .accentColor)
            HStack {
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if exportedCount > 0 || errorCount > 0 {
                    HStack(spacing: 12) {
                        Label("\(exportedCount) exportés", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        if errorCount > 0 {
                            Label("\(errorCount) erreurs", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.caption.bold())
                }
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
    private var actionButtons: some View {
        HStack(spacing: 12) {
            if hasNothingSelected && !availableAlbums.isEmpty {
                Label("Sélectionnez au moins un album ou les photos hors albums.", systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            Spacer()
            if isExporting {
                Button {
                    exportTask?.cancel()
                    exportTask = nil
                    statusText = "Exportation mise en pause."
                } label: {
                    Label("Mettre en pause", systemImage: "pause.fill")
                        .font(.headline)
                        .padding(.horizontal, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.large)
            } else {
                Button {
                    exportTask = Task { await startExport() }
                } label: {
                    Label("Lancer l'exportation", systemImage: "arrow.up.forward.app.fill")
                        .font(.headline)
                        .padding(.horizontal, 12)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(destinationURL == nil || !hasEnoughDiskSpace || hasNothingSelected)
            }
        }
    }
    
    // MARK: - Logique Métier & Exportation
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
        if let attributes = try? FileManager.default.attributesOfFileSystem(forPath: url.path),
           let freeSize = attributes[.systemFreeSize] as? NSNumber {
            return freeSize.int64Value
        }
        return nil
    }

    private func updateFreeSpaceLabel(for url: URL) {
        guard let capacity = availableDiskSpace(for: url) else {
            freeSpaceText = ""
            return
        }
        updateFreeSpaceLabel(bytes: capacity)
    }

    private func updateFreeSpaceLabel(bytes capacity: Int64) {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useTB]
        formatter.countStyle = .file
        freeSpaceText = "Disponible : \(formatter.string(fromByteCount: max(0, capacity)))"
        let oneGB: Int64 = 1_000_000_000
        if capacity < oneGB {
            freeSpaceColor = .red
        } else if capacity < (5 * oneGB) {
            freeSpaceColor = .orange
        } else {
            freeSpaceColor = .secondary
        }
    }
    
    private func startExport() async {
        guard let rootURL = destinationURL else { return }
        var remainingBytes = availableDiskSpace(for: rootURL) ?? 0
        if remainingBytes > 0 && remainingBytes < 2_000_000_000 {
            statusText = "Espace insuffisant (moins de 2 Go disponibles)."
            return
        }
        let sleepActivity = ProcessInfo.processInfo.beginActivity(
            options: [.idleSystemSleepDisabled, .suddenTerminationDisabled],
            reason: "Exportation de la photothèque en cours"
        )
        defer {
            ProcessInfo.processInfo.endActivity(sleepActivity)
            exportTask = nil
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            statusText = "Accès à la photothèque refusé dans Réglages Système."
            return
        }
        // Chargement de l'historique de reprise
        var completedIDs: Set<String> = resumeFromLastInterruption ? loadCompletedIdentifiers(from: rootURL) : []
        exportedCount = completedIDs.count
        errorCount = 0
        validFileKeys.removeAll()
        var errorLogs: [String] = []
        progress = 0
        var stoppedForDiskFull = false
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        // Correction du type générique PHAsset ici :
        let allAssets: PHFetchResult<PHAsset> = includeUnassigned ? PHAsset.fetchAssets(with: nil) : PHFetchResult<PHAsset>()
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
            for k in 0..<assets.count {
                assetsInAlbums.insert(assets.object(at: k).localIdentifier)
            }
            if !selectedAlbumIDs.contains(album.localIdentifier) { continue }
            let safeAlbumName = (album.localizedTitle ?? "Sans_titre")
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let albumFolder = rootURL.appendingPathComponent(safeAlbumName, isDirectory: true)
            var indexInAlbum = 1
            for j in 0..<assets.count {
                if Task.isCancelled {
                    saveCompletedIdentifiers(completedIDs, to: rootURL)
                    break
                }
                if let freeBytes = availableDiskSpace(for: rootURL), freeBytes < 500_000_000 {
                    stoppedForDiskFull = true
                    break
                }
                let asset = assets.object(at: j)
                processed += 1
                progress = totalSteps > 0 ? Double(processed) / Double(totalSteps) : 0
                // Vérification de la reprise sur interruption
                let taskKey = "\(album.localIdentifier)_\(asset.localIdentifier)"
                if resumeFromLastInterruption && completedIDs.contains(taskKey) {
                    indexInAlbum += 1
                    continue
                }
                if onlyEdited && !asset.hasAdjustments { continue }
                statusText = "Album « \(safeAlbumName) » — Exportés : \(exportedCount)"
                if let key = await exportSingleAsset(asset: asset, manager: imageManager, folder: albumFolder, index: indexInAlbum) {
                    validFileKeys.insert(key)
                    if let resource = PHAssetResource.assetResources(for: asset).first,
                       let fileSize = resource.value(forKey: "fileSize") as? Int64 {
                        remainingBytes -= fileSize
                    }
                    exportedCount += 1
                    indexInAlbum += 1
                    completedIDs.insert(taskKey)
                    if exportedCount % 10 == 0 { saveCompletedIdentifiers(completedIDs, to: rootURL) }
                    if exportedCount % 25 == 0 {
                        updateFreeSpaceLabel(bytes: remainingBytes)
                    }
                } else {
                    errorCount += 1
                    let dateStr = asset.creationDate?.formatted() ?? "Date inconnue"
                    let filename = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? asset.localIdentifier
                    errorLogs.append("[Album : \(safeAlbumName)] Fichier : \(filename) | Date : \(dateStr)")
                }
            }
        }
        // 2. Exportation des photos hors albums
        if includeUnassigned && !Task.isCancelled && !stoppedForDiskFull {
            var indexByYear: [Int: Int] = [:]
            for k in 0..<allAssets.count {
                if Task.isCancelled {
                    saveCompletedIdentifiers(completedIDs, to: rootURL)
                    break
                }
                if remainingBytes > 0 && remainingBytes < 500_000_000 {
                    stoppedForDiskFull = true
                    break
                }
               let asset = allAssets.object(at: k)
                processed += 1
                progress = totalSteps > 0 ? Double(processed) / Double(totalSteps) : 0
                if assetsInAlbums.contains(asset.localIdentifier) { continue }
                if onlyEdited && !asset.hasAdjustments { continue }
                let year = asset.creationDate.map { Calendar.current.component(.year, from: $0) } ?? 0
                let nextIndex = (indexByYear[year] ?? 0) + 1
                indexByYear[year] = nextIndex
                let taskKey = "unassigned_\(asset.localIdentifier)"
                if resumeFromLastInterruption && completedIDs.contains(taskKey) {
                    continue
                }
                let yearFolderName = year > 0 ? "\(year)" : "Date_inconnue"
                let targetFolder = rootURL
                    .appendingPathComponent("Hors_Albums", isDirectory: true)
                    .appendingPathComponent(yearFolderName, isDirectory: true)
                statusText = "Hors albums (\(yearFolderName)) — Exportés : \(exportedCount)"
                if let key = await exportSingleAsset(asset: asset, manager: imageManager, folder: targetFolder, index: nextIndex) {
                    validFileKeys.insert(key)
                    if let resource = PHAssetResource.assetResources(for: asset).first,
                       let fileSize = resource.value(forKey: "fileSize") as? Int64 {
                        remainingBytes -= fileSize
                    }
                    exportedCount += 1
                    completedIDs.insert(taskKey)
                    if exportedCount % 10 == 0 { saveCompletedIdentifiers(completedIDs, to: rootURL) }
                    if exportedCount % 25 == 0 {
                        updateFreeSpaceLabel(bytes: remainingBytes)
                    }
                } else {
                    errorCount += 1
                    let dateStr = asset.creationDate?.formatted() ?? "Date inconnue"
                    let filename = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? asset.localIdentifier
                    errorLogs.append("[Hors album] Fichier : \(filename) | Date : \(dateStr)")
                }
            }
        }
        saveCompletedIdentifiers(completedIDs, to: rootURL)
        if !errorLogs.isEmpty {
            let logURL = rootURL.appendingPathComponent("erreurs_export.txt")
            try? errorLogs.joined(separator: "\n").write(to: logURL, atomically: true, encoding: .utf8)
        }
        if stoppedForDiskFull {
            statusText = "Arrêt d'urgence : disque presque plein (< 500 Mo). \(exportedCount) fichiers sauvegardés."
        } else if Task.isCancelled {
            statusText = "Exportation mise en pause : \(exportedCount) fichiers exportés (\(errorCount) erreurs)."
        } else {
            var trashedInfo = ""
            if mirrorSyncEnabled && !resumeFromLastInterruption && errorCount == 0 {
                let trashedCount = cleanOrphanedFiles(in: rootURL, validKeys: validFileKeys)
                if trashedCount > 0 {
                    trashedInfo = " • \(trashedCount) déplacé(s) dans la Corbeille"
                }
            }
            statusText = "Terminé : \(exportedCount) fichiers exportés (\(errorCount) erreurs)\(trashedInfo)."
            NotificationManager.shared.sendExportFinishedNotification(
                exportedCount: exportedCount,
                destinationURL: rootURL
            )
        }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        updateFreeSpaceLabel(for: rootURL)
    }
    
    private func exportSingleAsset(asset: PHAsset, manager: PHImageManager, folder: URL, index: Int) async -> String? {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let year = asset.creationDate.map { Calendar.current.component(.year, from: $0) } ?? 0
            let baseName = String(format: "%04d_%04d", year, index)
            let fileKey = folder.standardizedFileURL.path + "/" + baseName
            
            if let existingFiles = try? FileManager.default.contentsOfDirectory(atPath: folder.path) {
                let matchingFiles = existingFiles.filter { $0.hasPrefix(baseName + ".") }
                
                if !matchingFiles.isEmpty {
                    if skipExistingFiles {
                        return fileKey
                    }
                    for file in matchingFiles {
                        try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
                    }
                }
            }
            
            if asset.mediaType == .image {
                try await exportEditedImage(asset: asset, manager: manager, folder: folder, baseName: baseName)
                applyCreationDate(of: asset, in: folder, baseName: baseName)
                return fileKey
            } else if asset.mediaType == .video {
                try await exportEditedVideo(asset: asset, manager: manager, folder: folder, baseName: baseName)
                applyCreationDate(of: asset, in: folder, baseName: baseName)
                return fileKey
            }
            return nil
        } catch {
            return nil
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
    
    private func cleanOrphanedFiles(in rootFolder: URL, validKeys: Set<String>) -> Int {
        let fileManager = FileManager.default
        var trashedCount = 0

        guard let enumerator = fileManager.enumerator(
            at: rootFolder,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        for case let fileURL as URL in enumerator {
            if fileURL.lastPathComponent == "erreurs_export.txt" { continue }

            let resourceValues = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
            if resourceValues?.isRegularFile == true {
                let folderPath = fileURL.deletingLastPathComponent().standardizedFileURL.path
                let nameWithoutExt = fileURL.deletingPathExtension().lastPathComponent
                let fileKey = folderPath + "/" + nameWithoutExt

                if !validKeys.contains(fileKey) {
                    do {
                        try fileManager.trashItem(at: fileURL, resultingItemURL: nil)
                        trashedCount += 1
                    } catch {
                        print("Erreur mise à la corbeille : \(fileURL.lastPathComponent)")
                    }
                }
            }
        }
        return trashedCount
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
