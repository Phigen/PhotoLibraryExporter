import SwiftUI
import AppKit

struct PhotoPreviewItem: Identifiable {
    let id: Int
    let name: String
    let originalDate: Date
    var newDate: Date
    var newTitle: String = ""
}

enum TimeUnit: String, CaseIterable, Identifiable {
    case seconds = "Secondes"
    case minutes = "Minutes"
    case hours = "Heures"
    case days = "Jours"
    
    var id: String { rawValue }
    
    var multiplier: Int {
        switch self {
        case .seconds: return 1
        case .minutes: return 60
        case .hours: return 3600
        case .days: return 86400
        }
    }
}

struct ChronoContentView: View {
    @State private var useCustomStartDate: Bool = false
    @State private var customStartDate: Date = Date()
    @State private var stepValue: Int = 1
    @State private var timeUnit: TimeUnit = .seconds
    @State private var reverseOrder: Bool = false
    @State private var updateTitle: Bool = true
    @State private var items: [PhotoPreviewItem] = []
    @State private var isLoading: Bool = false
    @State private var statusMessage: String = "Sélectionnez vos photos dans Apple Photos, puis cliquez sur Actualiser."
    @State private var isError: Bool = false
    
    private let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "dd/MM/yyyy HH:mm:ss"
        return df
    }()
    
    private let titleDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd_HH'h'mm'm'ss"
        return df
    }()
    
    var body: some View {
        VStack(spacing: 0) {
            // Contenu principal en 2 colonnes
            HStack(spacing: 0) {
                // COLONNE DE GAUCHE : Paramètres chronologiques
                VStack(alignment: .leading, spacing: 20) {
                    Label("Paramètres chronologiques", systemImage: "slider.horizontal.3")
                        .font(.headline)
                    
                    // Bloc 1 : Date de départ
                    VStack(alignment: .leading, spacing: 10) {
                        // Ligne 1 : Texte court + Interrupteur à droite
                        Toggle(isOn: $useCustomStartDate) {
                            Text("Nouvelle date de départ")
                                .font(.subheadline)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .onChange(of: useCustomStartDate) { _, newValue in
                            if newValue, let firstDate = items.first?.originalDate {
                                customStartDate = firstDate
                            }
                            recalculateDates()
                        }

                        // Champ Date + Secondes style maquette
                        if useCustomStartDate {
                            VStack(alignment: .leading, spacing: 6) {
                                FullDatePicker(date: $customStartDate)
                                    .frame(height: 24)
                                    .onChange(of: customStartDate) { _, _ in recalculateDates() }

                                Text(titleDateFormatter.string(from: customStartDate))
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.quaternary.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        
                        Divider()
                            .padding(.vertical, 4)
                        
                        // Incrément
                        HStack {
                            Text("Incrément")
                                .font(.subheadline)
                            Spacer()
                            TextField("0", value: $stepValue, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .frame(width: 55)
                                .onChange(of: stepValue) { _, _ in recalculateDates() }
                            
                            Stepper("", value: $stepValue, in: -99999...99999)
                                .labelsHidden()
                                .onChange(of: stepValue) { _, _ in recalculateDates() }
                            
                            Picker("", selection: $timeUnit) {
                                ForEach(TimeUnit.allCases) { unit in
                                    Text(unit.rawValue).tag(unit)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 105)
                            .onChange(of: timeUnit) { _, _ in recalculateDates() }
                        }
                        
                        // Bouton Inverser l'ordre (comme sur la maquette)
                        Button {
                            reverseOrder.toggle()
                        } label: {
                            Label(
                                reverseOrder ? "Ordre inversé (actif)" : "Inverser l'ordre",
                                systemImage: "arrow.up.arrow.down"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(reverseOrder ? .blue : nil)
                        .onChange(of: reverseOrder) { _, _ in fetchSelection() }
                    }
                    .padding(14)
                    .background(.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
                    
                    // Bloc 2 : Option de renommage
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Option de renommage")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        
                        Toggle(isOn: $updateTitle) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Générer un titre chronologique")
                                Text("(AAAA-MM-JJ_HHhMMmSS_##)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onChange(of: updateTitle) { _, _ in recalculateDates() }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
                    
                    Spacer()
                }
                .padding(18)
                .frame(width: 340)
                .background(.ultraThinMaterial)
                
                Divider()
                
                // COLONNE DE DROITE : Aperçu de la sélection
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Aperçu de la sélection (\(items.count) élément\(items.count > 1 ? "s" : ""))")
                            .font(.headline)
                        Spacer()
                        if isLoading {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 18)
                    
                    if items.isEmpty {
                        ContentUnavailableView {
                            Label("Aucune sélection chargée", systemImage: "photo.on.rectangle.angled")
                        } description: {
                            Text("Ouvrez Apple Photos, sélectionnez vos images puis cliquez sur « Actualiser la sélection ».")
                        } actions: {
                            Button {
                                openApplePhotos()
                            } label: {
                                Label("Ouvrir Apple Photos", systemImage: "arrow.up.forward.app")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Table(items) {
                            TableColumn("#") { item in
                                Text("\(item.id)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .width(28)
                            
                            TableColumn("Fichier") { item in
                                Text(item.name)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            
                            TableColumn("Date actuelle") { item in
                                Text(dateFormatter.string(from: item.originalDate))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .width(140)
                            
                            TableColumn("Nouvelle date") { item in
                                Text(dateFormatter.string(from: item.newDate))
                                    .monospacedDigit()
                                    .fontWeight(.medium)
                            }
                            .width(140)
                            
                            TableColumn("Nouveau titre") { item in
                                Text(updateTitle ? item.newTitle : "—")
                                    .monospacedDigit()
                                    .foregroundStyle(updateTitle ? .primary : .secondary)
                            }
                            .width(185)
                        }
                        .tableStyle(.inset(alternatesRowBackgrounds: true))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            
            Divider()
            
            // BARRE DU BAS : Statut + Boutons d'action
            HStack(spacing: 12) {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : (items.isEmpty ? "info.circle.fill" : "checkmark.circle.fill"))
                    .foregroundStyle(isError ? .red : (items.isEmpty ? .secondary : .green))
                
                Text(statusMessage)
                    .font(.subheadline)
                    .foregroundStyle(isError ? .red : .secondary)
                    .lineLimit(1)
                
                Spacer()
                Button {
                    openApplePhotos()
                } label: {
                    Label("Ouvrir Photos", systemImage: "photo.on.rectangle")
                }
                Button("Actualiser la sélection") {
                    fetchSelection()
                }
                .disabled(isLoading)
                Button("Appliquer à Photos") {
                    applyChanges()
                }
                .buttonStyle(.borderedProminent)
                .disabled(items.isEmpty || isLoading)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }
    
    // Recalcule les dates et titres d'aperçu instantanément
    private func recalculateDates() {
        guard let firstOriginalDate = items.first?.originalDate else { return }
        let baseDate = useCustomStartDate ? customStartDate : firstOriginalDate
        let stepInSeconds = Double(stepValue * timeUnit.multiplier)
        let padDigits = max(2, String(items.count).count)
        
        for index in items.indices {
            let calculatedDate = baseDate.addingTimeInterval(Double(index) * stepInSeconds)
            items[index].newDate = calculatedDate
            
            let datePart = titleDateFormatter.string(from: calculatedDate)
            let indexPart = String(format: "%0\(padDigits)d", index + 1)
            items[index].newTitle = "\(datePart)_\(indexPart)"
        }
    }
    
    private func openApplePhotos() {
        if let photosURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Photos") {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: photosURL, configuration: configuration) { _, error in
                if let error {
                    DispatchQueue.main.async {
                        self.isError = true
                        self.statusMessage = "Impossible d'ouvrir Apple Photos : \(error.localizedDescription)"
                    }
                }
            }
        }
    }
    
    // Récupère la sélection actuelle depuis Apple Photos
    private func fetchSelection() {
        isLoading = true
        isError = false
        statusMessage = "Lecture de la sélection dans Photos..."
        
        let scriptSource = """
        if application "Photos" is not running then return ""
        tell application "Photos"
            set sel to selection
            set totalCount to count of sel
            if totalCount is 0 then return ""
            set outputList to {}
            repeat with i from 1 to totalCount
                set p to item i of sel
                set pName to filename of p
                set pDate to date of p
                set y to year of pDate as string
                set m to text -2 thru -1 of ("0" & ((month of pDate as integer) as string))
                set d to text -2 thru -1 of ("0" & (day of pDate as string))
                set h to text -2 thru -1 of ("0" & (hours of pDate as string))
                set min to text -2 thru -1 of ("0" & (minutes of pDate as string))
                set sec to text -2 thru -1 of ("0" & (seconds of pDate as string))
                set end of outputList to (pName & "|" & y & "-" & m & "-" & d & " " & h & ":" & min & ":" & sec)
            end repeat
            set AppleScript's text item delimiters to linefeed
            return outputList as string
        end tell
        """
        
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            let script = NSAppleScript(source: scriptSource)
            let result = script?.executeAndReturnError(&error)
            
            DispatchQueue.main.async {
                isLoading = false
                if let error = error {
                    isError = true
                    statusMessage = "Erreur AppleScript : \(error[NSAppleScript.errorMessage] ?? "Inconnue")"
                    items = []
                    return
                }
                
                guard let rawString = result?.stringValue, !rawString.isEmpty else {
                    items = []
                    statusMessage = "Aucune photo sélectionnée dans Apple Photos."
                    return
                }
                
                let parser = DateFormatter()
                parser.dateFormat = "yyyy-MM-dd HH:mm:ss"
                
                var parsedItems: [PhotoPreviewItem] = []
                var lines = rawString.components(separatedBy: .newlines).filter { !$0.isEmpty }
                if reverseOrder { lines.reverse() }
                
                for (idx, line) in lines.enumerated() {
                    let parts = line.components(separatedBy: "|")
                    if parts.count == 2, let date = parser.date(from: parts[1]) {
                        parsedItems.append(PhotoPreviewItem(id: idx + 1, name: parts[0], originalDate: date, newDate: date))
                    }
                }
                
                items = parsedItems
                if let firstDate = items.first?.originalDate, !useCustomStartDate {
                    customStartDate = firstDate
                }
                recalculateDates()
                statusMessage = "\(items.count) photo(s) prête(s). Vérifiez l'aperçu avant d'appliquer."
            }
        }
    }
    
    // Applique les nouvelles dates et titres dans Apple Photos
    private func applyChanges() {
        guard let firstNewDate = items.first?.newDate else { return }
        
        isLoading = true
        isError = false
        statusMessage = "Mise à jour dans Apple Photos..."
        
        let stepInSeconds = stepValue * timeUnit.multiplier
        let reverseFlag = reverseOrder ? "true" : "false"
        let titleFlag = updateTitle ? "true" : "false"
        let padDigits = max(2, String(items.count).count)
        
        let cal = Calendar.current
        let year = cal.component(.year, from: firstNewDate)
        let month = cal.component(.month, from: firstNewDate)
        let day = cal.component(.day, from: firstNewDate)
        let hour = cal.component(.hour, from: firstNewDate)
        let minute = cal.component(.minute, from: firstNewDate)
        let second = cal.component(.second, from: firstNewDate)
        
        let scriptSource = """
        tell application "Photos"
            set sel to selection
            if \(reverseFlag) is true then
                set sel to reverse of sel
            end if
            set totalCount to count of sel
            if totalCount < 1 then return "Sélectionnez au moins 1 photo."
        
            set baseDate to (current date)
            set year of baseDate to \(year)
            set month of baseDate to \(month)
            set day of baseDate to \(day)
            set hours of baseDate to \(hour)
            set minutes of baseDate to \(minute)
            set seconds of baseDate to \(second)
        
            set zeros to "00000"
            repeat with i from 1 to totalCount
                set newD to (baseDate + ((i - 1) * \(stepInSeconds)))
                set date of item i of sel to newD
        
                if \(titleFlag) is true then
                    set y to year of newD as string
                    set m to text -2 thru -1 of ("0" & ((month of newD as integer) as string))
                    set d to text -2 thru -1 of ("0" & (day of newD as string))
                    set h to text -2 thru -1 of ("0" & (hours of newD as string))
                    set min to text -2 thru -1 of ("0" & (minutes of newD as string))
                    set sec to text -2 thru -1 of ("0" & (seconds of newD as string))
                    set idxStr to text -\(padDigits) thru -1 of (zeros & (i as string))
                    set newTitle to y & "-" & m & "-" & d & "_" & h & "h" & min & "m" & sec & "_" & idxStr
                    set name of item i of sel to newTitle
                end if
            end repeat
            return "Succès : " & totalCount & " photo(s) mise(s) à jour dans Photos."
        end tell
        """
        
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            let script = NSAppleScript(source: scriptSource)
            let result = script?.executeAndReturnError(&error)
            
            DispatchQueue.main.async {
                isLoading = false
                if let error = error {
                    isError = true
                    statusMessage = "Erreur : \(error[NSAppleScript.errorMessage] ?? "Échec")"
                } else {
                    statusMessage = result?.stringValue ?? "Terminé."
                    useCustomStartDate = false
                    fetchSelection()
                }
            }
        }
    }
}

struct FullDatePicker: NSViewRepresentable {
    @Binding var date: Date

    func makeNSView(context: Context) -> NSDatePicker {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = [.yearMonthDay, .hourMinuteSecond]
        picker.isBezeled = true
        picker.drawsBackground = true
        picker.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.dateChanged(_:))
        return picker
    }

    func updateNSView(_ nsView: NSDatePicker, context: Context) {
        nsView.dateValue = date
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject {
        var parent: FullDatePicker
        init(_ parent: FullDatePicker) { self.parent = parent }

        @objc func dateChanged(_ sender: NSDatePicker) {
            parent.date = sender.dateValue
        }
    }
}
