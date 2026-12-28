import Foundation

enum Language: String, CaseIterable, Identifiable {
    case polish = "pl", english = "en"

    var id: Self { self }

    var name: String {
        switch self {
        case .polish: "Polski"
        case .english: "English"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }
}

@MainActor
func tr(_ polish: String, _ english: String) -> String {
    switch Settings.shared.language {
    case .polish: polish
    case .english: english
    }
}
