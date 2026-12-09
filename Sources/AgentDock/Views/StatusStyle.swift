import SwiftUI
import AppKit
import AgentDockCore

extension SessionStatus {
    /// System colors only: blue = working, orange = waiting, green = idle/done, red = error.
    var color: Color {
        switch self {
        case .working: return .blue
        case .waiting: return .orange
        case .idle, .done: return .green
        case .error: return .red
        }
    }

    var nsColor: NSColor {
        switch self {
        case .working: return .systemBlue
        case .waiting: return .systemOrange
        case .idle, .done: return .systemGreen
        case .error: return .systemRed
        }
    }
}

/// The small colored status light used everywhere.
struct StatusDot: View {
    let status: SessionStatus
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(status.color)
            .frame(width: size, height: size)
            .overlay {
                if status == .waiting {
                    Circle()
                        .stroke(status.color.opacity(0.35), lineWidth: size * 0.5)
                        .frame(width: size * 1.9, height: size * 1.9)
                }
            }
            .frame(width: size * 2, height: size * 2)
            .accessibilityLabel(status.displayName)
    }
}

/// Makes a view "breathe" (opacity) about once every two seconds while `isActive`.
///
/// Driven by a `TimelineView` rather than `withAnimation(.repeatForever)`: a repeating
/// animation started in `onAppear` also captures the view's initial layout, so inside a
/// toolbar or list the view keeps sliding back and forth instead of only fading.
@MainActor
struct PulseModifier: ViewModifier {
    let isActive: Bool

    /// Seconds for one full fade out and back in.
    private static let period: TimeInterval = 1.8

    func body(content: Content) -> some View {
        if isActive {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                content.opacity(Self.opacity(at: context.date))
            }
        } else {
            content
        }
    }

    /// Smoothly between 1.0 and 0.55.
    private static func opacity(at date: Date) -> Double {
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        let wave = (1 - cos(phase * 2 * .pi)) / 2 // 0 -> 1 -> 0
        return 1 - 0.45 * wave
    }
}

extension View {
    @MainActor
    func pulsing(_ isActive: Bool) -> some View {
        modifier(PulseModifier(isActive: isActive))
    }
}

/// A capsule with a dot and a count, e.g. "● 1 waiting" (toolbar, menu bar header).
struct CountChip: View {
    let status: SessionStatus
    let count: Int
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(status.color).frame(width: 7, height: 7)
            Text("\(count) \(label)")
                .font(.callout.weight(.semibold))
                .foregroundStyle(status.color)
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(status.color.opacity(0.16), in: Capsule())
    }
}

/// Menu bar artwork. AppKit image work stays on the main actor.
@MainActor
enum MenuBarIcon {
    /// 18×18 pt template mark (black + alpha). `isTemplate` lets the menu bar tint it
    /// for light and dark appearances. The @2x bitmap is 36×36 pixels at the same point size.
    static let mark: NSImage = {
        let points = NSSize(width: 18, height: 18)
        let image = NSImage(size: points)
        append(image, resource: "MenuBarIcon18", pointSize: points)
        append(image, resource: "MenuBarIcon36", pointSize: points)
        guard !image.representations.isEmpty else { return fallbackMark() }
        image.isTemplate = true
        return image
    }()

    /// Used only when the template PNGs are missing from the resource bundle.
    private static func fallbackMark() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1.5, dy: 1.5))
            NSColor.black.setStroke()
            circle.lineWidth = 1.5
            circle.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// A colored dot rendered as a non-template image, so it keeps its color in the menu bar.
    /// `nil` draws a template outline (no sessions).
    static func dot(color: NSColor?, diameter: CGFloat = 10) -> NSImage {
        let size = NSSize(width: diameter + 2, height: diameter + 2)
        let image = NSImage(size: size, flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            if let color {
                color.setFill()
                circle.fill()
            } else {
                NSColor.labelColor.setStroke()
                circle.lineWidth = 1.5
                circle.stroke()
            }
            return true
        }
        image.isTemplate = color == nil
        return image
    }

    private static func append(_ image: NSImage, resource: String, pointSize: NSSize) {
        guard let url = AppResources.bundle.url(forResource: resource, withExtension: "png"),
              let data = try? Data(contentsOf: url),
              let rep = NSBitmapImageRep(data: data)
        else { return }
        // Point size, not pixel size: a 36×36 bitmap at 18×18 pt is the 2x image.
        rep.size = pointSize
        image.addRepresentation(rep)
    }
}

#Preview("Status dots") {
    HStack(spacing: 16) {
        ForEach(SessionStatus.allCases, id: \.self) { status in
            VStack {
                StatusDot(status: status, size: 10).pulsing(status == .waiting)
                Text(status.displayName).font(.caption)
            }
        }
        CountChip(status: .waiting, count: 1, label: "waiting")
    }
    .padding()
}
