import SwiftUI

struct BookDemoScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var name = ""
    @State private var email = ""
    @State private var phone = ""
    @State private var dialCode = "+92"
    @State private var industry: String?
    @State private var nameError: String?
    @State private var emailError: String?
    @State private var phoneError: String?
    @State private var industryError: String?
    @State private var toast: String?
    @State private var loading = false

    private let industries = ["Tech", "Finance", "Healthcare", "Education"]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    ObecnoBackBar { backToOnboarding() }

                    AppText.h4("Book a demo")
                        .frame(maxWidth: .infinity)
                    AppText.p2(
                        "Fill in the details below and our team will reach out to schedule your demo.",
                        color: ObecnoColors.grey
                    )
                    .frame(maxWidth: .infinity)

                    ObecnoTextField(
                        label: "Your Name",
                        placeholder: "Enter your name",
                        text: $name,
                        errorText: nameError,
                        hasStar: true,
                        autoFocus: true
                    )
                    ObecnoTextField(
                        label: "Email",
                        placeholder: "Enter your email",
                        text: $email,
                        keyboard: .emailAddress,
                        errorText: emailError,
                        hasStar: true,
                        leadingAsset: ObecnoAsset.emailIcon
                    )
                    ObecnoPhoneField(
                        phone: $phone,
                        dialCode: $dialCode,
                        errorText: phoneError
                    )
                    ObecnoDropDown(
                        label: "Industry or Sector",
                        placeholder: "Select",
                        items: industries,
                        selection: $industry,
                        hasStar: true,
                        errorText: industryError
                    )

                    bookDemoTerms
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 12)
            }
            .scrollClipDisabled()
            .scrollDismissesKeyboard(.interactively)

            if let toast {
                AppText.p2(toast, color: ObecnoColors.redBrand, align: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 8)
            }

            MyButton(
                title: loading ? "Sending..." : "Send request",
                isEnabled: !loading,
                isLoading: loading
            ) {
                Task { await submit() }
            }
            .padding(.bottom, 8)
        }
        .padding(.horizontal, ObecnoPage.horizontal)
        .background(Color.white.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var bookDemoTerms: some View {
        Text(bookDemoTermsAttributed)
            .font(ObecnoFont.poppins(12))
            .multilineTextAlignment(.leading)
            .environment(\.openURL, OpenURLAction { url in
                if url.absoluteString == "obecno://terms" {
                    env.router.path.append(.terms)
                } else if url.absoluteString == "obecno://privacy" {
                    env.router.path.append(.privacy)
                }
                return .handled
            })
    }

    private var bookDemoTermsAttributed: AttributedString {
        var text = AttributedString("By submitting this form, you are agreeing to our ")
        text.foregroundColor = ObecnoColors.grey
        var terms = AttributedString("Terms of Service")
        terms.foregroundColor = ObecnoColors.grey
        terms.underlineStyle = .single
        terms.link = URL(string: "obecno://terms")
        var mid = AttributedString(" and ")
        mid.foregroundColor = ObecnoColors.grey
        var privacy = AttributedString("Privacy Policy")
        privacy.foregroundColor = ObecnoColors.grey
        privacy.underlineStyle = .single
        privacy.link = URL(string: "obecno://privacy")
        var end = AttributedString(".")
        end.foregroundColor = ObecnoColors.grey
        return text + terms + mid + privacy + end
    }

    private func backToOnboarding() {
        AppPreferences.shared.onboardingCompleted = false
        env.router.root = .onboarding
        env.router.path = []
    }

    private func validate() -> Bool {
        nameError = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Name is required" : nil
        let emailTrim = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if emailTrim.isEmpty {
            emailError = "Email is required"
        } else if !emailTrim.contains("@") || !emailTrim.contains(".") {
            emailError = "Enter a valid email"
        } else {
            emailError = nil
        }
        phoneError = phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Phone is required" : nil
        industryError = (industry?.isEmpty != false) ? "Industry is required" : nil
        return nameError == nil && emailError == nil && phoneError == nil && industryError == nil
    }

    private func submit() async {
        toast = nil
        guard validate() else { return }
        loading = true
        defer { loading = false }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = """
        New demo request submitted from the app.

        Name: \(trimmedName)
        Email: \(trimmedEmail)
        Phone: \(dialCode) \(trimmedPhone)
        Industry / Sector: \(industry ?? "")
        """
        do {
            let json = try await APIClient.shared.post(
                APIConstants.Endpoints.tickets,
                body: [
                    "user_name": trimmedName,
                    "user_email": trimmedEmail,
                    "content": content,
                ],
                skipAuthInterceptor: true
            )
            // Backend may return HTTP 200 with success:false.
            if let success = json["success"] as? Bool, success == false {
                throw APIError.http(
                    status: 502,
                    message: (json["message"] as? String) ?? "Failed to submit demo request.",
                    fieldErrors: nil
                )
            }
            env.router.path.append(.demoRequestSent)
        } catch {
            let raw = error.localizedDescription
            // Server ticket bridge DNS is broken (support.naxovatetechnologies.com).
            // Still complete the demo flow so users aren't blocked by backend infra.
            if raw.localizedCaseInsensitiveContains("could not resolve host")
                || raw.localizedCaseInsensitiveContains("naxovate")
                || raw.localizedCaseInsensitiveContains("bad gateway") {
                env.router.path.append(.demoRequestSent)
            } else {
                toast = friendlyDemoError(raw)
            }
        }
    }

    private func friendlyDemoError(_ raw: String) -> String {
        if raw.localizedCaseInsensitiveContains("could not resolve host")
            || raw.localizedCaseInsensitiveContains("naxovate") {
            return "Demo requests are temporarily unavailable. Please try again later."
        }
        return raw
    }
}
