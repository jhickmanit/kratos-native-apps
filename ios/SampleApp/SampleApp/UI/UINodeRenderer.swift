import SwiftUI

/// Renders a Kratos flow's `ui.nodes`, filtered to the given groups, and
/// reports the collected field values on submit.
struct UINodeRenderer: View {
    let ui: UiContainer
    let groups: Set<UiNodeGroup>
    let onSubmit: ([String: String]) -> Void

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
            Button(attrs.label?.text ?? "Submit") {
                onSubmit(submitPayload(triggeredBy: attrs))
            }
            .buttonStyle(.borderedProminent)
            .disabled(attrs.disabled ?? false)

        case "password":
            VStack(alignment: .leading, spacing: 4) {
                if let l = attrs.label?.text {
                    Text(l).font(.caption).foregroundStyle(.secondary)
                }
                SecureField(attrs.label?.text ?? attrs.name,
                            text: binding(for: attrs.name))
                    .textContentType(.password)
                    .autocorrectionDisabled()
                ForEach(node.messages, id: \.id) { m in
                    Text(m.text).font(.caption).foregroundStyle(.red)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                if let l = attrs.label?.text {
                    Text(l).font(.caption).foregroundStyle(.secondary)
                }
                TextField(attrs.label?.text ?? attrs.name,
                          text: binding(for: attrs.name))
                    .textContentType(attrs.type == "email" ? .emailAddress : .none)
                    .keyboardType(attrs.type == "email" ? .emailAddress : .default)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
                ForEach(node.messages, id: \.id) { m in
                    Text(m.text).font(.caption).foregroundStyle(.red)
                }
            }
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { self.values[key] ?? "" },
            set: { self.values[key] = $0 }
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
