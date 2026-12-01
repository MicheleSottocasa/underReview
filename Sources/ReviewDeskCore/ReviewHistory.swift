import Foundation

/// What a re-review knows about the review before it: that review's findings and what the reviewer did with each,
/// the pull request's review threads, and the files changed since. Without it every review starts from scratch,
/// finds a different sample of problems and can't credit the fixes, so the score moves for no reason.
public struct ReviewHistory: Sendable {
    /// The latest review of the pull request.
    public var run: AIRun
    public var threads: [ReviewThread]
    /// Files changed since `run`'s head: empty on the same head, nil when GitHub couldn't tell (a force-push).
    public var changedFiles: [String]?

    public init(run: AIRun, threads: [ReviewThread], changedFiles: [String]?) {
        (self.run, self.threads, self.changedFiles) = (run, threads, changedFiles)
    }

    /// The prompt section. `report` is for the pass that turns a review command's report into findings: it can't
    /// review code itself, so it is asked to carry the previous findings over and filter the report instead.
    public func section(report: Bool = false) -> String {
        var text = "\n## Previous review\n\nAn earlier review of this pull request, on commit \(run.headRefOid.prefix(7)), "
            + "found the findings below. Reviews here are repeated as the author pushes fixes, and must stay consistent from one to the next:\n"
        text += report ? Self.reportRules : Self.reviewRules
        text += "\nFiles changed since that review: "
        switch changedFiles {
        case nil: text += "unknown (the branch's history was rewritten), so treat every file as changed.\n"
        case let files? where files.isEmpty: text += "none, it was on this same commit.\n"
        case let files?: text += files.joined(separator: ", ") + ".\n"
        }
        text += "\n### Previous findings\n"
        if run.result.findings.isEmpty { text += "\nNone.\n" }
        for (index, finding) in run.result.findings.enumerated() {
            let place = finding.path.map { " · `\($0)\(finding.line.map { ":\($0)" } ?? "")`" } ?? ""
            text += "\n\(index + 1). [\(finding.severity)] \(finding.title)\(place) · \(status(index))\n   "
                + Self.clipped(finding.rationale.isEmpty ? finding.comment : finding.rationale, 400) + "\n"
        }
        // ponytail: the latest 30 threads, first comment and last reply each; older ones rarely change a verdict.
        let threads = threads.suffix(30)
        if !threads.isEmpty {
            text += "\n### Review threads\n"
            for thread in threads {
                let state = thread.isResolved ? "resolved" : thread.isOutdated ? "open, on code that has since changed" : "open"
                text += "\n- `\(thread.path)\(thread.line.map { ":\($0)" } ?? "")` (\(state))"
                if let first = thread.comments.first { text += "\n  **\(first.author)**: " + Self.clipped(first.body, 400) }
                if thread.comments.count > 1, let last = thread.comments.last {
                    text += "\n  … **\(last.author)** (last of \(thread.comments.count - 1) repl\(thread.comments.count == 2 ? "y" : "ies")): "
                        + Self.clipped(last.body, 300)
                }
                text += "\n"
            }
        }
        return text
    }

    /// What the reviewer did with the previous finding at `index`.
    func status(_ index: Int) -> String {
        if run.dismissed?.contains(index) == true { return "dismissed by the reviewer" }
        return run.handled.contains(index) ? "sent to the author as a review comment" : "not acted on yet"
    }

    static let reviewRules = """
    - Check each previous finding against the current code. If it is still there, report it again with the same
      severity (unless the change made it better or worse) and set `previous` to its number. If it is fixed, leave it out.
    - Don't report again a finding dismissed by the reviewer, or a problem a resolved thread below settled, unless the
      new code brought it back.
    - Review the files changed since that review as usual. In the other files, report a new problem only if it is
      `high` or `critical` and certain: that code was already reviewed.
    - Set `previous` to null for every new finding.

    """

    static let reportRules = """
    - When the review reports a previous finding again, set `previous` to its number and keep its severity unless the
      review gives a reason to change it.
    - A previous finding that wasn't dismissed and sits in a file not changed since that review is still there: add it
      as a finding with its severity and `previous` set, even if the review doesn't mention it. In a changed file, add
      it only when the diff shows the code it is about is still there.
    - Leave out what repeats a finding dismissed by the reviewer, or a problem a resolved thread below settled, unless
      the review says the new code brought it back.
    - In files not changed since that review, leave out new `medium` and `low` issues: that code was already reviewed.
    - Set `previous` to null for every new finding.

    """

    static func clipped(_ text: String, _ limit: Int) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return flat.count > limit ? flat.prefix(limit) + "…" : flat
    }
}

/// How a review compares with the one it was told about, for its card: "7.3 → 8.1 · 3 fixed · 1 new".
public struct ScoreChange: Equatable, Sendable {
    public var before: Double
    public var after: Double
    /// Previous findings, not dismissed, that the review no longer reports.
    public var fixed: Int
    /// Findings that don't repeat a previous one.
    public var new: Int

    public init(_ run: AIRun, previous: AIRun) {
        let carried = Set(run.result.findings.compactMap(\.previous))
        fixed = previous.result.findings.indices.filter { previous.dismissed?.contains($0) != true && !carried.contains($0 + 1) }.count
        new = run.result.findings.filter { $0.previous == nil }.count
        (before, after) = (previous.score, run.score)
    }

    public var label: String {
        String(format: "%.1f → %.1f", before, after) + " · \(fixed) fixed · \(new) new"
    }
}
