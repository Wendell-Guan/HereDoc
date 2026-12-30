import HereDocAI
import HereDocModels
import SwiftUI

struct RelayAnswerView: View {
    let question: String
    let sources: [SourceAnchor]
    @Environment(\.dismiss) private var dismiss
    @State private var root = ""
    @State private var model = ""
    @State private var key = ""
    @State private var sending = false
    @State private var result = ""
    @State private var error = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Review what will be sent") {
                    Text(question).bold()
                    ForEach(sources.indices, id: \.self) { index in
                        Text("[\(index + 1)] \(sources[index].snippet)")
                    }
                }

                if !result.isEmpty {
                    Section("Model answer") {
                        Text(result).textSelection(.enabled)
                        Text("Check the answer against the passages above.").font(.footnote)
                    }
                } else {
                    Section {
                        TextField("HTTPS API root including /v1", text: $root)
                            .keyboardType(.URL)
                            .onChange(of: root) { key = "" }
                        TextField("Chat model ID", text: $model)
                        SecureField("API key for this request", text: $key)
                    } header: {
                        Text("OpenAI-compatible endpoint")
                    } footer: {
                        Text("Use a trusted endpoint. Sending shares this question and these passages with the provider and may incur charges. The app does not save the key.")
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(sending)

                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                    if sending {
                        ProgressView("Waiting for answer…")
                    } else if let url = URL(string: root), let host = url.host {
                        Button("Send to \(host)") {
                            sending = true
                            Task { await send(to: url) }
                        }
                        .disabled(key.isEmpty || model.isEmpty)
                    }
                }
            }
            .navigationTitle("Ask a model")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(sending)
            .toolbar { Button("Done") { dismiss() }.disabled(sending) }
        }
    }

    private func send(to url: URL) async {
        defer { sending = false }
        error = ""
        let token = key
        key = ""
        do {
            result = try await RelayAnswerClient().answer(
                question: question, sources: sources, root: url, model: model, key: token
            ).answer
        } catch RelayAnswerClient.Failure.invalidInput {
            error = "Check the HTTPS root, model and key. Leave off /chat/completions."
        } catch RelayAnswerClient.Failure.http(let code) {
            error = "Request failed (HTTP \(code)). Check the provider before retrying."
        } catch {
            self.error = "No answer received. Check provider activity before retrying."
        }
    }
}
