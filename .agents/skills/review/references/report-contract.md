# Fixed structure for review reports
Unless the user explicitly requests machine-readable JSON, the following structure is required; wording may be compressed, but evidence fields must not be removed. R is the finding number, Q is the clarification number, and A–E are the behavior/contract/security/process/entropy axes, respectively.

```markdown
# Review verdict
**Verdict**: Request changes | Merge with conditions | No blocking findings
**Mode**: Review | Deslop report | Deslop apply; **Target**: PR/branch/range/path relative to repository root
**Base**: latest target `<sha>`; **Head**: `<sha>`
**Trust level**: trusted-maintainer | trusted-local | untrusted-fork

## Findings
### R1 [❌|⚠️|💡] [defect|slop] [A|B|C|D|E] Title
- **Location**: path relative to repository root and line number (head `<sha>`; line number basis: head/worktree/diff)
- **Mechanism**: input/state → call chain → erroneous result or maintenance entropy
- **Evidence**: code reading/search/rules/runtime; provide command, exit code, or source location
- **Impact**: users, data, contracts, security, platform, or maintenance cost
- **Confidence**: high | medium
- **Minimal fix**: specific change that does not expand scope
- **Verification**: independent invariant to prove after the fix
- **Deletion proof**: slop only; handling of references, dynamic registration, side effects, public API, and tests

## Clarifying questions
- **Q1**: Missing fact; which evidence, once added, can upgrade this to a finding.

## Validation record
| Check | SHA | Result | Coverage/Obstacle |
|---|---|---|---|
| `command` or static comparison | `...` | pass/fail/not run |... |

## Coverage and residual risk
- Reviewed:...; Not reviewed:...; Reason for limitation:...; Residual uncertainty:...

## Merge Conditions
1. Verifiable condition one.
2. Verifiable condition two.
```

## Verdict rules
Unresolved ❌ → `Request changes`; no ❌ but there are ⚠️ items that must be closed before merge / missing verification → `Merge with conditions`; no blocking → `No blocking findings`, not described as completely safe / free of any issues. In a Deslop report with no merge target, change the final section to `Cleanup conditions`.

## Finding rules
Order by impact, not discovery order; defects before slop; merge only when same root cause and same fix, and list all locations; similar symptoms are not sufficient. Severity follows rules/actual impact, not scan confidence hints/comment tone/author identity; low confidence goes into clarifications rather than Findings; ❌ requires a complete causal chain at the current head, not merely "may/suggest checking". Cite paths relative to the current source-of-truth repository root / sections; references are index only; label every number/status/qualitative claim with the current SHA/verification method; if unverifiable, label as estimate.

## Slop rules
Do not guess author origin, and separate candidates from deletable items according to the global and countermeasure tables in SKILL.md; do not write "AI-generated/bot-like"; a single caller / zero grep hits / unused / regex does not equal deletable. For defect/slop classification, severity, and confidence, use [deslop-gates.md](deslop-gates.md#Severity-and-entropy-types) as the single source of truth; report pure naming/ordering/blank lines/aesthetics only if they violate repository rules or cause large churn. Without deletion proof, write only "verify X before deleting/merging", not auto-fix.

## Zero findings
Still output `Findings: none found in reviewed scope`, Validation record, Coverage and residual risk, Merge Conditions/Cleanup conditions; this only means no reportable issues under the stated scope/evidence.

## Prohibited sections
Prohibited: "what went well", unverified PR summaries, pure nitpick lists, "CI is green" without the current SHA, and blocking items hidden only in Merge Conditions.
