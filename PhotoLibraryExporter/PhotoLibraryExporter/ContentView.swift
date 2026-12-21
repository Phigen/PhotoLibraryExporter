import SwiftUI
import Photos
import AVFoundation
import AppKit
import UniformTypeIdentifiers
import ImageIO
import CryptoKit
import UserNotifications
import CoreLocation

// MARK: - Modèles
enum ImageExportFormat: String, CaseIterable, Identifiable {
    case original = "Format d'origine"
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
    @State private var albumSearchText = ""
    
    // Source & Filtres
    @State private var availableAlbums: [AlbumItem] = []
    @State private var selectedAlbumIDs: Set<String> = []
    @State private var showingAlbumPicker = false
    @State private var includeUnassigned = false
    @State private var onlyEdited = false
    
    // Estimation de la sélection
    @State private var estimatedMediaCount = 0
    @State private var estimatedBytes: Int64 = 0
    @State private var isEstimatingSize = false
    @State private var estimationTask: Task<Void, Never>?
    
    // Format & Comportement
    @State private var selectedFormat: ImageExportFormat = .jpeg
    @State private var compressionQuality: Double = 0.95
    @State private var compressTIFF = true
    @State private var skipExistingFiles = false
    @State private var mirrorSyncEnabled = false
    @State private var includeEditedInOriginal = true
    
    // État d'exécution
    @State private var exportTask: Task<Void, Never>?
    @State private var statusText = "Prêt à exporter vos photos."
    @State private var progress: Double = 0
    @State private var exportedCount = 0
    @State private var errorCount = 0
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
    
    private var selectionSummaryText: String {
        let albumCount = selectedAlbumIDs.count
        var parts: [String] = []
        if albumCount > 0 {
            parts.append("\(albumCount) album\(albumCount > 1 ? "s" : "") sélectionné\(albumCount > 1 ? "s" : "")")
        }
        if includeUnassigned {
            parts.append("photos hors albums")
        }
        let prefix = parts.joined(separator: " + ")
        return "\(prefix) (\(estimatedMediaCount) média\(estimatedMediaCount > 1 ? "s" : ""))"
    }
    
    private var filteredAlbums: [AlbumItem] {
        if albumSearchText.isEmpty {
            return availableAlbums
        }
        return availableAlbums.filter { $0.title.localizedCaseInsensitiveContains(albumSearchText) }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Contenu principal en 2 colonnes (identique à Dates & Titres)
            HStack(spacing: 0) {
                
                // COLONNE DE GAUCHE : Format & Destination
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Label("Paramètres d'exportation", systemImage: "slider.horizontal.3")
                            .font(.headline)

                        formatCard
                        destinationCard

                        Spacer()
                    }
                    .padding(18)
                }
                .frame(width: 340)
                .background(.ultraThinMaterial)
                .disabled(isExporting)

                Divider()

                // COLONNE DE DROITE : Sélection directe des albums & Filtres
                VStack(alignment: .leading, spacing: 12) {
                    // En-tête de la liste d'albums
                    HStack {
                        Text("Albums à exporter (\(selectedAlbumIDs.count) / \(availableAlbums.count))")
                            .font(.headline)

                        Spacer()

                        Button("Tout") {
                            selectedAlbumIDs = Set(availableAlbums.map(\.id))
                        }
                        .controlSize(.small)
                        .disabled(availableAlbums.isEmpty || isExporting)

                        Button("Aucun") {
                            selectedAlbumIDs.removeAll()
                        }
                        .controlSize(.small)
                        .disabled(selectedAlbumIDs.isEmpty || isExporting)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 18)

                    // Barre de recherche + Options globales
                    HStack(spacing: 12) {
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.secondary)
                            TextField("Filtrer les albums...", text: $albumSearchText)
                                .textFieldStyle(.plain)
                            if !albumSearchText.isEmpty {
                                Button {
                                    albumSearchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(6)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
                        .frame(maxWidth: 240)

                        Spacer()

                        Toggle("Photos hors albums", isOn: $includeUnassigned)
                            .toggleStyle(.checkbox)

                        Toggle("Retouchés uniquement", isOn: $onlyEdited)
                            .toggleStyle(.checkbox)
                    }
                    .padding(.horizontal, 18)
                    .disabled(isExporting)

                    // Liste directe des albums avec cases à cocher
                    if availableAlbums.isEmpty {
                        ContentUnavailableView(
                            "Aucun album trouvé",
                            systemImage: "rectangle.stack",
                            description: Text("Vérifiez l'accès à la photothèque Apple Photos.")
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List(filteredAlbums) { album in
                            HStack {
                                Toggle(isOn: Binding(
                                    get: { selectedAlbumIDs.contains(album.id) },
                                    set: { isSelected in
                                        if isSelected {
                                            selectedAlbumIDs.insert(album.id)
                                        } else {
                                            selectedAlbumIDs.remove(album.id)
                                        }
                                    }
                                )) {
                                    Text(album.title)
                                        .lineLimit(1)
                                }
                                .toggleStyle(.checkbox)

                                Spacer()

                                Text("\(album.count)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(.quaternary, in: Capsule())
                            }
                            .padding(.vertical, 2)
                        }
                        .listStyle(.inset(alternatesRowBackgrounds: true))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 18)
                        .disabled(isExporting)
                    }

                    // Bandeau résumé de l'estimation en bas de la liste
                    if !hasNothingSelected {
                        HStack(spacing: 12) {
                            if isEstimatingSize {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Calcul de la sélection en cours...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Label(selectionSummaryText, systemImage: "photo.on.rectangle")
                                    .font(.caption.weight(.medium))
                                Spacer()
                                Label("~\(ByteCountFormatter.string(fromByteCount: estimatedBytes, countStyle: .file))", systemImage: "internaldrive")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 18)
                        .padding(.bottom, 10)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider()

            // BARRE DU BAS : Progression + Boutons d'action (alignée sur l'onglet 1)
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(errorCount > 0 ? .red : .secondary)
                        .lineLimit(1)

                    if isExporting || progress > 0 {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .frame(maxWidth: 320)
                    }
                }

                Spacer()

                actionButtons
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .task {
            await loadAlbums()
        }
        .onChange(of: selectedAlbumIDs) { _, _ in triggerEstimation() }
        .onChange(of: includeUnassigned) { _, _ in triggerEstimation() }
        .onChange(of: onlyEdited) { _, _ in triggerEstimation() }
        .onChange(of: selectedFormat) { _, _ in triggerEstimation() }
        .onChange(of: includeEditedInOriginal) { _, _ in triggerEstimation() }
        .onChange(of: compressTIFF) { _, _ in triggerEstimation() }
        .onChange(of: compressionQuality) { _, _ in triggerEstimation() }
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
                .sheet(isPresented: $showingAlbumPicker, onDismiss: {
                    triggerEstimation()
                }) {
                    AlbumSelectionSheet(albums: availableAlbums, selectedIDs: $selectedAlbumIDs)
                }
                if !hasNothingSelected {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            if isEstimatingSize {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Calcul de la sélection en cours...")
                            } else {
                                Image(systemName: "photo.on.rectangle")
                                Text(selectionSummaryText)
                                    .bold()
                            }
                        }
                        
                        if !isEstimatingSize {
                            HStack(spacing: 6) {
                                Image(systemName: "internaldrive")
                                Text("Poids total estimé : ~\(ByteCountFormatter.string(fromByteCount: estimatedBytes, countStyle: .file))")
                            }
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                
                if selectedFormat == .original {
                    Toggle("Inclure également la version retouchée", isOn: $includeEditedInOriginal)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                } else if selectedFormat.supportsQualitySlider {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Qualité")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(compressionQuality, format: .percent.precision(.fractionLength(0)))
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
                
                Toggle("Synchronisation miroir", isOn: $mirrorSyncEnabled)
                    .toggleStyle(.checkbox)
                Text("Place les fichiers retirés d'Apple Photos dans la Corbeille (si 0 erreur).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 20)
                
                Spacer(minLength: 0)
            }
            .padding(8)
        } label: {
            Label("Format & Fichiers", systemImage: "slider.horizontal.3")
                .font(.headline)
        }
    }
    
    private var destinationCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    selectFolder()
                } label: {
                    Label("Parcourir...", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .disabled(isExporting)

                VStack(alignment: .leading, spacing: 4) {
                    Text(destinationURL?.path ?? "Aucun dossier de destination sélectionné")
                        .font(.callout.weight(.medium))
                        .lineLimit(2)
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
            }
            .padding(8)
        } label: {
            Label("Destination", systemImage: "externaldrive.fill")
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
                    statusText = "Arrêt de l’exportation en cours…"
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
        let remainingBytes = availableDiskSpace(for: rootURL) ?? 0
        if remainingBytes < 2_000_000_000 {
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
        
        exportedCount = 0
        errorCount = 0
        validFileKeys.removeAll()
        FileNameRegistry.shared.resetCache()
        var errorLogs: [String] = []
        progress = 0
        var stoppedForDiskFull = false
        
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        let allAssets: PHFetchResult<PHAsset> = includeUnassigned ? PHAsset.fetchAssets(with: nil) : PHFetchResult<PHAsset>()
        
        var assetsInAlbums = Set<String>()
        var totalSteps = 0
        
        albums.enumerateObjects { collection, _, _ in
            let assets = PHAsset.fetchAssets(in: collection, options: nil)
            for k in 0..<assets.count {
                assetsInAlbums.insert(assets.object(at: k).localIdentifier)
            }
            if selectedAlbumIDs.contains(collection.localIdentifier) {
                totalSteps += assets.count
            }
        }
        
        if includeUnassigned {
            for k in 0..<allAssets.count {
                if !assetsInAlbums.contains(allAssets.object(at: k).localIdentifier) {
                    totalSteps += 1
                }
            }
        }
        
        var processed = 0
        let imageManager = PHImageManager.default()
        var syncedFolders: Set<URL> = []
        
        // 1. Exportation des albums
        for i in 0..<albums.count {
            if Task.isCancelled || stoppedForDiskFull { break }
            let album = albums.object(at: i)
            if !selectedAlbumIDs.contains(album.localIdentifier) { continue }
            
            let assets = PHAsset.fetchAssets(in: album, options: nil)
            let safeAlbumName = (album.localizedTitle ?? "Sans_titre")
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let albumFolder = rootURL.appendingPathComponent(safeAlbumName, isDirectory: true)
            syncedFolders.insert(albumFolder.standardizedFileURL)
            
            for j in 0..<assets.count {
                if Task.isCancelled { break }
                
                // Contrôle de sécurité toutes les 10 photos traitées
                if processed % 10 == 0,
                   let freeBytes = availableDiskSpace(for: rootURL),
                   freeBytes < 500_000_000 {
                    stoppedForDiskFull = true
                    break
                }
                let asset = assets.object(at: j)
                processed += 1
                progress = totalSteps > 0 ? min(1.0, Double(processed) / Double(totalSteps)) : 0
                
                if onlyEdited && !asset.hasAdjustments { continue }
                
                let fileKey: String
                do {
                    fileKey = try makeFileKey(for: asset, in: albumFolder)
                    validFileKeys.insert(fileKey)
                } catch {
                    errorCount += 1
                    errorLogs.append("[Album : \(safeAlbumName)] Registre des noms : \(error.localizedDescription)")
                    continue
                }
                
                statusText = "Album « \(safeAlbumName) » — Exportés : \(exportedCount)"
                if await exportSingleAsset(asset: asset, manager: imageManager, folder: albumFolder) != nil {
                    exportedCount += 1
                    if exportedCount % 25 == 0, let freeBytes = availableDiskSpace(for: rootURL) {
                        updateFreeSpaceLabel(bytes: freeBytes)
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
            for k in 0..<allAssets.count {
                if Task.isCancelled { break }
                
                // Contrôle de sécurité toutes les 10 photos traitées
                if processed % 10 == 0,
                   let freeBytes = availableDiskSpace(for: rootURL),
                   freeBytes < 500_000_000 {
                    stoppedForDiskFull = true
                    break
                }
                let asset = allAssets.object(at: k)
                if assetsInAlbums.contains(asset.localIdentifier) { continue }
                
                processed += 1
                progress = totalSteps > 0 ? min(1.0, Double(processed) / Double(totalSteps)) : 0
                
                if onlyEdited && !asset.hasAdjustments { continue }
                
                let year = asset.creationDate.map { Calendar.current.component(.year, from: $0) } ?? 0
                let yearFolderName = year > 0 ? "\(year)" : "Date_inconnue"
                let targetFolder = rootURL
                    .appendingPathComponent("Hors_Albums", isDirectory: true)
                    .appendingPathComponent(yearFolderName, isDirectory: true)
                syncedFolders.insert(targetFolder.standardizedFileURL)
                
                let fileKey: String
                do {
                    fileKey = try makeFileKey(for: asset, in: targetFolder)
                    validFileKeys.insert(fileKey)
                } catch {
                    errorCount += 1
                    errorLogs.append("[Hors album] Registre des noms : \(error.localizedDescription)")
                    continue
                }
                
                statusText = "Hors albums (\(yearFolderName)) — Exportés : \(exportedCount)"
                if await exportSingleAsset(asset: asset, manager: imageManager, folder: targetFolder) != nil {
                    exportedCount += 1
                    if exportedCount % 25 == 0, let freeBytes = availableDiskSpace(for: rootURL) {
                        updateFreeSpaceLabel(bytes: freeBytes)
                    }
                } else {
                    errorCount += 1
                    let dateStr = asset.creationDate?.formatted() ?? "Date inconnue"
                    let filename = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? asset.localIdentifier
                    errorLogs.append("[Hors album] Fichier : \(filename) | Date : \(dateStr)")
                }
            }
        }
        
        do {
            try FileNameRegistry.shared.save()
        } catch {
            errorCount += 1
            errorLogs.append("Erreur de sauvegarde du registre : \(error.localizedDescription)")
        }
        
        if !errorLogs.isEmpty {
            let logURL = rootURL.appendingPathComponent("erreurs_export.txt")
            try? errorLogs.joined(separator: "\n").write(to: logURL, atomically: true, encoding: .utf8)
        }
        
        if stoppedForDiskFull {
            statusText = "Arrêt d'urgence : disque presque plein (< 500 Mo). \(exportedCount) fichiers sauvegardés."
        } else if Task.isCancelled {
            statusText = "Exportation mise en pause : \(exportedCount) fichiers exportés (\(errorCount) erreurs)."
        } else {
            var mirrorInfo = ""
            if mirrorSyncEnabled {
                if errorCount == 0 {
                    statusText = "Synchronisation miroir en cours (nettoyage des fichiers obsolètes)..."
                    let keysSnapshot = validFileKeys
                    let foldersSnapshot = syncedFolders
                    let trashed = await Task.detached(priority: .utility) {
                        return Self.cleanOrphanedFiles(in: foldersSnapshot, validKeys: keysSnapshot)
                    }.value
                    mirrorInfo = trashed > 0 ? " • \(trashed) fichier(s) obsolète(s) mis à la corbeille" : " • Dossier synchronisé"
                } else {
                    mirrorInfo = " • Nettoyage miroir ignoré (erreurs détectées)"
                }
            }
            statusText = "Terminé : \(exportedCount) fichiers exportés (\(errorCount) erreurs)\(mirrorInfo)."
            NotificationManager.shared.sendExportFinishedNotification(
                exportedCount: exportedCount,
                destinationURL: rootURL
            )
        }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        updateFreeSpaceLabel(for: rootURL)
    }

    
    // MARK: - Helpers de nommage et d'écriture


    private func makeBaseName(for asset: PHAsset, in folder: URL) throws -> String {
        return try FileNameRegistry.shared.baseName(for: asset, in: folder)
    }

    private func makeFileKey(for asset: PHAsset, in folder: URL) throws -> String {
        let baseName = try makeBaseName(for: asset, in: folder)
        return folder.standardizedFileURL.path + "/" + baseName
    }
    
    private func matchesBaseName(_ fileName: String, baseName: String) -> Bool {
        return fileName.hasPrefix(baseName + ".") || fileName.hasPrefix(baseName + "_")
    }
    
    private func exportSingleAsset(asset: PHAsset, manager: PHImageManager, folder: URL) async -> String? {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let baseName = try makeBaseName(for: asset, in: folder)
            let fileKey = folder.standardizedFileURL.path + "/" + baseName
            
            if let existingFiles = try? FileManager.default.contentsOfDirectory(atPath: folder.path) {
                let matchingFiles = existingFiles.filter { matchesBaseName($0, baseName: baseName) }
                
                if !matchingFiles.isEmpty {
                    let needsEditedVersion = (selectedFormat == .original && includeEditedInOriginal && asset.hasAdjustments)
                    let hasEditedFile = matchingFiles.contains { $0.contains("_modifiee.") }
                    
                    if skipExistingFiles && (!needsEditedVersion || hasEditedFile) {
                        return fileKey
                    }
                    for file in matchingFiles {
                        try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
                    }
                }
            }
            
            var createdURLs: [URL] = []
            if asset.mediaType == .image {
                createdURLs = try await exportEditedImage(asset: asset, manager: manager, folder: folder, baseName: baseName)
                injectLocationIfMissing(of: asset, into: createdURLs)
            } else if asset.mediaType == .video {
                createdURLs = try await exportEditedVideo(asset: asset, manager: manager, folder: folder, baseName: baseName)
            } else {
                return nil
            }
            
            applyCreationDate(of: asset, to: createdURLs)
            return fileKey
        } catch {
            print("❌ Erreur export : \(error.localizedDescription) | Détails : \(error)")
            return nil
        }
    }
    private func exportEditedImage(asset: PHAsset, manager: PHImageManager, folder: URL, baseName: String) async throws -> [URL] {
        if selectedFormat == .original {
            return try await exportOriginalImageResources(asset: asset, folder: folder, baseName: baseName)
        }
        
        // Raccourci ultra-rapide : si la photo n'est pas retouchée et qu'elle est déjà au format cible (ex: JPEG -> JPEG),
        // on copie directement le fichier par flux sans passer par PHImageManager.
        if !asset.hasAdjustments,
           let targetType = selectedFormat.utType,
           let targetExt = selectedFormat.fileExtension {
            let resources = PHAssetResource.assetResources(for: asset)
            if let primaryResource = resources.first(where: { $0.type == .photo || $0.type == .alternatePhoto }),
               primaryResource.uniformTypeIdentifier == targetType.identifier {
                let fileURL = uniqueURL(in: folder, baseName: baseName, ext: targetExt)
                try await writePhotoResource(primaryResource, to: fileURL)
                return [fileURL]
            }
        }
        
        let options = PHImageRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        let currentFormat = selectedFormat
        let currentQuality = CGFloat(compressionQuality)
        let useTIFFCompression = compressTIFF
        
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[URL], Error>) in
            manager.requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                if let error = info?[PHImageErrorKey] as? Error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let imageData = data else {
                    continuation.resume(throwing: NSError(domain: "ExportError", code: 1))
                    return
                }
                do {
                    guard let targetType = currentFormat.utType,
                          let targetExt = currentFormat.fileExtension,
                          let convertedData = self.convertImagePreservingMetadata(
                            from: imageData,
                            to: targetType,
                            quality: currentFormat.supportsQualitySlider ? currentQuality : nil,
                            compressTIFF: useTIFFCompression
                          ) else {
                        throw NSError(domain: "ExportError", code: 4, userInfo: [NSLocalizedDescriptionKey: "Conversion d’image impossible."])
                    }
                    let fileURL = self.uniqueURL(in: folder, baseName: baseName, ext: targetExt)
                    try convertedData.write(to: fileURL, options: .atomic)
                    continuation.resume(returning: [fileURL])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func exportOriginalImageResources(asset: PHAsset, folder: URL, baseName: String) async throws -> [URL] {
        let resources = PHAssetResource.assetResources(for: asset)
        let originalResources = resources.filter { $0.type == .photo || $0.type == .alternatePhoto }
        let editedResource = resources.first { $0.type == .fullSizePhoto }
        var jobs: [(PHAssetResource, String)] = []
        if includeEditedInOriginal, asset.hasAdjustments, let editedResource {
            jobs.append((editedResource, "_modifiee"))
            for (index, resource) in originalResources.enumerated() {
                jobs.append((resource, originalResources.count > 1 ? "_originale_\(index + 1)" : "_originale"))
            }
        } else {
            for (index, resource) in originalResources.enumerated() {
                jobs.append((resource, originalResources.count > 1 ? "_\(index + 1)" : ""))
            }
        }
        if let pairedVideo = resources.first(where: { $0.type == .pairedVideo }) {
            jobs.append((pairedVideo, "_live"))
        }
        guard !jobs.isEmpty else {
            throw NSError(domain: "ExportError", code: 5, userInfo: [NSLocalizedDescriptionKey: "Aucune ressource photo originale disponible."])
        }
        var writtenURLs: [URL] = []
        for (resource, suffix) in jobs {
            let ext = URL(fileURLWithPath: resource.originalFilename).pathExtension
            let safeExt = ext.isEmpty ? "jpg" : ext
            let target = uniqueURL(in: folder, baseName: baseName + suffix, ext: safeExt)
            try await writePhotoResource(resource, to: target)
            writtenURLs.append(target)
        }
        return writtenURLs
    }
    private func writePhotoResource(_ resource: PHAssetResource, to url: URL) async throws {
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: options) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    private func exportEditedVideo(asset: PHAsset, manager: PHImageManager, folder: URL, baseName: String) async throws -> [URL] {
        if selectedFormat == .original {
            return try await exportOriginalVideoResources(asset: asset, folder: folder, baseName: baseName)
        }
        
        let options = PHVideoRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        
        do {
            let exportSession = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<AVAssetExportSession, Error>) in
                manager.requestExportSession(forVideo: asset, options: options, exportPreset: AVAssetExportPresetHighestQuality) { session, info in
                    if let error = info?[PHImageErrorKey] as? Error {
                        continuation.resume(throwing: error)
                    } else if let session {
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
                nonisolated(unsafe) let session = exportSession
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    session.exportAsynchronously {
                        if session.status == .completed {
                            continuation.resume()
                        } else {
                            continuation.resume(throwing: session.error ?? NSError(domain: "ExportError", code: 3))
                        }
                    }
                }
            }
            return [fileURL]
        } catch {
            // Si AVFoundation ne sait pas décoder un vieux format (ex: .AVI), on copie le fichier brut
            return try await exportOriginalVideoResources(asset: asset, folder: folder, baseName: baseName)
        }
    }
    
    private func exportOriginalVideoResources(asset: PHAsset, folder: URL, baseName: String) async throws -> [URL] {
        let resources = PHAssetResource.assetResources(for: asset)
        let original = resources.first { $0.type == .video }
        let edited = resources.first { $0.type == .fullSizeVideo }
        var jobs: [(PHAssetResource, String)] = []
        if includeEditedInOriginal, asset.hasAdjustments, let edited {
            jobs.append((edited, "_modifiee"))
            if let original { jobs.append((original, "_originale")) }
        } else if let original {
            jobs.append((original, ""))
        }
        guard !jobs.isEmpty else {
            throw NSError(domain: "ExportError", code: 6, userInfo: [NSLocalizedDescriptionKey: "Aucune ressource vidéo originale disponible."])
        }
        var writtenURLs: [URL] = []
        for (resource, suffix) in jobs {
            let ext = URL(fileURLWithPath: resource.originalFilename).pathExtension
            let target = uniqueURL(in: folder, baseName: baseName + suffix, ext: ext.isEmpty ? "mov" : ext)
            try await writePhotoResource(resource, to: target)
            writtenURLs.append(target)
        }
        return writtenURLs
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
    
    private func applyCreationDate(of asset: PHAsset, to urls: [URL]) {
        guard let creationDate = asset.creationDate else { return }
        let attributes: [FileAttributeKey: Any] = [
            .creationDate: creationDate,
            .modificationDate: creationDate
        ]
        for url in urls {
            try? FileManager.default.setAttributes(attributes, ofItemAtPath: url.path)
        }
    }
    
    private func makeGPSDictionary(from location: CLLocation) -> [CFString: Any] {
        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        
        var gpsDict: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: abs(lat),
            kCGImagePropertyGPSLatitudeRef: lat >= 0 ? "N" : "S",
            kCGImagePropertyGPSLongitude: abs(lon),
            kCGImagePropertyGPSLongitudeRef: lon >= 0 ? "E" : "W"
        ]
        
        if location.verticalAccuracy >= 0 {
            let alt = location.altitude
            gpsDict[kCGImagePropertyGPSAltitude] = abs(alt)
            gpsDict[kCGImagePropertyGPSAltitudeRef] = alt >= 0 ? 0 : 1
        }
        return gpsDict
    }
    
    private func injectLocationIfMissing(of asset: PHAsset, into urls: [URL]) {
        guard let location = asset.location else { return }
        
        for url in urls {
            let ext = url.pathExtension.lowercased()
            // On ne modifie pas les vidéos ni les fichiers RAW/DNG
            guard ["jpg", "jpeg", "heic", "tiff", "tif", "png"].contains(ext) else { continue }
            
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let uti = CGImageSourceGetType(source) else { continue }
            
            let existingProps = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
            // Si le fichier possède déjà des coordonnées GPS EXIF, on ne touche à rien
            if let existingGPS = existingProps[kCGImagePropertyGPSDictionary] as? [CFString: Any],
               existingGPS[kCGImagePropertyGPSLatitude] != nil {
                continue
            }
            
            var updatedProps = existingProps
            updatedProps[kCGImagePropertyGPSDictionary] = makeGPSDictionary(from: location)
            
            // Création dans le dossier temporaire local du Mac (rapide et compatible ExFAT/SMB)
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString).\(ext)")
            
            guard let destination = CGImageDestinationCreateWithURL(tempURL as CFURL, uti, 1, nil) else { continue }
            
            // Copie les données image sans recompression en appliquant les métadonnées EXIF/GPS
            CGImageDestinationAddImageFromSource(destination, source, 0, updatedProps as CFDictionary)
            
            if CGImageDestinationFinalize(destination), FileManager.default.fileExists(atPath: tempURL.path) {
                do {
                    try FileManager.default.removeItem(at: url)
                    try FileManager.default.moveItem(at: tempURL, to: url)
                } catch {
                    try? FileManager.default.removeItem(at: tempURL)
                }
            } else {
                try? FileManager.default.removeItem(at: tempURL)
            }
        }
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
        loaded.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        await MainActor.run {
            self.availableAlbums = loaded
        }
    }
    
    nonisolated static func cleanOrphanedFiles(in targetFolders: Set<URL>, validKeys: Set<String>) -> Int {
        let fileManager = FileManager.default
        var trashedCount = 0
        
        for folder in targetFolders {
            guard let files = try? fileManager.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            
            for fileURL in files {
                let resourceValues = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
                if resourceValues?.isRegularFile == true {
                    let folderPath = folder.standardizedFileURL.path
                    let fileName = fileURL.lastPathComponent
                    let fullPath = folderPath + "/" + fileName
                    
                    let isValid = validKeys.contains { key in
                        fullPath.hasPrefix(key + ".") || fullPath.hasPrefix(key + "_")
                    }
                    
                    if !isValid {
                        do {
                            try fileManager.trashItem(at: fileURL, resultingItemURL: nil)
                            trashedCount += 1
                        } catch {
                            print("Erreur mise à la corbeille : \(fileURL.lastPathComponent)")
                        }
                    }
                }
            }
        }
        return trashedCount
    }
    
    private func triggerEstimation() {
        estimationTask?.cancel()
        if hasNothingSelected {
            estimatedMediaCount = 0
            estimatedBytes = 0
            isEstimatingSize = false
            return
        }
        
        isEstimatingSize = true
        let albumsSnapshot = selectedAlbumIDs
        let unassignedSnapshot = includeUnassigned
        let editedOnlySnapshot = onlyEdited
        let formatSnapshot = selectedFormat
        let includeEditedOrigSnapshot = includeEditedInOriginal
        let compressTIFFSnapshot = compressTIFF
        let qualitySnapshot = compressionQuality
        
        estimationTask = Task.detached(priority: .utility) {
            let result = Self.computeSelectionEstimate(
                selectedAlbumIDs: albumsSnapshot,
                includeUnassigned: unassignedSnapshot,
                onlyEdited: editedOnlySnapshot,
                format: formatSnapshot,
                includeEditedInOriginal: includeEditedOrigSnapshot,
                compressTIFF: compressTIFFSnapshot,
                quality: qualitySnapshot
            )
            if !Task.isCancelled {
                await MainActor.run {
                    self.estimatedMediaCount = result.count
                    self.estimatedBytes = result.bytes
                    self.isEstimatingSize = false
                }
            }
        }
    }
    
    nonisolated static func computeSelectionEstimate(
        selectedAlbumIDs: Set<String>,
        includeUnassigned: Bool,
        onlyEdited: Bool,
        format: ImageExportFormat,
        includeEditedInOriginal: Bool,
        compressTIFF: Bool,
        quality: Double
    ) -> (count: Int, bytes: Int64) {
        var totalCount = 0
        var totalBytes: Int64 = 0
        var assetsInAlbums = Set<String>()
        
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        
        func accumulateSize(for asset: PHAsset) {
            if onlyEdited && !asset.hasAdjustments { return }
            totalCount += 1
            
            // 1. Mode ORIGINAL : lecture de la taille réelle exacte sur le disque/iCloud
            if format == .original {
                let resources = PHAssetResource.assetResources(for: asset)
                for resource in resources {
                    let size = (resource.value(forKey: "fileSize") as? Int64) ?? 0
                    if resource.type == .fullSizePhoto || resource.type == .fullSizeVideo {
                        if includeEditedInOriginal && asset.hasAdjustments {
                            totalBytes += size
                        }
                    } else if resource.type == .photo || resource.type == .alternatePhoto || resource.type == .video || resource.type == .pairedVideo {
                        totalBytes += size
                    }
                }
                return
            }
            
            // 2. Autres formats (JPEG, HEIC, TIFF, PNG) : estimation instantanée par pixels/durée
            let pixels = Double(max(1, asset.pixelWidth * asset.pixelHeight))
            if asset.mediaType == .video {
                totalBytes += Int64(max(1.0, asset.duration) * 3_500_000) // ~3,5 Mo/s (plus réaliste pour la 4K)
            } else if asset.mediaType == .image {
                let bytesPerPixel: Double
                switch format {
                case .jpeg:
                     // Passe de ~0.12 (à 50%) à ~0.32 (à 100%), soit ~0.29 à 95%
                     bytesPerPixel = 0.10 + pow(quality, 2) * 0.22
                 case .heic:
                     // Passe de ~0.07 (à 50%) à ~0.20 (à 100%), soit ~0.18 à 95%
                     bytesPerPixel = 0.05 + pow(quality, 2) * 0.15
                 case .tiff:
                     bytesPerPixel = compressTIFF ? 1.45 : 3.00
                 case .png:
                     bytesPerPixel = 1.05
                 case .original:
                     bytesPerPixel = 0.35
                }
                totalBytes += Int64(pixels * bytesPerPixel)
            }
        }
        
        for i in 0..<albums.count {
            if Task.isCancelled { return (0, 0) }
            let album = albums.object(at: i)
            let assets = PHAsset.fetchAssets(in: album, options: nil)
            let isSelected = selectedAlbumIDs.contains(album.localIdentifier)
            
            for j in 0..<assets.count {
                if Task.isCancelled { return (0, 0) }
                let asset = assets.object(at: j)
                if includeUnassigned {
                    assetsInAlbums.insert(asset.localIdentifier)
                }
                if isSelected {
                    accumulateSize(for: asset)
                }
            }
        }
        
        if includeUnassigned {
            let allAssets = PHAsset.fetchAssets(with: nil)
            for k in 0..<allAssets.count {
                if Task.isCancelled { return (0, 0) }
                let asset = allAssets.object(at: k)
                if !assetsInAlbums.contains(asset.localIdentifier) {
                    accumulateSize(for: asset)
                }
            }
        }
        
        return (totalCount, totalBytes)
    }
}


// MARK: - Registre permanent des noms de fichiers

// MARK: - Registre permanent des noms de fichiers

final class FileNameRegistry {
    static let shared = FileNameRegistry()

    private var assignedNames: [String: String] = [:]
    private var folderFilesCache: [String: Set<String>] = [:]
    private let registryURL: URL
    private let lock = NSLock()
    private var loadError: Error?

    private init() {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!

        let appFolder = appSupport.appendingPathComponent(
            "PhotoLibraryExporter",
            isDirectory: true
        )

        registryURL = appFolder.appendingPathComponent("export_names.json")

        if FileManager.default.fileExists(atPath: registryURL.path) {
            do {
                let data = try Data(contentsOf: registryURL)
                assignedNames = try JSONDecoder().decode(
                    [String: String].self,
                    from: data
                )
            } catch {
                // Ne surtout pas repartir avec un registre vide :
                // cela pourrait modifier les noms déjà attribués.
                loadError = error
            }
        }
    }

    func baseName(for asset: PHAsset, in folder: URL) throws -> String {
        lock.lock()
        defer { lock.unlock() }

        if let loadError {
            throw loadError
        }

        let folderPath = folder.standardizedFileURL.path
        let assetKey = "\(folderPath)|\(asset.localIdentifier)"

        let datePrefix: String
        if let date = asset.creationDate {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd_HH'h'mm'm'ss"
            datePrefix = formatter.string(from: date)
        } else {
            datePrefix = "0000-00-00_00h00m00"
        }

        // Conserve le nom existant uniquement si la date n'a pas été modifiée dans Apple Photos.
        if let existing = assignedNames[assetKey], existing.hasPrefix(datePrefix + "_") {
            return existing
        }

        // Noms déjà attribués dans ce dossier pour cette seconde.
        let folderPrefix = "\(folderPath)|"
        let dateNamePrefix = datePrefix + "_"

        let usedNames = Set(
            assignedNames
                .filter { $0.key.hasPrefix(folderPrefix) }
                .map { $0.value }
                .filter { $0.hasPrefix(dateNamePrefix) }
        )

        // Chargement unique du contenu du dossier dans le cache mémoire.
        let existingFiles: Set<String>
        if let cached = folderFilesCache[folderPath] {
            existingFiles = cached
        } else {
            let filesOnDisk: [String]
            if FileManager.default.fileExists(atPath: folder.path) {
                filesOnDisk = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            } else {
                filesOnDisk = []
            }
            let setOnDisk = Set(filesOnDisk)
            folderFilesCache[folderPath] = setOnDisk
            existingFiles = setOnDisk
        }

        // Recherche du plus petit numéro disponible (01, 02, 03...).
        var index = 1
        var candidate: String

        repeat {
            candidate = String(format: "%@_%02d", datePrefix, index)
            index += 1
        } while usedNames.contains(candidate)
            || existingFiles.contains {
                $0 == candidate
                    || $0.hasPrefix(candidate + ".")
                    || $0.hasPrefix(candidate + "_")
            }

        // Attribution, mise à jour du cache et sauvegarde immédiate.
        assignedNames[assetKey] = candidate
        folderFilesCache[folderPath, default: []].insert(candidate)

        do {
            try saveLocked()
        } catch {
            assignedNames.removeValue(forKey: assetKey)
            folderFilesCache[folderPath]?.remove(candidate)
            throw error
        }

        return candidate
    }

    func resetCache() {
        lock.lock()
        defer { lock.unlock() }
        folderFilesCache.removeAll()
    }

    func save() throws {
        lock.lock()
        defer { lock.unlock() }

        if let loadError {
            throw loadError
        }

        try saveLocked()
    }

    private func saveLocked() throws {
        let folder = registryURL.deletingLastPathComponent()

        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )

        let data = try JSONEncoder().encode(assignedNames)

        try data.write(
            to: registryURL,
            options: .atomic
        )
    }
}

// MARK: - Fenêtre de sélection des albums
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
