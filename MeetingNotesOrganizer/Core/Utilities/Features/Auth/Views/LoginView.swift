import SwiftUI

// MARK: - Login View

/// Launch screen: tries biometric authentication first, then presents Log In or Create Account.
struct LoginView: View {
    // MARK: - Environment & State

    @EnvironmentObject private var viewModel: AuthViewModel
    @FocusState private var focusedField: LoginField?

    private enum LoginField {
        case fullName
        case email
        case password
        case confirmPassword
    }

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer(minLength: 24)

                ProfileAvatarView(imageData: viewModel.profileImageData, size: 88)

                VStack(spacing: 4) {
                    Text("Meeting Notes Organizer")
                        .font(.title2.bold())

                    if !viewModel.userProfile.fullName.trimmed.isEmpty {
                        Text(viewModel.userProfile.fullName.trimmed)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }

                    if let savedEmail = viewModel.effectiveEmail {
                        Text(savedEmail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                if viewModel.isBiometricFallbackVisible {
                    authFormContainer
                } else {
                    ProgressView("Waiting for Face ID…")
                }
            }
            .padding(24)
        }
    }

    // MARK: - Auth Form Container

    private var authFormContainer: some View {
        VStack(spacing: 16) {
            Picker(
                "Authentication Mode",
                selection: Binding(
                    get: { viewModel.authMode },
                    set: { viewModel.switchAuthMode(to: $0) }
                )
            ) {
                ForEach(AuthMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if viewModel.authMode == .login {
                loginFields
            } else {
                registrationFields
            }

            if let message = viewModel.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(message.contains("reset") ? Color.secondary : Color.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if viewModel.shouldSuggestRegistration {
                Button("Create Account with This Email") {
                    viewModel.switchToCreateAccountFromFailedLogin()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }

            primaryActionButton

            modeSwitchPrompt

            Button("Try Face ID Again") {
                Task { await viewModel.authenticateAtLaunch() }
            }
            .buttonStyle(.bordered)

            if viewModel.hasRegisteredAccount {
                Button("Reset Saved Account") {
                    viewModel.resetAccount()
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            }
        }
        .onAppear {
            focusedField = viewModel.authMode == .register ? .fullName : .email
        }
    }

    // MARK: - Form Fields

    private var loginFields: some View {
        VStack(spacing: 12) {
            Text("Sign in with your registered email and password.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            TextField("Email", text: $viewModel.email)
                .textFieldStyle(.roundedBorder)
                .emailInputConfiguration()
                .autocorrectionDisabled()
                .focused($focusedField, equals: .email)
                .submitLabel(.next)
                .onSubmit {
                    focusedField = .password
                }

            SecureField("Password", text: $viewModel.password)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .password)
                .submitLabel(.go)
                .onSubmit {
                    viewModel.loginWithCredentials()
                }
        }
    }

    private var registrationFields: some View {
        VStack(spacing: 12) {
            Text("Create a local account to secure your meeting notes.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            TextField("Full Name", text: $viewModel.fullName)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .fullName)
                .submitLabel(.next)
                .onSubmit {
                    focusedField = .email
                }

            TextField("Email", text: $viewModel.email)
                .textFieldStyle(.roundedBorder)
                .emailInputConfiguration()
                .autocorrectionDisabled()
                .focused($focusedField, equals: .email)
                .submitLabel(.next)
                .onSubmit {
                    focusedField = .password
                }

            TextField("Role / Title (Optional)", text: $viewModel.role)
                .textFieldStyle(.roundedBorder)

            TextField("Organization (Optional)", text: $viewModel.organization)
                .textFieldStyle(.roundedBorder)

            TextField("Department (Optional)", text: $viewModel.department)
                .textFieldStyle(.roundedBorder)

            SecureField("Password (min 6 characters)", text: $viewModel.password)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .password)
                .submitLabel(.next)
                .onSubmit {
                    focusedField = .confirmPassword
                }

            SecureField("Confirm Password", text: $viewModel.confirmPassword)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .confirmPassword)
                .submitLabel(.go)
                .onSubmit {
                    viewModel.registerAccount()
                }
        }
    }

    private var primaryActionButton: some View {
        Button(viewModel.authMode == .login ? "Log In" : "Create Account") {
            if viewModel.authMode == .login {
                viewModel.loginWithCredentials()
            } else {
                viewModel.registerAccount()
            }
        }
        .buttonStyle(.borderedProminent)
        .frame(maxWidth: .infinity)
    }

    private var modeSwitchPrompt: some View {
        Button {
            let nextMode: AuthMode = viewModel.authMode == .login ? .register : .login
            viewModel.switchAuthMode(to: nextMode)
        } label: {
            Text(
                viewModel.authMode == .login
                    ? "Don't have an account? Create Account"
                    : "Already have an account? Log In"
            )
            .font(.footnote.weight(.medium))
        }
    }
}
