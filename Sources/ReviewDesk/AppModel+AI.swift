import AppKit
import ReviewDeskCore

extension AppModel {
    func runs(for prID: String) -> [AIRun] {
        aiRuns.filter { $0.prID == prID }.sorted { $0.date > $1.date }
    }

    /// The latest analysis of an open PR predates its head: the author pushed since.
    func hasOutdatedAnalysis(_ pr: PullRequest) -> Bool {
        // Every sidebar row asks on every redraw: one pass for the latest run, no sort.
        pr.state == "OPEN" && aiRuns.filter { $0.prID == pr.id }.max { $0.date < $1.date }?.isOutdated(for: pr) == true
    }

    /// Counts the commits pushed since `run`, once per pair of heads. A failure or a diverged head (rebase,
    /// force-push) is cached too, as unknown, so the banner says "new commits" without asking GitHub again.
    func loadCommitsSince(_ run: AIRun, pr: PullRequest) async {
        let key = AppModel.headPair(run, pr)
        guard !pr.isDemo, commitsSince.index(forKey: key) == nil else { return }
        let count: Int? = try? await github.commitsAhead(repo: pr.repo, from: run.headRefOid, to: pr.headRefOid)
        commitsSince.updateValue(count, forKey: key) // a nil count is stored, not removed
    }

    /// The key of `commitsSince`: the analysed head and the current one.
    static func headPair(_ run: AIRun, _ pr: PullRequest) -> String { "\(run.headRefOid)..\(pr.headRefOid)" }

    /// Runs `run`'s analysis again on the current head, with the same engine, model and effort (the provider's current
    /// ones for runs saved without them) and the provider's review command. Every command but `/code-review` shows its
    /// context in the AI tab first, as always.
    func rerun(_ run: AIRun, pr: PullRequest) {
        guard !blockDemo(pr) else { return }
        if run.agents != nil {
            startSelfReview(pr, engine: run.engine, budget: UserDefaults.standard.object(forKey: "aiBudget") as? Int ?? 150_000,
                            options: run.options ?? aiOptions(for: run.engine))
            return
        }
        if reviewCommand(for: run.engine) == .codeReview {
            var options = run.options ?? aiOptions(for: run.engine, codeReview: true)
            // A run on ReviewDesk's prompt kept no level: `/code-review` needs one, so it gets the current one.
            if options.effort.isEmpty { options.effort = aiOptions(for: run.engine, codeReview: true).effort }
            startCodeReview(pr, engine: run.engine, options: options)
            return
        }
        // The run's engine travels with the request: the AI tab's own engine choice stays as the user left it.
        detailTab = .ai
        contextRequest = ContextRequest(prID: pr.id, engine: run.engine, options: run.options)
    }

    /// Claude Code's context window: "" for the model's default, "1m" for 1M tokens.
    static let claudeContextKey = "claudeContext"

    /// Where a provider's review command is kept (`ReviewCommand.stored`); Settings › AI and the AI tab change it.
    nonisolated static func reviewCommandKey(_ engine: AIEngine) -> String { "reviewCommand.\(engine.tool)" }

    /// What *Review* runs for `engine`: its own command, a saved prompt (Ollama) or ReviewDesk's prompt.
    func reviewCommand(for engine: AIEngine) -> ReviewCommand {
        ReviewCommand.resolve(UserDefaults.standard.string(forKey: Self.reviewCommandKey(engine)), for: engine, saved: reviewTemplates)
    }

    /// Adds or replaces a saved review prompt.
    func saveReviewTemplate(_ template: ReviewTemplate) {
        if let index = reviewTemplates.firstIndex(where: { $0.id == template.id }) {
            reviewTemplates[index] = template
        } else {
            reviewTemplates.append(template)
        }
    }

    /// A copy under a new id, right after the original.
    func duplicateReviewTemplate(_ template: ReviewTemplate) {
        let copy = ReviewTemplate(name: template.name + " copy", template: template.template)
        let index = reviewTemplates.firstIndex { $0.id == template.id }.map { $0 + 1 } ?? reviewTemplates.endIndex
        reviewTemplates.insert(copy, at: index)
    }

    /// Ollama falls back to ReviewDesk's prompt when its chosen saved prompt is deleted.
    func deleteReviewTemplate(_ id: UUID) {
        reviewTemplates.removeAll { $0.id == id }
    }

    /// Where each provider's model and effort are kept; Settings › AI and the AI tab change the same values.
    /// Ollama's model is its engine's (`ollamaModel`), so it has no model key here.
    static func optionKeys(_ engine: AIEngine) -> (model: String?, effort: String) {
        switch engine {
        case .claudeCode, .claudeSession: ("claudeModel", "reviewEffort")
        case .codex: ("codexModel", "codexEffort")
        case .ollama: (nil, "ollamaThink")
        }
    }

    /// The provider's model and effort. Claude Code's effort is `/code-review`'s level, so its other calls (Explain,
    /// Ask, fixes, follow-up checks) keep the CLI's default effort; Codex and Ollama use theirs everywhere.
    /// Ollama's thinking level waits until `loadOllamaThinks` found that the model can think.
    func aiOptions(for engine: AIEngine, codeReview: Bool = false) -> AIOptions {
        let defaults = UserDefaults.standard
        let keys = Self.optionKeys(engine)
        let model = keys.model.flatMap { defaults.string(forKey: $0) } ?? ""
        if engine.tool == "claude" {
            return AIOptions(model: AIOptions.claudeModel(model, longContext: defaults.string(forKey: Self.claudeContextKey) == "1m"),
                             effort: codeReview ? defaults.string(forKey: keys.effort) ?? "high" : "")
        }
        // A thinking level makes Ollama refuse a model that can't think: it goes only to one known to.
        if case .ollama(let name) = engine, ollamaThinks[name] != true { return AIOptions(model: "", effort: "") }
        return AIOptions(model: model, effort: defaults.string(forKey: keys.effort) ?? "")
    }

    /// Checks a provider's CLI version and login for Settings › AI; nothing is sent to a model.
    func loadProviderStatus(_ engine: AIEngine) async {
        providerStatus[engine.tool] = await reviewer.status(engine)
    }

    /// Fills the Ollama model picker from `ollama list`.
    func loadOllamaModels() async {
        ollamaModels = await reviewer.ollamaModels()
    }

    /// Asks Ollama once per model whether it can think, so the AI tab and Settings show the thinking picker only then.
    func loadOllamaThinks(_ name: String) async {
        guard !name.isEmpty, ollamaThinks[name] == nil else { return }
        ollamaThinks[name] = await reviewer.ollamaThinks(name)
    }

    /// GitHub's compare view between the analysed commit and the current head.
    func openChangesSince(_ run: AIRun, pr: PullRequest) {
        guard !blockDemo(pr), let url = GitHub.compareURL(repo: pr.repo, from: run.headRefOid, to: pr.headRefOid) else { return }
        NSWorkspace.shared.open(url)
    }

    /// Diff plus full files at head. Nothing is sent anywhere until the user runs the review.
    /// `projectContext` is false for stack reviews: they run without showing the context first, so nothing extra may go.
    func prepareContext(_ pr: PullRequest, budget: Int, projectContext: Bool = true) async throws -> ReviewContext {
        if pr.isDemo { throw DemoError.readOnly }
        if files[pr.id] == nil { try await fetchFiles(pr) }
        if details[pr.id] == nil { await loadDetail(pr.id) }
        let changed = files[pr.id] ?? []
        let paths = changed.filter { $0.status != "removed" && $0.patch != nil }.map(\.filename)
        let contents = try await github.fileContents(repo: pr.repo, paths: paths, ref: pr.headRefOid)
        var context = AIContext.build(pr: pr, body: details[pr.id]?.body ?? "", files: changed, contents: contents, budget: budget,
                                      rules: await repoRules(pr, changed: changed), ruleEntryPoints: projectRuleFiles(for: pr))
        if projectContext { context.extra = await extraContext(for: pr) }
        context.conversation = AIContext.conversationText(details[pr.id]?.comments ?? [])
        context.history = await reviewHistory(for: pr)
        return context
    }

    /// The PR's latest review, its review threads and the files changed since, for the next review to build on.
    /// A failed compare (the old commit is gone after a force-push) still sends the review, with the files unknown.
    func reviewHistory(for pr: PullRequest) async -> ReviewHistory? {
        guard let last = runs(for: pr.id).first else { return nil }
        let changed: [String]? = last.headRefOid == pr.headRefOid ? []
            : (try? await github.changedPaths(repo: pr.repo, from: last.headRefOid, to: pr.headRefOid)).map { $0.sorted() }
        return ReviewHistory(run: last, threads: details[pr.id]?.threads ?? [], changedFiles: changed)
    }

    /// The project this PR is filed in, with its extra AI context, when it has some.
    func contextSources(for pr: PullRequest) -> (project: Folder, sources: [ContextSource])? {
        guard let project = org.project(of: pr.itemKey), let sources = projectContext[project.id], !sources.isEmpty else { return nil }
        return (project, sources)
    }

    /// Reads the project's extra context: local files on this Mac, repositories through `gh`. Nothing is sent
    /// until a review or an Explain runs, and every file left out is listed with the reason.
    func extraContext(for pr: PullRequest) async -> [ContextFile] {
        var files: [ContextFile] = []
        for source in contextSources(for: pr)?.sources ?? [] {
            switch source.kind {
            case .local: files += await Task.detached { ProjectContext.readLocal(source.location) }.value
            case .repository: files += await ProjectContext.readRepository(source, github: github)
            }
        }
        var seen: Set<String> = [] // two sources can overlap; each file goes once
        return files.filter { seen.insert($0.path).inserted }
    }

    /// The repository's rule files on the PR's base branch: the rules the change has to follow. A failed fetch
    /// just means a review without them; it shouldn't block the review.
    func repoRules(_ pr: PullRequest, changed: [FileChange]) async -> [String: String] {
        let paths = RepoRules.candidates(changed: changed.map(\.filename), entryPoints: projectRuleFiles(for: pr))
        return (try? await github.fileContents(repo: pr.repo, paths: paths, ref: pr.baseRefName)) ?? [:]
    }

    /// The rule files the PR's project reads instead of AGENTS.md and the like at the root; empty for the defaults.
    func projectRuleFiles(for pr: PullRequest) -> [String] {
        org.project(of: pr.itemKey).flatMap { ruleEntryPoints[$0.id] } ?? []
    }

    func startReview(_ pr: PullRequest, engine: AIEngine, context: ReviewContext, options: AIOptions) {
        guard !blockDemo(pr) else { return }
        aiTasks[pr.id]?.cancel()
        aiTasks[pr.id] = Task {
            await review(pr, engine: engine, context: context, options: options)
            aiTasks[pr.id] = nil
        }
    }

    /// Claude Code's `/code-review` on the PR, with the chosen model and effort.
    func startCodeReview(_ pr: PullRequest, engine: AIEngine, options: AIOptions) {
        guard !blockDemo(pr) else { return }
        aiTasks[pr.id]?.cancel()
        aiTasks[pr.id] = Task {
            aiActivity[pr.id] = []
            await codeReview(pr, engine: engine, options: options, key: pr.id)
            aiStatus[pr.id] = nil
            aiActivity[pr.id] = nil
            aiTasks[pr.id] = nil
        }
    }

    /// Reviews every PR of the stack with its own agent, several at once (Settings › AI), bottom of the stack first.
    /// Each PR's status and live steps stay on that PR; `current`, where it started, shows them all.
    func startStackReview(_ prs: [PullRequest], engine: AIEngine, budget: Int, options: AIOptions, from current: String) {
        if let demo = prs.first(where: \.isDemo) { _ = blockDemo(demo); return }
        guard !prs.isEmpty else { return }
        cancelStackRun(current)
        stackRuns[current] = StackRun(members: prs.map(\.id), states: Dictionary(uniqueKeysWithValues: prs.map { ($0.id, .waiting) }))
        for pr in prs {
            aiActivity[pr.id] = []
            aiStatus[pr.id] = "Waiting for a free agent…"
        }
        // ponytail: a fixed cap on parallel agents (Settings › AI); Ollama runs one at a time on this Mac.
        let limit = engine.isLocal ? 1 : max(1, UserDefaults.standard.object(forKey: "stackParallelAgents") as? Int ?? 3)
        aiTasks[current] = Task {
            // Cancelling the stack review cancels every agent; Cancel on a row cancels just that one.
            await Parallel.run(prs, limit: limit) { pr in
                let member = Task { await self.reviewStackMember(pr, engine: engine, budget: budget, options: options, run: current) }
                aiTasks[pr.id] = member
                return member
            }
            for pr in prs where stackRuns[current]?.states[pr.id] == .waiting {
                stackRuns[current]?.states[pr.id] = .cancelled
                aiStatus[pr.id] = nil
            }
            stackRuns[current]?.isFinished = true
            aiTasks[current] = nil
        }
    }

    /// One PR of a stack review, with its own agent; its state and log stay on the PR.
    private func reviewStackMember(_ pr: PullRequest, engine: AIEngine, budget: Int, options: AIOptions, run: String) async {
        guard !Task.isCancelled, stackRuns[run]?.states[pr.id] == .waiting else { return } // stopped before its turn
        stackRuns[run]?.states[pr.id] = .running
        let before = aiRuns.count, errorBefore = lastError
        if reviewCommand(for: engine) == .codeReview {
            await codeReview(pr, engine: engine, options: options, key: pr.id)
        } else {
            do {
                aiStatus[pr.id] = "Preparing the context…"
                // A stack review never shows its context, so the project's extra context (sent only once seen) stays out.
                if contextSources(for: pr) != nil {
                    logStep("Project context isn't used in stack reviews; review the PR on its own to include it", pr: pr.id)
                }
                let context = try await prepareContext(pr, budget: budget, projectContext: false)
                if context.fitsBudget {
                    aiStatus[pr.id] = "Reviewing with \(engine.name)…"
                    await review(pr, engine: engine, context: context, options: options)
                } else {
                    stackRuns[run]?.states[pr.id] = .failed("Over the token budget: review it on its own and deselect files")
                }
            } catch {
                stackRuns[run]?.states[pr.id] = error.userMessage.map { .failed($0) } ?? .cancelled
            }
        }
        aiStatus[pr.id] = nil
        aiTasks[pr.id] = nil
        guard stackRuns[run]?.states[pr.id] == .running else { return }
        if Task.isCancelled {
            stackRuns[run]?.states[pr.id] = .cancelled
        } else if aiRuns.count > before, let result = aiRuns.last(where: { $0.prID == pr.id })?.result {
            stackRuns[run]?.states[pr.id] = .done(findings: result.findings.count)
        } else {
            stackRuns[run]?.states[pr.id] = .failed(lastError != errorBefore ? lastError ?? "No result" : "No result")
        }
    }

    /// The stack review this PR started or is part of, if any.
    func stackRun(for pr: PullRequest) -> (root: String, run: StackRun)? {
        if let run = stackRuns[pr.id] { return (pr.id, run) }
        return stackRuns.first { $0.value.members.contains(pr.id) }.map { ($0.key, $0.value) }
    }

    /// An AI run is going on for this PR: its own, or a stack review it's part of.
    func isAIBusy(_ pr: PullRequest) -> Bool {
        aiStatus[pr.id] != nil || stackRun(for: pr).map { !$0.run.isFinished } == true
    }

    /// Stops a stack review's agents, or hides a finished one together with its agents' logs.
    func cancelStackRun(_ root: String) {
        guard let run = stackRuns[root] else { return }
        if !run.isFinished {
            aiTasks[root]?.cancel()
            for id in run.members { aiTasks[id]?.cancel() }
            return
        }
        stackRuns[root] = nil
        for id in run.members where aiStatus[id] == nil { aiActivity[id] = nil }
    }

    func cancelReview(_ prID: String) {
        // A row of a stack review: stop only that agent (or skip it, if it hasn't started), keep its log in the list.
        if let root = stackRuns.first(where: { $0.value.members.contains(prID) && !$0.value.isFinished })?.key {
            if stackRuns[root]?.states[prID] == .waiting {
                stackRuns[root]?.states[prID] = .cancelled
                aiStatus[prID] = nil
            }
            aiTasks[prID]?.cancel()
            return
        }
        aiTasks[prID]?.cancel()
        aiTasks[prID] = nil
        aiStatus[prID] = nil
        aiActivity[prID] = nil
    }

    /// Adds a step to the live log, skipping repeats (the helper agent's text is forwarded twice).
    func logStep(_ text: String, pr prID: String) {
        var steps = aiActivity[prID] ?? []
        guard steps.last?.text != text else { return }
        steps.append(AIStep(text: text))
        aiActivity[prID] = Array(steps.suffix(40))
    }

    /// One PR's `/code-review`. Status and steps go to `key`, the PR whose progress box shows them (the one a
    /// stack review started from); the caller starts and clears that box. `label` names the PR in a stack run.
    private func codeReview(_ pr: PullRequest, engine: AIEngine, options: AIOptions, key: String, label: String? = nil) async {
        let on = label.map { " on \($0)" } ?? ""
        aiStatus[key] = "Running /code-review (\(options.effort))\(on) with \(engine.name)…"
        // `clone` is nil for a downloaded snapshot, which is only a folder.
        var snapshot: (path: URL, clone: String?)?
        do {
            if files[pr.id] == nil { try await fetchFiles(pr) }
            if details[pr.id] == nil { await loadDetail(pr.id) }
            // Diffs only: they let the second pass pick key areas; /code-review fetches the PR itself.
            let changed = files[pr.id] ?? []
            aiStatus[key] = "Reading the repository's rules\(on)…"
            let rules = await repoRules(pr, changed: changed)
            let entryPoints = projectRuleFiles(for: pr)
            let lookedFor = entryPoints.isEmpty ? "AGENTS.md, CONTRIBUTING.md…" : entryPoints.joined(separator: ", ")
            logStep(rules.isEmpty ? "No repository rules found (\(lookedFor))"
                                  : "Repository rules: " + RepoRules.candidates(changed: changed.map(\.filename), entryPoints: entryPoints)
                                      .filter { rules[$0] != nil }.joined(separator: ", "),
                    pr: key)
            // The project's folders are readable with the same read-only tools; other sources need Prepare Context.
            let sources = contextSources(for: pr)?.sources ?? []
            let folders = ProjectContext.folders(sources)
            if !folders.isEmpty {
                logStep("Project context, readable (read-only): " + folders.map { ($0 as NSString).abbreviatingWithTildeInPath }.joined(separator: ", "), pr: key)
            }
            // Everything not added says why: gone, refused as a folder, or a kind /code-review doesn't take.
            var missing: [String] = [], refused: [String] = [], unused: [String] = []
            for source in sources where ProjectContext.folders([source]).isEmpty {
                var isFolder: ObjCBool = false
                if source.kind == .local, !FileManager.default.fileExists(atPath: (source.location as NSString).expandingTildeInPath, isDirectory: &isFolder) {
                    missing.append(source.label)
                } else if source.kind == .local, isFolder.boolValue {
                    refused.append(source.label)
                } else {
                    unused.append(source.label)
                }
            }
            if !missing.isEmpty { logStep("Project context not found: " + missing.joined(separator: ", "), pr: key) }
            if !refused.isEmpty {
                logStep("Not given to /code-review (the whole disk, your home folder or above it, or a path with *?[]!#\\,() in it): "
                        + refused.joined(separator: ", "), pr: key)
            }
            if !unused.isEmpty {
                logStep("Not used by /code-review (Codex, Ollama and Ask use them): " + unused.joined(separator: ", "), pr: key)
            }
            var context = AIContext.build(pr: pr, body: details[pr.id]?.body ?? "", files: changed, contents: [:],
                                          budget: UserDefaults.standard.object(forKey: "aiBudget") as? Int ?? 150_000, rules: rules,
                                          ruleEntryPoints: entryPoints)
            // /code-review's own agent can't be told about it; the pass that turns its report into findings is.
            context.history = await reviewHistory(for: pr)
            if let history = context.history {
                logStep("Building on the review of \(history.run.headRefOid.prefix(7)) (\(history.run.result.findings.count) findings) "
                        + "and \(history.threads.count) review threads", pr: key)
            }
            let meter = UsageMeter()
            // The PR's files at its head, in a folder of its own per run, so reviews run side by side: downloaded from
            // GitHub, or a worktree of the linked clone, which stays on its branch.
            let download = UserDefaults.standard.string(forKey: Self.codeReviewFilesKey) == "download"
            let clone = download ? nil : localClones[pr.repo]
            do {
                if download {
                    aiStatus[key] = "Downloading \(pr.headRefOid.prefix(7))\(on)…"
                    snapshot = (try await github.snapshot(pr.ref, sha: pr.headRefOid), nil)
                } else if let clone {
                    aiStatus[key] = "Checking out \(pr.headRefOid.prefix(7))\(on)…"
                    snapshot = (try await clones.snapshot(pr.ref, sha: pr.headRefOid, from: URL(fileURLWithPath: clone)), clone)
                } else {
                    logStep("No local clone linked for \(pr.repo), so /code-review only reads the diff", pr: key)
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                logStep("Couldn't get the pull request's files, so /code-review only reads the diff: \(error.localizedDescription)", pr: key)
            }
            // The same checks as a project folder, and the real path Claude Code matches its rules against.
            let checkout = snapshot.flatMap { ProjectContext.folders([ContextSource(kind: .local, location: $0.path.path)]).first }
            aiStatus[key] = "Running /code-review (\(options.effort))\(on) with \(engine.name)…"
            let result = try await reviewer.codeReview(engine, prURL: pr.url, context: context, options: options,
                                                       folders: folders, checkout: checkout,
                                                       instructions: Prompts.codeReview, structureInstructions: Prompts.structure,
                                                       usage: meter) { step in
                Task { @MainActor in self.logStep(step, pr: key) }
            }
            var run = AIRun(prID: pr.id, engine: engine, headRefOid: pr.headRefOid, result: result)
            run.options = options
            run.previousRun = context.history?.run.id
            run.usage = meter.usage
            run.estimatedTokens = context.tokens
            run.command = ReviewCommand.codeReview.label(saved: reviewTemplates)
            aiRuns.append(run)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { report(error, engine.name) }
        }
        if let snapshot {
            if let clone = snapshot.clone { await clones.removeSnapshot(snapshot.path, from: URL(fileURLWithPath: clone)) }
            else { try? FileManager.default.removeItem(at: snapshot.path) }
        }
    }

    /// Where `/code-review` gets the pull request's files: "clone" (a worktree of the linked clone) or "download".
    static let codeReviewFilesKey = "codeReviewFiles"

    /// A review of the prepared context with the provider's review command: Codex's own review, a saved prompt, or
    /// ReviewDesk's prompt. Every one of them runs as tool-less (Codex: read-only) as before.
    private func review(_ pr: PullRequest, engine: AIEngine, context: ReviewContext, options: AIOptions) async {
        // Context prepared before the picker moved to /code-review still runs as prepared: on ReviewDesk's prompt.
        let chosen = reviewCommand(for: engine)
        let command = chosen == .codeReview ? ReviewCommand.generic : chosen
        let label = command.label(saved: reviewTemplates)
        aiStatus[pr.id] = command == .generic ? "Reviewing with \(engine.name)…" : "Reviewing with \(engine.name) (\(label))…"
        defer { aiStatus[pr.id] = nil }
        do {
            let meter = UsageMeter()
            let prompt: String
            let result: ReviewResult
            switch command {
            case .codexReview:
                prompt = AIContext.codexReviewPrompt(context)
                result = try await reviewer.codexReview(prompt: prompt, context: context, options: options,
                                                        structureInstructions: Prompts.structure, usage: meter)
            case .saved(let id):
                guard let template = reviewTemplates.first(where: { $0.id == id }) else {
                    throw AIError.failed("The saved review prompt \(label) was deleted")
                }
                prompt = template.prompt(context)
                result = try await reviewer.review(engine, prompt: prompt, options: options, usage: meter)
            case .generic, .codeReview:
                prompt = AIContext.prompt(context, instructions: Prompts.review)
                result = try await reviewer.review(engine, prompt: prompt, options: options, usage: meter)
            }
            var run = AIRun(prID: pr.id, engine: engine, headRefOid: pr.headRefOid, result: result)
            run.options = options
            run.previousRun = context.history?.run.id
            run.usage = meter.usage
            run.estimatedTokens = AIContext.estimateTokens(prompt)
            run.command = label
            aiRuns.append(run)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { report(error, engine.name) }
        }
    }

    /// Inline findings become local drafts; general ones go into the review body. Nothing is posted.
    /// A finding about code goes straight into the viewer's pending review on GitHub, as an inline comment on its line
    /// (or the nearest commentable one, naming the line); general remarks go into the review summary. Pending stays
    /// visible only to the viewer until they submit the review.
    func accept(_ runID: UUID, finding index: Int, includeSuggestion: Bool = true) {
        guard let runIndex = aiRuns.firstIndex(where: { $0.id == runID }), let pr = prs[aiRuns[runIndex].prID] else { return }
        guard !blockDemo(pr) else { return }
        let finding = aiRuns[runIndex].result.findings[index]
        aiRuns[runIndex].handled.insert(index)
        Task { await post(finding, pr: pr, includeSuggestion: includeSuggestion) }
    }

    /// Puts a finding (or an accepted fix) into the pending review, placed by `AIContext.placement`.
    private func post(_ finding: Finding, pr: PullRequest, includeSuggestion: Bool = true) async {
        if files[pr.id] == nil { await loadFiles(pr) }
        switch AIContext.placement(finding, files: files[pr.id] ?? [], includeSuggestion: includeSuggestion) {
        case .inline(let anchor, let startLine, let body):
            let id = addDraft(pr, anchor: anchor, body: body, startLine: startLine)
            await saveDrafts([id], pr: pr)
        case .summary(let text):
            let body = reviewDrafts.bodies[pr.id].map { $0 + "\n\n" } ?? ""
            reviewDrafts.bodies[pr.id] = body + text
        }
    }

    /// Asks the AI for a fix to `problem` in `path`, tool-less, with the PR description and the file's diff (the same
    /// material as Explain). The proposal waits in `fixes[key]` for the reviewer to edit, accept or discard.
    /// `note` is shown with the proposal (e.g. that the finding came from an older commit).
    func suggestFix(key: String, problem: String, path: String, pr: PullRequest, note: String? = nil) {
        guard !blockDemo(pr) else { return }
        let engine = preferredEngine(for: pr)
        var fix = Fix(engine: engine, path: path, head: pr.headRefOid)
        fix.note = note
        fixes[key] = fix
        // Only this request may fill or clear its entry: a discarded one (or one asked again) must not.
        let id = fix.id
        let isThisFix = { [weak self] in self?.fixes[key]?.id == id }
        fixes[key]?.task = Task {
            do {
                if files[pr.id] == nil { files[pr.id] = try await github.files(pr.ref) }
                guard let patch = files[pr.id]?.first(where: { $0.filename == path })?.patch else {
                    throw AIError.failed("\(path) has no diff on GitHub, so there are no lines a suggested change could replace")
                }
                let prompt = AIContext.fixPrompt(title: pr.title, body: details[pr.id]?.body ?? "", path: path, patch: patch,
                                                 problem: problem, instructions: Prompts.fix)
                let proposal = try await reviewer.structured(engine, prompt: prompt, schema: AIContext.fixSchema, as: FixProposal.self,
                                                             options: aiOptions(for: engine))
                    .validated(patch: patch)
                guard isThisFix() else { return }
                fixes[key]?.patch = patch
                fixes[key]?.proposal = proposal
            } catch {
                guard isThisFix(), !Task.isCancelled else { return }
                fixes[key] = nil
                report(error, engine.name)
            }
        }
    }

    /// Drops a fix; one still being asked is cancelled, which stops the CLI.
    func discardFix(_ key: String) {
        fixes[key]?.task?.cancel()
        fixes[key] = nil
    }

    /// Posts the reviewer's (possibly edited) fix to the pending review as a suggested change on its lines.
    func acceptFix(_ key: String, suggestion: String, comment: String, pr: PullRequest) {
        guard !blockDemo(pr), let fix = fixes[key], var proposal = fix.proposal else { return }
        // Its line numbers belong to the head it was asked on: after a push they may point at other code.
        guard fix.isCurrent(for: prs[pr.id] ?? pr) else {
            lastError = Fix.outdatedMessage
            return
        }
        (proposal.suggestion, proposal.comment) = (suggestion, comment)
        fixes[key] = nil
        Task { await post(proposal.finding(path: fix.path), pr: pr) }
    }

    /// Hides a finding; unlike one added to the pending review, a fix plan leaves it out too.
    func dismiss(_ runID: UUID, finding index: Int) {
        guard let runIndex = aiRuns.firstIndex(where: { $0.id == runID }) else { return }
        aiRuns[runIndex].handled.insert(index)
        aiRuns[runIndex].dismissed = (aiRuns[runIndex].dismissed ?? []).union([index])
    }

    func deleteRun(_ runID: UUID) {
        aiRuns.removeAll { $0.id == runID }
    }

    /// Asks a follow-up in a comment's Explain chat, with the same engine and context. Returns false if it failed,
    /// so the question can stay in the field.
    func askFollowUp(_ question: String, about commentID: String) async -> Bool {
        guard let chat = explanations[commentID], !chat.isAnswering, !chat.prompt.isEmpty else { return false }
        explanations[commentID]?.messages.append(ChatMessage(.reviewer, question))
        explanations[commentID]?.isAnswering = true
        defer { explanations[commentID]?.isAnswering = false }
        do {
            let prompt = AIContext.followUpPrompt(explainPrompt: chat.prompt, chat: chat.messages, question: question)
            let meter = UsageMeter()
            let answer = try await reviewer.ask(chat.engine, prompt: prompt, options: aiOptions(for: chat.engine), usage: meter)
            explanations[commentID]?.messages.append(ChatMessage(.assistant, answer))
            explanations[commentID]?.add(meter.usage)
            return true
        } catch {
            if explanations[commentID]?.messages.last == ChatMessage(.reviewer, question) { explanations[commentID]?.messages.removeLast() }
            report(error, chat.engine.name)
            return false
        }
    }

    func engine(named name: String, ollamaModel: String, for pr: PullRequest) -> AIEngine {
        switch name {
        case "linked" where agentLinks[pr.id] != nil: agentLinks[pr.id]!.engine
        case "codex": .codex
        case "ollama": .ollama(model: ollamaModel)
        default: .claudeCode
        }
    }

    /// The engine picked in the AI tab, so every AI action uses the same one.
    func preferredEngine(for pr: PullRequest) -> AIEngine {
        let defaults = UserDefaults.standard
        return engine(named: defaults.string(forKey: "aiEngine") ?? "claude",
                      ollamaModel: defaults.string(forKey: "ollamaModel") ?? "qwen2.5-coder", for: pr)
    }

    /// Asks the AI what a comment means, then keeps the chat open for follow-ups. Sends the PR description, the
    /// conversation and, for inline comments, that file's diff to the engine's provider (nothing leaves the Mac with Ollama).
    func explain(_ comment: Comment, thread: ReviewThread?, pr: PullRequest) {
        // One click sends at once, so nothing the reviewer hasn't seen listed: no project context here.
        startChat(comment.id, pr: pr, answerFirst: true) {
            try await self.chatContext(comment, thread: thread, pr: pr, projectContext: false)
        }
    }

    /// Opens the chat without an explanation first: the reviewer's own question is the first message.
    /// Same context as `explain`; nothing is sent until they ask.
    func openChat(_ comment: Comment, thread: ReviewThread?, pr: PullRequest) {
        guard explanations[comment.id] == nil else { return }
        // Ask sends nothing until the first question, and the chat lists the project context before that.
        startChat(comment.id, pr: pr, answerFirst: false) {
            try await self.chatContext(comment, thread: thread, pr: pr, projectContext: true)
        }
    }

    /// The same chat about lines selected in a file's diff (`key` names the selection): the PR description,
    /// the file's diff and the selected lines go to the engine. Tool-less, like every chat. As for a comment,
    /// only Ask adds the project's context, listed in the chat before the first question.
    func chatAboutLines(_ lines: [DiffLine], file: FileChange, pr: PullRequest, key: String, answerFirst: Bool) {
        guard answerFirst || explanations[key] == nil else { return }
        let body = details[pr.id]?.body ?? ""
        let prompt = { (extra: [ContextFile]) in
            AIContext.selectionPrompt(title: pr.title, body: body, path: file.filename, patch: file.patch ?? "",
                                      selected: lines, extra: extra, instructions: Prompts.selection)
        }
        startChat(key, pr: pr, answerFirst: answerFirst) {
            answerFirst ? prompt([]) : prompt(await self.chatExtra(key, pr: pr, fitting: prompt([])))
        }
    }

    /// The project's extra context that fits the token budget next to `base`, noted on the chat so it lists
    /// what it sends and what it leaves out.
    private func chatExtra(_ key: String, pr: PullRequest, fitting base: String) async -> [ContextFile] {
        let budget = UserDefaults.standard.object(forKey: "aiBudget") as? Int ?? 150_000
        let extra = ProjectContext.fitting(await extraContext(for: pr), budget: budget - AIContext.estimateTokens(base))
        explanations[key]?.extra = extra
        return extra
    }

    /// Opens the chat under `key` once `context` is ready; with `answerFirst` the AI answers it straight away,
    /// otherwise it waits for the reviewer's question.
    private func startChat(_ key: String, pr: PullRequest, answerFirst: Bool, context: @escaping () async throws -> String) {
        guard !blockDemo(pr) else { return }
        let engine = preferredEngine(for: pr)
        explanations[key] = Explanation(engine: engine)
        Task {
            do {
                let prompt = try await context()
                explanations[key]?.prompt = prompt
                if answerFirst {
                    let meter = UsageMeter()
                    let answer = try await reviewer.ask(engine, prompt: prompt, options: aiOptions(for: engine), usage: meter)
                    explanations[key]?.messages.append(ChatMessage(.assistant, answer))
                    explanations[key]?.add(meter.usage)
                }
                explanations[key]?.isAnswering = false
            } catch {
                explanations[key] = nil
                report(error, answerFirst ? engine.name : nil)
            }
        }
    }

    /// The material both chats start from: PR description, the comment's conversation and its file's diff, plus the
    /// project's extra context while it fits the token budget (the chat names what it sent and what it left out).
    private func chatContext(_ comment: Comment, thread: ReviewThread?, pr: PullRequest, projectContext: Bool) async throws -> String {
        if thread != nil, files[pr.id] == nil { try await fetchFiles(pr) }
        let conversation = thread?.comments ?? Array((details[pr.id]?.comments ?? []).prefix { $0.id != comment.id }.suffix(10) + [comment])
        let prompt = { (extra: [ContextFile]) in
            AIContext.explainPrompt(
                title: pr.title, body: self.details[pr.id]?.body ?? "", path: thread?.path, line: thread?.line,
                patch: thread.flatMap { thread in self.files[pr.id]?.first { $0.filename == thread.path }?.patch },
                conversation: conversation, comment: comment, extra: extra, instructions: Prompts.explain)
        }
        return projectContext ? prompt(await chatExtra(comment.id, pr: pr, fitting: prompt([]))) : prompt([])
    }
}

/// The Explain chat under a comment or a diff selection: the first answer, then the reviewer's follow-ups and their answers.
struct Explanation {
    var engine: AIEngine
    /// The first prompt (PR description, conversation, diff), resent with every follow-up so the context stays put.
    var prompt = ""
    var messages: [ChatMessage] = []
    var isAnswering = true
    /// The project's extra context: the included entries are in `prompt`, the rest were left out.
    var extra: [ContextFile] = []
    /// What the chat's answers used so far, as their CLI reported it.
    var usage: TokenUsage?

    mutating func add(_ more: TokenUsage?) {
        guard let more else { return }
        usage = usage.map { $0 + more } ?? more
    }
}

/// A fix the AI is proposing for a finding or a comment, until the reviewer accepts or discards it. In memory only.
struct Fix {
    let id = UUID()
    var engine: AIEngine
    var path: String
    /// The PR's head when the fix was asked: a push since makes its line numbers unreliable.
    var head: String
    /// The file's diff the fix was asked on, to show the lines it replaces.
    var patch: String?
    /// Nil while the AI is working.
    var proposal: FixProposal?
    /// Shown with the proposal, when there's something to warn about.
    var note: String?
    /// The request, while it runs, so Discard can cancel it.
    var task: Task<Void, Never>?

    static let outdatedMessage = "The author pushed since this fix was proposed: ask again"

    func isCurrent(for pr: PullRequest) -> Bool { pr.headRefOid == head }
}

/// The AI prompts, as customized in Settings. An empty override means the built-in default.
enum Prompts {
    static let reviewKey = "prompt.review", codeReviewKey = "prompt.codeReview", structureKey = "prompt.structure"
    static let explainKey = "prompt.explain", followUpKey = "prompt.followUp", fixKey = "prompt.fix", selectionKey = "prompt.selection"
    static let fixPlanKey = "prompt.fixPlan"
    static var fix: String { value(fixKey, AIContext.defaultFixInstructions) }

    static var review: String { value(reviewKey, AIContext.defaultReviewInstructions) }
    static var codeReview: String { value(codeReviewKey, AIContext.defaultCodeReviewInstructions) }
    static var structure: String { value(structureKey, AIContext.defaultStructureInstructions) }
    static var explain: String { value(explainKey, AIContext.defaultExplainInstructions) }
    static var followUp: String { value(followUpKey, FollowUp.defaultInstructions) }
    static var fixPlan: String { value(fixPlanKey, FixPlan.defaultInstructions) }
    static var selection: String { value(selectionKey, AIContext.defaultSelectionInstructions) }

    private static func value(_ key: String, _ fallback: String) -> String {
        let custom = UserDefaults.standard.string(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? fallback : custom
    }
}

/// One line of a running review's live log.
struct AIStep: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let date = Date()
}

/// A stack review: one agent per PR, in stack order.
struct StackRun: Equatable {
    enum State: Equatable {
        case waiting, running, cancelled
        case done(findings: Int)
        case failed(String)
    }

    var members: [String]
    var states: [String: State]
    var isFinished = false
    /// A self-review: member (agent id) → its focus, shown instead of a pull request.
    var labels: [String: String] = [:]
}
