import SwiftUI

struct ChargeSettings: View {
    let report: Report?
    let modes: [ChargeMode]
    let warning: String?
    let apply: (ChargeMode) -> Void
    let edit: () -> Void

    @State private var limit: Int
    @State private var behavior: ChargeMode.Behavior
    @State private var selected: String?

    init(
        report: Report?, modes: [ChargeMode], warning: String?,
        apply: @escaping (ChargeMode) -> Void, edit: @escaping () -> Void
    ) {
        self.report = report
        self.modes = modes
        self.warning = warning
        self.apply = apply
        self.edit = edit
        let target = report?.target ?? 50
        let action = report?.behavior ?? .drain
        _limit = State(initialValue: target)
        _behavior = State(initialValue: report?.limit == 100 ? .full : action)
        _selected = State(
            initialValue: modes.first {
                $0.limit == (report?.limit ?? 50) && $0.behavior == (report?.limit == 100 ? .full : action)
            }?.name)
    }

    private var choice: ChargeMode {
        ChargeMode(name: "Custom", limit: behavior == .full ? 100 : limit, behavior: behavior)
    }

    var guidance: String {
        switch behavior {
        case .drain:
            return
                "Above \(limit)%, use battery power with the lid open. At \(limit)%, return to the adapter and pause charging."
        case .hold:
            return
                "Pause charging at \(limit)%. If you're already above it, stay on adapter power and let the level fall naturally."
        case .full:
            return
                "Release the cap and let macOS manage charging. Turning the switch back on restores your last limit."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 12) {
                Image(systemName: "battery.75percent").font(.system(size: 25)).foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Charging").font(.title2.bold())
                    Text(
                        report.map { "Battery \($0.battery)%   ·   Current target \($0.limit)%" }
                            ?? "Choose how to charge at your desk."
                    )
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }
            if let warning {
                Text(warning).foregroundStyle(.orange).font(.callout).fixedSize(
                    horizontal: false, vertical: true)
            }
            HStack {
                Text("Mode").fontWeight(.medium)
                Spacer()
                Picker("Mode", selection: $selected) {
                    ForEach(modes, id: \.name) { mode in
                        Text("\(mode.name) · \(mode.limit)%").tag(Optional(mode.name))
                    }
                    Divider()
                    Text("Custom").tag(String?.none)
                }.labelsHidden().accessibilityLabel("Charging mode").frame(width: 235)
                    .onChange(of: selected) { _, name in
                        if let preset = modes.first(where: { $0.name == name }) {
                            if preset.limit < 100 { limit = preset.limit }
                            behavior = preset.behavior
                        }
                    }
            }
            VStack(spacing: 13) {
                HStack {
                    Text("Charge limit").fontWeight(.medium)
                    Spacer()
                    Text("\(choice.limit)%").monospacedDigit().font(.system(size: 21, weight: .semibold))
                    Stepper(
                        "Charge limit",
                        value: Binding(
                            get: { limit },
                            set: {
                                limit = $0
                                selected = nil
                            }),
                        in: 20...99
                    ).labelsHidden().disabled(behavior == .full)
                }
                Slider(
                    value: Binding(
                        get: { Double(limit) },
                        set: {
                            limit = Int($0.rounded())
                            selected = nil
                        }),
                    in: 20...99, step: 1
                ) {
                    Text("Target percentage")
                } minimumValueLabel: {
                    Text("20%")
                } maximumValueLabel: {
                    Text("99%")
                }
                .labelsHidden().accessibilityLabel("Charge limit").disabled(behavior == .full).tint(.green)
                Divider()
                Picker(
                    "Behavior",
                    selection: Binding(
                        get: { behavior },
                        set: {
                            behavior = $0
                            selected = nil
                        })
                ) {
                    Text("Hold").tag(ChargeMode.Behavior.hold)
                    Text("Drain & hold").tag(ChargeMode.Behavior.drain)
                    Text("Full charge").tag(ChargeMode.Behavior.full)
                }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Charging behavior")
                Text(guidance).foregroundStyle(.secondary).font(.callout)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(17).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 16))
            HStack {
                Button("Edit modes…", action: edit)
                Spacer()
                Button("Cancel") { NSApp.keyWindow?.close() }.keyboardShortcut(.cancelAction)
                Button(report == nil ? "Set Up & Apply" : "Apply") { apply(choice) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(!choice.isValid)
            }
        }.padding(24).frame(width: 440)
    }
}
