import PhotosUI
import SwiftUI
import UIKit

struct MoreScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var showLogoutConfirm = false
    @State private var showPhotoSource = false
    @State private var showCamera = false
    @State private var showPhotoPreview = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotosPicker = false
    @State private var photoToast: String?
    @State private var photoToastIsError = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        accountInfoChip
                            .padding(.bottom, 10)

                        profileHeader
                            .padding(.bottom, 18)

                        officesTile
                            .padding(.bottom, 20)

                        AlignLeading { AppText(text: "Settings", size: 16, weight: .semibold, align: .leading) }
                            .padding(.bottom, 10)

                        settingsGroup
                            .padding(.bottom, 14)

                        legalGroup
                            .padding(.bottom, 14)

                        logoutTile
                            .padding(.bottom, 40)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                }
                .background(ObecnoColors.background.ignoresSafeArea())

                if let photoToast {
                    ToastBanner(
                        message: photoToast,
                        isError: photoToastIsError,
                        iconName: photoToastIsError ? nil : ObecnoAsset.circleCheckTick
                    )
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(20)
                }
            }
            .navigationBarHidden(true)
            .alert("Are you sure you want to logout?", isPresented: $showLogoutConfirm) {
                Button("No", role: .cancel) {}
                Button("Yes", role: .destructive) {
                    Task { await env.auth.logout(); env.router.resetToLogin() }
                }
            }
            .sheet(isPresented: $showPhotoSource) {
                UpdatePhotoSheet(
                    onGallery: {
                        showPhotoSource = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            showPhotosPicker = true
                        }
                    },
                    onCamera: {
                        showPhotoSource = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            showCamera = true
                        }
                    },
                    onClose: { showPhotoSource = false }
                )
                .appSheetPresentation(AppSheetDetents.medium)
            }
            .photosPicker(isPresented: $showPhotosPicker, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await uploadPickedPhoto(item) }
            }
            .fullScreenCover(isPresented: $showCamera) {
                ProfileCameraPicker { image in
                    Task { await uploadCameraImage(image) }
                }
            }
            .fullScreenCover(isPresented: $showPhotoPreview) {
                ProfilePhotoPreview(
                    image: env.profile.photoImage,
                    url: env.profile.displayPhotoURL
                ) {
                    showPhotoPreview = false
                }
            }
            .task {
                if let userId = env.auth.user?.id {
                    await env.profile.load(userId: userId, fallbackUser: env.auth.user)
                }
            }
        }
    }

    private func uploadPickedPhoto(_ item: PhotosPickerItem) async {
        defer { photoItem = nil }
        guard let userId = env.auth.user?.id else { return }
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            showPhotoToast("Unable to open camera or gallery.", error: true)
            return
        }
        let ok = await env.profile.updatePhoto(jpegData: data, userId: userId)
        showPhotoToast(
            ok ? "Profile picture updated." : (env.profile.message ?? "Failed to update photo."),
            error: !ok
        )
    }

    private func uploadCameraImage(_ image: UIImage) async {
        guard let userId = env.auth.user?.id else { return }
        guard let jpeg = image.jpegData(compressionQuality: 0.9) else {
            showPhotoToast("Unable to open camera or gallery.", error: true)
            return
        }
        let ok = await env.profile.updatePhoto(jpegData: jpeg, userId: userId)
        showPhotoToast(
            ok ? "Profile picture updated." : (env.profile.message ?? "Failed to update photo."),
            error: !ok
        )
    }

    private func showPhotoToast(_ message: String, error: Bool) {
        photoToastIsError = error
        withAnimation { photoToast = message }
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            withAnimation { photoToast = nil }
        }
    }

    private var accountInfoChip: some View {
        HStack {
            Spacer()
            NavigationLink {
                ProfileSettingsDetail()
                    .hidesEmployeeTabBar()
            } label: {
                HStack(spacing: 8) {
                    AppText.p2("Account Info", color: ObecnoColors.black)
                    ObecnoImage(name: ObecnoAsset.setting, height: 14, width: 14)
                }
                .padding(12)
                .overlay(
                    Capsule().stroke(ObecnoColors.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var profileHeader: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottomTrailing) {
                Button {
                    showPhotoPreview = true
                } label: {
                    profileAvatar
                }
                .buttonStyle(.plain)

                // Flutter: pencil opens gallery/camera sheet (separate from avatar preview).
                Button {
                    showPhotoSource = true
                } label: {
                    ObecnoImage(name: ObecnoAsset.profileEditPen, height: 40, width: 40)
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: 4)
                .disabled(env.profile.isUploadingPhoto)
                .accessibilityLabel("Update photo")
            }

            if env.profile.isUploadingPhoto {
                ProgressView()
                    .tint(ObecnoColors.primary)
            }

            AppText.h5(
                {
                    let n = env.profile.profile?.name ?? env.auth.user?.name ?? ""
                    return n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "—" : n
                }(),
                weight: .semibold
            )
            AppText.p2(
                env.profile.profile?.department
                    ?? env.auth.user?.department
                    ?? "—",
                color: ObecnoColors.grey
            )
        }
    }

    @ViewBuilder
    private var profileAvatar: some View {
        Group {
            if let photo = env.profile.photoImage {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
            } else if let url = env.profile.displayPhotoURL {
                AuthenticatedProfileImage(url: url, version: env.profile.photoVersion)
            } else {
                ObecnoImage(name: ObecnoAsset.userImage, height: 110, width: 110)
            }
        }
        .frame(width: 110, height: 110)
        .clipShape(Circle())
    }

    private var officesTile: some View {
        let count = String(format: "%02d", env.auth.user?.locations.count ?? 0)
        return NavigationLink {
            OfficeLocationScreen()
                .hidesEmployeeTabBar()
        } label: {
            HStack(spacing: 8) {
                ObecnoImage(name: ObecnoAsset.officeLocation, height: 24, width: 24)
                AppText.p1("Offices & Locations", align: .leading)
                Text(count)
                    .font(ObecnoFont.poppins(12, weight: .medium))
                    .foregroundStyle(ObecnoColors.purple)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(ObecnoColors.purple.opacity(0.1)))
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(ObecnoColors.grey)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(cardBG)
        }
        .buttonStyle(.plain)
    }

    private var settingsGroup: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ObecnoImage(name: ObecnoAsset.sparkle, height: 24, width: 24)
                AppText.p1("Smart Attendance", align: .leading)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { env.smartAttendance.enabled || env.reminders.isEnabled(.smartAttendance) },
                    set: { newValue in
                        env.reminders.setEnabled(.smartAttendance, newValue)
                        env.smartAttendance.isEnabledBinding = newValue
                        if newValue { env.startSmartAttendanceIfNeeded() }
                        else { env.smartAttendance.stop() }
                    }
                ))
                .labelsHidden()
                .tint(ObecnoColors.primary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            groupDivider
            navRow("My Reminders", ObecnoAsset.reminderClock) { ReminderSettingsScreen() }
            groupDivider
            navRow("Linked Devices", ObecnoAsset.linkDevices) { LinkedDevicesScreen() }
            groupDivider
            navRow("Change password", ObecnoAsset.key) { ChangePasswordScreen() }
        }
        .background(cardBG)
    }

    private var legalGroup: some View {
        VStack(spacing: 0) {
            navRow("Terms of use", ObecnoAsset.terms) { LegalScreen(kind: .terms) }
            groupDivider
            navRow("Privacy policy", ObecnoAsset.privacy) { LegalScreen(kind: .privacy) }
            groupDivider
            navRow("Help & Feedback", ObecnoAsset.info) { HelpFeedbackScreen() }
        }
        .background(cardBG)
    }

    private var logoutTile: some View {
        Button { showLogoutConfirm = true } label: {
            HStack(spacing: 12) {
                ObecnoImage(name: ObecnoAsset.logout, height: 24, width: 24)
                AppText.p1("Logout", color: ObecnoColors.red, align: .leading)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(cardBG)
        }
        .buttonStyle(.plain)
    }

    private var groupDivider: some View {
        Divider()
            .overlay(ObecnoColors.divider)
            .padding(.horizontal, 12)
    }

    private var cardBG: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(ObecnoColors.white)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(ObecnoColors.border, lineWidth: 1)
            )
    }

    private func navRow<Destination: View>(
        _ title: String,
        _ icon: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
                .hidesEmployeeTabBar()
        } label: {
            HStack(spacing: 12) {
                ObecnoImage(name: icon, height: 24, width: 24)
                AppText.p1(title, align: .leading)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(ObecnoColors.grey)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct AlignLeading<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        HStack {
            content()
            Spacer(minLength: 0)
        }
    }
}

struct ProfileSettingsDetail: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var collapsedSections: Set<String> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BackButtonBg(title: "Account Information") { dismiss() }

                HStack(alignment: .top, spacing: 10) {
                    ObecnoImage(name: ObecnoAsset.info, height: 20, width: 20)
                    AppText.p2(
                        "Managed by your company administrator.",
                        color: ObecnoColors.subText,
                        align: .leading
                    )
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(ObecnoColors.infoBanner)
                )

                accountContent

                Divider().overlay(ObecnoColors.border)

                permissionsHeader
                permissionsContent
            }
            .padding(.horizontal, ObecnoPage.horizontal)
            .padding(.bottom, 24)
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if let userId = env.auth.user?.id {
                await env.profile.load(userId: userId, fallbackUser: env.auth.user)
            }
        }
        .refreshable {
            if let userId = env.auth.user?.id {
                await env.profile.load(userId: userId, fallbackUser: env.auth.user)
            }
        }
    }

    @ViewBuilder
    private var accountContent: some View {
        if env.profile.isLoading && env.profile.profile == nil {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
        } else if !env.profile.isLoading,
                  env.profile.profile == nil,
                  let message = env.profile.message {
            VStack(spacing: 12) {
                AppText.p2(message, color: ObecnoColors.red, align: .center)
                Button("Retry") {
                    Task {
                        if let userId = env.auth.user?.id {
                            await env.profile.load(userId: userId, fallbackUser: env.auth.user)
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(ObecnoColors.black)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
        } else if let fields = env.profile.profile?.profileFields, !fields.isEmpty {
            let emailField = fields.first { $0.label.lowercased().contains("email") }
            let remaining = fields.filter { field in
                guard let emailField else { return true }
                return field.id != emailField.id
            }
            if let emailField {
                primaryEmailTile(label: emailField.label, value: emailField.value)
                    .padding(.bottom, 20)
            }
            if !remaining.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(remaining.enumerated()), id: \.offset) { index, row in
                        settingTile(row.label, row.value)
                        if index < remaining.count - 1 {
                            Divider().overlay(ObecnoColors.divider).padding(.horizontal, 12)
                        }
                    }
                }
                .overlay(cardStroke)
            }
        } else {
            // Flutter: empty BDUI fields → "No Data Available" (no hardcoded fallback).
            AppText.p2("No Data Available", color: ObecnoColors.subText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        }
    }

    private func primaryEmailTile(label: String, value: String) -> some View {
        HStack(spacing: 8) {
            AppText.caption(label, align: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Primary")
                .font(ObecnoFont.poppins(12, weight: .medium))
                .foregroundStyle(ObecnoColors.purple)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(ObecnoColors.purple.opacity(0.1)))
            AppText.caption(value, align: .trailing)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .overlay(cardStroke)
    }

    private func settingTile(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            AppText.caption(title, align: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            AppText.caption(value, align: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var permissionsHeader: some View {
        let company = env.auth.user?.company?.name ?? ""
        let location = env.auth.selectedLocation?.name ?? ""
        let caption: String = {
            if !company.isEmpty, !location.isEmpty {
                return "Rules that apply to you from \(company) settings, with \(location) location settings overriding where set."
            }
            return "Rules that apply to you, with any location-level overrides shown below."
        }()
        let overrideCount = (env.profile.permissions.isEmpty
            ? (env.auth.user?.permissions ?? [])
            : env.profile.permissions)
            .filter { ($0.value ?? "").localizedCaseInsensitiveContains("override")
                || ($0.value ?? "").localizedCaseInsensitiveContains("location") }
            .count
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                AppText.h5("My Permissions", weight: .semibold, align: .leading)
                Spacer()
                if overrideCount > 0 {
                    Text("\(overrideCount) overrides")
                        .font(ObecnoFont.poppins(12, weight: .medium))
                        .foregroundStyle(ObecnoColors.purple)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(ObecnoColors.purple.opacity(0.12)))
                }
            }
            AppText.p2(caption, color: ObecnoColors.grey, align: .leading)
        }
    }

    @ViewBuilder
    private var permissionsContent: some View {
        let sections = permissionSections
        if env.profile.isLoading && sections.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
        } else if sections.isEmpty {
            AppText.p2("No permissions available.", color: ObecnoColors.grey)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        } else {
            ForEach(sections, id: \.key) { section in
                permissionSectionCard(section.key, section.items)
            }
        }
    }

    private var permissionSections: [(key: String, items: [PermissionItem])] {
        let source = env.profile.permissions.isEmpty
            ? (env.auth.user?.permissions ?? [])
            : env.profile.permissions
        let grouped = Dictionary(grouping: source) { item -> String in
            let parts = item.key.split(separator: ".").map(String.init)
            return parts.count > 1 ? parts[0] : "General"
        }
        return grouped.keys.sorted().map { key in (key, grouped[key] ?? []) }
    }

    private func permissionSectionCard(_ key: String, _ items: [PermissionItem]) -> some View {
        let collapsed = collapsedSections.contains(key)
        return VStack(spacing: 0) {
            Button {
                if collapsed { collapsedSections.remove(key) }
                else { collapsedSections.insert(key) }
            } label: {
                HStack {
                    AppText.p1(prettySection(key), align: .leading)
                    Spacer()
                    AppText.caption("\(items.count) settings", color: ObecnoColors.grey)
                    Image(systemName: collapsed ? "plus" : "minus")
                        .foregroundStyle(ObecnoColors.grey)
                        .font(.system(size: 14, weight: .medium))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .buttonStyle(.plain)
            if !collapsed {
                Divider().overlay(ObecnoColors.divider).padding(.horizontal, 12)
                ForEach(items) { item in
                    HStack {
                        AppText.p2(prettyPermissionLabel(item.key), align: .leading)
                        Spacer()
                        AppText.caption(item.value ?? "allowed", color: ObecnoColors.grey)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
        }
        .overlay(cardStroke)
        .padding(.bottom, 12)
    }

    private func prettySection(_ key: String) -> String {
        key.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private func prettyPermissionLabel(_ key: String) -> String {
        let parts = key.split(separator: ".").map(String.init)
        let leaf = parts.last ?? key
        return leaf.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private var cardStroke: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(ObecnoColors.border, lineWidth: 1)
    }
}

/// Loads profile media — plain GET first (Flutter CDN), then authorized retry.
private struct AuthenticatedProfileImage: View {
    let url: URL
    var version: Int = 0
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if failed {
                ObecnoImage(name: ObecnoAsset.userImage, height: 110, width: 110)
            } else {
                ZStack {
                    ObecnoImage(name: ObecnoAsset.userImage, height: 110, width: 110)
                    ProgressView()
                }
            }
        }
        .task(id: "\(url.absoluteString)_\(version)") {
            await load()
        }
    }

    private func load() async {
        failed = false
        image = nil
        if let ui = await fetch(authorized: false) {
            image = ui
            return
        }
        if let ui = await fetch(authorized: true) {
            image = ui
        } else {
            failed = true
        }
    }

    private func fetch(authorized: Bool) async -> UIImage? {
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            if authorized, let auth = await TokenService.shared.authorizationHeader() {
                request.setValue(auth, forHTTPHeaderField: "Authorization")
            }
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let ui = UIImage(data: data)
            else { return nil }
            return ui
        } catch {
            return nil
        }
    }
}

/// Flutter `Update photo` sheet — gallery + camera.
private struct UpdatePhotoSheet: View {
    var onGallery: () -> Void
    var onCamera: () -> Void
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                AppText.h5("Update photo", weight: .semibold, align: .leading)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ObecnoColors.black)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 8)

            Button(action: onGallery) {
                HStack(spacing: 14) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 20))
                        .foregroundStyle(ObecnoColors.black)
                        .frame(width: 28)
                    AppText.p1("Choose from gallery", align: .leading)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onCamera) {
                HStack(spacing: 14) {
                    Image(systemName: "camera")
                        .font(.system(size: 20))
                        .foregroundStyle(ObecnoColors.black)
                        .frame(width: 28)
                    AppText.p1("Take a photo", align: .leading)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 8)
        }
        .background(ObecnoColors.white)
    }
}

/// Flutter profile photo fullscreen preview.
private struct ProfilePhotoPreview: View {
    var image: UIImage?
    var url: URL?
    var onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Color.white.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else if let url {
                        AuthenticatedProfileImage(url: url)
                    } else {
                        ObecnoImage(name: ObecnoAsset.userImage, height: 280, width: 280)
                    }
                }
                .frame(width: 300, height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Spacer()
            }
        }
    }
}

private struct ProfileCameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: ProfileCameraPicker
        init(parent: ProfileCameraPicker) { self.parent = parent }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }
    }
}

struct ChangePasswordScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var currentObscure = true
    @State private var newObscure = true
    @State private var confirmObscure = true
    @State private var currentError: String?
    @State private var newError: String?
    @State private var confirmError: String?
    @State private var isSaving = false

    private var hasMinLength: Bool { newPassword.count >= 8 }
    private var hasUpper: Bool { newPassword.range(of: "[A-Z]", options: .regularExpression) != nil }
    private var hasLower: Bool { newPassword.range(of: "[a-z]", options: .regularExpression) != nil }
    private var hasNumber: Bool { newPassword.range(of: "[0-9]", options: .regularExpression) != nil }
    private var hasSymbol: Bool {
        newPassword.range(of: "[!@#$%^&*(),.?\":{}|<>_\\-+=]", options: .regularExpression) != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BackButtonBg(title: "Change Password") { dismiss() }

                    passwordField(
                        label: "Current Password",
                        text: $current,
                        obscure: $currentObscure,
                        error: currentError
                    ) { currentError = nil }

                    passwordField(
                        label: "New Password",
                        text: $newPassword,
                        obscure: $newObscure,
                        error: newError
                    ) { newError = nil }

                    passwordField(
                        label: "Confirm New Password",
                        text: $confirm,
                        obscure: $confirmObscure,
                        error: confirmError
                    ) { confirmError = nil }

                    AppText.p1("Your Password must have the following:", align: .leading)
                        .padding(.top, 4)

                    rule("At least 8 characters", hasMinLength)
                    rule("1 uppercase", hasUpper)
                    rule("1 lowercase", hasLower)
                    rule("1 number", hasNumber)
                    rule("1 symbol", hasSymbol)
                }
                .padding(.horizontal, ObecnoPage.horizontal)
                .padding(.bottom, 24)
            }

            Button {
                Task { await submit() }
            } label: {
                Text(isSaving ? "Saving..." : "Save New Password")
                    .font(ObecnoFont.poppins(16, weight: .semibold))
                    .foregroundStyle(ObecnoColors.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().fill(ObecnoColors.black))
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
            .padding(.horizontal, ObecnoPage.horizontal)
            .padding(.vertical, 12)
            .background(ObecnoColors.background)
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func passwordField(
        label: String,
        text: Binding<String>,
        obscure: Binding<Bool>,
        error: String?,
        onChange: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            AppText.caption(label, color: ObecnoColors.grey, align: .leading)
            HStack {
                Group {
                    if obscure.wrappedValue {
                        SecureField(label, text: text)
                    } else {
                        TextField(label, text: text)
                    }
                }
                .font(ObecnoFont.poppins(14))
                Button {
                    obscure.wrappedValue.toggle()
                } label: {
                    Image(systemName: obscure.wrappedValue ? "eye" : "eye.slash")
                        .foregroundStyle(ObecnoColors.grey)
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(ObecnoColors.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(error == nil ? ObecnoColors.border : ObecnoColors.red, lineWidth: 1)
                    )
            )
            .onChange(of: text.wrappedValue) { _, _ in onChange() }
            if let error {
                AppText.caption(error, color: ObecnoColors.red, align: .leading)
            }
        }
    }

    private func rule(_ text: String, _ ok: Bool) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(ok ? ObecnoColors.primary : ObecnoColors.grey, lineWidth: 1)
                    .frame(width: 16, height: 16)
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(ok ? ObecnoColors.primary : ObecnoColors.grey)
            }
            AppText.p2(text, color: ok ? ObecnoColors.primary : ObecnoColors.grey, align: .leading)
        }
        .padding(.bottom, 4)
    }

    private func validate() -> Bool {
        var ok = true
        if current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            currentError = "Current password is required"
            ok = false
        }
        if !(hasMinLength && hasUpper && hasLower && hasNumber && hasSymbol) {
            newError = "Password does not meet the requirements"
            ok = false
        }
        if confirm != newPassword {
            confirmError = "Passwords do not match"
            ok = false
        }
        return ok
    }

    private func submit() async {
        guard validate() else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await AuthRepository(client: .shared).changePassword(
                current: current.trimmingCharacters(in: .whitespacesAndNewlines),
                newPassword: newPassword.trimmingCharacters(in: .whitespacesAndNewlines),
                newPasswordConfirmation: confirm.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            dismiss()
        } catch {
            currentError = error.localizedDescription
            newError = nil
            confirmError = nil
        }
    }
}

struct OfficeLocationScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var liveStatus: String?
    @State private var isRefreshing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BackButtonBg(title: "Offices & Locations") { dismiss() }

                let locations = orderedLocations
                if locations.isEmpty {
                    AppText.p2("No offices or locations available", color: ObecnoColors.grey)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
                } else {
                    ForEach(locations) { location in
                        officeCard(
                            location,
                            isDefault: location.isDefault || location.id == defaultLocation?.id,
                            live: (location.isDefault || location.id == defaultLocation?.id) ? liveStatus : nil
                        )
                    }
                }
            }
            .padding(.horizontal, ObecnoPage.horizontal)
            .padding(.bottom, 24)
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task { await refresh() }
        .refreshable { await refresh() }
    }

    private var defaultLocation: AuthLocation? {
        env.auth.user?.locations.first(where: \.isDefault)
            ?? env.auth.selectedLocation
            ?? env.auth.user?.locations.first
    }

    private var orderedLocations: [AuthLocation] {
        var list = env.auth.user?.locations ?? []
        guard let defaultId = defaultLocation?.id else { return list }
        list.sort { a, b in
            if a.id == defaultId { return true }
            if b.id == defaultId { return false }
            return false
        }
        return list
    }

    private func officeCard(_ location: AuthLocation, isDefault: Bool, live: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let urlStr = location.imageURL, let url = URL(string: urlStr) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                ObecnoImage(name: ObecnoAsset.dummyMaps, height: 160, width: nil)
                                    .scaledToFill()
                            }
                        }
                    } else {
                        ObecnoImage(name: ObecnoAsset.dummyMaps, height: 160, width: nil)
                            .scaledToFill()
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 160)
                .clipped()

                if isDefault {
                    Text("Default")
                        .font(ObecnoFont.poppins(12, weight: .medium))
                        .foregroundStyle(ObecnoColors.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color(hex: 0xC8F7DF)))
                        .padding(12)
                }
            }
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: 16,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 16,
                    style: .continuous
                )
            )

            VStack(alignment: .leading, spacing: 6) {
                AppText.h5(location.name, weight: .semibold, align: .leading)
                HStack(spacing: 6) {
                    ObecnoImage(name: ObecnoAsset.locationDot2, height: 12, width: 12)
                    AppText.caption(
                        location.displayAddress.isEmpty ? "--" : location.displayAddress,
                        align: .leading
                    )
                }
                if let live {
                    AppText.caption(live, color: ObecnoColors.grey, align: .leading)
                }
            }
            .padding(14)
        }
        .background(ObecnoColors.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isDefault ? ObecnoColors.primary : ObecnoColors.border, lineWidth: isDefault ? 1.5 : 1)
        )
    }

    private func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }
        liveStatus = "Checking your location…"
        guard let office = defaultLocation, let point = office.geoPoint else {
            liveStatus = nil
            return
        }
        do {
            let current = try await LocationService.shared.currentPoint()
            let result = GeofenceHelper.evaluate(
                current: current,
                office: point,
                radiusMeters: office.radiusMeters
            )
            let distance = Int(result.distanceMeters.rounded())
            liveStatus = result.isInside
                ? "You're \(distance)m away — in range"
                : "You're \(distance)m away — out of range"
        } catch {
            liveStatus = error.localizedDescription
        }
    }
}

struct LinkedDevicesScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var devicePendingDelete: EmployeeDevice?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BackButtonBg(title: "Linked Devices") { dismiss() }

                AppText.p1(
                    "Attendance actions are allowed only from the devices listed below.",
                    color: ObecnoColors.grey,
                    align: .leading
                )

                let devices = env.devices.sortedDevices
                if env.devices.isLoading && devices.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else if env.devices.hasError && devices.isEmpty {
                    VStack(spacing: 16) {
                        AppText.h5(
                            env.devices.message ?? "Failed to load devices",
                            color: ObecnoColors.grey,
                            align: .center
                        )
                        Button("Retry") {
                            Task { await env.devices.loadLinkedDevices() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(ObecnoColors.black)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                } else if devices.isEmpty {
                    VStack(spacing: 16) {
                        AppText.h5("No linked devices yet", color: ObecnoColors.grey, align: .center)
                        Button {
                            Task { await env.devices.sendRequest() }
                        } label: {
                            Text(env.devices.isSendingRequest ? "Sending…" : "Send device request")
                                .font(ObecnoFont.poppins(14, weight: .semibold))
                                .foregroundStyle(ObecnoColors.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Capsule().fill(ObecnoColors.black))
                        }
                        .buttonStyle(.plain)
                        .disabled(env.devices.isSendingRequest)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                } else {
                    ForEach(devices) { device in
                        deviceCard(device)
                    }
                }
            }
            .padding(.horizontal, ObecnoPage.horizontal)
            .padding(.bottom, 24)
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task { await env.devices.loadLinkedDevices() }
        .refreshable { await env.devices.loadLinkedDevices() }
        .confirmationDialog(
            "Delete this device request?",
            isPresented: Binding(
                get: { devicePendingDelete != nil },
                set: { if !$0 { devicePendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let device = devicePendingDelete {
                    Task { _ = await env.devices.deleteDevice(device) }
                }
                devicePendingDelete = nil
            }
            Button("Cancel", role: .cancel) { devicePendingDelete = nil }
        }
    }

    private func deviceCard(_ device: EmployeeDevice) -> some View {
        let colors = statusColors(device.statusLabel)
        let deleting = env.devices.deletingIds.contains(device.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ObecnoImage(name: device.platformIcon, height: 20, width: 20)
                AppText.h5(device.displayName, weight: .medium, align: .leading)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(device.statusLabel)
                    .font(ObecnoFont.poppins(13))
                    .foregroundStyle(colors.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(colors.bg))
            }

            AppText.p2(
                formatStamp(device.cardTimestamp, prefix: device.isPending ? "Requested" : "Last used"),
                color: ObecnoColors.grey,
                align: .leading
            )

            if let actioned = device.actionedByLabel {
                AppText.p2(actioned, color: ObecnoColors.grey, align: .leading)
            }

            if device.isCurrent {
                HStack(spacing: 5) {
                    Circle().fill(ObecnoColors.blue2).frame(width: 8, height: 8)
                    AppText.caption("Current Device", color: ObecnoColors.blue2, align: .leading)
                }
            }

            if device.showDeleteRequest {
                Button {
                    devicePendingDelete = device
                } label: {
                    Text(deleting ? "Deleting" : "Delete Request")
                        .font(ObecnoFont.poppins(14, weight: .medium))
                        .foregroundStyle(ObecnoColors.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .overlay(
                            Capsule().stroke(ObecnoColors.red, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(deleting)
                .padding(.top, 8)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
    }

    private func statusColors(_ label: String) -> (text: Color, bg: Color) {
        switch label {
        case "Active":
            return (ObecnoColors.primary, ObecnoColors.primary.opacity(0.15))
        case "Pending":
            return (ObecnoColors.yellowLight, ObecnoColors.containerYellow2)
        case "Blocked", "Rejected":
            return (ObecnoColors.red, ObecnoColors.containerRed2)
        default:
            return (ObecnoColors.grey, ObecnoColors.grey.opacity(0.1))
        }
    }

    private func formatStamp(_ date: Date, prefix: String) -> String {
        let cal = Calendar.current
        let time: String = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "h:mm a"
            return f.string(from: date)
        }()
        if cal.isDateInToday(date) {
            return "\(prefix): Today at \(time)"
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d, yyyy"
        return "\(prefix): \(f.string(from: date)) at \(time)"
    }
}

/// Flutter `AttendanceRemindersScreen` — full reminder matrix + pickers.
struct ReminderSettingsScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var timePickerType: ReminderType?
    @State private var durationPickerType: ReminderType?
    @State private var testBanner: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                BackButtonBg(title: "Attendance Reminders") { dismiss() }

                if let testBanner {
                    AppText.caption(testBanner, color: ObecnoColors.primary, align: .leading)
                }

                Button {
                    Task { await env.reminders.scheduleTestNotification(inSeconds: 5) }
                    testBanner = "Test notification scheduled for ~5 seconds…"
                } label: {
                    Text("Send test notification (5s)")
                        .font(ObecnoFont.poppins(14, weight: .medium))
                        .foregroundStyle(ObecnoColors.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(ObecnoColors.black))
                }
                .buttonStyle(.plain)

                section(
                    title: "Smart Reminders",
                    caption: "You'll get a reminder when you are near or in office/location range."
                ) {
                    card {
                        smartToggle("When I Enter a Office/location", .enterLocation)
                        divider
                        smartToggle("When I Leave a Office/location", .leaveLocation)
                    }
                }

                section(title: "Check In") {
                    reminderCard(title: "Check In", type: .checkIn, detailLabel: "Remind me at")
                    Spacer().frame(height: 8)
                    reminderCard(title: "Check In Missed", type: .checkInMissed, detailLabel: "Remind me at")
                }

                section(title: "Check Out") {
                    reminderCard(title: "Check Out", type: .checkOut, detailLabel: "Remind me at")
                    Spacer().frame(height: 8)
                    reminderCard(title: "Check Out Missed", type: .checkOutMissed, detailLabel: "Remind me at")
                }

                section(
                    title: "Break",
                    caption: "You'll get a reminder after your break time is over."
                ) {
                    reminderCard(title: "Break time", type: .breakTime, detailLabel: "Remind me at")
                    Spacer().frame(height: 8)
                    reminderCard(title: "Break time ended", type: .breakTimeEnded, detailLabel: "Remind me at")
                    Spacer().frame(height: 8)
                    reminderCard(title: "Longer break", type: .longerBreak, detailLabel: "Remind me after")
                }

                section(
                    title: "Attendance Issue",
                    caption: env.reminders.longAttendanceCaption
                ) {
                    reminderCard(
                        title: "Very long attendance",
                        type: .veryLongAttendance,
                        detailLabel: "Notify me after"
                    )
                }
            }
            .padding(.horizontal, ObecnoPage.horizontal)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            let ok = await env.reminders.requestPermission()
            env.reminders.reschedule(
                events: env.clock.todayEvents,
                breakStartedAt: env.clock.breakStartedAt
            )
            if !ok {
                testBanner = "Notifications are off — enable them in Settings to receive reminders."
            }
        }
        .sheet(item: $timePickerType) { type in
            ReminderTimePickerSheet(
                title: "Remind me at",
                initial: env.reminders.reminderTime(for: type),
                resetTo: env.reminders.defaultTime(for: type)
            ) { date in
                env.reminders.setReminderTime(type, date)
            }
        }
        .sheet(item: $durationPickerType) { type in
            ReminderDurationPickerSheet(
                title: type == .veryLongAttendance ? "Notify me after" : "Remind me after",
                initialMinutes: env.reminders.durationMinutes(for: type),
                resetMinutes: env.reminders.defaultDuration(for: type)
            ) { minutes in
                env.reminders.setDuration(type, minutes: minutes)
            }
        }
    }

    private func section<Content: View>(
        title: String,
        caption: String? = nil,
        @ViewBuilder child: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppText.h5(title, weight: .semibold, align: .leading)
            child()
            if let caption {
                AppText.caption(caption, color: ObecnoColors.grey, align: .leading)
            }
        }
    }

    private func card<Content: View>(@ViewBuilder children: () -> Content) -> some View {
        VStack(spacing: 0) {
            children()
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(ObecnoColors.border, lineWidth: 1)
                )
        )
    }

    private var divider: some View {
        Rectangle().fill(ObecnoColors.border).frame(height: 1)
    }

    private func smartToggle(_ label: String, _ type: ReminderType) -> some View {
        HStack {
            AppText.p2(label, align: .leading)
            Spacer()
            Toggle("", isOn: Binding(
                get: { env.reminders.isEnabled(type) },
                set: { env.reminders.setEnabled(type, $0) }
            ))
            .labelsHidden()
            .tint(ObecnoColors.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func reminderCard(title: String, type: ReminderType, detailLabel: String) -> some View {
        let on = env.reminders.isEnabled(type)
        let detailValue = type.canPickDuration
            ? env.reminders.durationLabel(for: type)
            : env.reminders.timeLabel(for: type)
        return card {
            HStack {
                AppText.p2(title, align: .leading)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { env.reminders.isEnabled(type) },
                    set: { env.reminders.setEnabled(type, $0) }
                ))
                .labelsHidden()
                .tint(ObecnoColors.primary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            if on {
                divider
                Button {
                    if type.canPickDuration {
                        durationPickerType = type
                    } else if type.canPickTime {
                        timePickerType = type
                    }
                } label: {
                    HStack {
                        AppText.p2(detailLabel, align: .leading)
                        Spacer()
                        AppText.p2(detailValue, align: .trailing)
                        if type.canPickTime || type.canPickDuration {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(ObecnoColors.black)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct HelpFeedbackScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var email = ""
    @State private var phoneCode = "+92"
    @State private var phone = ""
    @State private var department = ""
    @State private var issue = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var showSent = false
    @State private var nameError: String?
    @State private var emailError: String?
    @State private var issueError: String?

    private let dialCodes = ["+92", "+1", "+91", "+44"]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    BackButtonBg(title: "Help & Feedback") { dismiss() }

                    AppText.p2(
                        "Fill in the details below and our team will get back to you.",
                        color: ObecnoColors.grey,
                        align: .leading
                    )
                    .padding(.bottom, 4)

                    labeledField(
                        label: "Your Name ",
                        starred: true,
                        placeholder: "Enter your name",
                        text: $name,
                        error: nameError
                    ) { nameError = nil }

                    labeledField(
                        label: "Email ",
                        starred: true,
                        placeholder: "Enter your email",
                        text: $email,
                        error: emailError,
                        keyboard: .emailAddress,
                        leading: { ObecnoImage(name: ObecnoAsset.emailIcon, height: 12, width: 16) }
                    ) { emailError = nil }

                    phoneRow

                    VStack(alignment: .leading, spacing: 6) {
                        AppText.caption("Department", color: ObecnoColors.grey, align: .leading)
                        Text(department.isEmpty ? "Department" : department)
                            .font(ObecnoFont.poppins(14))
                            .foregroundStyle(department.isEmpty ? ObecnoColors.grey50 : ObecnoColors.black)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(fieldBG)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        labelRow("Describe the issue ", starred: true)
                        TextField("Tell us what happened", text: $issue, axis: .vertical)
                            .lineLimit(5...8)
                            .font(ObecnoFont.poppins(14))
                            .padding(12)
                            .frame(minHeight: 120, alignment: .topLeading)
                            .background(fieldBG)
                            .onChange(of: issue) { _, _ in issueError = nil }
                        if let issueError {
                            AppText.caption(issueError, color: ObecnoColors.red, align: .leading)
                        }
                    }

                    if let errorMessage {
                        AppText.caption(errorMessage, color: ObecnoColors.danger, align: .leading)
                    }
                }
                .padding(.horizontal, ObecnoPage.horizontal)
                .padding(.bottom, 16)
            }

            Button {
                Task { await submit() }
            } label: {
                Text(isSubmitting ? "Sending..." : "Send request")
                    .font(ObecnoFont.poppins(16, weight: .semibold))
                    .foregroundStyle(ObecnoColors.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().fill(ObecnoColors.black))
            }
            .buttonStyle(.plain)
            .disabled(isSubmitting)
            .padding(.horizontal, ObecnoPage.horizontal)
            .padding(.vertical, 12)
            .background(ObecnoColors.background)
        }
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showSent) {
            HelpFeedbackSentScreen {
                showSent = false
                dismiss()
            }
        }
        .task {
            if let userId = env.auth.user?.id {
                await env.profile.load(userId: userId, fallbackUser: env.auth.user)
            }
            prefill()
        }
    }

    private var phoneRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            labelRow("Phone", starred: true)
            HStack(spacing: 10) {
                Menu {
                    ForEach(dialCodes, id: \.self) { code in
                        Button(code) { phoneCode = code }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(phoneCode).font(ObecnoFont.poppins(14))
                        Image(systemName: "chevron.down").font(.system(size: 11))
                    }
                    .foregroundStyle(ObecnoColors.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .background(fieldBG)
                }
                TextField("Phone number", text: $phone)
                    .keyboardType(.phonePad)
                    .font(ObecnoFont.poppins(14))
                    .padding(12)
                    .background(fieldBG)
            }
        }
    }

    private func labeledField(
        label: String,
        starred: Bool,
        placeholder: String,
        text: Binding<String>,
        error: String?,
        keyboard: UIKeyboardType = .default,
        @ViewBuilder leading: () -> some View = { EmptyView() },
        onChange: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            labelRow(label, starred: starred)
            HStack(spacing: 8) {
                leading()
                TextField(placeholder, text: text)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(keyboard == .emailAddress ? .never : .sentences)
                    .autocorrectionDisabled(keyboard == .emailAddress)
                    .font(ObecnoFont.poppins(14))
            }
            .padding(12)
            .background(fieldBG)
            .onChange(of: text.wrappedValue) { _, _ in onChange() }
            if let error {
                AppText.caption(error, color: ObecnoColors.red, align: .leading)
            }
        }
    }

    private func labelRow(_ label: String, starred: Bool) -> some View {
        HStack(spacing: 2) {
            AppText.caption(label, color: ObecnoColors.grey, align: .leading)
            if starred {
                Text("*").font(ObecnoFont.poppins(12)).foregroundStyle(ObecnoColors.red)
            }
        }
    }

    private var fieldBG: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(ObecnoColors.white)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(ObecnoColors.border, lineWidth: 1)
            )
    }

    private func prefill() {
        let p = env.profile.profile
        let u = env.auth.user
        name = p?.name ?? u?.name ?? ""
        email = p?.email ?? u?.email ?? ""
        department = p?.department ?? u?.department ?? ""
        let split = HelpFeedbackPhone.split(p?.phone ?? "")
        phoneCode = dialCodes.contains(split.code) ? split.code : "+92"
        phone = split.number
    }

    private func submit() async {
        guard !isSubmitting else { return }
        nameError = nil
        emailError = nil
        issueError = nil
        errorMessage = nil

        var ok = true
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            nameError = "Name is required"
            ok = false
        }
        let emailTrim = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if emailTrim.isEmpty || !emailTrim.contains("@") {
            emailError = "Enter a valid email"
            ok = false
        }
        if phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Phone is required."
            ok = false
        }
        if issue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issueError = "Issue is required"
            ok = false
        }
        guard ok else { return }

        isSubmitting = true
        defer { isSubmitting = false }

        let device = UIDevice.current
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm"
        let content = HelpFeedbackPhone.buildContent(
            name: name,
            email: email,
            phoneCode: phoneCode,
            phone: phone,
            department: department,
            issue: issue,
            deviceName: device.name,
            deviceMac: "",
            complaintDate: df.string(from: Date()),
            employeeId: env.profile.profile?.id ?? env.auth.user?.id ?? "",
            os: "iOS \(device.systemVersion)",
            appVersion: version,
            company: env.auth.user?.company?.name ?? "",
            role: "Employee",
            designation: env.profile.profile?.designation ?? "",
            employeeCode: env.profile.profile?.employeeCode ?? ""
        )
        do {
            _ = try await APIClient.shared.post(
                APIConstants.Endpoints.tickets,
                body: [
                    "user_name": name.trimmingCharacters(in: .whitespacesAndNewlines),
                    "user_email": email.trimmingCharacters(in: .whitespacesAndNewlines),
                    "content": content,
                ]
            )
            showSent = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct HelpFeedbackSentScreen: View {
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                BackButtonBg { onClose() }
                    .padding(.horizontal, ObecnoPage.horizontal)

                Spacer(minLength: 40)

                ObecnoImage(name: ObecnoAsset.demoReq, height: 200, width: 280)
                AppText.h4("Request Sent")
                AppText.p2("Thanks for reaching out!", color: ObecnoColors.grey, align: .center)
                AppText.p2(
                    "Our team has received your request and will contact you shortly.",
                    color: ObecnoColors.grey,
                    align: .center
                )
                .padding(.horizontal, 24)

                Spacer()
            }

            Button(action: onClose) {
                Text("Close")
                    .font(ObecnoFont.poppins(16, weight: .semibold))
                    .foregroundStyle(ObecnoColors.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        Capsule()
                            .fill(ObecnoColors.white)
                            .overlay(Capsule().stroke(ObecnoColors.black, lineWidth: 1))
                    )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, ObecnoPage.horizontal)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ObecnoColors.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }
}

enum HelpFeedbackPhone {
    static let dialCodes = ["+92", "+1", "+91", "+44"]

    static func split(_ raw: String) -> (code: String, number: String) {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        if value.hasPrefix("00") { value = "+" + value.dropFirst(2) }
        let sorted = dialCodes.sorted { $0.count > $1.count }
        for code in sorted {
            if value.hasPrefix(code) {
                return (code, String(value.dropFirst(code.count)))
            }
            let digits = String(code.dropFirst())
            if value.hasPrefix(digits) {
                return (code, String(value.dropFirst(digits.count)))
            }
        }
        if value.hasPrefix("0"), value.count >= 10 {
            return ("+92", String(value.dropFirst()))
        }
        return ("+92", value.replacingOccurrences(of: "+", with: ""))
    }

    static func buildContent(
        name: String,
        email: String,
        phoneCode: String,
        phone: String,
        department: String,
        issue: String,
        deviceName: String,
        deviceMac: String,
        complaintDate: String,
        employeeId: String,
        os: String,
        appVersion: String,
        company: String,
        role: String,
        designation: String,
        employeeCode: String
    ) -> String {
        func line(_ label: String, _ value: String) -> String {
            let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(label): \(t.isEmpty ? "—" : t)"
        }
        let fullPhone = "\(phoneCode) \(phone)".trimmingCharacters(in: .whitespaces)
        return [
            "New help & feedback request submitted from the app.",
            "",
            "Issue:",
            issue.trimmingCharacters(in: .whitespacesAndNewlines),
            "",
            line("Name", name),
            line("Email", email),
            line("Phone", fullPhone),
            line("Department", department),
            line("Device name", deviceName),
            line("Device MAC", deviceMac),
            line("Date of complaint", complaintDate),
            line("Employee ID", employeeId),
            line("Employee code", employeeCode),
            line("Company", company),
            line("Role", role),
            line("Designation", designation),
            line("OS", os),
            line("App version", appVersion),
        ].joined(separator: "\n")
    }
}

enum LegalKind: String, Identifiable {
    case terms, privacy
    var id: String { rawValue }
    var title: String { self == .terms ? "Terms of Use" : "Privacy Policy" }
}

struct LegalScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let kind: LegalKind
    @State private var content = "Loading…"
    @State private var updatedAt: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ObecnoBackBar {
                    // More tab pushes via NavigationLink — dismiss back to More.
                    // Unauth flows use AppRouter.path / root destinations.
                    if !env.router.path.isEmpty {
                        env.router.path.removeLast()
                    } else if env.router.root == .terms || env.router.root == .privacy {
                        env.router.root = env.auth.isAuthenticated ? .employeeTabs : .onboarding
                        env.router.path = []
                    } else {
                        dismiss()
                    }
                }

                AppText.h1(kind.title, align: .leading)
                    .padding(.top, 20)
                AppText.p2(
                    updatedAt.map { "Last updated: \($0)" } ?? "Last updated: —",
                    color: ObecnoColors.grey,
                    align: .leading
                )
                .padding(.top, 6)
                .padding(.bottom, 20)

                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, para in
                    Text(para)
                        .font(ObecnoFont.poppins(14))
                        .foregroundStyle(ObecnoColors.black)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 14)
                }
                Spacer(minLength: 100)
            }
            .padding(.horizontal, ObecnoPage.horizontal)
        }
        .background(Color.white.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private var paragraphs: [String] {
        content
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func load() async {
        let path = kind == .terms
            ? APIConstants.Endpoints.termsAndConditions
            : APIConstants.Endpoints.privacyPolicy
        guard let json = try? await APIClient.shared.get(path, skipAuthInterceptor: true) else {
            content = "Content not available"
            return
        }
        let data = json["data"]
        var raw = ""
        if let s = data as? String {
            raw = s
        } else if let map = data as? [String: Any] {
            raw = (map["content"] as? String)
                ?? (map["html"] as? String)
                ?? (map["body"] as? String)
                ?? ""
            updatedAt = map["updated_at"] as? String ?? map["updatedAt"] as? String
        }
        if raw.isEmpty {
            raw = (json["message"] as? String) ?? ""
        }
        let plain = HtmlPlainText.strip(raw)
        content = plain.isEmpty ? "Content not available" : plain
    }
}

enum HtmlPlainText {
    static func strip(_ html: String) -> String {
        guard !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        var text = html
        text = text.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(
            of: #"</(p|div|li|h[1-6]|tr|blockquote)\s*>"#,
            with: "\n\n",
            options: [.regularExpression, .caseInsensitive]
        )
        text = text.replacingOccurrences(of: #"<li[^>]*>"#, with: "\n• ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        let entities: [String: String] = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
            "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&rsquo;": "\u{2019}", "&lsquo;": "\u{2018}",
            "&rdquo;": "\u{201D}", "&ldquo;": "\u{201C}",
            "&mdash;": "\u{2014}", "&ndash;": "\u{2013}",
        ]
        for (entity, value) in entities {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        var out: [String] = []
        var blank = 0
        for line in lines {
            if line.isEmpty {
                blank += 1
                if blank > 1 { continue }
                out.append("")
            } else {
                blank = 0
                out.append(line)
            }
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct DeviceBlockedScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var isSending = false
    @State private var isLoggingOut = false
    @State private var leaving = false
    @State private var statusMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "iphone.slash")
                .font(.system(size: 48))
                .foregroundStyle(ObecnoColors.danger)
            AppText.h5("Device blocked", weight: .semibold)
            AppText.p2(
                "Please contact your manager or HR department to unblock this device.",
                color: ObecnoColors.subText,
                align: .center
            )
            if let statusMessage {
                AppText.caption(statusMessage, color: ObecnoColors.grey, align: .center)
            }
            Button {
                Task { await sendRequest() }
            } label: {
                Text(isSending ? "Sending…" : "Send request")
                    .font(ObecnoFont.poppins(16, weight: .semibold))
                    .foregroundStyle(ObecnoColors.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().fill(ObecnoColors.black))
            }
            .buttonStyle(.plain)
            .disabled(isSending || isLoggingOut || leaving)

            Button {
                Task { await logout() }
            } label: {
                Text(isLoggingOut ? "Logging out…" : "Log out")
                    .font(ObecnoFont.poppins(16, weight: .semibold))
                    .foregroundStyle(ObecnoColors.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Capsule().fill(ObecnoColors.danger))
            }
            .buttonStyle(.plain)
            .disabled(isSending || isLoggingOut || leaving)
        }
        .padding(24)
        .task { await pollLoop() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task { await checkApproved() }
        }
    }

    private func pollLoop() async {
        await checkApproved()
        while !Task.isCancelled && !leaving {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await checkApproved()
        }
    }

    private func checkApproved() async {
        guard !leaving, !isLoggingOut else { return }
        await env.devices.refreshDevices()
        if env.devices.approvalState == .approved {
            goHome()
        }
    }

    private func sendRequest() async {
        guard !isSending, !leaving else { return }
        isSending = true
        defer { isSending = false }
        await env.devices.sendRequest()
        statusMessage = env.devices.message ?? "Request sent."
        if env.devices.approvalState == .approved {
            goHome()
        }
    }

    private func logout() async {
        guard !isLoggingOut, !leaving else { return }
        isLoggingOut = true
        leaving = true
        await env.auth.logout()
        env.router.resetToLogin()
    }

    private func goHome() {
        guard !leaving else { return }
        leaving = true
        env.applyInitialRoute()
    }
}
