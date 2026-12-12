import SwiftUI
import TransmissionKit

/// Creates or edits a connection, with a "Test Connection" check.
struct ConnectionEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var profile: ConnectionProfile
    @State private var password: String
    @State private var test: TestState = .idle
    private let isNew: Bool

    private enum TestState: Equatable {
        case idle
        case running
        case succeeded(String)
        case failed(String)
    }

    init(profile: ConnectionProfile, isNew: Bool) {
        _profile = State(initialValue: profile)
        _password = State(initialValue: isNew ? "" : Keychain.password(for: profile.id) ?? "")
        self.isNew = isNew
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $profile.name, prompt: Text(profile.host.isEmpty ? "My Server" : profile.host))
            }

            Section("Server") {
                TextField("Host", text: $profile.host, prompt: Text("nas.local or 192.168.1.10"))
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Port", value: $profile.port, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                Toggle("Use HTTPS", isOn: $profile.useTLS)
                TextField("RPC Path", text: $profile.rpcPath)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            Section {
                Toggle("Requires Authentication", isOn: $profile.requiresAuthentication.animation())
                if profile.requiresAuthentication {
                    TextField("User Name", text: $profile.username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                }
            } header: {
                Text("Authentication")
            } footer: {
                Text("Passwords are stored in the keychain of this device.")
            }

            Section {
                Button {
                    Task { await runTest() }
                } label: {
                    HStack {
                        Text("Test Connection")
                        Spacer()
                        if test == .running { ProgressView() }
                    }
                }
                .disabled(!profile.isValid || test == .running)

                switch test {
                case .succeeded(let message):
                    Label(message, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .failed(let message):
                    Label(message, systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                default:
                    EmptyView()
                }
            }
        }
        .navigationTitle(isNew ? "New Connection" : "Edit Connection")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    model.save(profile, password: password)
                    dismiss()
                }
                .disabled(!profile.isValid)
            }
        }
        .onChange(of: profile) { test = .idle }
        .onChange(of: password) { test = .idle }
    }

    private func runTest() async {
        test = .running
        let client = TransmissionClient(configuration: profile.serverConfiguration(password: password))
        do {
            let session = try await client.sessionGet()
            test = .succeeded(String(localized: "Connected to Transmission \(session.version) (RPC version \(session.rpcVersion))"))
        } catch {
            test = .failed(error.localizedDescription)
        }
    }
}
