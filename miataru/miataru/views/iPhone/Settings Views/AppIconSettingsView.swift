import SwiftUI
import UIKit

struct AppIconSettingsView: View {
    private enum Icon: String, CaseIterable {
        case standard = "Miataru"
        case spring = "Miataru-Spring"
        case summer = "Miataru-Summer"
        case autumn = "Miataru-Autumn"
        case winter = "Miataru-Winter"
        case christmas = "Miataru-Christmas"
        case halloween = "Miataru-Halloween"
        case newYear = "Miataru-NewYear"
        case sakura = "Miataru-Sakura"

        var alternateName: String? { self == .standard ? nil : rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .standard: "app_icon_standard"
            case .spring: "app_icon_spring"
            case .summer: "app_icon_summer"
            case .autumn: "app_icon_autumn"
            case .winter: "app_icon_winter"
            case .christmas: "app_icon_christmas"
            case .halloween: "app_icon_halloween"
            case .newYear: "app_icon_new_year"
            case .sakura: "app_icon_sakura"
            }
        }
    }

    @State private var selectedName = UIApplication.shared.alternateIconName
    @State private var isChangingIcon = false
    @State private var showsChangeError = false

    var body: some View {
        List(Icon.allCases, id: \.self) { icon in
            let isSelected = selectedName == icon.alternateName
            Button {
                changeIcon(to: icon)
            } label: {
                HStack(spacing: 12) {
                    Image("\(icon.rawValue)-Preview")
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 40, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .accessibilityHidden(true)
                    Text(icon.title, tableName: "SettingsDiagnostics")
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .foregroundStyle(.primary)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("settings_app_icon_\(icon.rawValue)")
        }
        .disabled(isChangingIcon || !UIApplication.shared.supportsAlternateIcons)
        .navigationTitle(Text("app_icon_title", tableName: "SettingsDiagnostics"))
        .alert(Text("app_icon_change_error", tableName: "SettingsDiagnostics"), isPresented: $showsChangeError) {
            Button(role: .cancel) {
                showsChangeError = false
            } label: {
                Text("OK")
            }
        }
    }

    private func changeIcon(to icon: Icon) {
        guard !isChangingIcon, selectedName != icon.alternateName else { return }
        isChangingIcon = true
        Task { @MainActor in
            defer { isChangingIcon = false }
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                selectedName = UIApplication.shared.alternateIconName
            } catch {
                showsChangeError = true
            }
        }
    }
}
