import SwiftUI

/// Puhe's dark, Linear-style palette. The windows always use dark appearance.
enum Theme {
    static let ground = Color(hex: 0x08090A)
    static let panel = Color(hex: 0x0F1011)
    static let raised = Color(hex: 0x16171A)
    static let border = Color.white.opacity(0.07)
    static let hairline = Color.white.opacity(0.05)

    static let text = Color(hex: 0xF7F8F8)
    static let textSecondary = Color(hex: 0x8A8F98)

    /// Fills and the orb's light. Use `accentText` for violet text on dark.
    static let accent = Color.puheAccent
    static let accentText = Color(hex: 0xA99BFF)

    static let success = Color(hex: 0x4CB782)
    static let warning = Color(hex: 0xF2994A)
    static let danger = Color(hex: 0xEB5757)

    static let radius: CGFloat = 10
    static let quick = Animation.easeOut(duration: 0.14)
    static let settle = Animation.spring(response: 0.34, dampingFraction: 0.86)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// A bordered group of rows separated by hairlines.
struct Panel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Theme.panel)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.border))
    }
}

struct PanelDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 14)
    }
}

/// Title and optional one-line explanation on the left, control on the right.
struct SettingRow<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.leading, 2)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A key on the keyboard, drawn as a small cap.
struct KeyCap: View {
    let label: String

    init(_ label: String) { self.label = label }

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.text)
            .fixedSize()
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 20)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.1)))
            .accessibilityLabel("\(label) key")
    }
}

/// Compact Linear-style button: secondary by default, `.primary` for the one main action.
struct PuheButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind = .secondary

    func makeBody(configuration: Configuration) -> some View {
        PuheButton(configuration: configuration, kind: kind)
    }

    private struct PuheButton: View {
        let configuration: ButtonStyleConfiguration
        let kind: Kind
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(kind == .primary ? Color.white : Theme.text)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(background, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(kind == .primary ? Color.white.opacity(0.12) : Theme.border))
                .opacity(isEnabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(Theme.quick, value: configuration.isPressed)
                .animation(Theme.quick, value: hovering)
                .onHover { hovering = $0 && isEnabled }
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }

        private var background: Color {
            switch kind {
            case .primary: hovering ? Theme.accent.opacity(0.88) : Theme.accent
            case .secondary: Color.white.opacity(hovering ? 0.09 : 0.05)
            }
        }
    }
}

extension ButtonStyle where Self == PuheButtonStyle {
    static var puhe: PuheButtonStyle { PuheButtonStyle() }
    static var puhePrimary: PuheButtonStyle { PuheButtonStyle(kind: .primary) }
}

/// Pop-up choice drawn at panel level: a quiet field with the current value, the native menu on click.
struct MenuField<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, label: String)]
    @Binding var selection: Value

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { i in
                    Text(options[i].label).tag(options[i].value)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(options.first { $0.value == selection }?.label ?? "")
                .font(.system(size: 12.5))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .tint(Theme.text) // borderless menus draw their label in the tint; accent text would fail contrast
        .padding(.horizontal, 10)
        .frame(width: 196, height: 28, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.border))
        .accessibilityLabel(title)
    }
}

/// One-line text field in the same quiet box as `MenuField`, with a violet border while editing.
struct PuheTextField: View {
    let title: String
    let prompt: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        TextField(title, text: $text, prompt: Text(verbatim: ""))
            .textFieldStyle(.plain)
            .labelsHidden()
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.text)
            .focused($focused)
            // AppKit draws its own prompt too dim for AA contrast and ignores a colour set on it.
            .background(alignment: .leading) {
                if text.isEmpty {
                    Text(prompt)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Theme.accentText : Theme.border))
            .accessibilityLabel(title)
            .accessibilityHint(text.isEmpty ? prompt : "")
    }
}

/// A coloured dot and a short label, e.g. engine status.
struct StatusPill: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(Color.white.opacity(0.04), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.border))
        .accessibilityElement(children: .combine)
    }
}

/// Dark window ground with the faint violet light at the top: the orb's light, the one glow in the app.
struct WindowGround: View {
    var body: some View {
        ZStack(alignment: .top) {
            Theme.ground
            RadialGradient(colors: [Theme.accent.opacity(0.16), .clear],
                           center: .top, startRadius: 0, endRadius: 320)
                .frame(height: 320)
        }
        .ignoresSafeArea()
    }
}
