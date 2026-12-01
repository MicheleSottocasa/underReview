import Foundation
import Testing
@testable import ReviewDeskCore

private func comment(_ author: String, _ body: String) -> ReviewDeskCore.Comment {
    ReviewDeskCore.Comment(id: UUID().uuidString, author: author, body: body, createdAt: .now, kind: .review)
}

private func finding(_ severity: String, _ title: String, previous: Int? = nil) -> Finding {
    Finding(severity: severity, title: title, rationale: "Why \(title)", path: "a.swift", line: 3, comment: "c", previous: previous)
}

private func history(changed: [String]? = ["a.swift"]) -> ReviewHistory {
    var run = AIRun(prID: "PR_1", engine: .claudeCode, headRefOid: "abcdef123456",
                    result: ReviewResult(summary: "", findings: [finding("high", "Leak"), finding("medium", "Race"), finding("low", "Nit")]))
    run.handled = [0, 1]
    run.dismissed = [1]
    let threads = [
        ReviewThread(id: "T1", path: "a.swift", line: 3, side: .right, isResolved: true, isOutdated: false,
                     comments: [comment("ann", "Please close the file"), comment("bob", "Done"), comment("ann", "Thanks")]),
        ReviewThread(id: "T2", path: "b.swift", line: nil, side: .right, isResolved: false, isOutdated: true,
                     comments: [comment("ann", String(repeating: "x", count: 500))]),
    ]
    return ReviewHistory(run: run, threads: threads, changedFiles: changed)
}

@Test func historyNumbersThePreviousFindingsWithWhatTheReviewerDid() {
    let text = history().section()
    #expect(text.contains("on commit abcdef1"))
    #expect(text.contains("1. [high] Leak · `a.swift:3` · sent to the author as a review comment\n   Why Leak"))
    #expect(text.contains("2. [medium] Race · `a.swift:3` · dismissed by the reviewer"))
    #expect(text.contains("3. [low] Nit · `a.swift:3` · not acted on yet"))
    #expect(text.contains("Files changed since that review: a.swift."))
}

@Test func historyListsThreadsWithTheirFirstCommentAndLastReply() {
    let text = history().section()
    #expect(text.contains("- `a.swift:3` (resolved)\n  **ann**: Please close the file\n  … **ann** (last of 2 replies): Thanks"))
    #expect(text.contains("- `b.swift` (open, on code that has since changed)\n  **ann**: " + String(repeating: "x", count: 400) + "…"))
}

@Test func historySaysWhenNothingOrAnUnknownSetChanged() {
    #expect(history(changed: []).section().contains("none, it was on this same commit."))
    #expect(history(changed: nil).section().contains("unknown (the branch's history was rewritten)"))
}

@Test func everyReviewPromptCarriesTheHistory() throws {
    var context = ReviewContext(title: "T", body: "", files: [], budget: 1000)
    let without = context.tokens
    #expect(!AIContext.prompt(context).contains("## Previous review"))
    context.history = history()
    #expect(context.tokens > without)
    #expect(AIContext.prompt(context).contains("report it again with the same"))
    #expect(AIContext.codexReviewPrompt(context).contains("## Previous review"))
    // The pass that structures a report carries previous findings over instead of reviewing the code.
    let structure = AIContext.structurePrompt(report: "r", context: context)
    #expect(structure.contains("even if the review doesn't mention it") && !structure.contains("report it again with the same"))
    let saved = ReviewTemplate(name: "Mine", template: "{title}").prompt(context)
    let previous = try #require(saved.range(of: "## Previous review")), format = try #require(saved.range(of: AIContext.resultFormat))
    #expect(previous.lowerBound < format.lowerBound) // the result format says "the material above"
}

@Test func findingsNameThePreviousOneTheyRepeat() throws {
    let schema = try JSONSerialization.jsonObject(with: Data(AIContext.schema.utf8)) as? [String: Any]
    let fields = (((schema?["properties"] as? [String: Any])?["findings"] as? [String: Any])?["items"] as? [String: Any])?["required"] as? [String]
    #expect(fields?.contains("previous") == true) // strict mode needs every property listed
    // Reviews saved before it existed still load.
    let old = try JSONDecoder().decode(Finding.self, from: Data(#"{"severity":"low","title":"t","rationale":"r","comment":"c"}"#.utf8))
    #expect(old.previous == nil)
}

@Test func selfReviewAgentsCarryingTheSameFindingOverAreDuplicates() {
    let a = Finding(severity: "high", title: "Leak in reader", rationale: "", path: "a.swift", line: 3, comment: "", previous: 1)
    let b = Finding(severity: "medium", title: "File handle never closed", rationale: "", path: "a.swift", line: 30, comment: "", previous: 1)
    let merged = SelfReview.merge([(SelfReview.focuses[0], ReviewResult(summary: "", findings: [a])),
                                   (SelfReview.focuses[2], ReviewResult(summary: "", findings: [b]))])
    #expect(merged.findings == [a])
    #expect(!SelfReview.isDuplicate(finding("low", "x"), finding("low", "totally different words")))
}

@Test func scoreChangeCountsFixedAndNewFindings() {
    var previous = AIRun(prID: "PR_1", engine: .claudeCode, headRefOid: "a",
                         result: ReviewResult(summary: "", findings: [finding("high", "Leak"), finding("medium", "Race"), finding("low", "Nit")]))
    previous.dismissed = [2] // a dismissed one isn't "fixed" when it's gone
    let run = AIRun(prID: "PR_1", engine: .claudeCode, headRefOid: "b",
                    result: ReviewResult(summary: "", findings: [finding("medium", "Race", previous: 2), finding("low", "Typo")]))
    let change = ScoreChange(run, previous: previous)
    #expect((change.fixed, change.new) == (1, 1))
    #expect(change.label == "6.9 → 9.0 · 1 fixed · 1 new")
}
