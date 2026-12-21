import SwiftUI
import Photos
import AppKit
import CryptoKit
import UniformTypeIdentifiers


// MARK: - Modèles de Diagnostic
enum DiagnosticCategory: String, CaseIterable, Identifiable {
    case emptyAlbums = "Albums vides"
    case orphanAssets = "Photos hors albums"
    case duplicates = "Doublons potentiels"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .emptyAlbums: return "folder.badge.minus"
        case .orphanAssets: return "photo.badge.exclamationmark"
        case .duplicates: return "square.on.square"
        }
    }
}

struct EmptyAlbumItem: Identifiable {
    let id: String
    let title: String
    let collection: PHAssetCollection
}

struct DiagnosticAssetItem: Identifiable {
    let id: String
    let filename: String
    let creationDate: Date
    let dimensions: String
    let fileSize: Int64
    let isVideo: Bool
    let asset: PHAsset
    var albumNames: String = ""
    var isProtected: Bool = false
    var duplicateGroupHint: String = ""
}

// MARK: - Miniature PhotoKit asynchrone
struct AssetThumbnailView: View {
    let asset: PHAsset
    @State private var image: NSImage?
    
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: asset.mediaType == .video ? "video" : "photo")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 38, height: 38)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .task(id: asset.localIdentifier) {
            await loadThumbnail()
        }
    }
    
    private func loadThumbnail() async {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        
        let targetSize = CGSize(width: 76, height: 76)
        await withCheckedContinuation { continuation in
            var resumed = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: options
            ) { nsImage, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if let nsImage {
                    Task { @MainActor in
                        self.image = nsImage
                    }
                }
                if !isDegraded && !resumed {
                    resumed = true
                    continuation.resume()
                }
            }
        }
    }
}

// MARK: - Vue Principale de Diagnostic
struct DiagnosticContentView: View {
    // Catégorie active
    @State private var selectedCategory: DiagnosticCategory = .emptyAlbums
    
    // Résultats de l'analyse
    @State private var emptyAlbums: Array<EmptyAlbumItem> = Array()
    @State private var orphanAssets: Array<DiagnosticAssetItem> = Array()
    @State private var duplicateAssets: Array<DiagnosticAssetItem> = Array()
    @State private var allAlbums: Array<AlbumItem> = Array()
    
    // Sélections
    @State private var selectedEmptyAlbumIDs: Set<String> = Set()
    @State private var selectedOrphanIDs: Set<String> = Set()
    @State private var selectedDuplicateIDs: Set<String> = Set()
    
    // Action rapide pour les orphelins
    @State private var targetAlbumForOrphansID: String = ""
    @State private var newOrphanAlbumName: String = ""
    @State private var selectedOrphanYear: String = "Toutes"
    @State private var renameOrphansOnAssign: Bool = false
    
    private var availableOrphanYears: Array<String> {
        let calendar = Calendar.current
        let years = Set(orphanAssets.compactMap { item -> String? in
            guard item.creationDate != Date.distantPast else { return nil }
            return String(calendar.component(.year, from: item.creationDate))
        })
        return years.sorted(by: >)
    }
    
    private var filteredOrphanAssets: Array<DiagnosticAssetItem> {
        guard selectedOrphanYear != "Toutes" else { return orphanAssets }
        let calendar = Calendar.current
        return orphanAssets.filter { item in
            guard item.creationDate != Date.distantPast else { return false }
            return String(calendar.component(.year, from: item.creationDate)) == selectedOrphanYear
        }
    }
    
    // État d'exécution
    @State private var isScanning: Bool = false
    @State private var actionProgress: Double? = nil
    @State private var hasScannedOnce: Bool = false
    @State private var statusText: String = "Cliquez sur « Analyser la photothèque » pour lancer l'audit."
    @State private var isError: Bool = false
    
    private let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "dd/MM/yyyy HH:mm"
        return df
    }()
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                // COLONNE DE GAUCHE : Synthèse & Navigation
                VStack(alignment: .leading, spacing: 16) {
                    Label("Santé de la photothèque", systemImage: "stethoscope")
                        .font(.headline)
                    
                    Button {
                        runAudit()
                    } label: {
                        HStack {
                            if isScanning {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Analyse en cours...")
                            } else {
                                Label("Analyser la photothèque", systemImage: "magnifyingglass")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(isScanning)
                    
                    Button {
                        exportAuditReportCSV()
                    } label: {
                        Label("Exporter le rapport CSV", systemImage: "tablecells")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(!hasScannedOnce || isScanning || (emptyAlbums.isEmpty && orphanAssets.isEmpty && duplicateAssets.isEmpty))
                    
                    Divider()
                    
                    // 3 cartes de synthèse cliquables
                    VStack(spacing: 10) {
                        summaryCard(
                            category: .emptyAlbums,
                            count: emptyAlbums.count,
                            subtitle: "Albums sans aucun média"
                        )
                        
                        summaryCard(
                            category: .orphanAssets,
                            count: orphanAssets.count,
                            subtitle: "Médias hors de tout album"
                        )
                        
                        summaryCard(
                            category: .duplicates,
                            count: duplicateAssets.count,
                            subtitle: "Copies identiques détectées"
                        )
                    }
                    
                    Spacer()
                    
                    // Rappel sécurité Apple Photos
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.secondary)
                        Text("Les médias supprimés restent récupérables 30 jours dans « Supprimés récemment » d'Apple Photos.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                }
                .padding(18)
                .frame(width: 340)
                .background(.ultraThinMaterial)
                
                Divider()
                
                // COLONNE DE DROITE : Détails & Actions sur la catégorie choisie
                VStack(alignment: .leading, spacing: 12) {
                    rightHeaderView
                        .padding(.horizontal, 18)
                        .padding(.top, 18)
                    
                    if !hasScannedOnce && !isScanning {
                        ContentUnavailableView(
                            "Aucun audit effectué",
                            systemImage: "checklist",
                            description: Text("Lancez une analyse à gauche pour repérer les albums vides, les photos hors albums et les doublons.")
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        switch selectedCategory {
                        case .emptyAlbums:
                            emptyAlbumsListView
                            
                        case .orphanAssets:
                            assetsListView(
                                items: filteredOrphanAssets,
                                selectedIDs: $selectedOrphanIDs,
                                emptyTitle: "Aucune photo orpheline",
                                emptyDescription: "Aucune photo hors album trouvée pour ce filtre."
                            )
                            .id(selectedOrphanYear)
                            .onChange(of: selectedOrphanYear) { _, _ in
                                selectedOrphanIDs.removeAll()
                            }
                            
                        case .duplicates:
                            assetsListView(
                                items: duplicateAssets,
                                selectedIDs: $selectedDuplicateIDs,
                                emptyTitle: "Aucun doublon détecté",
                                emptyDescription: "Aucun fichier en double n'a été trouvé dans votre photothèque."
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            
            Divider()
            
            // BARRE DU BAS : Statut + Progression ou Boutons d'action
            HStack(spacing: 12) {
                Text(statusText)
                    .font(.subheadline)
                    .foregroundStyle(isError ? .red : .secondary)
                    .lineLimit(1)
                
                Spacer()
                
                if let actionProgress {
                    HStack(spacing: 10) {
                        ProgressView(value: actionProgress)
                            .progressViewStyle(.linear)
                            .frame(width: 240)
                        
                        Text(actionProgress, format: .percent.precision(.fractionLength(0)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                } else {
                    bottomActionButtons
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }
    
    // MARK: - Sous-vues
    private func summaryCard(category: DiagnosticCategory, count: Int, subtitle: String) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            selectedCategory = category
        } label: {
            HStack(spacing: 12) {
                Image(systemName: category.icon)
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: 26)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(hasScannedOnce ? "\(count)" : "—")
                    .font(.headline.monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        isSelected ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.15),
                        in: Capsule()
                    )
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.secondary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
    
    private var rightHeaderView: some View {
        HStack {
            Label(selectedCategory.rawValue, systemImage: selectedCategory.icon)
                .font(.headline)
            
            Spacer()
            
            switch selectedCategory {
            case .emptyAlbums:
                if !emptyAlbums.isEmpty {
                    Button("Tout") { selectedEmptyAlbumIDs = Set(emptyAlbums.map { $0.id }) }
                        .controlSize(.small)
                    Button("Aucun") { selectedEmptyAlbumIDs.removeAll() }
                        .controlSize(.small)
                }
            case .orphanAssets:
                if !orphanAssets.isEmpty {
                    Picker("Année :", selection: $selectedOrphanYear) {
                        Text("Toutes les années (" + String(orphanAssets.count) + ")").tag("Toutes")
                        Divider()
                        ForEach(availableOrphanYears, id: \.self) { year in
                            Text(year).tag(year)
                        }
                    }
                    .frame(width: 195)
                    
                    Button("Tout") {
                        selectedOrphanIDs = Set(filteredOrphanAssets.map { $0.id })
                    }
                    .controlSize(.small)
                    
                    Button("Aucun") {
                        selectedOrphanIDs.removeAll()
                    }
                    .controlSize(.small)
                }
            case .duplicates:
                if !duplicateAssets.isEmpty {
                    Button("Tout") { selectedDuplicateIDs = Set(duplicateAssets.map { $0.id }) }
                        .controlSize(.small)
                    Button("Aucun") { selectedDuplicateIDs.removeAll() }
                        .controlSize(.small)
                }
            }
        }
    }
    
    private var emptyAlbumsListView: some View {
        Group {
            if emptyAlbums.isEmpty {
                ContentUnavailableView(
                    "Aucun album vide",
                    systemImage: "checkmark.circle",
                    description: Text("Tous vos albums contiennent au moins un élément.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(emptyAlbums) { album in
                    HStack {
                        Toggle(isOn: Binding(
                            get: { selectedEmptyAlbumIDs.contains(album.id) },
                            set: { isSelected in
                                if isSelected { selectedEmptyAlbumIDs.insert(album.id) }
                                else { selectedEmptyAlbumIDs.remove(album.id) }
                            }
                        )) {
                            Label(album.title, systemImage: "folder")
                        }
                        .toggleStyle(.checkbox)
                        Spacer()
                        Text("0 élément")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }
        }
    }
    
    private func assetsListView(
        items: Array<DiagnosticAssetItem>,
        selectedIDs: Binding<Set<String>>,
        emptyTitle: String,
        emptyDescription: String
    ) -> some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    emptyTitle,
                    systemImage: "checkmark.circle",
                    description: Text(emptyDescription)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(items) { item in
                    DiagnosticAssetRowView(
                        item: item,
                        isSelected: Binding(
                            get: { selectedIDs.wrappedValue.contains(item.id) },
                            set: { isSelected in
                                if isSelected { selectedIDs.wrappedValue.insert(item.id) }
                                else { selectedIDs.wrappedValue.remove(item.id) }
                            }
                        ),
                        dateFormatter: dateFormatter
                    )
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }
        }
    }
    @ViewBuilder
    
    private var bottomActionButtons: some View {
        switch selectedCategory {
        case .emptyAlbums:
            Button(role: .destructive) {
                deleteSelectedEmptyAlbums()
            } label: {
                Label("Supprimer les albums vides (\(selectedEmptyAlbumIDs.count))", systemImage: "trash")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(selectedEmptyAlbumIDs.isEmpty || isScanning)
            
        case .orphanAssets:
            Picker("Album cible :", selection: $targetAlbumForOrphansID) {
                Text("+ Nouvel album...").tag("__NEW__")
                if !allAlbums.isEmpty {
                    Divider()
                    ForEach(allAlbums) { album in
                        Text(album.title).tag(album.id)
                    }
                }
            }
            .frame(width: 185)
            
            if targetAlbumForOrphansID == "__NEW__" {
                TextField("Nom de l'album...", text: $newOrphanAlbumName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
            }
            
            Toggle("Renommer le titre", isOn: $renameOrphansOnAssign)
                .toggleStyle(.checkbox)
                .help("Applique le titre chronologique AAAA-MM-JJ_HHhMMmSS_01 dans Apple Photos")
            
            Button {
                assignOrphansToAlbum()
            } label: {
                Label("Ranger (" + String(selectedOrphanIDs.count) + ")", systemImage: "folder.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .disabled(
                selectedOrphanIDs.isEmpty ||
                targetAlbumForOrphansID.isEmpty ||
                (targetAlbumForOrphansID == "__NEW__" && newOrphanAlbumName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ||
                isScanning
            )
            
            Button(role: .destructive) {
                deleteAssets(ids: selectedOrphanIDs, isDuplicateAction: false)
            } label: {
                Label("Supprimer (" + String(selectedOrphanIDs.count) + ")", systemImage: "trash")
            }
            .disabled(selectedOrphanIDs.isEmpty || isScanning)
            
        case .duplicates:
            Button(role: .destructive) {
                deleteAssets(ids: selectedDuplicateIDs, isDuplicateAction: true)
            } label: {
                Label("Supprimer les doublons sélectionnés (\(selectedDuplicateIDs.count))", systemImage: "trash")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(selectedDuplicateIDs.isEmpty || isScanning)
        }
    }
    
    // MARK: - Logique d'audit PhotoKit
    private func runAudit() {
        isScanning = true
        isError = false
        statusText = "Analyse des albums et des médias en cours..."
        Task.detached(priority: .userInitiated) {
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard status == .authorized || status == .limited else {
                await MainActor.run {
                    self.isScanning = false
                    self.isError = true
                    self.statusText = "Accès à la photothèque refusé."
                }
                return
            }
            // 1. Analyse des albums (vides + collecte des IDs classés)
            var foundEmptyAlbums: Array<EmptyAlbumItem> = Array()
            var allFoundAlbums: Array<AlbumItem> = Array()
            var assignedAssetIDs: Set<String> = Set()
            var assetAlbumNamesMap: Dictionary<String, Array<String>> = Dictionary()
            let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
            userAlbums.enumerateObjects { collection, _, _ in
                let assets = PHAsset.fetchAssets(in: collection, options: nil)
                let title = collection.localizedTitle ?? "Sans titre"
                
                // Gardez UNIQUEMENT celui-ci :
                allFoundAlbums.append(AlbumItem(
                    id: collection.localIdentifier,
                    title: title,
                    count: assets.count,
                    collection: collection
                ))
                
                if assets.count == 0 {
                    foundEmptyAlbums.append(EmptyAlbumItem(
                        id: collection.localIdentifier,
                        title: title,
                        collection: collection
                    ))
                } else {
                    // 👈 Assurez-vous qu'il n'y a PLUS de nonEmptyAlbums.append(...) ici !
                    assets.enumerateObjects { asset, _, _ in
                        assignedAssetIDs.insert(asset.localIdentifier)
                        var names = assetAlbumNamesMap.removeValue(forKey: asset.localIdentifier) ?? Array()
                        names.append(title)
                        assetAlbumNamesMap.updateValue(names, forKey: asset.localIdentifier)
                    }
                }
            }
            
            foundEmptyAlbums.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            allFoundAlbums.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            // 2. Analyse de tous les médias (orphelins + signatures pour doublons)
            var foundOrphans: Array<DiagnosticAssetItem> = Array()
            var signatureGroups: Dictionary<String, Array<DiagnosticAssetItem>> = Dictionary()
            let allAssetsFetch = PHAsset.fetchAssets(with: nil)
            allAssetsFetch.enumerateObjects { asset, _, _ in
                let resources = PHAssetResource.assetResources(for: asset)
                let primaryResource = resources.first
                let filename = primaryResource?.originalFilename ?? "Inconnu"
                let fileSize = (primaryResource?.value(forKey: "fileSize") as? Int64) ?? 0
                let dims = "\(asset.pixelWidth)×\(asset.pixelHeight)"
                let albumsList = assetAlbumNamesMap[asset.localIdentifier] ?? Array()
                let albumLabel = albumsList.isEmpty ? "Hors album" : "Album : " + albumsList.joined(separator: ", ")
                let hasEdits = resources.contains { $0.type == .adjustmentData }
                let protected = asset.isFavorite || hasEdits
                
                let item = DiagnosticAssetItem(
                    id: asset.localIdentifier,
                    filename: filename,
                    creationDate: asset.creationDate ?? Date.distantPast,
                    dimensions: dims,
                    fileSize: fileSize,
                    isVideo: asset.mediaType == .video,
                    asset: asset,
                    albumNames: albumLabel,
                    isProtected: protected
                )
                // Est-ce un orphelin ?
                if !assignedAssetIDs.contains(asset.localIdentifier) {
                    foundOrphans.append(item)
                }
                // Signature de doublon : dimensions + taille exacte + durée arrondie
                if fileSize > 0 {
                    let durationKey = Int(asset.duration.rounded())
                    let sig = "\(asset.mediaType.rawValue)_\(asset.pixelWidth)x\(asset.pixelHeight)_\(fileSize)_\(durationKey)"
                    var group = signatureGroups.removeValue(forKey: sig) ?? Array()
                    group.append(item)
                    signatureGroups.updateValue(group, forKey: sig)
                }
            }
            // 3. Vérification cryptographique (SHA-256) sur les candidats de même taille/dimensions
            var foundDuplicates: Array<DiagnosticAssetItem> = Array()
            var preselectedDuplicateIDs: Set<String> = Set()
            
            for (_, group) in signatureGroups where group.count > 1 {
                // Regrouper uniquement ceux qui ont EXACTEMENT le même contenu binaire (SHA-256)
                var exactHashGroups: Dictionary<String, Array<DiagnosticAssetItem>> = Dictionary()
                
                for candidate in group {
                    if let hash = await computeAssetSHA256(asset: candidate.asset) {
                        var exactGroup = exactHashGroups.removeValue(forKey: hash) ?? Array()
                        exactGroup.append(candidate)
                        exactHashGroups.updateValue(exactGroup, forKey: hash)
                    }
                }
                
                for (_, exactGroup) in exactHashGroups where exactGroup.count > 1 {
                    let sortedGroup = exactGroup.sorted { a, b in
                        let aInAlbum = (a.albumNames != "Hors album")
                        let bInAlbum = (b.albumNames != "Hors album")
                        if aInAlbum != bInAlbum {
                            return aInAlbum
                        }
                        return a.creationDate < b.creationDate
                    }
                    
                    let keeperName = sortedGroup.first?.filename ?? ""
                    for (index, var dupItem) in sortedGroup.enumerated() {
                        if index == 0 {
                            dupItem.duplicateGroupHint = dupItem.isProtected ? "Original (Favori/Retouché) conservé" : "Original conservé"
                        } else if dupItem.isProtected {
                            dupItem.duplicateGroupHint = "Copie conservée (Favori/Retouché)"
                        } else {
                            dupItem.duplicateGroupHint = "Copie de " + keeperName
                            preselectedDuplicateIDs.insert(dupItem.id)
                        }
                        foundDuplicates.append(dupItem)
                    }
                }
            }
            foundOrphans.sort { $0.creationDate > $1.creationDate }
            let finalEmpty = foundEmptyAlbums
            let finalOrphans = foundOrphans
            let finalDuplicates = foundDuplicates
            let finalPreselectedDups = preselectedDuplicateIDs
            let finalAlbums = allFoundAlbums
            await MainActor.run {
                self.emptyAlbums = finalEmpty
                self.orphanAssets = finalOrphans
                self.duplicateAssets = finalDuplicates
                self.allAlbums = finalAlbums
                if self.targetAlbumForOrphansID.isEmpty {
                    self.targetAlbumForOrphansID = finalAlbums.first?.id ?? "__NEW__"
                }
                self.selectedEmptyAlbumIDs = Set(finalEmpty.map { $0.id })
                self.selectedOrphanIDs.removeAll()
                self.selectedOrphanYear = "Toutes"
                self.selectedDuplicateIDs = finalPreselectedDups
                self.isScanning = false
                self.hasScannedOnce = true
                self.statusText = "Audit terminé : \(finalEmpty.count) album(s) vide(s), \(finalOrphans.count) orphelin(s), \(finalPreselectedDups.count) doublon(s) en trop."
            }
        }
    }
    
    private func computeAssetSHA256(asset: PHAsset) async -> String? {
        guard let resource = PHAssetResource.assetResources(for: asset).first else { return nil }
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = false // Ignore les fichiers non téléchargés d'iCloud pour rester rapide
        
        return await withCheckedContinuation { continuation in
            var hasher = SHA256()
            var bytesHashed = 0
            let maxBytesToHash = 2_097_152 // 2 Mo suffisent largement
            
            PHAssetResourceManager.default().requestData(for: resource, options: options) { chunk in
                if bytesHashed < maxBytesToHash {
                    let remaining = maxBytesToHash - bytesHashed
                    let slice = chunk.prefix(remaining)
                    hasher.update(data: slice)
                    bytesHashed += slice.count
                }
            } completionHandler: { error in
                if error != nil {
                    continuation.resume(returning: nil)
                } else {
                    let digest = hasher.finalize()
                    let hex = digest.map { String(format: "%02x", $0) }.joined()
                    continuation.resume(returning: hex)
                }
            }
        }
    }
    
    // MARK: - Actions de nettoyage
    private func deleteSelectedEmptyAlbums() {
        let collectionsToDelete = emptyAlbums
            .filter { selectedEmptyAlbumIDs.contains($0.id) }
            .map { $0.collection }
        guard !collectionsToDelete.isEmpty else { return }
        Task {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCollectionChangeRequest.deleteAssetCollections(collectionsToDelete as NSFastEnumeration)
                }
                await MainActor.run {
                    self.statusText = "✅ \(collectionsToDelete.count) album(s) vide(s) supprimé(s)."
                    self.isError = false
                }
                runAudit()
            } catch {
                await MainActor.run {
                    self.isError = true
                    self.statusText = "Erreur lors de la suppression : \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func assignOrphansToAlbum() {
        let assetIDs = Array(selectedOrphanIDs)
        let albumID = targetAlbumForOrphansID
        let customAlbumTitle = newOrphanAlbumName.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldRename = renameOrphansOnAssign
        let itemsToRename = orphanAssets
            .filter { selectedOrphanIDs.contains($0.id) }
            .sorted { $0.creationDate < $1.creationDate }
        
        guard !assetIDs.isEmpty, !albumID.isEmpty else { return }
        if albumID == "__NEW__" && customAlbumTitle.isEmpty { return }
        
        isScanning = true
        isError = false
        actionProgress = 0.05
        statusText = "Classement de " + String(assetIDs.count) + " média(s) dans l'album..."
        
        Task.detached(priority: .userInitiated) {
            do {
                var targetAlbumID = albumID
                
                // 1. Créer le nouvel album en premier si demandé
                if albumID == "__NEW__" {
                    var createdID: String?
                    try await PHPhotoLibrary.shared().performChanges {
                        let req = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: customAlbumTitle)
                        createdID = req.placeholderForCreatedAssetCollection.localIdentifier
                    }
                    if let createdID { targetAlbumID = createdID }
                }
                
                // 2. Ajouter les photos par paquets de 250 pour animer la barre de progression
                let batchSize = 250
                let total = assetIDs.count
                var processed = 0
                let progressWeight = shouldRename ? 0.5 : 1.0 // 50% si renommage suit, sinon 100%
                
                while processed < total {
                    let end = min(processed + batchSize, total)
                    let batchIDs = Array(assetIDs[processed..<end])
                    let currentTargetID = targetAlbumID
                    let currentProcessed = processed
                    
                    await MainActor.run {
                        self.actionProgress = (Double(currentProcessed) / Double(total)) * progressWeight
                        self.statusText = "Classement : " + String(currentProcessed) + " / " + String(total) + " média(s)..."
                    }
                    
                    try await PHPhotoLibrary.shared().performChanges {
                        let assetsFetch = PHAsset.fetchAssets(withLocalIdentifiers: batchIDs, options: nil)
                        if let targetAlbum = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [currentTargetID], options: nil).firstObject,
                           let changeRequest = PHAssetCollectionChangeRequest(for: targetAlbum) {
                            changeRequest.addAssets(assetsFetch)
                        }
                    }
                    processed = end
                }
                
                // 3. Renommage chronologique optionnel (50% -> 100% si activé)
                var renameError: String? = nil
                if shouldRename {
                    renameError = await applyChronologicalTitlesInBatches(to: itemsToRename)
                }
                
                let finalRenameError = renameError
                await MainActor.run {
                    self.isScanning = false
                    self.actionProgress = nil
                    let destName = (albumID == "__NEW__") ? "« " + customAlbumTitle + " »" : "l'album"
                    if let finalRenameError {
                        self.isError = true
                        self.statusText = "Rangé(s) dans " + destName + ", mais erreur renommage : " + finalRenameError
                    } else {
                        let renameNote = shouldRename ? " et renommé(s)" : ""
                        self.statusText = "✅ " + String(assetIDs.count) + " média(s) rangé(s) dans " + destName + renameNote + "."
                        self.isError = false
                    }
                    self.newOrphanAlbumName = ""
                    self.runAudit()
                }
            } catch {
                await MainActor.run {
                    self.isScanning = false
                    self.actionProgress = nil
                    self.isError = true
                    self.statusText = "Erreur lors du classement : " + error.localizedDescription
                }
            }
        }
    }
    
    private func applyChronologicalTitlesInBatches(to items: Array<DiagnosticAssetItem>) async -> String? {
        let titleFormatter = DateFormatter()
        titleFormatter.dateFormat = "yyyy-MM-dd_HH'h'mm'm'ss"
        
        var usedBaseNames: Dictionary<String, Int> = Dictionary()
        var preparedEntries: Array<(fullID: String, shortUUID: String, title: String)> = Array()
        
        for item in items {
            let baseDate = titleFormatter.string(from: item.creationDate)
            let count = (usedBaseNames[baseDate] ?? 0) + 1
            usedBaseNames[baseDate] = count
            let suffix = String(format: "%02d", count)
            let newTitle = baseDate + "_" + suffix
            
            let fullID = item.id.replacingOccurrences(of: "\"", with: "\\\"")
            let shortUUID = String(item.id.split(separator: "/").first ?? Substring(item.id))
                .replacingOccurrences(of: "\"", with: "\\\"")
            let escapedTitle = newTitle.replacingOccurrences(of: "\"", with: "\\\"")
            preparedEntries.append((fullID: fullID, shortUUID: shortUUID, title: escapedTitle))
        }
        
        let batchSize = 50
        let total = preparedEntries.count
        var processed = 0
        
        while processed < total {
            let end = min(processed + batchSize, total)
            let batch = preparedEntries[processed..<end]
            
            await MainActor.run {
                self.actionProgress = Double(processed) / Double(total)
                self.statusText = "Renommage dans Apple Photos : " + String(processed) + " / " + String(total) + "..."
            }
            
            var scriptLines: Array<String> = Array()
            scriptLines.append("tell application \"Photos\"")
            for entry in batch {
                scriptLines.append("try")
                scriptLines.append("set name of (media item id \"" + entry.fullID + "\") to \"" + entry.title + "\"")
                scriptLines.append("on error")
                scriptLines.append("set name of (media item id \"" + entry.shortUUID + "\") to \"" + entry.title + "\"")
                scriptLines.append("end try")
            }
            scriptLines.append("end tell")
            
            let fullScript = scriptLines.joined(separator: "\n")
            if let appleScript = NSAppleScript(source: fullScript) {
                var errorDict: NSDictionary?
                appleScript.executeAndReturnError(&errorDict)
                if let err = errorDict?[NSAppleScript.errorMessage] as? String {
                    return err
                }
            }
            
            processed = end
        }
        
        return nil
    }
    
    private func applyChronologicalTitles(to items: Array<DiagnosticAssetItem>) -> String? {
        let titleFormatter = DateFormatter()
        titleFormatter.dateFormat = "yyyy-MM-dd_HH'h'mm'm'ss"
        
        var usedBaseNames: Dictionary<String, Int> = Dictionary()
        var scriptLines: Array<String> = Array()
        scriptLines.append("tell application \"Photos\"")
        
        for item in items {
            let baseDate = titleFormatter.string(from: item.creationDate)
            let count = (usedBaseNames[baseDate] ?? 0) + 1
            usedBaseNames[baseDate] = count
            let suffix = String(format: "%02d", count)
            let newTitle = baseDate + "_" + suffix
            
            let fullID = item.id.replacingOccurrences(of: "\"", with: "\\\"")
            let shortUUID = String(item.id.split(separator: "/").first ?? Substring(item.id))
                .replacingOccurrences(of: "\"", with: "\\\"")
            let escapedTitle = newTitle.replacingOccurrences(of: "\"", with: "\\\"")
            
            scriptLines.append("try")
            scriptLines.append("set name of (media item id \"" + fullID + "\") to \"" + escapedTitle + "\"")
            scriptLines.append("on error")
            scriptLines.append("set name of (media item id \"" + shortUUID + "\") to \"" + escapedTitle + "\"")
            scriptLines.append("end try")
        }
        
        scriptLines.append("end tell")
        let fullScript = scriptLines.joined(separator: "\n")
        
        if let appleScript = NSAppleScript(source: fullScript) {
            var errorDict: NSDictionary?
            appleScript.executeAndReturnError(&errorDict)
            if let err = errorDict?[NSAppleScript.errorMessage] as? String {
                return err
            }
        }
        return nil
    }
    
    
    private func deleteAssets(ids: Set<String>, isDuplicateAction: Bool) {
        let assetIDs = Array(ids)
        guard !assetIDs.isEmpty else { return }
        Task {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let assetsFetch = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
                    PHAssetChangeRequest.deleteAssets(assetsFetch)
                }
                await MainActor.run {
                    self.statusText = "✅ \(assetIDs.count) élément(s) déplacé(s) dans « Supprimés récemment »."
                    self.isError = false
                }
                runAudit()
            } catch {
                await MainActor.run {
                    let nsError = error as NSError
                    if nsError.domain == PHPhotosErrorDomain && nsError.code == PHPhotosError.userCancelled.rawValue {
                        self.isError = false
                        self.statusText = "Suppression annulée par l'utilisateur."
                    } else {
                        self.isError = true
                        self.statusText = "Suppression refusée : \(error.localizedDescription)"
                    }
                }
            }
        }
    }
    
    
    // MARK: - Export Rapport CSV
    
    private func exportAuditReportCSV() {
        var lines: [String] = []
        
        let headers = [
            "Catégorie",
            "Statut / Recommandation",
            "Nom du fichier ou de l'album",
            "Date de création",
            "Dimensions",
            "Taille fichier",
            "Albums associés",
            "Protégé (Favori/Retouché)",
            "Identifiant Apple Photos"
        ]
        lines.append(headers.map(escapeCSV).joined(separator: ";"))
        
        let sizeFormatter = ByteCountFormatter()
        sizeFormatter.countStyle = .file
        
        for album in emptyAlbums {
            let fields = [
                "Album vide",
                "À supprimer",
                album.title,
                "-",
                "-",
                "0 Ko",
                "-",
                "Non",
                album.id
            ]
            lines.append(fields.map(escapeCSV).joined(separator: ";"))
        }
        
        for item in orphanAssets {
            let dateStr = item.creationDate == Date.distantPast ? "Sans date" : dateFormatter.string(from: item.creationDate)
            let sizeStr = sizeFormatter.string(fromByteCount: item.fileSize)
            let fields = [
                "Photo hors album",
                "À classer",
                item.filename,
                dateStr,
                item.dimensions,
                sizeStr,
                item.albumNames,
                item.isProtected ? "Oui" : "Non",
                item.id
            ]
            lines.append(fields.map(escapeCSV).joined(separator: ";"))
        }
        
        for item in duplicateAssets {
            let dateStr = item.creationDate == Date.distantPast ? "Sans date" : dateFormatter.string(from: item.creationDate)
            let sizeStr = sizeFormatter.string(fromByteCount: item.fileSize)
            let fields = [
                "Doublon potentiel",
                item.duplicateGroupHint.isEmpty ? "Doublon" : item.duplicateGroupHint,
                item.filename,
                dateStr,
                item.dimensions,
                sizeStr,
                item.albumNames,
                item.isProtected ? "Oui" : "Non",
                item.id
            ]
            lines.append(fields.map(escapeCSV).joined(separator: ";"))
        }
        
        let csvContent = "\u{FEFF}" + lines.joined(separator: "\r\n")
        
        let panel = NSSavePanel()
        panel.title = "Exporter le rapport d'audit PhotoSuite"
        panel.message = "Enregistrer la liste des anomalies et doublons au format CSV."
        
        let fileDateFormatter = DateFormatter()
        fileDateFormatter.dateFormat = "yyyy-MM-dd_HH'h'mm"
        panel.nameFieldStringValue = "PhotoSuite_Audit_\(fileDateFormatter.string(from: Date())).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try csvContent.write(to: url, atomically: true, encoding: .utf8)
                self.isError = false
                self.statusText = "✅ Rapport CSV exporté : \(url.lastPathComponent)"
            } catch {
                self.isError = true
                self.statusText = "Erreur lors de l'export CSV : \(error.localizedDescription)"
            }
        }
    }
    
    private func escapeCSV(_ value: String) -> String {
        let needsQuotes = value.contains(";") || value.contains("\"") || value.contains("\n") || value.contains("\r")
        if needsQuotes {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }
    
    struct DiagnosticAssetRowView: View {
        let item: DiagnosticAssetItem
        @Binding var isSelected: Bool
        let dateFormatter: DateFormatter
        
        var body: some View {
            HStack(spacing: 12) {
                Toggle("", isOn: $isSelected)
                    .labelsHidden()
                    .toggleStyle(.checkbox)
                
                AssetThumbnailView(asset: item.asset)
                
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.filename)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    
                    HStack(spacing: 8) {
                        Text(dateFormatter.string(from: item.creationDate))
                        Text("•")
                        Text(item.dimensions)
                        Text("•")
                        Text(item.albumNames)
                            .foregroundStyle(item.albumNames == "Hors album" ? Color.secondary : Color.blue)
                        if !item.duplicateGroupHint.isEmpty {
                            Text("• \(item.duplicateGroupHint)")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Text(ByteCountFormatter.string(fromByteCount: item.fileSize, countStyle: .file))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 3)
        }
    }
}
