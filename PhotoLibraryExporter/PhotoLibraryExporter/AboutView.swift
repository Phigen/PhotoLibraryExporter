import SwiftUI

struct AboutView: View {
    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "4"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        VStack(spacing: 16) {
            // Icône officielle de l'application
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 84, height: 84)
                .shadow(radius: 3)

            // Titre et version
            VStack(spacing: 4) {
                Text("PhotoLibraryExporter")
                    .font(.title2)
                    .fontWeight(.bold)

                Text(appVersion)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()
                .padding(.horizontal, 20)

            // Texte de présentation
            VStack(alignment: .leading, spacing: 12) {
                Text("À propos de ce projet")
                    .font(.headline)

                Text("Je ne suis pas programmeur. J'ai conçu cette application pour répondre à un besoin personnel précis : sauvegarder et classer proprement ma photothèque Apple Photos hors de l'application, sans perdre mes retouches ni la qualité d'origine.")
                    .font(.callout)
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("L'intégralité du code Swift et SwiftUI a été générée, ajustée et mise au point pas à pas grâce à l'assistance de l'IA de Google (Gemini), à partir de mes besoins et de mes tests réels. Je partage cet outil gratuitement en espérant qu'il puisse être tout aussi utile à d'autres utilisateurs Mac.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)

            Divider()
                .padding(.horizontal, 20)
                .padding(.top, 4)

            // Lien vers votre dépôt GitHub (remplacez l'URL par la vôtre)
            if let githubURL = URL(string: "https://github.com/Phigen/PhotoLibraryExporter") {
                Link("Voir le projet sur GitHub", destination: githubURL)
                    .font(.footnote)
            }
        }
        .padding(24)
        .frame(width: 440)
    }
}
