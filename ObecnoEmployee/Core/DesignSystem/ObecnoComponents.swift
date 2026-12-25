import SwiftUI
import UIKit

/// Flutter `MyButton` — height 48, radius 50 (pill), default green fill.
struct MyButton: View {
    let title: String
    var backgroundColor: Color = ObecnoColors.secondaryButton
    var fontColor: Color = ObecnoColors.white
    var borderColor: Color? = nil
    var height: CGFloat = 48
    var radius: CGFloat = 50
    var isEnabled: Bool = true
    var isLoading: Bool = false
    var trailingAsset: String? = nil
    var compact: Bool = false
    let action: () -> Void

    @State private var pressed = false

    var body: some View {
        Button(action: {
            guard isEnabled, !isLoading else { return }
            action()
        }) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(loaderColor)
                        .frame(width: 22, height: 22)
                } else {
                    AppText.button(title, color: isEnabled ? fontColor : fontColor.opacity(0.7))
                    if let trailingAsset {
                        ObecnoImage(name: trailingAsset, height: 12, width: 12)
                    }
                }
            }
            .frame(maxWidth: compact ? nil : .infinity)
            .frame(height: height)
            .padding(.horizontal, compact ? 20 : 12)
            .background(isEnabled ? backgroundColor : backgroundColor.opacity(0.6))
            .overlay(
                Capsule()
                    .stroke(resolvedBorder, lineWidth: 1)
            )
            .clipShape(Capsule())
            .scaleEffect(pressed ? 0.97 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressed = true }
                .onEnded { _ in pressed = false }
        )
        .animation(.easeOut(duration: 0.12), value: pressed)
    }

    private var resolvedBorder: Color {
        if let borderColor { return borderColor }
        return isEnabled ? backgroundColor : backgroundColor.opacity(0.4)
    }

    private var loaderColor: Color {
        if fontColor != ObecnoColors.white { return fontColor }
        if backgroundColor == ObecnoColors.white || backgroundColor == .clear {
            return ObecnoColors.primary
        }
        return ObecnoColors.white
    }
}

/// UIKit-backed field — stable first-responder (never re-set secure/keyboard while editing).
struct ObecnoUIKitTextField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isSecure: Bool = false
    var keyboard: UIKeyboardType = .default
    var autoFocus: Bool = false
    var onFocusChange: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField(frame: .zero)
        field.delegate = context.coordinator
        field.placeholder = placeholder
        field.text = text
        field.isSecureTextEntry = isSecure
        field.keyboardType = keyboard
        field.returnKeyType = .done
        field.autocapitalizationType = keyboard == .emailAddress ? .none : .sentences
        field.autocorrectionType = (keyboard == .emailAddress || keyboard == .phonePad) ? .no : .default
        field.spellCheckingType = .no
        field.smartDashesType = .no
        field.smartQuotesType = .no
        field.font = UIFont(name: "Poppins-Regular", size: 12) ?? .systemFont(ofSize: 12)
        field.textColor = .black
        field.tintColor = UIColor(ObecnoColors.primary)
        field.backgroundColor = .clear
        field.borderStyle = .none
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        context.coordinator.didScheduleAutoFocus = false
        if autoFocus {
            context.coordinator.didScheduleAutoFocus = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak field] in
                field?.becomeFirstResponder()
            }
        }
        return field
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.parent = self
        // Re-applying keyboardType while editing can resign first responder after one char.
        // Secure toggle must still apply while focused (eye icon).
        if uiView.isFirstResponder {
            if uiView.isSecureTextEntry != isSecure {
                let selected = uiView.selectedTextRange
                uiView.isSecureTextEntry = isSecure
                uiView.selectedTextRange = selected
            }
            return
        }
        if uiView.text != text {
            uiView.text = text
        }
        if uiView.placeholder != placeholder {
            uiView.placeholder = placeholder
        }
        if uiView.isSecureTextEntry != isSecure {
            uiView.isSecureTextEntry = isSecure
        }
        if uiView.keyboardType != keyboard {
            uiView.keyboardType = keyboard
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: ObecnoUIKitTextField
        var didScheduleAutoFocus = false
        private var isPushingToSwiftUI = false

        init(_ parent: ObecnoUIKitTextField) { self.parent = parent }

        @objc func editingChanged(_ field: UITextField) {
            let value = field.text ?? ""
            guard parent.text != value else { return }
            isPushingToSwiftUI = true
            parent.text = value
            isPushingToSwiftUI = false
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            #if targetEnvironment(simulator)
            SimulatorSoftwareKeyboard.enable()
            textField.reloadInputViews()
            #endif
            parent.onFocusChange?(true)
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            parent.onFocusChange?(false)
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return true
        }
    }
}

/// Flutter `CustomTextField` subset used on login / book demo.
struct ObecnoTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var showSecureToggle: Bool = false
    var keyboard: UIKeyboardType = .default
    var errorText: String? = nil
    var radius: CGFloat = 14
    var showLabel: Bool = true
    var hasStar: Bool = false
    var leadingAsset: String? = nil
    var leadingSystemImage: String? = nil
    var labelColor: Color = ObecnoColors.black
    var autoFocus: Bool = false

    @State private var isFocused = false
    @State private var obscure = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showLabel {
                HStack(spacing: 2) {
                    AppText.p2(label, color: labelColor, align: .leading)
                    if hasStar {
                        Text("*")
                            .font(ObecnoFont.poppins(14, weight: .semibold))
                            .foregroundStyle(ObecnoColors.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                if let leadingAsset {
                    ObecnoImage(name: leadingAsset, height: 16, width: 16)
                        .allowsHitTesting(false)
                } else if let leadingSystemImage {
                    Image(systemName: leadingSystemImage)
                        .font(.system(size: 14))
                        .foregroundStyle(ObecnoColors.grey)
                        .allowsHitTesting(false)
                }
                ObecnoUIKitTextField(
                    text: $text,
                    placeholder: placeholder,
                    isSecure: isSecure && obscure,
                    keyboard: keyboard,
                    autoFocus: autoFocus,
                    onFocusChange: { isFocused = $0 }
                )
                .frame(maxWidth: .infinity, minHeight: 22)

                if showSecureToggle {
                    Button {
                        obscure.toggle()
                    } label: {
                        Image(systemName: obscure ? "eye" : "eye.slash")
                            .font(.system(size: 16))
                            .foregroundStyle(ObecnoColors.black.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius)
                    .fill(ObecnoColors.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(borderColor, lineWidth: errorText == nil ? (isFocused ? 1.5 : 1) : 1.5)
            )

            if let errorText, !errorText.isEmpty {
                AppText.caption(errorText, color: ObecnoColors.red, align: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear { obscure = isSecure }
    }

    private var borderColor: Color {
        if errorText != nil { return ObecnoColors.redBrand }
        return isFocused ? ObecnoColors.primary : ObecnoColors.border
    }
}

/// Flutter `PhoneField` — dial code picker + number.
struct ObecnoPhoneField: View {
    @Binding var phone: String
    @Binding var dialCode: String
    var errorText: String? = nil
    var codes: [String] = ["+92", "+1", "+44", "+61", "+971", "+91"]

    @State private var isFocused = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 2) {
                AppText.p2("Phone", color: ObecnoColors.black, align: .leading)
                Text("*")
                    .font(ObecnoFont.poppins(14, weight: .semibold))
                    .foregroundStyle(ObecnoColors.red)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) {
                Menu {
                    ForEach(codes, id: \.self) { code in
                        Button(code) { dialCode = code }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "phone")
                            .font(.system(size: 14))
                            .foregroundStyle(ObecnoColors.black)
                        Text(dialCode)
                            .font(ObecnoFont.poppins(12, weight: .medium))
                            .foregroundStyle(ObecnoColors.black)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(ObecnoColors.grey)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                }
                .buttonStyle(.plain)

                Rectangle()
                    .fill(ObecnoColors.divider)
                    .frame(width: 1, height: 28)

                ObecnoUIKitTextField(
                    text: $phone,
                    placeholder: "300 123 45678",
                    keyboard: .phonePad,
                    onFocusChange: { isFocused = $0 }
                )
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(ObecnoColors.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(borderColor, lineWidth: errorText == nil ? (isFocused ? 1.5 : 1) : 1.5)
            )

            if let errorText, !errorText.isEmpty {
                AppText.caption(errorText, color: ObecnoColors.red, align: .leading)
            }
        }
    }

    private var borderColor: Color {
        if errorText != nil { return ObecnoColors.redBrand }
        return isFocused ? ObecnoColors.primary : ObecnoColors.border
    }
}

/// Flutter `CustomDropDown` — popup overlays content (does not push layout).
struct ObecnoDropDown: View {
    let label: String
    let placeholder: String
    let items: [String]
    @Binding var selection: String?
    var hasStar: Bool = false
    var errorText: String? = nil

    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 2) {
                AppText.p2(label, color: ObecnoColors.black, align: .leading)
                if hasStar {
                    Text(" *")
                        .font(ObecnoFont.poppins(14, weight: .semibold))
                        .foregroundStyle(ObecnoColors.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                withAnimation(.easeOut(duration: 0.18)) { isOpen.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Text(selection?.isEmpty == false ? (selection ?? placeholder) : placeholder)
                        .font(ObecnoFont.poppins(12, weight: .medium))
                        .foregroundStyle(
                            selection?.isEmpty == false ? ObecnoColors.black : ObecnoColors.grey50
                        )
                    Spacer(minLength: 0)
                    ObecnoImage(name: ObecnoAsset.downBlack, height: 8, width: 14)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .background(ObecnoColors.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            errorText == nil ? ObecnoColors.border : ObecnoColors.redBrand,
                            lineWidth: errorText == nil ? 1 : 1.5
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            // Overlay menu so terms / content below do not shift.
            .overlay(alignment: .topLeading) {
                if isOpen {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(items, id: \.self) { item in
                            Button {
                                selection = item
                                withAnimation(.easeOut(duration: 0.15)) { isOpen = false }
                            } label: {
                                Text(item)
                                    .font(ObecnoFont.poppins(12, weight: .semibold))
                                    .foregroundStyle(ObecnoColors.black)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 14)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ObecnoColors.white)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: Color.black.opacity(0.14), radius: 18, x: 0, y: 8)
                    .padding(.top, 54)
                    .transition(.opacity)
                }
            }
            .zIndex(isOpen ? 20 : 0)

            if let errorText, !errorText.isEmpty {
                AppText.caption(errorText, color: ObecnoColors.red, align: .leading)
            }
        }
        .zIndex(isOpen ? 20 : 0)
    }
}

/// Flutter `BackCircleButton` — 42pt grey circle, 16pt back arrow.
struct BackCircleButton: View {
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: { if enabled { action() } }) {
            Image(systemName: "arrow.left")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(ObecnoColors.black)
                .frame(width: 42, height: 42)
                .background(Circle().fill(ObecnoColors.greyContainer))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// Canonical back bar — same placement as Book a Demo (top-left, 8pt from top).
/// Use this everywhere; do not hand-roll HStack + BackCircleButton.
struct ObecnoBackBar: View {
    var title: String? = nil
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            BackCircleButton(enabled: enabled, action: action)
            if let title {
                AppText.h6(title)
                    .frame(maxWidth: .infinity)
                Color.clear.frame(width: 42, height: 42)
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(.top, 8)
    }
}

/// Flutter `BackButtonBg` — delegates to `ObecnoBackBar` for consistent placement.
struct BackButtonBg: View {
    var title: String? = nil
    var showBack: Bool = true
    let action: () -> Void

    var body: some View {
        if showBack {
            ObecnoBackBar(title: title, action: action)
        } else {
            HStack(spacing: 0) {
                Color.clear.frame(width: 42, height: 42)
                if let title {
                    AppText.h6(title)
                        .frame(maxWidth: .infinity)
                } else {
                    Spacer(minLength: 0)
                }
                Color.clear.frame(width: 42, height: 42)
            }
            .padding(.top, 8)
        }
    }
}

/// Flutter `SnackbarHelper.showTopToast` — dark pill, optional leading icon.
struct ToastBanner: View {
    let message: String
    var isError: Bool = false
    /// Optional override — when set, wins over `isError` defaults.
    var background: Color? = nil
    var foreground: Color? = nil
    /// Flutter toast `imagePath` (e.g. `circle_check_down`) — height 20.
    var iconName: String? = nil

    var body: some View {
        let bg = background
            ?? (isError ? ObecnoColors.redBrand : ObecnoColors.black)
        let fg = foreground ?? ObecnoColors.white
        HStack(spacing: 0) {
            // Flutter SnackbarHelper: image padding right 10 / bottom 5, height 20.
            if let iconName {
                ObecnoImage(name: iconName, height: 20, width: 20)
                    .padding(.trailing, 10)
                    .padding(.bottom, 5)
            }
            AppText.p2(message, color: fg, align: .center)
                .lineLimit(3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(bg)
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(0.2), radius: 12, x: 0, y: 6)
        .padding(.horizontal, 16)
    }
}

/// Flutter `WaterRippleEffect` — expanding concentric circles.
struct WaterRippleEffect: View {
    var color: Color
    var size: CGFloat = 250
    var rippleCount: Int = 4
    var minScale: CGFloat = 0.2
    var maxScale: CGFloat = 1.6
    var opacityFactor: Double = 0.25
    var duration: Double = 5
    var play: Bool = true

    /// Canvas must fit `size * maxScale` so ripples aren't clipped to a box.
    private var canvasSize: CGFloat { size * maxScale }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !play)) { context in
            let t = play
                ? CGFloat(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: duration) / duration)
                : 0
            Canvas { ctx, canvasSize in
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                // Base radius matches Flutter painter: half of `size`, not full canvas.
                let baseRadius = size / 2
                for index in 0..<rippleCount {
                    let delay = CGFloat(index) / CGFloat(max(rippleCount, 1))
                    let local = (t + delay).truncatingRemainder(dividingBy: 1)
                    let scale = minScale + (maxScale - minScale) * local
                    let opacity = Double((1 - local) * opacityFactor)
                    let r = baseRadius * scale
                    var path = Path()
                    path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                    ctx.fill(path, with: .color(color.opacity(opacity)))
                }
            }
            .frame(width: canvasSize, height: canvasSize)
            .allowsHitTesting(false)
        }
    }
}

/// UIKit disc — short ease color change on state (not the long SwiftUI toast tween).
private final class RoundSnapView: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = min(bounds.width, bounds.height) / 2
    }
}

private struct SnapFillCircle: UIViewRepresentable {
    var uiColor: UIColor
    var animated: Bool = true

    func makeUIView(context: Context) -> RoundSnapView {
        let v = RoundSnapView()
        v.isUserInteractionEnabled = false
        v.clipsToBounds = true
        v.backgroundColor = uiColor
        return v
    }

    func updateUIView(_ uiView: RoundSnapView, context: Context) {
        guard uiView.backgroundColor?.isEqual(uiColor) != true else { return }
        if animated {
            UIView.animate(
                withDuration: 0.22,
                delay: 0,
                options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction]
            ) {
                uiView.backgroundColor = uiColor
            }
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            uiView.backgroundColor = uiColor
            CATransaction.commit()
        }
    }
}

/// Flutter `ButtonAnimations.press` — soft scale on finger-down.
private struct PunchPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Circular Check In / Check Out matching Flutter `CheckInButton`.
struct CheckInButton: View {
    let title: String
    var color: Color = ObecnoColors.primary
    var uiColor: UIColor = UIColor(red: 14 / 255, green: 213 / 255, blue: 116 / 255, alpha: 1)
    var isOnBreak: Bool = false
    var isLoading: Bool = false
    var enabled: Bool = true
    var size: CGFloat = 250
    var showBreakBadge: Bool = false
    var breakBadgeText: String = "Break"
    var breakBadgeColor: Color = ObecnoColors.yellow
    var pendingTitle: String? = nil
    var pendingColor: Color? = nil
    var pendingUIColor: UIColor? = nil
    var pendingIsOnBreak: Bool? = nil
    var onBreakTap: (() -> Bool)? = nil
    var breakPendingTitle: String? = nil
    var breakPendingColor: Color? = nil
    var breakPendingUIColor: UIColor? = nil
    var isActive: Bool = true
    let action: () -> Bool

    @State private var flashTitle: String?
    @State private var flashColor: Color?
    @State private var flashUIColor: UIColor?
    @State private var flashOnBreak: Bool?
    @State private var stateBump = false

    private var shownTitle: String { flashTitle ?? title }
    private var shownColor: Color { flashColor ?? color }
    private var shownUIColor: UIColor { flashUIColor ?? uiColor }
    private var shownOnBreak: Bool { flashOnBreak ?? isOnBreak }

    var body: some View {
        let rippleSize = size + 40
        let box = CheckInButtonLayout.stackSize(size: size)
        let badge = CheckInButtonLayout.badgeSize(size: size)
        let badgeInset = CheckInButtonLayout.badgeInset(size: size)
        // Flutter `Stack(clipBehavior: Clip.none)`: ripple, punch circle, then
        // Break `Positioned`. Keep the badge in this stack so it appears when
        // Check In flips to Check Out (a trailing overlay stayed empty).
        ZStack {
            WaterRippleEffect(
                color: shownColor,
                size: size,
                rippleCount: 4,
                minScale: 0.2,
                maxScale: 1.6,
                opacityFactor: 0.25,
                duration: 5,
                play: isActive && !isLoading
            )

            Button {
                guard enabled, !isLoading else { return }
                applyFlash(
                    title: pendingTitle,
                    color: pendingColor,
                    uiColor: pendingUIColor,
                    onBreak: pendingIsOnBreak
                )
                // Failed punches must drop the Check Out flash. Otherwise the
                // circle looks checked in while session stays idle and Break hides.
                if !action() { clearFlash() }
            } label: {
                ZStack {
                    SnapFillCircle(uiColor: shownUIColor)
                        .frame(width: size, height: size)
                        .shadow(color: shownColor.opacity(0.25), radius: 40, x: 0, y: 0)
                    if isLoading {
                        ProgressView().tint(.white).scaleEffect(1.35)
                    } else {
                        VStack(spacing: shownOnBreak ? 6 : 8) {
                            ObecnoImage(
                                name: shownOnBreak ? ObecnoAsset.mugHotWhite : ObecnoAsset.checkInHand,
                                height: shownOnBreak ? 56 : 88,
                                width: shownOnBreak ? 56 : 88
                            )
                            .padding(.leading, shownOnBreak ? 4 : 0)
                            AppText.h5(shownTitle, color: .white, weight: .semibold)
                        }
                        .padding(.horizontal, 12)
                        .opacity(stateBump ? 0.55 : 1)
                        .scaleEffect(stateBump ? 0.94 : 1)
                        .animation(.easeOut(duration: 0.18), value: stateBump)
                        .animation(.easeOut(duration: 0.18), value: shownTitle)
                    }
                }
            }
            .buttonStyle(PunchPressButtonStyle())
            .disabled(!enabled || isLoading)

            if showBreakBadge && enabled && !shownOnBreak && !isLoading {
                Button {
                    applyFlash(
                        title: breakPendingTitle,
                        color: breakPendingColor,
                        uiColor: breakPendingUIColor,
                        onBreak: true
                    )
                    if onBreakTap?() != true { clearFlash() }
                } label: {
                    VStack(spacing: 2) {
                        ObecnoImage(name: ObecnoAsset.mugHot, height: 26, width: 26)
                        AppText.p2(breakBadgeText, color: ObecnoColors.subText)
                    }
                    .frame(width: badge, height: badge)
                    .background(Circle().fill(breakBadgeColor))
                    .shadow(color: breakBadgeColor.opacity(0.4), radius: 6, x: 0, y: 2)
                }
                .buttonStyle(PunchPressButtonStyle())
                .accessibilityLabel(breakBadgeText)
                // Flutter `Positioned` is relative to the size+80 stack, not the
                // ripple canvas (`size * 1.6`). Pin the badge to that stack.
                .padding(.trailing, badgeInset)
                .padding(.bottom, badgeInset)
                .frame(width: box, height: box, alignment: .bottomTrailing)
            }
        }
        .frame(width: box, height: box)
        .onChange(of: title) { _, newTitle in
            if flashTitle == nil || flashTitle == newTitle {
                flashTitle = nil
                flashColor = nil
                flashUIColor = nil
                flashOnBreak = nil
            }
        }
        .onChange(of: uiColor) { _, new in
            if flashUIColor == nil || flashUIColor!.isEqual(new) {
                flashUIColor = nil
                flashColor = nil
                flashTitle = nil
                flashOnBreak = nil
            }
        }
    }

    private func clearFlash() {
        flashTitle = nil
        flashColor = nil
        flashUIColor = nil
        flashOnBreak = nil
    }

    private func applyFlash(title: String?, color: Color?, uiColor: UIColor?, onBreak: Bool?) {
        flashTitle = title
        flashColor = color
        flashUIColor = uiColor
        flashOnBreak = onBreak
        stateBump = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 90_000_000)
            stateBump = false
        }
    }
}

/// Shared page gutter matching Flutter `AppSizes` phone defaults.
enum ObecnoPage {
    static let horizontal: CGFloat = 16
    static let vertical: CGFloat = 40
}

// MARK: - Flutter OrbConverge + AppShimmer (attendance refresh)

/// Faithful SwiftUI port of Flutter `OrbConverge` / Originkit Particle Tether.
/// Defaults match Flutter refresh: density 300, dotSize 153, speed 50, spread 180, turn 32, tilt -1.
struct OrbConvergeView: View {
    var size: CGFloat = 200
    var color: Color = ObecnoColors.primary
    var density: Double = 300
    var dotSize: Double = 153
    var speed: Double = 50
    var spinTurns: Int = 0
    var spread: Double = 180
    var turn: Double = 32
    var tilt: Double = -1

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { timeline in
            let phase = Self.phase(at: timeline.date, speed: speed)
            Canvas { context, canvasSize in
                OrbConvergeMath.paint(
                    context: context,
                    size: canvasSize,
                    phase: phase,
                    dotColor: color,
                    density: density,
                    dotSize: dotSize,
                    spinTurns: spinTurns,
                    spread: spread,
                    turn: turn,
                    tilt: tilt
                )
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Same continuous phase as Flutter ticker: `(elapsed * speed/50) / period`.
    private static func phase(at date: Date, speed: Double) -> Double {
        let spd = OrbConvergeMath.clamp(speed, -100, 100) / 50
        var p = (date.timeIntervalSinceReferenceDate * spd / OrbConvergeMath.period)
            .truncatingRemainder(dividingBy: 1)
        if p < 0 { p += 1 }
        return p
    }
}

/// Line-by-line port of Flutter `_OrbMath` / `_OrbConvergePainter`.
enum OrbConvergeMath {
    static let tau = Double.pi * 2
    static let period: Double = 4.8
    static let baseSpread: Double = 0.3
    static let perspective: Double = 3.5
    static let depthSize: Double = 1
    static let depthFade: Double = 1
    static let minRadius: Double = 0.6
    static let maxDots = 1024

    private static var fitCache: [String: Double] = [:]

    struct Params {
        var n: Double
        var sp: Double
        var ds: Double
        var yw: Double
        var sn: Double
        var pc: Double
        var t: Double
    }

    struct Dot {
        var x: Double
        var y: Double
        var z: Double
        var rScale: Double = 1
        var aScale: Double = 1
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(hi, max(lo, v))
    }

    static func clamp01(_ x: Double) -> Double { clamp(x, 0, 1) }

    static func bump(_ x: Double) -> Double {
        0.5 - 0.5 * cos(tau * clamp01(x))
    }

    static func dotsN(base: Double, n: Double) -> Int {
        max(1, Int((base * n).rounded()))
    }

    static func fib(_ i: Int, _ n: Int) -> (Double, Double, Double) {
        let y = 1 - (Double(i) / Double(max(1, n - 1))) * 2
        let r = sqrt(max(0, 1 - y * y))
        let th = 2.399963 * Double(i)
        return (cos(th) * r, y, sin(th) * r)
    }

    static func polar(_ p: (Double, Double, Double)) -> (Double, Double) {
        (acos(clamp(p.1, -1, 1)), atan2(p.2, p.0))
    }

    static func spin(_ p: Dot, yaw: Double, pitch: Double) -> Dot {
        let ca = cos(yaw), sa = sin(yaw)
        let rx = p.x * ca - p.z * sa
        var rz = p.x * sa + p.z * ca
        let co = cos(pitch), so = sin(pitch)
        let ry = p.y * co - rz * so
        rz = p.y * so + rz * co
        return Dot(x: rx, y: ry, z: rz, rScale: p.rScale, aScale: p.aScale)
    }

    static func frame(_ t: Double, _ p: Params) -> [Dot] {
        let n = dotsN(base: 150, n: p.n)
        let k = bump(t)
        var out: [Dot] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            let pol = polar(fib(i, n))
            let th = pol.0 + (.pi / 2 - pol.0) * k
            let sr = sin(th)
            let base = Dot(
                x: cos(pol.1) * sr,
                y: cos(th),
                z: sin(pol.1) * sr,
                rScale: 0.8 + 0.5 * k,
                aScale: 0.9
            )
            out.append(spin(base, yaw: tau * t, pitch: 0.4))
        }
        return out
    }

    static func project(
        _ pts: [Dot],
        size: Double,
        p: Params
    ) -> [(x: Double, y: Double, r: Double, a: Double, z: Double)] {
        let c = size / 2
        let R = size * baseSpread * p.sp
        let pv = perspective
        let yaw = p.yw + tau * p.sn * p.t
        var list: [(x: Double, y: Double, r: Double, a: Double, z: Double)] = []
        list.reserveCapacity(pts.count)
        for pt in pts {
            let q = spin(pt, yaw: yaw, pitch: p.pc)
            let s = pv / (pv - q.z)
            let f = clamp01((q.z + 1.1) / 2.2)
            list.append((
                c + q.x * R * s,
                c + q.y * R * s,
                p.ds * (0.4 + 1.6 * depthSize * f) * s * q.rScale,
                (0.07 + 0.93 * pow(f, 1.55 * depthFade)) * q.aScale,
                q.z
            ))
        }
        list.sort { $0.z < $1.z }
        return list
    }

    static func autoFit(
        size: Double,
        p: Params,
        restYaw: Double,
        restPitch: Double
    ) -> Double {
        let key = "\(size)/\(p.n)/\(p.sp)/\(restYaw)/\(restPitch)/\(p.sn)"
        if let hit = fitCache[key] { return hit }

        let half = size / 2
        var ext = 0.0
        for k in 0..<20 {
            let t = Double(k) / 20.0
            let probe = Params(n: p.n, sp: p.sp, ds: 1, yw: restYaw, sn: p.sn, pc: restPitch, t: t)
            let dots = frame(t, probe)
            for d in project(dots, size: size, p: probe) {
                if d.a <= 0.05 || d.r <= 0.15 { continue }
                ext = max(
                    ext,
                    max(abs(d.x - half) + 0.5 * d.r, abs(d.y - half) + 0.5 * d.r)
                )
            }
        }
        let fit = ext > 1
            ? max(0.55, min(1.7, (0.415 * size) / ext))
            : 1.0
        fitCache[key] = fit
        return fit
    }

    static func dotScaleFor(_ size: Double) -> Double {
        if size <= 46 { return 0.4 }
        if size <= 190 { return 0.4 + ((size - 46) / 144) * 0.6 }
        if size <= 340 { return 1 + ((size - 190) / 150) * 0.55 }
        return 1.55
    }

    static func paint(
        context: GraphicsContext,
        size: CGSize,
        phase: Double,
        dotColor: Color,
        density: Double,
        dotSize: Double,
        spinTurns: Int,
        spread: Double,
        turn: Double,
        tilt: Double
    ) {
        var context = context
        let cw = Double(size.width)
        let ch = Double(size.height)
        guard cw >= 2, ch >= 2 else { return }

        let ballSize = max(4, min(cw, ch))
        let bx = (cw - ballSize) / 2
        let by = (ch - ballSize) / 2

        let params = Params(
            n: clamp(density, 20, 300) / 100,
            sp: clamp(spread, 40, 180) / 100,
            ds: dotScaleFor(ballSize) * (clamp(dotSize, 20, 300) / 100),
            yw: (clamp(turn, -180, 180) * .pi) / 180,
            sn: Double(max(-3, min(3, spinTurns))),
            pc: (clamp(tilt, -90, 90) * .pi) / 180,
            t: phase
        )

        let restYaw = (clamp(turn, -180, 180) * .pi) / 180
        let restPitch = (clamp(tilt, -90, 90) * .pi) / 180
        let fit = autoFit(size: ballSize, p: params, restYaw: restYaw, restPitch: restPitch)
        let half = ballSize / 2
        let dots = frame(phase, params)

        var drawn = 0
        for d in project(dots, size: ballSize, p: params) {
            if drawn >= maxDots { break }
            let rr = d.r * (0.55 + 0.45 * fit)
            if rr <= 0.05 || d.a <= 0.004 { continue }

            var dr = rr
            var da = min(1, d.a)
            if dr < minRadius {
                da *= (dr / minRadius) * (dr / minRadius)
                dr = minRadius
            }

            let cx = bx + half + (d.x - half) * fit
            let cy = by + half + (d.y - half) * fit
            let diam = CGFloat(dr * 2)
            let rect = CGRect(
                x: CGFloat(cx) - diam / 2,
                y: CGFloat(cy) - diam / 2,
                width: diam,
                height: diam
            )
            context.fill(Path(ellipseIn: rect), with: .color(dotColor.opacity(da)))
            drawn += 1
        }
    }
}

/// Flutter `AppShimmerColors` — neutral grey only (never green).
enum AppShimmerColors {
    static let base = Color(hex: 0xE0E0E0)
    static let highlight = Color(hex: 0xF5F5F5)
    static let period: Double = 0.6
}

/// Flutter `AppShimmerOverlay` — shimmer gradient sweeps across the real UI.
struct ShimmerOverlayModifier: ViewModifier {
    var isActive: Bool

    func body(content: Content) -> some View {
        if isActive {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let cycle = t.truncatingRemainder(dividingBy: AppShimmerColors.period) / AppShimmerColors.period
                // Flutter Shimmer LTR: highlight band slides 0→1 across the child.
                let mid = CGFloat(cycle)
                content
                    .redacted(reason: .placeholder)
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: AppShimmerColors.base, location: max(0, mid - 0.35)),
                                .init(color: AppShimmerColors.highlight, location: mid),
                                .init(color: AppShimmerColors.base, location: min(1, mid + 0.35)),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .opacity(0.85)
                        .blendMode(.plusLighter)
                        .allowsHitTesting(false)
                    }
            }
        } else {
            content
        }
    }
}

extension View {
    func shimmerOverlay(isActive: Bool) -> some View {
        modifier(ShimmerOverlayModifier(isActive: isActive))
    }

    /// Hide custom employee tab bar while this pushed screen is visible.
    func hidesEmployeeTabBar() -> some View {
        modifier(HidesEmployeeTabBarModifier())
    }
}

/// Pushed destinations cover the bottom nav (Flutter `Navigator.push` above shell).
private struct HidesEmployeeTabBarModifier: ViewModifier {
    @Environment(AppEnvironment.self) private var env
    @State private var boundTab: Int?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard boundTab == nil else { return }
                let tab = env.router.selectedTab
                boundTab = tab
                env.router.adjustTabBarHide(tab: tab, delta: 1)
            }
            .onDisappear {
                guard let tab = boundTab else { return }
                env.router.adjustTabBarHide(tab: tab, delta: -1)
                boundTab = nil
            }
    }
}

/// Skeleton list while attendance month loads (Flutter `_buildLoadingShimmer`).
struct AttendanceListShimmer: View {
    var body: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppShimmerColors.base)
                .frame(height: 110)
            ForEach(0..<5, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppShimmerColors.base)
                    .frame(height: 88)
            }
            Spacer(minLength: 0)
        }
        .shimmerOverlay(isActive: true)
        .padding(.top, 4)
    }
}

// MARK: - Flutter `ShimmerRefreshIndicator` (instagramStyle + showOrb)

private struct RefreshScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// Instagram-style pull: displace list → orb while fetching → shimmer reveal.
struct ShimmerRefreshView<Content: View>: View {
    var triggerFraction: CGFloat = 0.40
    /// Flutter attendance uses `orbSize: 200`.
    var orbSize: CGFloat = 200
    var revealDuration: Duration = .milliseconds(320)
    var orbColor: Color = ObecnoColors.primary
    /// Flutter default 50; attendance uses a slightly snappier spin.
    var orbSpeed: Double = 72
    var edgeOffset: CGFloat = 12
    let onRefresh: () async -> Void
    @ViewBuilder var content: () -> Content

    @State private var phase: Phase = .idle
    @State private var pullOffset: CGFloat = 0
    @State private var armed = false
    enum Phase: Equatable {
        case idle
        case pulling
        case refreshing
        case revealing
    }

    var body: some View {
        GeometryReader { geo in
            let trigger = max(120, geo.size.height * triggerFraction)
            ZStack {
                ScrollView {
                    content()
                        .opacity(phase == .refreshing ? 0 : 1)
                        .offset(y: phase == .refreshing ? 0 : pullOffset * 0.92)
                        .shimmerOverlay(isActive: phase == .revealing)
                        .background(
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: RefreshScrollOffsetKey.self,
                                    value: proxy.frame(in: .named("shimmerRefresh")).minY
                                )
                            }
                        )
                }
                .coordinateSpace(name: "shimmerRefresh")
                .scrollIndicators(.hidden)
                .onPreferenceChange(RefreshScrollOffsetKey.self) { minY in
                    handleScroll(minY: minY, trigger: trigger)
                }
                // Fallback deep-pull when rubber-band doesn't fire preferences reliably.
                .simultaneousGesture(pullGesture(trigger: trigger))

                orbLayer(trigger: trigger)
            }
            .clipped()
        }
    }

    @ViewBuilder
    private func orbLayer(trigger: CGFloat) -> some View {
        let showPullOrb = phase == .pulling && pullOffset > 8
        let show = phase == .refreshing || showPullOrb
        if show {
            let progress = min(1, pullOffset / trigger)
            let scale: CGFloat = phase == .refreshing ? 1 : (0.45 + 0.55 * progress)
            let opacity: Double = phase == .refreshing ? 1 : Double(progress)
            OrbConvergeView(
                size: orbSize,
                color: orbColor,
                density: 300,
                dotSize: 153,
                speed: orbSpeed,
                spinTurns: 0,
                spread: 180,
                turn: 32,
                tilt: -1
            )
                .scaleEffect(scale)
                .opacity(opacity)
                .offset(y: phase == .refreshing ? 0 : (edgeOffset + pullOffset * 0.5 - orbSize / 2))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: phase == .refreshing ? .center : .top)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }

    private func pullGesture(trigger: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                guard phase == .idle || phase == .pulling else { return }
                // Only count downward pulls that start near the top of the list.
                guard value.startLocation.y < 140, value.translation.height > 0 else { return }
                let next = min(value.translation.height, trigger * 1.2)
                phase = .pulling
                pullOffset = next
                armed = next >= trigger * 0.85
            }
            .onEnded { _ in
                guard phase == .pulling else { return }
                if armed {
                    Task { await runRefresh() }
                } else {
                    withAnimation(.easeOut(duration: 0.14)) {
                        pullOffset = 0
                        phase = .idle
                    }
                }
                armed = false
            }
    }

    private func handleScroll(minY: CGFloat, trigger: CGFloat) {
        guard phase == .idle || phase == .pulling else { return }
        if minY > 8 {
            phase = .pulling
            pullOffset = min(minY, trigger * 1.2)
            if pullOffset >= trigger * 0.9 { armed = true }
        } else if phase == .pulling {
            // Rubber-band snapped back — fire if armed.
            if armed {
                Task { await runRefresh() }
            } else {
                pullOffset = 0
                phase = .idle
            }
            armed = false
        }
    }

    @MainActor
    private func runRefresh() async {
        guard phase != .refreshing, phase != .revealing else { return }
        withAnimation(.easeOut(duration: 0.15)) {
            phase = .refreshing
            pullOffset = 0
            armed = false
        }
        await onRefresh()
        withAnimation(.easeOut(duration: 0.10)) {
            phase = .revealing
        }
        try? await Task.sleep(for: revealDuration)
        withAnimation(.easeOut(duration: 0.12)) {
            phase = .idle
            pullOffset = 0
        }
    }
}

/// Binding-driven orb refresh for month switches / tab reloads (same orb → shimmer).
struct OrbRefreshHost<Content: View>: View {
    @Binding var isRefreshing: Bool
    var orbSize: CGFloat = 200
    var orbColor: Color = ObecnoColors.primary
    var revealDuration: Duration = .milliseconds(320)
    var orbSpeed: Double = 72
    @ViewBuilder var content: () -> Content

    @State private var revealing = false

    var body: some View {
        ZStack {
            content()
                .opacity(isRefreshing ? 0 : 1)
                .shimmerOverlay(isActive: revealing)
                .allowsHitTesting(!isRefreshing && !revealing)

            if isRefreshing {
                // Same constructor args as Flutter `ShimmerRefreshIndicator` orb.
                OrbConvergeView(
                    size: orbSize,
                    color: orbColor,
                    density: 300,
                    dotSize: 153,
                    speed: orbSpeed,
                    spinTurns: 0,
                    spread: 180,
                    turn: 32,
                    tilt: -1
                )
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .animation(.easeOut(duration: 0.12), value: isRefreshing)
        .onChange(of: isRefreshing) { _, refreshing in
            if !refreshing {
                Task { @MainActor in
                    revealing = true
                    try? await Task.sleep(for: revealDuration)
                    revealing = false
                }
            }
        }
    }
}
