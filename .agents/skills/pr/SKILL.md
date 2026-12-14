---
name: pr
description: Open or update an internal pull request in ccch1mneyyy/dsh-Go, including writing or rewriting its description. Use for every PR the maintainer creates or edits here, and for /pr. External pull requests are not accepted (see AGENTS.md).
---

Ship the current change as an internal pull request a reviewer can understand from the description alone: why it exists, the shape of the implementation, and what was actually verified. External PRs are never accepted; this skill is only for the maintainer's own branches.

1. One PR, one topic. Make sure the change has a clear goal; do not automatically package an implementation as a PR just because an issue exists. Link the issue (if any).
2. Commit and push the branch; the branch's upstream is itself, and never push `main`. Use `type(scope): summary` for commit messages (conventional commits, Chinese or English consistent with the surrounding context). Stage only explicit paths.
3. Read the full diff and related code, and make sure you can explain ownership and behavior; collect the verification that was actually run.
4. Write the body using the in-repo [PR template](../../../.github/PULL_REQUEST_TEMPLATE.md):
   - **Why the change**: one sentence.
   - **Special things to note**: 1–3 reviewer reminders; also note checks that were not run here.
   - **Change outline**: minimal diagrams (file tree/call chain/key shape), one sentence per diagram; no file-by-file changelog.
   - **Verification**: commands actually executed and their results; clearly distinguish real-device and desktop results.
   Write the body in Chinese, as one person speaking to another.
5. Publish with `gh pr create --body-file` / `gh pr edit --body-file`, then run `gh pr view` to confirm the rendered result; report the PR URL, linked issue, and CI status.
