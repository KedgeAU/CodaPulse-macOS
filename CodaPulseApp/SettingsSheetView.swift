import SwiftUI

struct SettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library: LibraryViewModel
    @ObservedObject var player: AudioPlayerController
    @ObservedObject private var themeStore = CodaThemeStore.shared

    @State private var serverURL: String = ""
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var sessionSyncURL: String = ""
    @State private var deviceName: String = "Mac mini"
    @State private var sessionToken: String = ""
    @State private var isTesting: Bool = false
    @State private var feedbackMessage: String?
    @State private var feedbackIsError: Bool = false

    var body: some View {
        ZStack {
            CodaTheme.backgroundGradient
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CODAPULSE SETTINGS")
                            .font(CodaTheme.heading(13, weight: .bold))
                            .foregroundStyle(CodaTheme.textPrimary)
                        Text("Subsonic API v1.16.1 • Salted MD5 Auth • Keychain Protected")
                            .font(CodaTheme.mono(10, weight: .regular))
                            .foregroundStyle(CodaTheme.textMuted)
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(CodaTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("APPEARANCE")
                            .font(CodaTheme.mono(9.5, weight: .bold))
                            .foregroundStyle(CodaTheme.cyan)
                        Spacer()
                        Text(themeStore.preset.subtitle)
                            .font(CodaTheme.mono(9, weight: .regular))
                            .foregroundStyle(CodaTheme.textMuted)
                    }

                    HStack(spacing: 8) {
                        ForEach(CodaThemePreset.allCases) { preset in
                            let isSelected = themeStore.preset == preset
                            Button {
                                themeStore.setPreset(preset)
                            } label: {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(preset == .basalt ? Color(hex: 0xB0936A) : Color(hex: 0x7AA2F7))
                                        .frame(width: 8, height: 8)
                                    Text(preset.displayName)
                                        .font(CodaTheme.body(11.5, weight: isSelected ? .bold : .medium))
                                        .foregroundStyle(isSelected ? CodaTheme.textPrimary : CodaTheme.textSecondary)
                                    Spacer(minLength: 0)
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(CodaTheme.purple)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(isSelected ? CodaTheme.panel : CodaTheme.bgDeep)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? CodaTheme.purple : CodaTheme.border,
                                            lineWidth: isSelected ? 1.2 : 0.9
                                        )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .background(CodaTheme.bgStorm)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            CodaTheme.isBasalt
                                ? AnyShapeStyle(CodaTheme.border)
                                : AnyShapeStyle(CodaTheme.edgeGlowGradient.opacity(0.45)),
                            lineWidth: 1
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    fieldRow(
                        label: "SERVER URL (APP GROUP DEFAULTS)",
                        placeholder: "http://your-navidrome-host:4533",
                        text: $serverURL,
                        secure: false
                    )
                    fieldRow(
                        label: "USERNAME (APP GROUP DEFAULTS)",
                        placeholder: "your-username",
                        text: $username,
                        secure: false
                    )
                    fieldRow(
                        label: "PASSWORD (MACOS KEYCHAIN)",
                        placeholder: "••••••••••••",
                        text: $password,
                        secure: true
                    )

                    Divider()
                        .background(CodaTheme.border.opacity(0.6))
                        .padding(.vertical, 2)

                    Text("SESSION SYNC / HANDOFF (OPTIONAL)")
                        .font(CodaTheme.mono(9.5, weight: .bold))
                        .foregroundStyle(CodaTheme.cyan)

                    fieldRow(
                        label: "SESSION SYNC URL (TERMINAL HUB)",
                        placeholder: "http://your-hub-host:8080",
                        text: $sessionSyncURL,
                        secure: false
                    )

                    HStack(spacing: 10) {
                        fieldRow(
                            label: "DEVICE NAME",
                            placeholder: "Mac mini",
                            text: $deviceName,
                            secure: false
                        )
                        fieldRow(
                            label: "SESSION TOKEN (KEYCHAIN)",
                            placeholder: "Optional",
                            text: $sessionToken,
                            secure: true
                        )
                    }
                }
                .padding(14)
                .background(CodaTheme.bgStorm)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            CodaTheme.isBasalt
                                ? AnyShapeStyle(CodaTheme.border)
                                : AnyShapeStyle(CodaTheme.edgeGlowGradient.opacity(0.45)),
                            lineWidth: 1
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if let feedbackMessage {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(feedbackIsError ? CodaTheme.red : CodaTheme.green)
                            .frame(width: 7, height: 7)
                        Text(feedbackMessage)
                            .font(CodaTheme.mono(11, weight: .medium))
                            .foregroundStyle(feedbackIsError ? CodaTheme.red : CodaTheme.green)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(CodaTheme.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                HStack {
                    Button {
                        Task { await testConnection() }
                    } label: {
                        HStack(spacing: 6) {
                            if isTesting {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                            }
                            Text(isTesting ? "Testing..." : "Test Connection")
                                .font(CodaTheme.mono(11, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(CodaTheme.panel)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(CodaTheme.cyan.opacity(0.6), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isTesting)

                    Spacer()

                    Button("Cancel") {
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .font(CodaTheme.mono(11, weight: .medium))
                    .foregroundStyle(CodaTheme.textSecondary)
                    .padding(.horizontal, 10)

                    Button {
                        Task { await saveConfig() }
                    } label: {
                        Text("Save & Connect")
                            .font(CodaTheme.mono(11, weight: .bold))
                            .foregroundStyle(CodaTheme.bgDeep)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(CodaTheme.edgeGlowGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .frame(width: 480)
        .onAppear {
            serverURL = library.config.serverURL
            username = library.config.username
            password = library.config.password
            sessionSyncURL = library.config.sessionSyncURL
            deviceName = library.config.effectiveDeviceName
            sessionToken = library.config.sessionToken
        }
    }

    private func draftConfig() -> CodaServerConfig {
        CodaServerConfig(
            serverURL: serverURL.trimmingCharacters(in: .whitespacesAndNewlines),
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password,
            sessionSyncURL: sessionSyncURL.trimmingCharacters(in: .whitespacesAndNewlines),
            deviceName: deviceName.trimmingCharacters(in: .whitespacesAndNewlines),
            deviceID: library.config.deviceID,
            sessionToken: sessionToken.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private func testConnection() async {
        isTesting = true
        defer { isTesting = false }
        let draft = draftConfig()
        guard draft.isConfigured else {
            feedbackIsError = true
            feedbackMessage = "Enter Server URL, username, and password."
            return
        }
        do {
            let version = try await SubsonicClient.shared.ping(config: draft)
            feedbackIsError = false
            feedbackMessage = "Connected! Subsonic API v\(version)."
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
        }
    }

    private func saveConfig() async {
        let draft = draftConfig()
        do {
            try await library.saveAndReconnect(newConfig: draft, player: player)
            dismiss()
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
        }
    }

    private func fieldRow(label: String, placeholder: String, text: Binding<String>, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(CodaTheme.mono(9, weight: .semibold))
                .foregroundStyle(CodaTheme.textSecondary)
            Group {
                if secure {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            .textFieldStyle(.plain)
            .font(CodaTheme.mono(11.5, weight: .regular))
            .foregroundStyle(CodaTheme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(CodaTheme.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(CodaTheme.border, lineWidth: 0.9)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}
