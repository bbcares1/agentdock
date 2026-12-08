import AgentDockCore
import AppKit
import SwiftUI

enum Theme {
    static func tint(_ status: SessionStatus) -> Color {
        switch status {
        case .working: .blue
        case .waiting: .orange
        case .done: .green
        case .error: .red
        }
    }

    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let sidebar = Color(nsColor: .underPageBackgroundColor)
    static let field = Color(nsColor: .textBackgroundColor)
    static let chip = Color(nsColor: .controlBackgroundColor)
    static let onAccent = Color(nsColor: .textBackgroundColor)
}

extension SessionStatus {
    var label: String {
        switch self {
        case .working: "Working"
        case .waiting: "Waiting"
        case .done: "Done"
        case .error: "Error"
        }
    }
}

struct StatusDot: View {
    var status: SessionStatus
    var diameter: CGFloat = 10
    var breathes: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        Circle()
            .fill(Theme.tint(status))
            .frame(width: diameter, height: diameter)
            .opacity(breathes && !reduceMotion && dimmed ? 0.35 : 1)
            .accessibilityLabel(status.label)
            .onAppear(perform: animate)
            .onChange(of: breathes) { _, _ in animate() }
    }

    private func animate() {
        guard breathes, !reduceMotion else {
            dimmed = false
            return
        }
        dimmed = false
        withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) {
            dimmed = true
        }
    }
}

struct WaitingGlow: ViewModifier {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .shadow(color: active ? Color.orange.opacity(lit || reduceMotion ? 0.9 : 0.2) : .clear, radius: active ? 8 : 0)
            .onAppear(perform: animate)
            .onChange(of: active) { _, _ in animate() }
    }

    private func animate() {
        guard active, !reduceMotion else {
            lit = false
            return
        }
        withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) {
            lit = true
        }
    }
}

struct StatusCountLabel: View {
    var status: SessionStatus
    var text: String

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(status: status, diameter: 8)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

struct StatusCountPill: View {
    var status: SessionStatus
    var text: String

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(status: status, diameter: 8)
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.tint(status))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.tint(status).opacity(0.18)))
    }
}

struct TopRoundedRectangle: Shape {
    var radius: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRoundedRect(
            in: rect,
            cornerRadii: RectangleCornerRadii(
                topLeading: radius,
                bottomLeading: 0,
                bottomTrailing: 0,
                topTrailing: radius
            )
        )
        return path
    }
}
