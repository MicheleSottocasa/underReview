# Changelog

ReviewDesk is a beta preview: there is no stable release yet. Each version below is a preview build.
Add a `## <version>` section here before tagging a release: the release workflow publishes it as the release's description.

## Unreleased

## 0.10.1

- **Review scores you can trust:** the score is now computed from the findings you haven't dismissed, no longer asked of the model: each critical takes off 3, high 1.5, medium 0.75, low 0.25, and any high finding caps it at 6.9, any critical at 3.9. The same findings always give the same score, so fixing them raises it. Self Review scores its merged findings instead of keeping the lowest agent's score. Past reviews are rescored the same way.
- **Re-reviews build on the last one:** a new review gets the previous review's findings (and which ones you sent or dismissed), the review threads and the files changed since. It reports again what's still there, skips what you dismissed or a resolved thread settled, and in files it already read reports only new high or critical problems, so fixing comments no longer surfaces a fresh batch of issues. The run card shows the change, e.g. *7.3 → 8.1 · 3 fixed · 1 new*.
- **Fewer guesses in findings:** review prompts report only problems the model can point to in the code, and every prompt, custom ones too, grades severity on the same fixed scale.
- **Polling on large inboxes:** pull requests are fetched ten at a time, so polling many of them no longer hits GitHub's timeout.

## 0.10.0

- **Model and effort for every provider:** Codex takes a model and a reasoning effort (minimal to high), Ollama a pulled model (or any name under *Other…*) and, for models that can think, a thinking level. Pick them in the AI tab or Settings › AI; *Default* passes nothing, so the CLI's own default applies. Run cards show what a run used, and *Re-run* reuses it.
- **Claude Code model versions and 1M context:** besides a family (Opus, Sonnet…), Claude Code can run a pinned version or any model id under *Other…*, and use the 1M-token context window.
- **Each provider's own review command:** Claude Code runs `/code-review` (the default) or ReviewDesk's prompt; Codex its own review (`codex exec review`, read-only, its report turned into findings like `/code-review`'s) or ReviewDesk's prompt; Ollama ReviewDesk's prompt or a review prompt you saved. Each AI review card names the command that produced it.
- **Saved review prompts for Ollama:** *Add…*, *Edit*, *Duplicate* and *Delete* in Settings › AI. Their placeholders (`{title}`, `{description}`, `{diff}`, `{files}`, `{rules}`, `{context}`, `{conversation}`) are filled from the approved context, and the result format is always appended. They're prompts only: nothing in them runs.
- **Codex in Settings:** Settings › AI shows each AI CLI's version and login, with a refresh button, and explains what Codex runs with. A failed Codex run now says what Codex reported (usage limit, expired login, unknown model) instead of an empty error.
- **Workload Identity Federation for Claude Code:** Settings › AI › Claude Code › *Sign-in* can use an Anthropic profile, or a federation rule, organization, service account (and optional workspace) with the path of the OIDC token file, instead of the subscription login. The variables go only to `claude`, the token file is checked before every run, and API-key logins are still refused. Every child process also loses inherited federation and OAuth-token variables, so nothing overrides the sign-in you chose.
- **Fix Plan for your own pull requests:** a *Fix Plan* tab collects the feedback to address (open threads, threads waiting for your reply, each reviewer's latest change request or summary, and the findings of ReviewDesk's newest AI review on one of the pull request's last 3 commits, unless you dismissed them) and *Plan Fixes* has the AI propose, per item, an action (change the code, reply only, push back, already done, unclear), the steps, the lines and a reply. Accept, skip or edit each item; an outdated plan offers *Re-plan*. It runs without tools and changes nothing.
- **Plan Stack:** in a stack, the Fix Plan tab lists every open pull request of yours with what it has to address and its plan, and *Plan Stack (N)* plans, bottom first, those with feedback and no current plan.
- **Act on a fix plan:** *Post Reply* or *Post Accepted Replies (N)* sends the proposed replies, *Copy as Agent Prompt* copies the accepted code changes as one prompt, and *Open in Editor* opens an item's line. *Fix (N)…* has Claude Code or Codex make the accepted changes in the background in your local clone, on the pull request's branch, with your own instructions added: file tools only, so it doesn't build, test, commit or push, and hidden files like `.env` stay off-limits; it ends with what it changed, for you to review. After a push, items whose lines changed are marked *Maybe done*. ReviewDesk itself edits, commits and pushes nothing.
- **Your own pull requests get their own tabs:** Conversation, Fix Plan, Changes, AI Review (as a self-review) and Notes; Follow-up and Risk are hidden there. A PR with feedback to address opens on Fix Plan.
- **Feedback to address in the sidebar:** My PRs rows show "N to address" (reviewers on hover) and are listed first, an outdated fix plan shows orange sparkles, a reviewer's change request or new comments post a notification (unless muted), and the state filter has *Feedback to Address*.
- **Self Review:** on your own pull request, AI Review runs one agent each for correctness, tests, security and repository rules, in parallel and without tools, with live progress like Review Stack, and merges their findings into one result.
- **Archive:** merged and closed pull requests move to a collapsed *Archive* group at the bottom of To Review, My PRs or their folder once they've been done for over a day (Settings › General sets 1 to 30 days, or off). Right-click › *Move to Archive* archives one yourself; it comes back when the author pushes or your review is requested again, and *Unarchive* takes any item out. Archived pull requests are still monitored.
- **Discard Review:** a button in the Changes review bar deletes your whole pending review and every local draft, after a confirmation that says comments added on github.com go too, as with GitHub's own *Cancel review*.
- **Review score:** every AI review and risk analysis gives a score from 1.0 to 10.0 (higher is safer to merge as it stands; below 4 means critical problems), colored next to the AI Review summary and at the top of Risk.
- **Rules entry points per project:** right-click a project › *AI Context…* › *Repository rules* to name the rule files its reviews check (say `docs/AGENTS.md`) instead of the root ones. Nested AGENTS.md and CLAUDE.md are still read.
- **Feedback:** *Help › Suggest a Feature…* and *Report a Problem…* (also in the sidebar footer) open a prefilled GitHub issue with the ReviewDesk and macOS versions and the AI provider, nothing private.
- **Beta builds:** previews like 0.10.0-beta.1 to beta.5 are published as pre-releases that the in-app updater doesn't offer; their testers are offered final releases like this one.

## 0.10.0-beta.5

- **Plan Stack:** in a stack, the Fix Plan tab lists every open pull request of yours with what it has to address and its plan. *Plan Stack (N)* plans, bottom first, those with feedback and no current plan, with the engine, model and effort picked there, and shows its progress on the pull request you started it from. Codex and Ollama skip *Prepare Context*, as in stack reviews. Planning still changes and posts nothing.

## 0.10.0-beta.4

- **Fix runs in the background:** *Fix (N)…* no longer opens Terminal. Claude Code or Codex makes the accepted changes in your local clone like a review runs, with its steps and *Cancel* in the Fix Plan tab, then shows what it changed. It needs the clone on the pull request's branch, and it can only read and edit files there: no commands, so it doesn't build, test, commit or push, and hidden files like `.env` stay off-limits.

## 0.10.0-beta.3

- **Fix from the plan:** *Fix (N)…* on a fix plan sends the accepted code changes to Claude Code or Codex, started in a new Terminal window in your local clone, with your own instructions added at the end of the prompt. The sheet shows the full prompt before it goes. The agent runs as your own session and asks before it changes anything; ReviewDesk itself still edits, commits and pushes nothing.

## 0.10.0-beta.2

- **Fix Plan includes the AI review:** the findings of ReviewDesk's newest AI review run on one of the pull request's last 3 commits are planned like reviewers' comments, whether they're only shown in AI Review or were added to your pending review. Only the ones you dismissed are left out. They alone enable the tab and count in *N to address*; they get no reply to post, since nobody waits for one.

## 0.10.0-beta.1

- **Model and effort for every provider:** Codex takes a model and a reasoning effort (minimal to high), Ollama a pulled model (or any name under *Other…*) and, for models that can think, a thinking level. Pick them in the AI tab or Settings › AI; *Default* passes nothing, so the CLI's own default applies. Run cards show what a run used, and *Re-run* reuses it.
- **Claude Code model versions and 1M context:** besides a family (Opus, Sonnet…), Claude Code can run a pinned version or any model id under *Other…*, and use the 1M-token context window.
- **Each provider's own review command:** Claude Code runs `/code-review` (the default) or ReviewDesk's prompt; Codex its own review (`codex exec review`, read-only, its report turned into findings like `/code-review`'s) or ReviewDesk's prompt; Ollama ReviewDesk's prompt or a review prompt you saved. Each AI review card names the command that produced it.
- **Saved review prompts for Ollama:** *Add…*, *Edit*, *Duplicate* and *Delete* in Settings › AI. Their placeholders (`{title}`, `{description}`, `{diff}`, `{files}`, `{rules}`, `{context}`, `{conversation}`) are filled from the approved context, and the result format is always appended. They're prompts only: nothing in them runs.
- **Codex in Settings:** Settings › AI shows each AI CLI's version and login, with a refresh button, and explains what Codex runs with. A failed Codex run now says what Codex reported (usage limit, expired login, unknown model) instead of an empty error.
- **Workload Identity Federation for Claude Code:** Settings › AI › Claude Code › *Sign-in* can use an Anthropic profile, or a federation rule, organization, service account (and optional workspace) with the path of the OIDC token file, instead of the subscription login. The variables go only to `claude`, the token file is checked before every run, and API-key logins are still refused. Every child process also loses inherited federation and OAuth-token variables, so nothing overrides the sign-in you chose.
- **Fix Plan for your own pull requests:** a *Fix Plan* tab collects the feedback reviewers left you (open threads, threads waiting for your reply, each reviewer's latest change request or summary) and *Plan Fixes* has the AI propose, per comment, an action (change the code, reply only, push back, already done, unclear), the steps, the lines and a reply. Accept, skip or edit each item; an outdated plan offers *Re-plan*. It runs without tools and changes nothing.
- **Act on a fix plan:** *Post Reply* or *Post Accepted Replies (N)* sends the proposed replies, *Copy as Agent Prompt* copies the accepted code changes as one prompt for Claude Code or Codex in your clone, and *Open in Editor* opens an item's line. After a push, items whose lines changed are marked *Maybe done*. ReviewDesk still edits, commits and pushes nothing.
- **Your own pull requests get their own tabs:** Conversation, Fix Plan, Changes, AI Review (as a self-review) and Notes; Follow-up and Risk are hidden there. A PR with feedback to address opens on Fix Plan.
- **Feedback to address in the sidebar:** My PRs rows show "N to address" (reviewers on hover) and are listed first, an outdated fix plan shows orange sparkles, a reviewer's change request or new comments post a notification (unless muted), and the state filter has *Feedback to Address*.
- **Self Review:** on your own pull request, AI Review runs one agent each for correctness, tests, security and repository rules, in parallel and without tools, with live progress like Review Stack, and merges their findings into one result.
- **Archive:** merged and closed pull requests move to a collapsed *Archive* group at the bottom of To Review, My PRs or their folder once they've been done for over a day (Settings › General sets 1 to 30 days, or off). Right-click › *Move to Archive* archives one yourself; it comes back when the author pushes or your review is requested again, and *Unarchive* takes any item out. Archived pull requests are still monitored.
- **Discard Review:** a button in the Changes review bar deletes your whole pending review and every local draft, after a confirmation that says comments added on github.com go too, as with GitHub's own *Cancel review*.
- **Review score:** every AI review and risk analysis gives a score from 1.0 to 10.0 (higher is safer to merge as it stands; below 4 means critical problems), colored next to the AI Review summary and at the top of Risk.
- **Rules entry points per project:** right-click a project › *AI Context…* › *Repository rules* to name the rule files its reviews check (say `docs/AGENTS.md`) instead of the root ones. Nested AGENTS.md and CLAUDE.md are still read.
- **Feedback:** *Help › Suggest a Feature…* and *Report a Problem…* (also in the sidebar footer) open a prefilled GitHub issue with the ReviewDesk and macOS versions and the AI provider, nothing private.
- **Beta builds:** versions like this one are published as pre-releases that the in-app updater doesn't offer; testers are offered the final release once it ships.

## 0.9.7

- `/code-review` no longer tries `cd` and `git` in the pull request's files, piped or redirected `gh pr diff` commands, or your `~/.claude/CLAUDE.md`, which were refused step after step: its rules now reach the agent that does the review.

## 0.9.6

- **Pull request files for `/code-review`:** each review reads the pull request's files at its head commit, in a folder of its own removed afterwards, so reviews run side by side and your clone stays on its branch. Pick in Settings › AI: a worktree of the clone linked in Repositories (quick), or a download from GitHub (no clone needed). Without either it reads only the diff.
- `/code-review` no longer tries to clone the repository or search your disk for its files, which was refused step after step.

## 0.9.5

- **Token usage:** each AI run shows an estimate of the tokens it will use before you start it, including whole stacks, and what it really used afterwards (in, out and cached on hover). `/code-review` estimates learn from your past runs.
- A `/code-review` that read the diff is no longer rejected as "couldn't read the diff" when the read happened in a helper agent the app wasn't watching live.

## 0.9.4

- Opening a key area from Changes › Focus no longer crashes the app.

## 0.9.3

- **Notification icon:** at launch ReviewDesk unregisters other copies of itself macOS still knows (an update's temporary copy, a dev build), which made notifications show a blank icon.

## 0.9.2

- **Resolved section in Follow-up:** in a Follow-up result, requests whose conversation is resolved move to a collapsed *Resolved* section at the bottom, so only the ones still open are listed on top.
- **Approve from Follow-up:** the Follow-up tab has an *Approve…* button, on once every thread you're involved in is resolved and the latest check ran on the current head commit; while it's off it says what's missing. It asks for confirmation with an optional comment, and isn't offered on your own pull request.

## 0.9.1

- **Resolve All Addressed:** a Follow-up result resolves every conversation it judged addressed in one go, after a confirmation listing them; failures are named and don't stop the rest. It's off on a check older than the latest commits.
- **SSH remotes for Check Out:** a clone whose remote is written `git@github.com:/owner/repo.git` (slash after the colon), or goes through an SSH host alias whose HostName is github.com (`git@github-work:owner/repo`), is now recognised when linking it.

## 0.9.0

- **Key areas on removed code:** the AI can now point at code a pull request deletes (a dropped check, say), by its old line numbers. The diff marks those lines on the removed side, and Focus and Risk label them "Removed code, old lines …".
- **Key Areas Only:** a toggle in Changes shows only the hunks with key areas or comments, folding the rest of each file behind an "N lines hidden" row you can click to open.
- **Mark files Viewed as you read:** an option in Settings › General, off by default, marks a file as Viewed on GitHub once you've marked all its key areas as read.
- **One reading list for Risk and Focus:** key areas are numbered in the same reading order in both, show which ones you've read, and can be marked as read from Risk too. Clicking one in Risk opens that exact area in *Changes › Focus*.
- **Key areas across files:** ⌃⌘] past a file's last key area opens the first one of the next file that has some, in the Focus list's order, and ⌃⌘[ past the first goes back to the previous file's last one.
- **To Review shows what waits for you:** pull requests whose review is requested (again, too), that changed since your review or that you haven't reviewed yet stay on top; the ones you're done with move to a collapsed *Reviewed* group that remembers whether you opened it. A stack stays in To Review while any of its pull requests waits.
- **Suggest Fix on your own pull requests:** the suggested change goes into your pending review as a review comment, and *Finish Review* offers only *Comment* there, since GitHub refuses an approval or change request on your own pull request.
- **Linked commits and pull requests say what they are:** hovering a paragraph names the commits of the pull request and the pull requests ReviewDesk follows that it links to (headline, or title and state), the header's short SHA shows the head commit's headline, and right-clicking it or a listed commit copies the full SHA.
- **A clearer pull request header:** the repository, number and author stand apart, the branches are chips you click to copy, and the stack position steps to the pull request below or above (or jumps to any of them from its menu). Status badges and reviewers share their own line.
- **Merge conflicts show up:** a red triangle marks a pull request (and its stack) that conflicts with its base, the header shows *Conflicts* (click to resolve them on GitHub) or *Behind <base>*, and you're notified when one of your own pull requests starts to conflict.
- **Color themes:** Settings › Appearance picks, edits and previews the diff and syntax colors (light and dark), and imports or exports them as a JSON theme file. Colors a file leaves out keep the default.
- **Color themes:** Settings › Appearance picks, edits and previews the diff, syntax and accent colors (light and dark, your threads' and others' colors included), and imports or exports them as a JSON theme file. Colors a file leaves out keep the default.
- **Import a theme from your editor:** *Import from IDE…* finds VS Code, Cursor and JetBrains IDEs (IntelliJ IDEA, PyCharm, WebStorm, Android Studio, …), shows the theme each one uses and previews what it gives before saving. *Import…* also reads a VS Code theme file or a JetBrains `.icls` scheme.
- In side-by-side mode, added and deleted files are shown in one full-width column instead of next to an empty half.
- **Actions show progress until their result is on screen:** submitting a review, replying, resolving, editing, deleting, reacting to or hiding a comment keeps its *Submitting…*/*Sending…* state or a spinner until the reloaded pull request shows the change, instead of briefly showing the old state. Deleting a draft, marking a file viewed and the linked agent's actions (stop, logs, open in Terminal, refresh) show a spinner too, and the item can't be clicked again meanwhile. Failures still appear in the error banner.
- With **Soft-wrap long lines** off, long diff lines scroll sideways (trackpad, or Shift with a mouse wheel) instead of being cut at the edge. Every line moves together, both halves in side-by-side mode; line numbers and comments stay in place.
- **Open in Editor:** the Changes tab opens a changed file from the local clone in your editor (from the diff header, or by right-clicking it in the file tree), at the line you jumped to or else at its first change. Pick VS Code, Cursor, Windsurf, Zed, IntelliJ IDEA, PyCharm or your own link in Settings › Repositories; by default the file opens in your default text editor, never in the app that would run it.
- **Check Out:** link a repository to its clone on this Mac (Settings › Repositories, or the first time you use it) and check a pull request's branch out there with one click, through `gh pr checkout`. ReviewDesk checks that the folder has a remote on that repository on github.com, and refuses to check out over uncommitted changes, an unfinished merge, rebase or bisect, detached commits no branch contains, or untracked and ignored files the pull request would overwrite.
- After the author rebases, *Check if addressed* reads the whole diff instead of a comparison that mixed in the base branch's own changes.
- **Review commit by commit:** a picker in Changes shows all commits, those since your last review, one commit or a range (Shift-click), and Conversation lists the commits, each opening Changes on it, as a link to one of them does. New comments go only on lines that are also in the whole pull request's diff.
- **Show a definition:** ⌘-click a function, class, constant or variable in the diff to see its declaration, doc comment, file and line, and whether this pull request changes it, then jump to it. Works for Python, Swift, JavaScript, TypeScript and Go.
- **Ask the AI about part of the diff:** in Changes, click a line number to select a line and Shift-click to extend; ✨ Explain or 💬 Ask then opens the same chat as for a comment, about those lines.
- Pull requests inside a stack show their number under the title in the sidebar, like standalone ones.
- The Conversation tab uses the whole width of the window instead of stopping at 900 points, so long descriptions and comments wrap less.
- The **Add reaction** button opens the 8 reactions in one row, as on GitHub, with the ones you gave highlighted and each one named on hover. Arrow keys move between them, Return picks, Esc closes.
- **Involving Me** in Changes shows only the review threads you started, replied in (pending replies too) or are @mentioned in. When there are some, the file tree narrows to the files that have one, with their count; the other threads keep their marker in the gutter. The choice is remembered.
- **Your threads stand out:** a review thread you started has a teal border and bar, one started by someone else a violet one, tinted when you replied in it; folded resolved threads keep their color, dimmed. Your own comments get a light teal background and a **You** badge, so ownership doesn't depend on color alone.
- **Review status in the PR view:** the header shows your review (*Approved*, *Changes requested*, *Commented*, *Dismissed*, and *re-requested* when you're asked again), *on an older commit* when the author pushed since (click to see the new commits on GitHub), your unsent comments and the conversations waiting for your reply (click to jump to one), plus a Reviewers line with GitHub's review decision and everyone else's latest review (an approval or change request isn't hidden by a later reply). The Changes review bar keeps a compact version.
- A folded resolved thread tells you what it's about without opening it: who resolved it, who took part (up to 3, then +N, you as "you"), how many comments, and the first line of the first comment (hover for all of it).
- While ReviewDesk opens, the sidebar shows "Loading pull requests…" instead of an empty list or "No pull requests", and a spinner replaces the toolbar's Refresh button whenever the list is being fetched.
- Refreshing while ReviewDesk is still connecting to GitHub no longer leads to a wrong "Your review was requested" notification for each pull request awaiting your review: refreshes wait until your GitHub account is known.
- **Picking a key area in Changes › Focus is reliable:** each area shows its own lines and reason (they all repeated the first file's), the one you pick stays selected and is marked more strongly in the diff, arrow keys move through the areas, the jump lands on the first of the area's lines that is in the diff, coming back to a file no longer jumps to an old area, and lines that aren't in the diff say so.
- **Previous and next file in Changes:** the diff header shows "File 3 of 12" with up/down buttons, and ⌘[ / ⌘] move to the previous or next file in the order of the file list (the tree, narrowed by Involving Me when it's on, or the Focus list). A comment you were still writing is kept as a local draft when you move to another file or tab.
- **Previous and next comment in a file:** the diff header shows "Comment 1 of 3" with up/down buttons, and ⌥⌘[ / ⌥⌘] jump to the previous or next line with review threads (only those shown, with Involving Me on) or drafts, unfolding its comments if you had folded them. After a jump to a key area, the next comment is the first one below it.
- **Previous and next key area in a file:** the diff header shows "Key area 2 of 4" with up/down buttons, and ⌃⌘[ / ⌃⌘] jump between the AI's key areas of the file, top to bottom, selecting each in the Focus list and marking it in the diff. Whole-file areas are skipped.
- **Focus as a reading queue:** each key area's reason now sits in the diff, in a callout above its lines with its risk question and a **Mark as Read** button; read areas fold to one line. The bar above the diff counts "3 of 8 key areas read", and **Next Unread** (⌃⌘U) opens the next area you haven't read, in the Focus list's order. Read marks are kept per pull request and reset when new commits arrive.
- **Collapse the conversation:** each card in the Conversation tab (the description, comments and reviews) has a chevron that folds it to its header, and *Collapse All* / *Expand All* folds or unfolds them all at once.
- **Linked commits and PRs:** commit SHAs, `#123`, `GH-123`, `owner/repo#123`, `owner/repo@sha` and GitHub URLs in descriptions, comments and AI text are links, as on GitHub (not inside code). A PR ReviewDesk follows opens in the app; anything else opens on GitHub. The header shows the head commit's short SHA.
- **Inline threads in Conversation:** the Conversation tab shows every inline review thread under the review that started it, with its file, the diff lines above it, a *Show in Changes* link and the usual reply, resolve and Explain actions. Resolved and outdated threads start folded, and *Collapse All* folds threads too. A filter on top shows *All*, *Started by Me* (threads, comments and reviews you started) or *Unresolved*, and is remembered.
- **What's New before you update:** *What's New* on the update banner, in *Check for Updates…* and in Settings › Updates lists the changes of every version since yours, newest first with their release dates, with the install button and *Later*.
- **What's New after an update:** the first launch of a new version lists what changed since the version you had, from the notes bundled in the app (so it works offline). A fresh install doesn't show it; *Help › What's New* reopens this version's notes.
- **Involving Me in Conversation:** the Conversation tab's filter has an *Involving Me* option, like the one in Changes: only the threads you started, replied in or were @mentioned in, under their reviews, plus your own comments and reviews and those that mention you.
- **Faster first open:** the pull request list is kept on disk, so the sidebar shows it as soon as ReviewDesk opens (the footer says how old it is), and the first refresh only fetches the pull requests that changed since.
- **To Review and My PRs:** the sidebar's Inbox is split in two. *To Review* lists other people's pull requests; *My PRs* lists yours, and each shows the reviews others left on it (how many approved, asked for changes or commented; hover for who).
- **Outdated AI analysis is obvious:** when the author pushes after an AI review, AI Review, Risk and Changes show one banner ("The author pushed 3 commits since this analysis") with *Re-run* (same engine, model and effort) and *Show Changes Since* (GitHub's comparison). The sidebar row gets orange sparkles, the header an *AI analysis outdated* badge, and key areas in the diff are dimmed.
- **Extra AI context per project:** right-click a project › *AI Context…* to attach docs, local folders or another GitHub repository. Codex and Ollama reviews list every file in *Prepare Context*, where you can deselect it. Claude Code's `/code-review` can read the folders' non-hidden files with its read-only tools. *Ask* lists what fits the token budget in its chat before your first question is sent. One-click *Explain* and stack reviews leave it out.
- **Suggest a fix:** *Suggest Fix* on an AI finding, or the wand on an inline review comment, asks the AI for replacement code. It shows the lines it would replace next to the fix, which you can edit. *Add to Pending Review* posts it as a GitHub suggested change the author applies in one click, or *Discard* drops it. Nothing is written to your code or pushed.

## 0.8.1

- **Notifications in the app:** the bell in the toolbar lists the notifications received since ReviewDesk opened (up to 50, newest first), with a badge for new ones. Click one to open its pull request; muted pull requests are listed too, marked as muted.
- **Suggested code changes:** AI findings can carry a small, certain fix. The card shows the code with a checkbox, and accepting sends it with the comment as a GitHub suggested change (single or multi-line) that the author applies with one click, submitted with your review. When its lines aren't all in the diff it's sent as plain code instead.
- A spinner in the sidebar marks every pull request an AI review, follow-up check or stack run is working on; hover it to see what the agent is doing.

## 0.8.0

- The pull request header shows how many lines the whole pull request adds and removes; hover for the number of files.
- Scrolling large diffs is smooth again: the diff is parsed and highlighted once instead of on every pointer move.
- **AI findings go straight into your pending review:** a finding about code becomes an inline comment on your pending GitHub review (on its line, or the nearest line GitHub accepts, naming the one it meant) instead of landing in the review summary. Only general remarks still go to the summary.
- A Claude Code review that couldn't read the pull request's diff now fails with an error saying so, instead of looking like a clean pull request with no findings.
- **AI review works when ReviewDesk is opened from Finder or the Dock:** `/code-review` couldn't find `gh` (apps opened that way get a minimal `PATH`), so it never saw the diff. The tools ReviewDesk starts now get the folders of `gh`, `claude` and the usual install locations on their `PATH`.
- Every icon in the sidebar explains itself in plain words on hover (open, draft, changed since your review, merged, closed, comments not sent yet, your review, replies waiting for you, review requested, notifications off), and hovering a row explains all of its icons at once.

## 0.7.2

- Switching pull request or tab while something loads no longer shows "The operation couldn't be completed (Swift.CancellationError error 1)": cancelled work isn't reported as an error anymore.
## 0.7.1

- Pull requests you approved are left out of stack runs: the Follow-up stack list hides them ("N approved by you, hidden"), and *Review Stack* and *Check Stack* don't start agents on them.
- In-app updates no longer leave a temporary copy registered with macOS, which could blank the icon in notifications.
## 0.7.0

- **Review Stack runs one agent per pull request, in parallel:** up to 3 at once by default (Settings › AI; Ollama one at a time). The progress box lists every pull request with its agent's state (waiting, running, done with its findings, failed, stopped) and live log, on the pull request you started from and on each member. Click a row to open that pull request, stop one agent alone, or *Cancel All*.
- **Check a whole stack:** the Follow-up tab lists every pull request of the stack with its latest check, and *Check Stack* checks all those with new commits or replies since your review, bottom first.
- **Install updates from the app:** *Install and Relaunch* downloads the new version, checks it against GitHub's checksum, replaces the app and relaunches it. Updates installed this way don't need the first install's right-click → Open.
## 0.6.0

- **Follow-up check:** after the author pushes or replies to your comments, *Check if addressed* asks the AI whether the changes and replies since your review handle each of your requests (addressed, partly, not addressed, pushed back or unclear), with the evidence and a button to resolve addressed threads. Its prompt is editable in Settings.
## 0.5.0

- **Onboarding tour:** on first launch, and from *Help › Show Tour*, a guided tour explains each area on a demo stack of fictional pull requests, with comments, diffs and a sample AI analysis. The demo is read-only and never saved.
- **Screenshots** of the demo in the README.
- AI rationales and key-area reasons show `code` and **bold** formatting instead of raw Markdown.
- Notifications show the app icon again after installing over an older copy.
## 0.4.0

- **Chat about a comment:** ✨ *Explain* now opens a chat where you can ask follow-up questions, and 💬 *Ask* opens it straight away for your own question. Both keep the same context: the PR description, the conversation and the diff.
- AI engines are labelled by maturity where you pick them: Claude Code is beta, Codex and Ollama are alpha.
- The app says it's a beta preview, in the sidebar footer and in Settings › General.
- Each GitHub release now describes what changed, from this changelog.

## 0.3.0

- **Changed since your review:** an open PR you reviewed that got new commits afterwards has its own state, with an orange badge, a "new commits since your review" marker and a *Changed Since Review* filter.
- **Last fetch:** the bottom of the sidebar shows when the PR list was last fetched, a spinner while fetching, the error if it failed, and a refresh button.
- **Update notices:** ReviewDesk checks GitHub Releases at launch and every 6 hours, and offers to download a newer version (banner, notification, *Check for Updates…*).
- **CI:** every push and pull request builds the app and runs the tests on GitHub.

## 0.2.0

- **Claude Code's `/code-review`** runs the AI review, with a model and effort picker, read-only access to the PR, and live progress while it works.
- **Risk tab:** walks the review as five questions (data, access, scale, failure, explain), with the AI's answer and level for each, the author's Risk notes and your own checkboxes.
- **Focus filter** in Changes: the key files and sections to read before submitting, plus every file with comments you haven't submitted.
- **Repository rules:** reviews check the change against `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md` and similar files.
- **Comments:** edit, delete, react, resolve or hide as resolved, *Explain* with AI, and styled inline code.
- **Viewed checkboxes** for changed files, synced with GitHub.
- **Settings:** refresh intervals, diff layout, AI engine and model, and every AI prompt.
- **Far fewer GitHub API calls**, so the hourly rate limit isn't hit anymore; refreshes every 180 s in front and 600 s in the background.
- Docstrings and other multi-line strings are colored as strings.

## 0.1.0

- First preview: a native macOS app for reviewing GitHub pull requests. It has an inbox with local projects and folders, native GitHub stacks, a side-by-side diff with inline drafts saved to your pending GitHub review, update notifications and a menu bar item, and AI-assisted review with Claude Code, Codex or Ollama.
