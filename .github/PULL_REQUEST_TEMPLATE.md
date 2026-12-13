<!-- Internal PRs for maintainers and their delegates only. This repository currently does not accept external PRs; please use issues for suggestions and questions. -->

## Why the change

<!-- Briefly describe the problem being solved and the new behavior; include relevant issue numbers if applicable. Creating new issues is not mandatory for pure documentation or standalone fixes. -->

## Special things to note

<!-- 1-3 reminders for reviewers: compatibility, migration, residual risks, deliberately uncovered areas; write "None" if none exist. -->

## Change outline

<!--
Explain key changes with minimal file trees, call chains, or data flows, each diagram accompanied by one sentence; simple changes can use short paragraphs instead of forcing diagrams to fill templates.
When involving client-side, bridging, or plugin protocols, explain compatibility strategies for the other end; for UI changes, include screenshots or screen recordings using synthetic data and check for privacy.
-->

## Verification

<!--
Verification commands should follow "Common Checks" in CONTRIBUTING.md, selecting the minimal sufficient set based on changes: focus on regression first, then expand scope based on evidence, don't mechanically run full test suites.
Only list actually executed commands and results. Skipped, aborted, or failed tests cannot be marked as passed; clearly state uncovered areas and reasons.
Separately record results from physical devices and desktop: when involving Android/PRoot/direct boot/mobile control/update installation, specify actual device ABI, boot method, and verification scope.
-->

| Check | Actual Result | Environment & Uncovered Areas |
|---|---|---|
| <!-- Command or manual verification --> | <!-- Passed / Failed / Skipped / Aborted / Not run --> | <!-- Fill as needed --> |

<!--
Before submission, self-check based on changes - skip inapplicable items:
- Only stage explicit paths; exclude credentials, real sessions, personal configs, or test build caches.
- Don't manually modify generated files; l10n, user guides, and plugin skills should be generated from their inputs.
- Keep UI text synchronized between English and Chinese; synchronize bilingual changes in README, CONTRIBUTING, SECURITY, and docs/guide.
- Keep runtime patches synchronized with pins.json, verifying strict application and corresponding regressions.
- When porting third-party content, specify source version/commit, license, and modifications while preserving required notices.
-->
