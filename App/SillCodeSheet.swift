import DesignKit
import SwiftUI
import WidgetCore

/// The code a widget is drawn with, to read and to change. A change is run on
/// this iPhone with the widget's own test data before it can be saved.
struct SillCodeSheet: View {
    let design: WidgetDesign
    let onSave: (WidgetDesign) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var size: WidgetSize
    @State private var code: [WidgetSize: String]
    @State private var isChecking = false
    @State private var problem: String?
    @State private var confirmsDiscard = false

    init(design: WidgetDesign, initialSize: WidgetSize, onSave: @escaping (WidgetDesign) throws -> Void) {
        self.design = design
        self.onSave = onSave
        let code = design.pen?.code ?? [:]
        _code = State(initialValue: code)
        _size = State(initialValue: code[initialSize] != nil ? initialSize : WidgetSize.allCases.first { code[$0] != nil } ?? .small)
    }

    private var sizes: [WidgetSize] { WidgetSize.allCases.filter { code[$0] != nil } }
    private var changed: [WidgetSize] { sizes.filter { code[$0] != design.pen?.code[$0] } }
    private var text: Binding<String> {
        Binding(get: { code[size] ?? "" }, set: { code[size] = $0; problem = nil })
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if sizes.count > 1 {
                    Picker("Widget size", selection: $size) {
                        ForEach(sizes, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                TextEditor(text: text)
                    .font(.system(.footnote, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(theme.rule, lineWidth: 1)
                    }
                    .disabled(isChecking)
                    .accessibilityLabel("Code for the \(size.title.lowercased()) size")
                    .accessibilityIdentifier("widget-code")
                if let problem {
                    Text(problem)
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.danger)
                        .accessibilityIdentifier("widget-code-problem")
                } else {
                    Text("This code only draws the widget. It can't reach the internet or anything on your iPhone.")
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .padding(16)
            .background(theme.background)
            .navigationTitle("Widget code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        if changed.isEmpty { dismiss() } else { confirmsDiscard = true }
                    }
                    .disabled(isChecking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isChecking {
                        ProgressView().accessibilityLabel("Checking the code")
                    } else {
                        Button("Save") { save() }
                            .disabled(changed.isEmpty)
                            .accessibilityIdentifier("save-widget-code")
                    }
                }
            }
            .confirmationDialog("Discard your changes?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
            }
        }
        .interactiveDismissDisabled(isChecking || !changed.isEmpty)
    }

    private func save() {
        guard let pen = design.pen else { return }
        isChecking = true
        problem = nil
        Task { @MainActor in
            defer { isChecking = false }
            var next = pen
            for size in changed {
                let text = code[size] ?? ""
                let job = PenJob(size: size, code: text, samples: pen.samples, hard: [], lists: false)
                let report = await PenReview.run(job).report
                if let reason = report.failure {
                    self.size = size
                    problem = "This code doesn't work yet: \(reason)"
                    return
                }
                next.code[size] = text
                next.fit = (next.fit ?? [:]).merging([size: report.fit ?? .object([:])]) { $1 }
            }
            var saved = design
            saved.pen = next
            do {
                try onSave(saved)
                dismiss()
            } catch {
                problem = "The code couldn't be saved. Your changes are still here. Try again."
            }
        }
    }
}
