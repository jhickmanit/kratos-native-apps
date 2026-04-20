import SwiftUI

/// Renders a Kratos flow's `ui.nodes`, filtered to the given groups, and
/// reports the collected field values on submit.
///
/// Screens can supply `submitLabels` to override the generic "Submit"
/// button text per group — e.g. `[.password: "Change password"]`. Kratos
/// doesn't send meaningful labels for submit nodes on Ory Network
/// projects, so the screen is the best place to know what the button does.
struct UINodeRenderer: View {
    let ui: UiContainer
    let groups: Set<UiNodeGroup>
    let submitLabels: [UiNodeGroup: String]
    let onSubmit: ([String: String]) -> Void

    init(ui: UiContainer,
         groups: Set<UiNodeGroup>,
         submitLabels: [UiNodeGroup: String] = [:],
         onSubmit: @escaping ([String: String]) -> Void) {
        self.ui = ui
        self.groups = groups
        self.submitLabels = submitLabels
        self.onSubmit = onSubmit
    }

    @State private var values: [String: String] = [:]

    var visibleNodes: [UiNode] {
        ui.nodes.filter { groups.contains($0.group) || $0.group == .default }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let top = ui.messages, !top.isEmpty {
                ForEach(top, id: \.id) { msg in
                    Text(msg.text)
                        .foregroundStyle(msg.type == "error" ? Color.red : Color.secondary)
                }
            }

            ForEach(Array(visibleNodes.enumerated()), id: \.offset) { _, node in
                renderNode(node)
            }
        }
        .padding()
        .onAppear { seedInitialValues() }
    }

    @ViewBuilder
    private func renderNode(_ node: UiNode) -> some View {
        switch node.attributes {
        case .input(let attrs):
            renderInput(node: node, attrs: attrs)
        case .anchor(let attrs):
            Link(attrs.title.text, destination: URL(string: attrs.href) ?? URL(string: "about:blank")!)
        case .text(let attrs):
            Text(attrs.text.text).foregroundStyle(.secondary)
        case .unknown:
            EmptyView()
        }
    }

    @ViewBuilder
    private func renderInput(node: UiNode, attrs: UiInputAttributes) -> some View {
        switch attrs.type {
        case "hidden":
            EmptyView()
        case "submit":
            // Label precedence: screen-provided override (by group) wins,
            // then Kratos's `label.text` (Ory Network projects rarely send
            // one for submit nodes), then a generic "Submit" fallback.
            Button(submitLabels[node.group] ?? attrs.label?.text ?? "Submit") {
                onSubmit(submitPayload(triggeredBy: attrs))
            }
            .buttonStyle(.borderedProminent)
            .disabled(attrs.disabled ?? false)

        case "password":
            labeledField(node: node, attrs: attrs) {
                SecureField(title(for: attrs), text: binding(for: attrs.name))
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier(attrs.name)
            }

        case "checkbox":
            VStack(alignment: .leading, spacing: 4) {
                Toggle(title(for: attrs), isOn: boolBinding(for: attrs.name))
                    .disabled(attrs.disabled ?? false)
                    .accessibilityIdentifier(attrs.name)
                ForEach(node.messages, id: \.id) { m in
                    Text(m.text).font(.caption).foregroundStyle(.red)
                }
            }

        default:
            labeledField(node: node, attrs: attrs) {
                TextField(title(for: attrs), text: binding(for: attrs.name))
                    .textContentType(attrs.type == "email" ? .emailAddress : .none)
                    .keyboardType(attrs.type == "email" ? .emailAddress : .default)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier(attrs.name)
            }
        }
    }

    /// Shared chrome for text-ish inputs: title above, field, per-node
    /// validation messages below.
    @ViewBuilder
    private func labeledField<Content: View>(node: UiNode, attrs: UiInputAttributes,
                                             @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title(for: attrs)).font(.caption).foregroundStyle(.secondary)
            content()
                .textFieldStyle(.roundedBorder)
            ForEach(node.messages, id: \.id) { m in
                Text(m.text).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private func title(for attrs: UiInputAttributes) -> String {
        attrs.label?.text ?? humanize(attrs.name)
    }

    /// Turn `traits.name.first` into `First name`, `newsletter` into `Newsletter`.
    /// Drops a leading `traits.` prefix, replaces dots/underscores with spaces,
    /// reverses "name.*" dotted pairs to "* name".
    private func humanize(_ raw: String) -> String {
        var s = raw
        if s.hasPrefix("traits.") { s.removeFirst("traits.".count) }
        if s.hasPrefix("name.") {
            let rest = String(s.dropFirst("name.".count))
            s = "\(rest) name"
        }
        s = s.replacingOccurrences(of: ".", with: " ")
             .replacingOccurrences(of: "_", with: " ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { self.values[key] ?? "" },
            set: { self.values[key] = $0 }
        )
    }

    private func boolBinding(for key: String) -> Binding<Bool> {
        Binding(
            get: { (self.values[key] ?? "").lowercased() == "true" },
            set: { self.values[key] = $0 ? "true" : "false" }
        )
    }

    private func seedInitialValues() {
        for node in ui.nodes {
            if case let .input(attrs) = node.attributes {
                if values[attrs.name] == nil {
                    values[attrs.name] = attrs.value?.stringValue ?? ""
                }
            }
        }
    }

    private func submitPayload(triggeredBy attrs: UiInputAttributes) -> [String: String] {
        var payload = values
        payload[attrs.name] = attrs.value?.stringValue ?? ""
        return payload
    }
}
