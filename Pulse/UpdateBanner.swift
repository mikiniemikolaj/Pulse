import SwiftUI

struct UpdateBanner: View {
    let updater: Updater
    let release: Release

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: updater.failure == nil ? "arrow.down.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(updater.failure == nil ? .blue : .orange)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("Dostępna wersja \(release.version)", "Version \(release.version) is available"))
                    .font(.system(size: 13, weight: .medium))
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if updater.isInstalling {
                ProgressView().controlSize(.small)
            } else if updater.failure == nil {
                button(tr("Aktualizuj", "Update"), action: updater.install)
            } else {
                button(tr("Pobierz", "Download")) { NSWorkspace.shared.open(Updater.page) }
            }
        }
        .padding(10)
        .background(.blue.opacity(0.14), in: .rect(cornerRadius: 14))
    }

    private var status: String {
        if updater.isInstalling { return tr("Aktualizuję, Pulse uruchomi się ponownie", "Updating, Pulse will restart") }
        return switch updater.failure {
        case nil: tr("Masz wersję \(updater.current)", "You have version \(updater.current)")
        case .download: tr("Nie udało się pobrać pliku", "The download failed")
        case .damaged: tr("Pobrany plik jest nieprawidłowy", "The downloaded file is not valid")
        case .unsupported: tr("Ta wersja wymaga nowszego macOS", "This version needs a newer macOS")
        case .replace: tr("Nie udało się podmienić aplikacji", "The app could not be replaced")
        }
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .foregroundStyle(.white)
                .background(.blue, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}
