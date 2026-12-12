import XCTest
@testable import TastierinoCore

final class LocalEventServerTests: XCTestCase {
    func testHealthEndpointReturnsOK() async throws {
        let port: UInt16 = 47398
        let server = LocalEventServer(port: port)
        try server.start()
        defer { server.stop() }

        try await Task.sleep(nanoseconds: 150_000_000)

        let url = URL(string: "http://127.0.0.1:\(port)/v1/health")!
        let (data, response) = try await URLSession.shared.data(from: url)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 200)
        let body = String(data: data, encoding: .utf8) ?? ""
        XCTAssertTrue(body.contains(#""status":"ok""#))
    }

    func testPostEventForwardsDecodedEvent() async throws {
        let port: UInt16 = 47399
        let server = LocalEventServer(port: port)
        let expectation = XCTestExpectation(description: "Receive provider event")

        final class Box: @unchecked Sendable {
            var event: IncomingProviderEvent?
        }
        let box = Box()

        server.onEvent = { event in
            box.event = event
            expectation.fulfill()
        }

        try server.start()
        defer { server.stop() }

        try await Task.sleep(nanoseconds: 150_000_000)

        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/events")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"provider":"opencode","sessionId":"sess-42","title":"Fix bug","state":"needsInput","deepLink":"opencode://session/sess-42"}"#.utf8)

        let (_, response) = try await URLSession.shared.data(for: request)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 200)

        await fulfillment(of: [expectation], timeout: 2.0)
        XCTAssertEqual(box.event?.provider, .opencode)
        XCTAssertEqual(box.event?.sessionId, "sess-42")
        XCTAssertEqual(box.event?.state, "needsInput")
    }
}
