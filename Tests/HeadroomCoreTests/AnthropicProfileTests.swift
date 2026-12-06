import Testing
import Foundation
@testable import HeadroomCore

private func mockProfileSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockProtocol.self]
    return URLSession(configuration: configuration)
}

/// The response shape verified live against a real account on 2026-09-04 — see
/// the controller's note on task 12.
private let sampleResponse = Data(#"""
{"account": {"uuid": "u-1", "email": "someone@example.com", "full_name": "Someone", "has_claude_max": true},
 "organization": {"uuid": "o-1", "name": "Org", "organization_type": "claude_max",
                  "rate_limit_tier": "default_claude_max_20x"},
 "application": {"uuid": "a-1", "name": "Claude Code"}}
"""#.utf8)

extension NetworkTests {
    @Suite struct AnthropicProfileTests {
        @Test func parsesTheEmailAndPlanFromTheResponse() async throws {
            MockProtocol.response = (200, sampleResponse)
            let profile = try await AnthropicProfileClient(session: mockProfileSession())
                .fetch(accessToken: "tok")
            #expect(profile.email == "someone@example.com")
            #expect(profile.plan == "default_claude_max_20x")
            #expect(profile.organizationName == "Org")
            #expect(profile.organizationUUID == "o-1")
        }

        @Test func sendsTheRequiredHeaders() async throws {
            MockProtocol.response = (200, sampleResponse)
            _ = try await AnthropicProfileClient(session: mockProfileSession()).fetch(accessToken: "secret-tok")
            #expect(MockProtocol.lastHeaders["Authorization"] == "Bearer secret-tok")
            #expect(MockProtocol.lastHeaders["User-Agent"] == HeadroomConstants.anthropicUserAgent)
            #expect(MockProtocol.lastHeaders["Content-Type"] == "application/json")
        }

        @Test func anHttpErrorIsRecognised() async {
            MockProtocol.response = (401, Data())
            await #expect(throws: AnthropicProfileError.http(401)) {
                _ = try await AnthropicProfileClient(session: mockProfileSession()).fetch(accessToken: "tok")
            }
        }

        @Test func aMissingEmailThrowsRatherThanInventingAnIdentity() async {
            MockProtocol.response = (200, Data(#"{"account": {"uuid": "u-1"}}"#.utf8))
            await #expect(throws: AnthropicProfileError.responseWithoutEmail) {
                _ = try await AnthropicProfileClient(session: mockProfileSession()).fetch(accessToken: "tok")
            }
        }

        /// The shape a lapsed subscription answers with, taken from a real
        /// account on 2026-12-06: the token still works, the plan is gone.
        @Test func aCancelledSubscriptionIsReportedAsSuch() async throws {
            MockProtocol.response = (200, Data(#"""
            {"account": {"email": "x@y.pl", "has_claude_max": false, "has_claude_pro": false},
             "organization": {"uuid": "o-1", "name": "x@y.pl's Organization",
                              "organization_type": "claude_free", "billing_type": "none",
                              "rate_limit_tier": "default_claude_ai",
                              "subscription_status": "canceled"}}
            """#.utf8))
            let profile = try await AnthropicProfileClient(session: mockProfileSession()).fetch(accessToken: "tok")
            #expect(profile.hasSubscription == false)
            #expect(profile.subscriptionStatus == "canceled")
        }

        @Test func aMissingOrganizationGivesANilPlan() async throws {
            MockProtocol.response = (200, Data(#"{"account": {"email": "x@y.pl"}}"#.utf8))
            let profile = try await AnthropicProfileClient(session: mockProfileSession()).fetch(accessToken: "tok")
            #expect(profile.email == "x@y.pl")
            #expect(profile.plan == nil)
        }
    }
}
