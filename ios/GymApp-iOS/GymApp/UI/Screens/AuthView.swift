import SwiftUI

struct AuthCredentialDrafts: Equatable {
    var email = ""
    var repeatedEmail = ""
    var password = ""
    var repeatedPassword = ""
    var displayName = ""

    mutating func clearSensitiveFields() {
        password = ""
        repeatedPassword = ""
    }
}

/// Shared sign-up display-name draft rule (mirrored by Android
/// `sanitizeSignUpDisplayNameDraft`): keep letters, digits, space, dot, dash and
/// underscore, collapse whitespace runs to one space, and clamp to 32 Unicode scalars.
enum AuthDisplayNameRule {
    static let maximumScalars = 32

    static func sanitizedDraft(_ value: String) -> String {
        var result = String.UnicodeScalarView()
        var count = 0
        var previousWasSpace = false
        for scalar in value.unicodeScalars {
            if count >= maximumScalars { break }
            let isSpace = scalar.properties.isWhitespace
            guard isSpace || isAllowed(scalar) else { continue }
            if isSpace {
                if previousWasSpace { continue }
                result.append(" ")
                previousWasSpace = true
            } else {
                result.append(scalar)
                previousWasSpace = false
            }
            count += 1
        }
        return String(result)
    }

    static func scalarCount(_ value: String) -> Int {
        value.unicodeScalars.count
    }

    static let minimumScalars = 2

    enum SignUpRejection: Equatable {
        case length
        case characters
        /// Static rules of `public.safe_leaderboard_display_name`: links, 7+ digits,
        /// `@`, or no letter/digit. The server would reject the profile upsert forever.
        case serverRules
    }

    enum SignUpCheck: Equatable {
        case valid(String)
        case rejected(SignUpRejection)
    }

    /// Trims and collapses every whitespace run to one space (mirrors Android
    /// `normalizeSignUpDisplayName` and the server's `[[:space:]]+` collapse).
    static func normalized(_ value: String) -> String {
        var result = String.UnicodeScalarView()
        var previousWasSpace = false
        for scalar in value.unicodeScalars {
            if scalar.properties.isWhitespace {
                if !previousWasSpace { result.append(" ") }
                previousWasSpace = true
            } else {
                result.append(scalar)
                previousWasSpace = false
            }
        }
        return String(result).trimmingCharacters(in: CharacterSet(charactersIn: " "))
    }

    // Static link rule of safe_leaderboard_display_name (supabase/migrations/
    // 20260711084556_create_leaderboard_public.sql), case-insensitive. The constant
    // pattern is valid, so the force-try cannot fail.
    private static let serverLinkPattern = try! NSRegularExpression(
        pattern: "(https?://|www[.]|discord[.]gg|t[.]me/|[\\p{L}\\p{Nd}_-]+[.](com|net|org|io|gg)(/|\\z))",
        options: [.caseInsensitive]
    )

    /// Local sign-up validation (mirrors Android `checkSignUpDisplayName`): the client
    /// alphabet, the stricter 32 scalar cap and the static server rules. Shared vectors:
    /// shared/display-name-v1.json.
    static func checkSignUp(_ raw: String) -> SignUpCheck {
        let name = normalized(raw)
        let length = scalarCount(name)
        guard (minimumScalars ... maximumScalars).contains(length) else {
            return .rejected(.length)
        }
        var asciiDigits = 0
        var hasLetterOrDigit = false
        if raw.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) {
            return .rejected(.characters)
        }
        for scalar in name.unicodeScalars {
            if scalar == " " { continue }
            guard isAllowed(scalar) else { return .rejected(.characters) }
            if scalar != "." && scalar != "-" && scalar != "_" { hasLetterOrDigit = true }
            if ("0" ... "9").contains(scalar) { asciiDigits += 1 }
        }
        let range = NSRange(name.startIndex..., in: name)
        if !hasLetterOrDigit
            || asciiDigits > 6
            || serverLinkPattern.firstMatch(in: name, options: [], range: range) != nil {
            return .rejected(.serverRules)
        }
        return .valid(name)
    }

    private static func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter,
             .modifierLetter, .otherLetter, .decimalNumber:
            return true
        default:
            return scalar == "." || scalar == "-" || scalar == "_"
        }
    }
}

@MainActor
public struct AuthView: View {
    @ObservedObject private var authService: AuthService
    @AppStorage("app-language") private var languageCode = AppLanguage.firstRunDefault.rawValue

    @State private var mode: AuthMode = .signIn
    @State private var drafts = AuthCredentialDrafts()
    @State private var passwordVisible = false
    @State private var repeatedPasswordVisible = false
    @State private var localMessage: String?
    @State private var showOfflineSheet = false
    @State private var offlineDisplayName = ""
    @State private var offlineMessage: String?

    @FocusState private var focusedField: AuthField?

    init(authService: AuthService) {
        self.authService = authService
    }

    public var body: some View {
        GymBackground {
            ScrollView {
                VStack(spacing: 16) {
                    brandHeader
                    authPanel
                    legalLinks
                }
                .frame(maxWidth: 580)
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .sheet(isPresented: $showOfflineSheet) {
            offlineSheet
                .gymSheetPresentation()
        }
        .onChange(of: mode) { _, _ in
            clearSensitiveDrafts()
            localMessage = nil
            authService.message = nil
            focusedField = .email
        }
        .onChange(of: authService.pendingConfirmationEmail) { _, pendingEmail in
            if pendingEmail != nil {
                clearSensitiveDrafts()
            }
        }
        .onDisappear(perform: clearSensitiveDrafts)
#if DEBUG
        .onReceive(UIAuditRouter.shared.$pendingPresentation.compactMap { $0 }) { _ in
            // UI-audit: opens the device-profile sheet once; nothing is created.
            guard UIAuditRouter.shared.consume(.offlineProfileSheet) else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                offlineMessage = nil
                showOfflineSheet = true
            }
        }
#endif
    }

    private var brandHeader: some View {
        GymHeroPanel(
            contentPadding: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)
        ) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    GymBrandMark(size: 48)
                    brandTitle
                    Spacer(minLength: 4)
                    heroLanguageMenu
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center) {
                        GymBrandMark(size: 40)
                        Spacer(minLength: 10)
                        heroLanguageMenu
                    }
                    brandTitle
                }
            }
        }
    }

    private var brandTitle: some View {
        Text("GymApp")
            .font(.title2.weight(.bold))
            .accessibilityAddTraits(.isHeader)
    }

    private var heroLanguageMenu: some View {
        AppLanguageMenu(onHero: true)
            .accessibilitySortPriority(2)
    }

    private var authPanel: some View {
        GymPanel(highlighted: true) {
            VStack(alignment: .leading, spacing: 16) {
                GymSectionTitle(
                    title: authService.pendingConfirmationEmail == nil
                        ? (mode == .signIn ? "Sign in to your account" : "Create account")
                        : (authService.pendingConfirmationEmailWasSent
                            ? "Check your email"
                            : "Confirm your email first, then sign in."),
                    supporting: authService.pendingConfirmationEmail == nil
                        ? nil
                        : (authService.pendingConfirmationEmailWasSent
                            ? "We sent a confirmation link to the address below. Open the newest email from GymApp and tap “Confirm email”. Then return to GymApp and sign in."
                            : "Confirm your email first, then sign in.")
                )

                if let pendingEmail = authService.pendingConfirmationEmail {
                    emailConfirmationCard(email: pendingEmail)
                } else {
                GymSegmentedControl(
                    "Account action",
                    selection: $mode,
                    options: AuthMode.allCases.map { ($0, $0.title(languageCode: languageCode)) }
                )
                .accessibilityHint("Switch between signing in and creating an account")

                VStack(alignment: .leading, spacing: 13) {
                    emailField

                    if mode == .signUp {
                        repeatedEmailField
                        displayNameField
                    }

                    passwordField(
                        title: "Password",
                        text: $drafts.password,
                        isVisible: $passwordVisible,
                        field: .password,
                        contentType: mode == .signIn ? .password : .newPassword,
                        submitLabel: mode == .signIn ? .go : .next
                    )

                    if mode == .signUp {
                        passwordField(
                            title: "Repeat password",
                            text: $drafts.repeatedPassword,
                            isVisible: $repeatedPasswordVisible,
                            field: .repeatedPassword,
                            contentType: .newPassword,
                            submitLabel: .go
                        )
                    }

                    if mode == .signUp,
                       focusedField == .password || focusedField == .repeatedPassword {
                        Text("Use at least 6 characters (up to 72 UTF-8 bytes).")
                            .font(.caption)
                            .foregroundStyle(GymTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let localMessage {
                    GymStatusBanner(message: localMessage, isError: true)
                } else if let message = authService.message {
                    GymStatusBanner(message: message, isError: authService.messageIsError)
                }

                Button(action: submit) {
                    HStack(spacing: 9) {
                        if authService.isLoading {
                            ProgressView()
                                .tint(.white)
                                .accessibilityHidden(true)
                        }
                        Text(
                            authService.isLoading
                                ? gymLocalized("Please wait…", languageCode: languageCode)
                                : mode.submitTitle(languageCode: languageCode)
                        )
                    }
                }
                .buttonStyle(GymPrimaryButtonStyle(fillColor: GymTheme.brandFill))
                .disabled(authService.isLoading)
                .accessibilityHint(
                    gymLocalized(
                        mode == .signIn
                            ? "Signs in to your cloud account"
                            : "Creates a cloud account",
                        languageCode: languageCode
                    )
                )

                secondaryAccountActions
                }

                Divider()
                    .overlay(GymTheme.outline.opacity(0.5))

                Button {
                    localMessage = nil
                    offlineMessage = nil
                    clearSensitiveDrafts()
                    showOfflineSheet = true
                } label: {
                    Label("Continue without an account", systemImage: "iphone")
                        .font(.subheadline.weight(.medium))
                        .imageScale(.small)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(GymTheme.primary)
                .disabled(authService.isLoading)
            }
        }
    }

    private var emailField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Email")
            TextField("you@example.com", text: $drafts.email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focusedField, equals: .email)
                .onSubmit {
                    focusedField = mode == .signUp ? .repeatedEmail : .password
                }
                .gymTextFieldChrome()
                .accessibilityLabel("Email")
        }
    }

    private var repeatedEmailField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Repeat email")
            TextField("you@example.com", text: $drafts.repeatedEmail)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focusedField, equals: .repeatedEmail)
                .onSubmit { focusedField = .displayName }
                .gymTextFieldChrome()
                .accessibilityLabel("Repeat email")
        }
    }

    private var displayNameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Display name")
            TextField("Athlete", text: $drafts.displayName)
                .onChange(of: drafts.displayName) { _, newValue in
                    let clean = AuthDisplayNameRule.sanitizedDraft(newValue)
                    if clean != newValue { drafts.displayName = clean }
                }
                .textContentType(.nickname)
                .submitLabel(.next)
                .focused($focusedField, equals: .displayName)
                .onSubmit { focusedField = .password }
                .gymTextFieldChrome()
                .accessibilityLabel("Display name")
        }
    }

    private func passwordField(
        title: String,
        text: Binding<String>,
        isVisible: Binding<Bool>,
        field: AuthField,
        contentType: UITextContentType,
        submitLabel: SubmitLabel
    ) -> some View {
        let boundedText = Binding(
            get: { text.wrappedValue },
            set: { text.wrappedValue = GymLoginPasswordPolicy.boundedDraft($0) }
        )
        return VStack(alignment: .leading, spacing: 6) {
            fieldLabel(title)
            Group {
                if isVisible.wrappedValue {
                    TextField(gymLocalized(title, languageCode: languageCode), text: boundedText)
                } else {
                    SecureField(gymLocalized(title, languageCode: languageCode), text: boundedText)
                }
            }
            .textContentType(contentType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(submitLabel)
            .focused($focusedField, equals: field)
            .onSubmit {
                if field == .password, mode == .signUp {
                    focusedField = .repeatedPassword
                } else {
                    submit()
                }
            }
            .padding(.trailing, 30)
            .gymTextFieldChrome()
            // The toggle sits in an overlay (not a row sibling) so its ≥44pt
            // tap target doesn't inflate this field's height beyond the
            // email field's height — same font, same chrome padding.
            .overlay(alignment: .trailing) {
                Button {
                    isVisible.wrappedValue.toggle()
                } label: {
                    Image(systemName: isVisible.wrappedValue ? "eye.slash" : "eye")
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .foregroundStyle(GymTheme.textSecondary)
                .padding(.trailing, 2)
                .accessibilityLabel(
                    gymText(
                        isVisible.wrappedValue ? "Hide \(title.lowercased())" : "Show \(title.lowercased())",
                        isVisible.wrappedValue
                            ? "Сховати поле «\(gymLocalized(title, languageCode: languageCode).lowercased())»"
                            : "Показати поле «\(gymLocalized(title, languageCode: languageCode).lowercased())»",
                        isVisible.wrappedValue
                            ? "Скрыть поле «\(gymLocalized(title, languageCode: languageCode).lowercased())»"
                            : "Показать поле «\(gymLocalized(title, languageCode: languageCode).lowercased())»",
                        languageCode: languageCode
                    )
                )
            }
        }
    }

    @ViewBuilder
    private var secondaryAccountActions: some View {
        if mode == .signIn {
            Button("Forgot password?") {
                requestPasswordReset()
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(GymTheme.primary)
            .disabled(authService.isLoading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
        }
    }

    private func emailConfirmationCard(email pendingEmail: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "envelope.badge")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(GymTheme.primary)
                    .frame(width: 44, height: 44)
                    .background(GymTheme.primary.opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(authService.pendingConfirmationEmailWasSent ? "Confirmation link sent to" : "Email")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.textSecondary)
                    Text(pendingEmail)
                        .font(.headline)
                        .foregroundStyle(GymTheme.textPrimary)
                        .textSelection(.enabled)
                }
            }

            if authService.pendingConfirmationEmailWasSent {
                Text("If you cannot find it, check your Spam folder.")
                    .font(.caption)
                    .foregroundStyle(GymTheme.textSecondary)
            }

            if let localMessage {
                GymStatusBanner(message: localMessage, isError: true)
            } else if let message = authService.message {
                GymStatusBanner(message: message, isError: authService.messageIsError)
            }

            Button(authService.pendingConfirmationEmailWasSent ? "Send email again" : "Send confirmation email") {
                localMessage = nil
                focusedField = nil
                Task { await authService.resendConfirmation(email: pendingEmail) }
            }
            .buttonStyle(GymPrimaryButtonStyle())
            .disabled(authService.isLoading)

            Button("Use a different address") {
                drafts.email = pendingEmail
                drafts.repeatedEmail = ""
                clearSensitiveDrafts()
                localMessage = nil
                mode = .signUp
                authService.dismissEmailConfirmation(clearPendingRequest: true)
                focusedField = .email
            }
            .buttonStyle(GymSecondaryButtonStyle())
            .disabled(authService.isLoading)

            Button("Back to sign in") {
                drafts.email = pendingEmail
                clearSensitiveDrafts()
                localMessage = nil
                mode = .signIn
                authService.dismissEmailConfirmation(clearPendingRequest: false)
                focusedField = .email
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .disabled(authService.isLoading)
        }
        .padding(16)
        .background(GymTheme.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(GymTheme.primary.opacity(0.3), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }

    private var legalLinks: some View {
        GymPanel {
            VStack(spacing: 8) {
                Text("Workout data is handled under the Privacy Policy.")
                    .font(.footnote)
                    .foregroundStyle(GymTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 28) {
                        privacyLink
                        supportLink
                    }

                    VStack(spacing: 0) {
                        privacyLink
                        supportLink
                    }
                }
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
        }
    }

    private var privacyLink: some View {
        Link(destination: GymAppConfiguration.privacyPolicyURL) {
            Label("Privacy Policy", systemImage: "hand.raised")
                .lineLimit(1)
        }
        .frame(minHeight: 44)
        .accessibilityHint("Opens the privacy policy in your browser")
    }

    private var supportLink: some View {
        Link(destination: GymAppConfiguration.supportURL) {
            Label("Support", systemImage: "questionmark.circle")
                .lineLimit(1)
        }
        .frame(minHeight: 44)
        .accessibilityHint("Opens GymApp support in your browser")
    }

    private var offlineSheet: some View {
        GymBackground {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(AuthCompactCopy.offlineTitle(languageCode: languageCode))
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)

                    Text(AuthCompactCopy.offlineConsequence(languageCode: languageCode))
                        .font(.subheadline)
                        .foregroundStyle(GymTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(AuthCompactCopy.profileName(languageCode: languageCode))
                        .font(.subheadline.weight(.semibold))
                    TextField(
                        AuthCompactCopy.localPlaceholder(languageCode: languageCode),
                        text: $offlineDisplayName
                    )
                    .textContentType(.nickname)
                    .submitLabel(.done)
                    .gymTextFieldChrome()
                    .onSubmit(continueOffline)

                    if let offlineMessage {
                        GymStatusBanner(message: offlineMessage, isError: true)
                    }

                    Button(action: continueOffline) {
                        Text(AuthCompactCopy.continueOffline(languageCode: languageCode))
                    }
                    .buttonStyle(GymPrimaryButtonStyle(fillColor: GymTheme.brandFill))
                    .disabled(authService.isLoading)

                    Button {
                        showOfflineSheet = false
                    } label: {
                        Text(AuthCompactCopy.cancel(languageCode: languageCode))
                            .font(.subheadline)
                            .foregroundStyle(GymTheme.primary)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(GymTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())

                    if !authService.savedLocalProfiles.isEmpty {
                        Divider()
                            .overlay(GymTheme.outline.opacity(0.5))

                        Text(AuthCompactCopy.savedProfiles(languageCode: languageCode))
                            .font(.subheadline.weight(.semibold))

                        ForEach(authService.savedLocalProfiles) { profile in
                            Button {
                                resumeOfflineProfile(profile.id)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "person.crop.circle")
                                        .accessibilityHidden(true)
                                    Text(profile.displayName)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .accessibilityHidden(true)
                                }
                            }
                            .buttonStyle(GymSecondaryButtonStyle())
                            .disabled(authService.isLoading)
                            .accessibilityHint(
                                gymText(
                                    "Opens this saved offline profile",
                                    "Відкриває цей збережений офлайн-профіль",
                                    "Открывает этот сохранённый офлайн-профиль",
                                    languageCode: languageCode
                                )
                            )
                        }
                    }
                }
                .padding(20)
            }
        }
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(gymLocalized(title, languageCode: languageCode))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(GymTheme.textPrimary)
    }

    private func clearSensitiveDrafts() {
        drafts.clearSensitiveFields()
        passwordVisible = false
        repeatedPasswordVisible = false
    }

    private func submit() {
        guard !authService.isLoading else { return }
        localMessage = validationMessage()
        guard localMessage == nil else { return }

        let submittedEmail = drafts.email
        let submittedPassword = drafts.password
        let submittedDisplayName = AuthDisplayNameRule.normalized(drafts.displayName)
        let submittedMode = mode
        focusedField = nil
        authService.message = nil
        Task {
            switch submittedMode {
            case .signIn:
                await authService.signIn(
                    email: submittedEmail,
                    password: submittedPassword
                )
            case .signUp:
                _ = await authService.signUp(
                    email: submittedEmail,
                    password: submittedPassword,
                    displayName: submittedDisplayName
                )
            }
        }
    }

    private func requestPasswordReset() {
        localMessage = validEmail(drafts.email)
            ? nil
            : gymLocalized("Enter a valid email address first.")
        guard localMessage == nil else { return }
        let submittedEmail = drafts.email
        focusedField = nil
        Task { await authService.requestPasswordReset(email: submittedEmail) }
    }

    private func resendConfirmation() {
        localMessage = validEmail(drafts.email)
            ? nil
            : gymLocalized("Enter a valid email address first.")
        guard localMessage == nil else { return }
        let submittedEmail = drafts.email
        focusedField = nil
        Task { await authService.resendConfirmation(email: submittedEmail) }
    }

    private func continueOffline() {
        // A cloud sign-in or email link may still be completing; never race it.
        guard !authService.isLoading else { return }
        do {
            try authService.continueOffline(displayName: offlineDisplayName)
            offlineMessage = nil
            showOfflineSheet = false
        } catch AuthServiceError.duplicateLocalProfile {
            offlineMessage = AuthCompactCopy.duplicateProfile(languageCode: languageCode)
        } catch {
            offlineMessage = gymErrorMessage(error)
        }
    }

    private func resumeOfflineProfile(_ profileID: String) {
        guard !authService.isLoading else { return }
        do {
            try authService.continueOffline(profileID: profileID)
            offlineMessage = nil
            showOfflineSheet = false
        } catch {
            offlineMessage = gymErrorMessage(error)
        }
    }

    private func validationMessage() -> String? {
        guard validEmail(drafts.email) else {
            return gymLocalized("Enter a valid email address.")
        }
        guard !drafts.password.isEmpty else { return gymLocalized("Enter your password.") }

        if mode == .signIn,
           !GymLoginPasswordPolicy.accepts(drafts.password) {
            return gymLocalized(
                GymLoginPasswordPolicy.errorMessage,
                languageCode: languageCode
            )
        }

        if mode == .signUp {
            let cleanEmail = normalizedEmail(drafts.email)
            guard cleanEmail == normalizedEmail(drafts.repeatedEmail) else {
                return gymLocalized("Email addresses do not match.")
            }
            guard validPassword(drafts.password) else {
                return gymLocalized(GymPasswordPolicy.errorMessage)
            }
            guard drafts.password == drafts.repeatedPassword else {
                return gymLocalized("Passwords do not match.")
            }

            switch AuthDisplayNameRule.checkSignUp(drafts.displayName) {
            case .valid:
                break
            case .rejected(.length):
                return gymLocalized("Display name must be 2–32 characters.")
            case .rejected(.characters):
                return gymLocalized(AuthServiceError.invalidDisplayName.errorDescription ?? "")
            case .rejected(.serverRules):
                return gymLocalized(AuthServiceError.unsafeDisplayName.errorDescription ?? "")
            }
        }
        return nil
    }

    private func normalizedEmail(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func validEmail(_ value: String) -> Bool {
        let clean = normalizedEmail(value)
        let pattern = #"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$"#
        return clean.count <= 254 && clean.range(of: pattern, options: .regularExpression) != nil
    }

    private func validPassword(_ value: String) -> Bool {
        GymPasswordPolicy.accepts(value)
    }
}

enum AuthCompactCopy {
    static func localPlaceholder(languageCode: String) -> String {
        gymDefaultLocalProfileName(languageCode: languageCode)
    }

    static func offlineTitle(languageCode: String) -> String {
        gymText("Profile on this device", "Профіль на цьому пристрої", "Профиль на этом устройстве", languageCode: languageCode)
    }

    static func offlineConsequence(languageCode: String) -> String {
        gymText(
            "Workouts are stored only on this device. To keep them safe, make a backup.",
            "Тренування зберігаються лише на цьому пристрої. Щоб не втратити їх, робіть резервну копію.",
            "Тренировки хранятся только на этом устройстве. Чтобы не потерять их, делайте резервную копию.",
            languageCode: languageCode
        )
    }

    static func profileName(languageCode: String) -> String {
        gymText("Profile name", "Ім’я профілю", "Имя профиля", languageCode: languageCode)
    }

    static func continueOffline(languageCode: String) -> String {
        gymText("Continue without an account", "Продовжити без акаунта", "Продолжить без аккаунта", languageCode: languageCode)
    }

    static func cancel(languageCode: String) -> String {
        gymText("Cancel", "Скасувати", "Отмена", languageCode: languageCode)
    }

    static func savedProfiles(languageCode: String) -> String {
        gymText("Saved profiles", "Збережені профілі", "Сохранённые профили", languageCode: languageCode)
    }

    static func duplicateProfile(languageCode: String) -> String {
        gymText(
            "A saved profile already uses this name.",
            "Збережений профіль уже має таке ім’я.",
            "Сохранённый профиль уже использует это имя.",
            languageCode: languageCode
        )
    }
}

private enum AuthMode: String, CaseIterable, Identifiable {
    case signIn
    case signUp

    var id: Self { self }
    func title(languageCode: String) -> String {
        gymLocalized(self == .signIn ? "Sign in" : "Sign up", languageCode: languageCode)
    }

    func submitTitle(languageCode: String) -> String {
        gymLocalized(self == .signIn ? "Sign in" : "Create account", languageCode: languageCode)
    }
}

private enum AuthField: Hashable {
    case email
    case repeatedEmail
    case displayName
    case password
    case repeatedPassword
}
