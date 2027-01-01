import SwiftUI

/// Scrubbing a slider should never change power sources at each intermediate stop.
@MainActor
final class ChargeLimit: ObservableObject {
    @Published private(set) var percent: Int
    private var confirmed: Int
    private var editing = false
    private var timer: Task<Void, Never>?
    private var submitted: Int?
    private var queued: Int?
    var apply: ((Int) -> Void)?

    init(_ value: Int) {
        percent = value
        confirmed = value
    }

    func scrub(_ value: Double) {
        guard value.isFinite else { return }
        let next = Int(min(100, max(20, value)).rounded())
        guard next != percent else { return }
        percent = next
        // Keyboard and VoiceOver adjustments may not start a mouse drag.
        if !editing {
            timer?.cancel()
            timer = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(260)) } catch { return }
                self?.commit()
            }
        }
    }

    func track(_ dragging: Bool) {
        timer?.cancel()
        editing = dragging
        if !dragging { commit() }
    }

    func commit() {
        timer?.cancel()
        timer = nil
        if submitted != nil {
            queued = percent
        } else if percent != confirmed {
            submitted = percent
            apply?(percent)
        }
    }

    func confirm(_ value: Int) {
        confirmed = value
        submitted = nil
        if editing || timer != nil {
            queued = nil
            return
        }
        if let next = queued {
            queued = nil
            percent = next
            commit()
        } else {
            percent = value
        }
    }

    func cancelChange() {
        timer?.cancel()
        timer = nil
        queued = nil
        submitted = nil
        editing = false
        percent = confirmed
    }
}

struct ChargeSettings: View {
    @ObservedObject var limit: ChargeLimit

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Charge limit").font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("\(limit.percent)%")
                    .font(.system(size: 21, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.primary)
            }
            Slider(
                value: Binding(get: { Double(limit.percent) }, set: limit.scrub),
                in: 20...100, onEditingChanged: limit.track
            )
            .tint(Color(nsColor: .systemGreen))
            .accessibilityLabel("Charge limit")
            .accessibilityValue("\(limit.percent) percent")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: limit.scrub(Double(limit.percent + 1))
                case .decrement: limit.scrub(Double(limit.percent - 1))
                @unknown default: break
                }
            }
        }
        .padding(.horizontal, 23)
        .padding(.vertical, 20)
        .frame(width: 348)
    }
}
