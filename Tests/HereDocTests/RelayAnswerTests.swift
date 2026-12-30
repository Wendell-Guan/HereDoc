import Foundation
import HereDocAI
import HereDocModels
import Testing

struct RelayAnswerTests {
    private let root = URL(string: "https://relay.example/team/v1/")!
    private let source = SourceAnchor(documentID: UUID(), pageNumber: 3, snippet: "Paper boat", boundingBox: nil)

    @Test
    func preservesPrefixAndKeepsCitationsLocal() async throws {
        let question = String(repeating: "航行 🌍 ", count: 240)
        let client = RelayAnswerClient { request in
            #expect(request.url?.absoluteString == "https://relay.example/team/v1/chat/completions")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer demo")
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["model"] as? String == "team/chat")
            let messages = try #require(json["messages"] as? [[String: String]])
            let content = try #require(messages.last?["content"])
            #expect(content.contains(question))
            #expect(content.contains(source.snippet))
            #expect(!content.contains(source.documentID.uuidString))
            return (Data(#"{"choices":[{"message":{"content":"A paper boat."}}]}"#.utf8), 200)
        }
        let result = try await client.answer(question: question, sources: [source],
                                             root: root, model: "team/chat", key: "demo")
        #expect(result.answer == "A paper boat.")
        #expect(result.sources == [source])
    }

    @Test
    func invalidInputsStayOffline() async {
        let client = RelayAnswerClient { _ in
            Issue.record("Unexpected request")
            return (Data(), 500)
        }
        for url in ["http://relay.example/v1", "https://relay.example/v1?x=y", "https://relay.example/v1/chat/completions"] {
            await #expect(throws: RelayAnswerClient.Failure.invalidInput) {
                try await client.answer(question: "Question", sources: [source],
                                        root: URL(string: url)!, model: "chat", key: "demo")
            }
        }
        await #expect(throws: RelayAnswerClient.Failure.invalidInput) {
            try await client.answer(question: "Question", sources: [], root: root, model: "chat", key: "demo")
        }
    }

    @Test
    func rejectsFailedOrEmptyReplies() async {
        for status in [401, 429, 500, 200] {
            let client = RelayAnswerClient { _ in (Data(#"{"choices":[]}"#.utf8), status) }
            await #expect(throws: RelayAnswerClient.Failure.self) {
                try await client.answer(question: "Question", sources: [source],
                                        root: root, model: "chat", key: "demo")
            }
        }
    }
}
