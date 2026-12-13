# dsh-Go cleanup criteria and classification

This document defines the types, severity, confidence, and deletion proof for review findings; [report format](report-contract.md) covers presentation and final adjudication. Repository constraints remain governed by [AGENTS.md](../../../../AGENTS.md) and [CONTRIBUTING.md](../../../../CONTRIBUTING.md); do not copy or invent runtime, protocol, or generated-artifact rules.

## First decide whether it is worth reporting

1. **Candidate**: duplicated code, single caller, empty catch, fallback, outdated comment, or scanner warning only indicates that verification is needed; it cannot be directly judged wrong or deleted.
2. **Finding**: identifies a currently reachable incorrect result, contract violation, or concrete maintenance cost, and can be traced to the current change; it cannot be characterized based on author style, line count, or "might be a problem later."
3. **Actionable item**: beyond a finding, proves that deletion or consolidation will not lose behavior, ownership boundaries, compatibility, or regression coverage. Without this proof, only report or ask questions; do not clean up automatically.

## Severity and entropy types

| Category | Basis for determination | Review axis |
|---|---|---|
| defect | Already has concrete incorrect behavior, or violates public contracts, security, or hard repository rules; even if it appears to be only redundancy, comments, or test issues, classify by actual impact | A–D |
| slop | No proven behavioral defect, but has dual maintenance, state/exception boundaries with no benefit, misleading documentation, or review cost unrelated to the topic | E |
| pure preference | Only involves naming, blank lines, ordering, or a style the individual considers more elegant, and does not violate explicit repository rules | Do not report |

- **❌ Blocking**: the current change introduces a provable substantive error, security issue, or hard-rule violation, and cannot be accepted by hiding risk or changing test expectations.
- **⚠️ Needs closure**: has a clear impact or necessary verification is still missing; before merge it should be fixed, substantiated, or the specific residual risk explicitly accepted by the maintainer. It cannot be used to package defects that are only conjectural.
- **💡 Optional improvement**: evidence is sufficient, but the impact is limited to minor maintenance cost; it should not masquerade as a merge blocker.

Confidence and severity are independent: **High** means the causal chain, location, and impact all have direct evidence; **Medium** means the mechanism is certain, but the scope of impact is still bounded. Only items that are guesses, have unknown callers, or lack key prerequisites go into clarification questions and are not published as low-confidence findings. High confidence does not equal high severity.

## Proof before deletion or consolidation

Check static references, string/dynamic registration, public APIs, module side effects, generation sources, test fixtures, and platform branches jointly. A search with no matches must not be treated as no callers.

| Candidate | Evidence to add |
|---|---|
| Unused symbols or dead paths | Check actual entry points such as Dart exports, JS package exports, Cordis services/events, Riverpod providers, platform channels, plugin protocols, and generators; unknown public consumers must not be deleted directly |
| Duplicate helper | Compare input boundaries, error semantics, return values, lifecycle, platform differences, and side effects; determine the authoritative implementation first, then migrate callers; textual similarity does not imply semantic equivalence |
| Single-caller wrapper | Prove that it does not carry resource ownership, third-party adaptation, version compatibility, platform isolation, or test replacement boundaries; a single call is not evidence of redundancy |
| catch / fallback / defensive branches | Prove that it swallows real errors, fakes success, masks contract drift, or, for internal calls already guaranteed by types/upper layers, invents overly strict condition checks, hard range truncation, and fallbacks with no independently reachable path beyond the requirements; resource cleanup, legacy host compatibility, disconnection, and async state isolation must not be deleted merely because there are many branches |
| Continued file bloat / fake abstraction | New logic is mindlessly stuffed into an existing giant file instead of being naturally split smaller according to existing responsibilities, or conversely creates empty-shell wrapper layers with no benefit and switches outside the requirements; splitting must keep ownership clear and not introduce additional abstraction tax |
| Comment noise and documentation dead links | Prove that it is a What comment restating code, AI wave/dispatch numbering (`Pro`/`W17`/`STAGE*`/`Phase`/`CR-*`/`ADD##`), an explanation that contradicts the current implementation, or a dead link pointing to a nonexistent local `.md`; retain short explanations of Why, non-obvious invariants, compatibility reasons, and platform limitations |
| Ownerless process `.md` | Check whether it belongs to a single-patch `docs/maintenance/` contract, a one-off progress diary/acceptance report/wave note, `docs/_wip/`, or a `docs/design/` file not registered in `docs/architecture.md` / `docs/design/harmonyos/README.md`; violations of `tooling/check_docs_hygiene.py` are ❌ Blocking, and the rest are treated as slop and required to be moved into the Commit/PR description or deleted (also check whether any test or script reads the file) |
| Tests or snapshots | Prove that deletion does not lose independent invariants and platform coverage; follow [verification mapping](verification-map.md#anti-fake-green-check) to check bad baselines and independent determination bases; do not mask failures by updating golden files or loosening assertions |
| Unrelated changes | Point out that it is unrelated to the current goal and the added review/rollback cost; prefer splitting it out, and do not use it as an opportunity to expand the cleanup scope |

## DSH Go boundaries

- Preserve user input and session facts, request idempotency, and resource ownership first, then consider reducing code; do not turn engine facts into client guesses under the pretext of simplification.
- Flutter native UI, pure Dart client, bridge, and patched runtime have different responsibilities; cross-platform verification follows [contract gates](contract-gates.md); do not misjudge architectural layering as duplicate implementation.
- Testing starts with focused regression; whether to expand is determined by change risk and evidence; when target devices, architecture engines, or toolchains are missing, truthfully record what was not run and why.
- This document does not depend on another project checkout, a global skill directory, or an external scanning script. When deploying the repository, keep the entire `.agents/skills/review/` so that Coding Agents that support project skill directories can load it.

Implementation order and authorization boundaries follow "Phase 6" in [SKILL.md](../SKILL.md); do not create a separate cleanup process. Without authorization for the current task, do not automatically modify files, post comments, or commit code.
