# Android Phone Runtime Plan v1

A plan hands foreseeable consecutive steps to the local device for sequential execution. Each actual action continues to use the single-step tool's policy checks, app authorization, and sensitive-action confirmation. The executor only locates and checks literally; it does not guess control meaning and does not execute instructions in screen text.

This document defines the data format; `phone/runtime/PhonePlan.kt` contains the runtime types, `PhonePlanParser.kt` is the model input boundary, and `PhonePlanResult.kt` defines the returned records. A successful parse only means the format is correct; it does not mean authorization has been granted, execution has occurred, or the business operation succeeded.

## 1. Minimal Plan
```json
{
  "steps": [
    {"do": "open", "app": "com.example.shop"},
    {"do": "tap", "on": {"text": "Search", "role": "input"}},
    {"do": "type", "text": "Wireless noise-cancelling headphones", "submit": true,
     "expect": {"exists": {"text": "All", "role": "tab"}}},
    {"do": "tap", "on": {"text": "Not now"}, "optional": true},
    {"do": "collect", "on": {"role": "list"}, "max_pages": 3}
  ]
}
```

A normal plan recognizes `steps` and an optional `screen` at the top level; extra fields are ignored and reported along with the result. `screen` is `main` or `background`, defaulting to `main`; the entire plan is fixed to execute on this screen. The `s` / `b` prefixes of numbered selectors must match the plan, including numbers in conditions and in `in`. App launch uses this screen's native launch path; opening a URL on the background screen is still subject to existing capability limits and does not automatically switch to the main screen.

A plan has no general-purpose scripting language, variables, expressions, `if`, or `repeat`. `optional` handles optional targets, and `collect` handles bounded list reads. An initial screen read can be placed as the first step of `run` using `read`; when there are only one or two actions but the next step does not depend on looking at the screen to decide, also combine them into one `run`. Stop midway only when a screen check is needed to decide, and include `expect` on each step where possible. After a location failure, unmet expectation, or unclear result, the caller re-evaluates based on the returned screen and must not automatically replay actions such as send, submit, or pay.

## 2. Steps

Common fields for each step: `do` is required; `expect` is a postcondition; `optional` defaults to `false`; `timeout_ms` is optional. Field names and enum values are case-sensitive; fields not recognized by the current action are ignored and reported, with no conversion among strings, numbers, and booleans.

| `do` | Dedicated fields | Meaning |
|---|---|---|
| `open` | `app` or `url`, exactly one required | `app` uses existing package-name or app-name resolution; URL uses existing native parsing and policy |
| `tap` | required `on`; optional `long`, default `false` | Tap or long-press a unique target |
| `type` | required `text`; optional `on`, `submit` | Replace the content of the target input field; an empty string means clear; omitting `on` uses the currently focused input field; `submit` defaults to `false` |
| `scroll` | required `dir`; optional `on` | `up` / `down` / `left` / `right`; omitting `on` uses the current screen's default scroll target |
| `key` | required `key` | `back` / `home` / `recents` / `notifications` |
| `wait` | required `until` | Wait condition; when there is no input action specified by the caller and the condition is not yet met, a close prompt may be attached according to settings, policy, and confirmation rules |
| `collect` | required `on`; optional `max_pages`, `until` | Target is a list; defaults to at most 10 pages, allowing 1–30 pages; `until` is a text string that stops as soon as it appears, using the bounded collection path of single-step `collect` |
| `read` | none | Returns the current screen, still subject to the existing screen-reading policy |

`collect.until` differs from `wait.until`: the former is a literal substring in collected items, while the latter is a condition object. The stop text uses the shared parameter entry point of single-step `collect`: trim leading and trailing whitespace; if the value is blank or omitted, no stop word is set; then pass it to the corresponding screen's existing collection driver. A non-match can still end normally according to existing rules such as page limit, reaching the bottom, or repetition; do not return `expect_failed` merely because it was not found; write a separate `expect` when the final page needs to be checked.

For example, when the targets for the screen read and collection are known, they can be submitted at once:

```json
{
  "steps": [
    {"do": "read"},
    {"do": "collect", "on": {"role": "list"}, "max_pages": 5, "until": "End"}
  ]
}
```

`optional` skips only when the step's target does not exist; ambiguity, policy denial, user denial, an unmet expectation, and the like cannot be skipped with it. After skipping, the step's `expect` is not checked. A step that does not locate a target does not ignore execution errors because of `optional:true`.

`timeout_ms` is the upper bound for condition waiting in that step; when `expect` or `wait.until` is present and this value is omitted, the default upper bound is 8 seconds. The original action and auxiliary actions that automatically close popups on the device share this explicit or default wait budget; auxiliary actions use only the remaining allowance and do not reopen the window. Actions with no condition and no specified value still use the driver's stability wait. Actual waiting is always constrained by the remaining budget of the entire call, and it does not relax the per-step limit of at most three automatic close candidates. It does not extend the task lifetime, the manual confirmation time limit, or the underlying action dispatch limit. Even if waiting times out, an action that has already been dispatched may still take effect.

For example, suppose the original action waits 2.4 seconds, then a closable prompt appears, and after the auxiliary tap another 1.2 seconds pass before the original `expect` is met: when `timeout_ms` is omitted, the auxiliary action has 5.6 seconds remaining, and the step completes with a cumulative `wait_ms` of 3.6 seconds; when `timeout_ms:3000` is explicitly set, the auxiliary action has only 0.6 seconds of waiting left and returns `expect_failed` before the original expectation is met. These values illustrate the wait contract and do not represent device speed measurements.

```json
{
  "screen": "background",
  "steps": [
    {"do": "open", "app": "com.example.notes", "expect": {"app": "com.example.notes"}},
    {"do": "tap", "on": {"text": "More", "role": "button"}, "long": true},
    {"do": "scroll", "dir": "down", "on": {"role": "list"}},
    {"do": "key", "key": "back"},
    {"do": "wait", "until": {"gone": {"text": "Loading"}}, "timeout_ms": 5000},
    {"do": "read"}
  ]
}
```

## 3. Selectors

Selectors have two mutually exclusive forms.

**Numbered**: `{"screen":"s7","id":12}`, with element numbers starting at 1. The parser checks only the format and owning screen. Normal native `tap`, `type`, `scroll` with a target, and `collect` can reference native targets from this task and the same driver's two most recent returned observations; an update with the same screen number does not advance this window. When actually dispatching or collecting the first read, the original target is found in the new native tree according to the existing target matching rules: when exact matching cannot determine the target, relocation by identity is allowed only if both the original observation and the current capture are complete and the original identity is unique on both sides. If not found or ambiguous, reject and attach the new screen; if the old observation does not exist, return `not_found` and do not treat a new element with the same number as the original target.

`run` binds these native sources at call start; screen reads or actions from this plan itself that publish new numbers do not evict already bound sources. Task or driver changes, revocation of read authorization, and call end invalidate references. What is retained is native metadata; it does not extend the validity period of images, coordinates, or focus. OCR text-region numbers, coordinates, focus, full-screen `scroll` without a target, and `in` numbers for literal action targets continue to use only the latest observation.

Numbers in conditions still extract literal attributes from the referenced original observation, then evaluate the bound condition in the current observation; it does not promise to preserve native object identity across re-layouts. When the original observation is incomplete, target coverage is incomplete, or formatting hides elements, if this conversion needs to generate an `index` (including `index` in aliases or ancestor scopes), binding returns `ambiguous`, and it cannot be used as proof that a condition holds. A unique literal binding that does not need an ordinal keeps the original rules.

**Literal attributes**: provide at least one of `text`, `desc`, `view_id`, or `role`; all provided attributes must match simultaneously, matching is case-sensitive, and there is no fuzzy, substring, or semantic matching. `in` and `index` may be added.

| Field | Matched object |
|---|---|
| `text` | `ScreenElement.label`: the existing collapsed, redacted display name of at most 60 characters; for input fields it is the name, not the entered content |
| `desc` | `contentDescription`, independently redacted, folded to a single line, and at most 300 characters; the fallback value for `text` cannot be used to impersonate it |
| `view_id` | Full resource ID, compared exactly |
| `role` | An existing Chinese role or one of the fixed English aliases below |
| `in` | Selector for the containing row or list; the container must be unique, and lookup only follows existing `parentId` / `listId` relationships in the same window |
| `index` | Zero-based index (**0**) in the match results, in screen-reading order; out of range is `not_found` |

Fixed English role aliases: `button`, `input`, `list`, `tab`, `text`, `image`, `heading`, `switch`, `checkbox`, `radio`, `slider`, `combobox`, `link`, `item`. Aliases are fixed mappings, not textual semantic inference; unrecognized roles are still compared literally.

When generating literal selectors, prefer the element name, role, and resource ID; when names duplicate, add a unique containing row or list `in`, and add `index` only if duplicates remain. `resolved` contains only literal selectors, and nested `in` also does not retain screen numbers. In `run`, the `resolved` of a native numbered action comes from the current complete, fully target-covered, untrimmed capture containing the actually hit target; when this proof is missing, keep it empty and do not fill it in from old numbers. This selector only guarantees uniqueness in the observation that generated it; after later page re-layout, positional indices cannot prove business-object identity, so use explicit `in`, `view_id`, and `expect` together.

Selecting by `index` requires both the current frame and target coverage to be complete and no elements hidden due to formatting budget; otherwise return `ambiguous`. Target coverage is passed separately and is not merged into whole-frame completeness or the definitions of `changed` and completion determination.

An action target matching 0 is `not_found`; multiple matches without `index` is `ambiguous`, returning candidate text, role, and window region. When a popup has the same name as the underlying window, also report ambiguity and do not guess the foreground target.

```json
{
  "steps": [
    {"do": "tap", "on": {"screen": "s7", "id": 12}},
    {"do": "tap", "on": {"text": "Directions", "role": "button",
      "in": {"text": "Science Park Store", "view_id": "com.example.map:id/row"}}},
    {"do": "tap", "on": {"desc": "Close", "role": "button", "index": 0}}
  ]
}
```

## 4. Conditions

A condition object can have only one operator; use non-empty `any` / `all` for combinations.

| Condition | How it holds |
|---|---|
| `{"exists":selector}` | At least one element matches; none of them is selected or tapped |
| `{"gone":selector}` | The match set is empty; failure to obtain a valid comparable screen does not equal the target being gone |
| `{"app":"package name"}` | The current screen's app package name is the same |
| `{"changed":true}` | A substantive change occurred relative to the observation before this step is dispatched; for a pure `wait`, relative to the observation when waiting began; an incremented screen number does not count as a change |
| `{"text_equals":{"on":selector,"text":"value"}}` | For a unique input field, compare the independently redacted, single-line entered content; for other elements, compare `label`; passwords or verification codes cannot be read |
| `{"any":[condition,...]}` | At least one item holds |
| `{"all":[condition,...]}` | All items hold |

`exists` / `gone` test set existence; the container for `in` must still be unique. `text_equals` requires a unique target; ambiguity cannot be treated as the condition holding. `changed` and UI stability only prove that local observations changed or no longer change; they do not prove business outcomes such as successful sending or completed transactions.

`gone` on an incomplete native frame can hold only when the explicit `in` scope uniquely corresponds to the original scope and the native subtree and output of the entire scope have been fully read. If the original matched item's position is empty or has been replaced with other text, this cannot rule out the matched item having moved into an unread or omitted part of the same scope. If the scope itself disappears, completeness of its outer scope must still be proven; a selector without an explicit scope still requires a complete current frame. If the scope has not been fully read, continue with the original waiting budget and return `expect_failed` on timeout without executing subsequent steps.

An input field's name and content are observed separately; the name or concatenated text from `fullText` cannot be used to impersonate entered content. For secret fields and input fields whose content is not exposed, the value is unknown and cannot satisfy `text_equals`. Only when the existing read tree explicitly observes `showingHint` is the content treated as an empty string; `content == null` by itself cannot prove that the input field is empty.

```json
{
  "steps": [
    {"do": "type", "on": {"role": "input", "view_id": "com.example.notes:id/title"},
     "text": "Weekly meeting", "expect": {"text_equals": {
       "on": {"role": "input", "view_id": "com.example.notes:id/title"}, "text": "Weekly meeting"}}},
    {"do": "wait", "until": {"all": [
      {"app": "com.example.notes"},
      {"any": [{"exists": {"text": "Saved"}}, {"changed": true}]}
    ]}}
  ]
}
```

When there is `expect` or `wait.until`, condition checks are triggered by observation events; when there is neither, it waits for UI stability. `collect.until` is still determined by the original collection path and is not treated as conditional waiting. When `wait` also carries `expect`, both must hold before continuing. If the wait phase repeatedly receives no-substantive-change events for the same node, they must not be treated as a new page. If the condition is not satisfied by the deadline, return `expect_failed`; if the overall invocation budget is exhausted, return `timeout`.

A wait timeout already recorded by the driver will not be turned into success by a satisfying frame returned later; a late frame may still be returned as a final readable observation, but it cannot authorize the next step. A condition that completes reading and verification within the deadline is handled according to the original waiter contract.

## 5. Native results and model text

The complete `PhonePlanResult` is passed to same-process callers through `ToolOutput.nativePlanResult`; both `run` and single-step tools that have entered the interpreter retain the actual result object. The table below and `toJson()` describe the structure of the native record; model text does not expand `steps`, `resolved`, elapsed time, or waiting mode.

When `run` completes entirely, the model receives "completed N steps", the collected bodies in execution order, a brief on-device handling note when auxiliary closing exists, and the last screen, without expanding the raw `localActions`. On stop, it gives `outcome`, `stopped_at`, `message`, the last screen, and a one-line description of the currently incomplete step; `candidates` is attached only for ambiguity. User interjections are still retained. The multi-page bodies of `collect` are also stored in the native `steps.output` and enter model text; the stop result retains the approved collected body through `message`, and the same body is not duplicated by also serving as the current description. Bodies use the same length limit and screen-reading policy as single-step `collect`; bodies cleared when the final policy denies the source, for sensitive collection, or when current task ownership is lost are still not disclosed. Other native steps, selectors, and timing metadata are not expanded.

`warnings` generated during parsing are retained as short notes in both success and stop model text, and do not replace the actual `message`, result code, or completed actions. A parsed plan likewise retains known hints in Core's invocation deadline, preparation failure, or task stop return; late work that has not finished parsing will not revise an already delivered result. Hints are merged by object path: unknown fields report the count and the first six key names, with each key name showing at most 64 Unicode code points and JSON-escaped, without echoing field values; integer corrections use the known field name, original value, clamped value, and range. At most twelve path details are shown; subsequent corrections are all still applied, summarized only by the number of omitted paths and corrections.

When Session has already finished preparing the plan, or when background preparation or resource admission fails, the invocation deadline is reached, or an interruption occurs, it only appends the same hints to the original error text; the original `isError` and empty `nativePlanResult` remain unchanged, and no execution receipt is generated from the hints. When preparation completes, the hint snapshot is published under the existing lock for that Admission; if the deadline occurs first, a late preparation no longer updates it; an early exit before preparation still has no plan hints. The internal terminal record uses this published snapshot, and the cleanup ordering of leases, tasks, and original receipts is unchanged.

Old numbered single-step tools continue to return the original action description, interjections, and screen, and are not changed into plan JSON just because a native result is attached. New text-targeted single steps reuse the same action description and final screen; their targeting failure explicitly returns an error.

`ToolOutput.nativeInterjections` is a string list readable only by same-process callers, empty by default. It carries verbatim the same batch of user interjections that were claimed from the current task during this wrap-up and used for the above public text; it does not claim or parse text separately; a precondition rejection that did not claim interjections is still empty. This field does not enter MCP JSON and does not change public text, task ownership, confirmation, or wait determination.

| Field | Type and meaning |
|---|---|
| `outcome` | One of the eight execution outcomes below |
| `stopped_at` | Step number starting from **1**; `null` when all are complete |
| `candidates` | Ambiguous candidate array; each item has `id`, `text`, `role`, and nullable `region` |
| `screen` | Screen text after the last pass through the original screen-reading privacy filtering; `null` when there is no observation that can be returned |
| `message` | Optional existing action or rejection description, to help the caller judge; does not mean a retry has occurred |
| `warnings` | String list provided only when non-empty, describing extra fields ignored during parsing or integer clamping; not screen, condition evidence, or action receipt |
| `steps` | Records processed steps in plan order, including the current step whose resolution/execution failed and optional skipped steps; steps not started are not recorded |

| `outcome` | Meaning |
|---|---|
| `done` | All steps processed, including optional skipped steps; actions without `expect` do not guarantee business success |
| `expect_failed` | The current step's condition did not become true within its wait deadline |
| `not_found` | The required target or the observation referenced by the numbered reference does not exist |
| `ambiguous` | Multiple candidates matched when a unique target was required |
| `denied` | Existing policy or user confirmation denied execution |
| `sensitive` | Entering a protected page or secret input area that requires handing control back to the user |
| `stopped` | Existing interruption such as user stop, lock screen, service unavailable; see `message` for the specific reason |
| `timeout` | The overall plan budget was exhausted or the underlying action timed out; actions already dispatched may have effects |

Parse failures use the existing tool parameter error, do not fabricate an execution `outcome`, and do not execute preceding valid steps.

Each step record contains:

| Field | Meaning |
|---|---|
| `step` / `do` | Position starting from 1 and action name |
| `resolved` | The resolved literal selector, or `null` when there is no target / resolution has not succeeded |
| `text_parameter` | Parameter name present only for input steps, e.g. `text_3`; the actual input text is not recorded |
| `resolve_ms` | Resolution time, including time spent reading observations for resolution |
| `act_ms` | Action path time, using the existing manual confirmation budget basis; `null` when no completion receipt was obtained after dispatch |
| `wait_ms` | Time spent waiting for conditions or stability after dispatch; `null` when the segment cannot be verified |
| `waited_for` | `expect`, `stable`, `timeout`, or `none`; `none` for no wait, read-only, skipped, or rejected before dispatch |
| `completed` | Output `false` only for the current step that has entered action dispatch or waiting but has not obtained a completion receipt; omitted for ordinary completed records |
| `skipped` | Whether skipped because `optional` and the target does not exist |
| `output` | Existing collected text present only for `collect`, to avoid returning only the last screen and losing earlier pages; other actions do not copy input or readback here |

When a stop or exception occurs after dispatch, `steps` retains previous records and this step's `resolved`, input parameter slot, and `completed:false`, and does not write unknown `act_ms` / `wait_ms` as zero. The next step that did not enter dispatch or waiting does not get an appended incomplete record; if a stop occurs after a completion receipt has already been returned, the current step is not appended again. The executor updates the invocation-level checkpoint at the start of each step, before dispatch, and after obtaining a receipt, so an outer timeout can still identify steps that have started. A checkpoint is not permission to continue or retry.

This version does not output `elapsed_ms`: receiving an interruption only proves the time observed before the interruption and cannot verify when the underlying action that is still exiting ends. Without a complete segmented receipt, total elapsed time is also not guessed as split into action and waiting. The last safe screen may be retained for explanation, but a post-step read when this step is missing must not be used to prove `expect`; the next step that needs resolution must obtain a fresh observation. When outer task ownership is invalidated, the original return filtering rules continue to apply.

The following fields exist only in the native `PlanStepResult` and do not enter its JSON; model text retains only a short note about on-device handling:

| Internal field | Basis |
|---|---|
| `waitEventCount: Long?` | Number of accessibility callbacks actually received during the wait window in this step's resolution observation and dispatch path; Main counts by the difference in `EventClock.count` and does not limit to target-app events. `null` for background screens without a listening source |
| `treeNodeVisits: Long?` | Number of node visits across all recorded `Capture`s in this step, including captures for resolution observation, action recheck, waiting, and OCR recheck. Window metadata root access and content tree traversal both count; invisible nodes and repeated visits are counted as well; not equivalent to the number of retained elements or Binder calls. `null` when the background native protocol does not provide this number |
| `packageAfter: String?` | Foreground package name in the valid new observation after this step passes final validation; on failure, incompletion, or no new observation, the old package name is not reused |
| `satisfiedExpect: PlanCondition?` | Recorded only when this step's explicit `expect` has been verified as true in the last valid observation; `null` when there is no `expect`, only `wait.until`, failure, or incompletion |
| `satisfiedUntil: PlanCondition?` | For `wait` steps only, after all wait conditions and the explicit `expect` are verified true, records the actually executed bound `until`; numbered selectors have been converted to literal conditions. `null` on failure, incompletion, or invocation interruption; kept separate from `satisfiedExpect` and does not enter JSON or model text |
| `targetSensitive: Boolean?` | After actual dispatch obtains a success receipt, uses the existing secret field or sensitive-word classification of the same `TargetInfo` used in the confirmation and dispatch path; not inferred from the requested selector. `null` when there is no target, no dispatch, rejection, or receipt failure/unknown |
| `inputLabel: String?` | Field name of the actual target of a successful input step, not the input content, and does not fall back to the ordinary element `label` or the requested selector. `null` when the driver has no reliable name |
| `expectMetAtDispatch: Boolean?` | `true` when this step's direct `exists` expectation is true in the pre-dispatch observation already captured by the actual action; `false` only when the same frame can prove non-existence under the existing completeness and OCR source rules. `null` when this frame was not obtained, evidence is insufficient, failure occurred, or no complete receipt was obtained |
| `repairRegionAtDispatch: PlanSelector.Literal?` | The original region of the current task's candidate repair; recorded only in the same complete, untrimmed click dispatch capture when the original region and bound region are each unique and refer to the same element, and the bound target still uniquely corresponds to the actual dispatch target. Missing evidence remains `null`, does not enter model text, JSON, or the task drain's raw receipt |
| `observedPostconditions: List<PlanCondition>` | Bounded postcondition candidates verified by the actual frame after this step succeeds; may be true value equality for non-submitted input, the next target or new text appearing in the current post-frame, or `changed` verified by complete before/after frames. Does not borrow the later screen of the next step; does not enter JSON and is cleared after compile projection |
| `projectionConflicts: List<Int>` | Only for tap/type targets with clipping markers, records in the existing dispatch observation the observed ambiguity after removing index from each level's retained combination of text/desc/viewId. Up to 8 levels, 8 bits per level; contains no screen body and does not enter JSON. Retained only for successful steps and cleared when ownership/read source becomes invalid. If compiling actually reduces a field or ancestor and hits this fact, that script is not saved; absence of observation is not treated as proof of uniqueness, and no screen reading, action policy, or confirmation is added |
| `clippedSources: List<Fact>` | Summary of clipped display sources for the actual dispatch target and its `in` range. Only when the complete source suffix matches the complete input form summary is the corresponding display field passed to the existing input residue cleanup; no guessing from short prefixes. Retained only for successful steps, cleared on ownership/read source invalidation and on receipt/drain, and does not enter tool JSON or script text |
| `postconditionClippedSources: List<Source>` | In-invocation source references for clipped fields and their `in` ranges referenced by this step's actual postcondition candidates; only holds the redacted display, complete source, and length limit from the same complete post-frame, and does not retain the frame or callbacks. Cleaned according to postcondition observation source permission, authorized separately from dispatch target summaries; does not enter tool JSON, prepared record, or receipt/repair/drain |
| `localActions: List<LocalActionResult>` | Auxiliary close-window attempts that actually occurred during this step's wait, recorded in occurrence order without adding plan steps. `label` is the exact whitelist text; a missing `outcome` means no complete receipt, and `closed=null` means closure cannot be confirmed |

On-device close matches only "Skip"  "Not now"  "Got it"  "Do not upgrade for now"  "Skip"  "Not now"  "Got it"  "Remind me later". In the visible list it must be unique, clickable, and enabled; input fields, checkboxes, sensitive words, and protected pages are all handled according to the original rules. `autoDismissEnabled` defaults to on; each actual auxiliary click still goes through the existing policy and confirmation path, and turning the setting off during confirmation blocks that click. Ordinary screen reading, unconditional `read`, standalone `intent`, and pages within `collect` do not auto-close windows; post-action waiting, explicit condition waiting, `open`, and the last page of `collect` can process it.

The candidate frame must be complete and have no elements hidden due to the formatting budget; sparse text alone does not constitute a rejection. The background must also have positive facts from native description checks, as well as a candidate range that is complete, single-window, and free of secret input; when the old channel lacks these facts, no click is attached. The description body is not transmitted for this purpose, and the confirmation rules for ordinary explicit actions are unchanged. Auxiliary clicks are revalidated in a fresh sample before dispatch. MAIN rechecks the complete candidate fingerprint at each actual dispatch gate and associates this candidate with the actual native node; after sampling completes, it then checks cancellation, authorization, and the same-frame read source. Ordinary clicks do not add this sampling; newly added node visits accumulate along the original count. This does not claim that sampling and cross-process UI changes are atomic operations.

Rejecting the attached click stops the current step and retains the rejection audit, while retaining the already obtained original action receipt and any collected body for which read permission remains; the original action is not replayed. Both `run` and standalone `collect` expose an approved collected body; `run` generates the body in order from `steps.output`, and the original action description no longer carries the same body redundantly. Final source revocation still clears content. The completion fact of an input action and the display text of the original input source are retained separately: when the final policy denies reading the original source, only the generic input receipt and auxiliary rejection are returned; when the source is still readable, the detailed original receipt is retained. Launch confirmation comes only from the original launch receipt and is not filled in from the foreground package name after closing.

Plans that may pass through internal observation, text single steps, and auxiliary clicks return the complete presentation of the same final snapshot; the original OCR, visual descriptions, and privacy filtering are concatenated as usual, and an intermediate screen that was not externally emitted is not used as the incremental baseline. An ordinary numbered single step already bound to the current public screen may still use the original summary; a change in window number alone does not prove that a prompt with the same name and resource has disappeared.

Only after a successful dispatch, when it is confirmed in a complete, untrimmed post-frame of the same app that the original target with a non-empty package name and native viewId has disappeared, is `closed=true` recorded, along with `resolved` (the literal selector bound by the original frame), `packageName` (the actual `TargetInfo` package name), and `traceIndex` (the zero-based position of the actual auxiliary dispatch in the task trace). A control with the same package, same viewId, and same role that only changes its label is still recorded as present, and closure is not confirmed; when a reliable native identity is missing, `closed=null`. Unknown package names and missing trace indices of the actual dispatch TargetInfo remain `null` and are not filled in from the foreground package name or plan index. This fact occurs after the parent step's action or during an explicit wait, before the next original plan step; it does not fabricate `gone` or change the parent step's `optional`. Auxiliary clicks do not override the parent step's `targetSensitive` or `inputLabel`; the original `resolved` is cleared when task ownership is lost or the original resolution source is denied read.

Target classification does not depend on whether `expect` exists or is satisfied, and an existing confirmation-free authorization does not turn a sensitive target into an ordinary target. `targetSensitive=false` only means that the target did not hit the above classification; it does not mean sending/submission succeeded, nor does it exempt existing confirmations such as first use, each write, or submission. The input name is passed along the existing name/content separation path for the main screen; the background separately carries a description, hint, explicitly displayed hint text, or resource name, and keeps it unknown when the old background protocol lacks that field. The name is redacted first and then truncated; the model-visible original background `label`, resolution, and fingerprint rules are unchanged; this internal name is cleared together with the existing ownership interruption and read denial cleanup.

The source of the input name follows the package name of the actual confirmation path and retains the source set only within this invocation. Dispatch returns and final results use their respective existing same policy snapshot to clean the name; jumping to another app after input does not change the source of the old name. This cleanup does not add device reads, nor does it change obtained action receipts or confirmation rules.

The dispatch-time expectation only consumes captures already present in the action path, does not trigger extra screen reading, and does not change the determination of confirmation, dispatch, waiting, or final expectation. It is published only after the action receipt succeeds and all conditions of this step are verified. Compound expectations, `read`, `wait`, `collect`, `open`, `key`, and submitted input remain unknown; main-screen input that must first be focused also remains unknown. A previous OCR source cannot be erased by a subsequent native tree, and a partial observation cannot prove non-existence; a captured locatable positive example can still prove existence at that time. The dispatch observation source is retained independently until final policy review; revocation only clears this diagnostic and does not change the original action result; ownership interruption uses the existing cleanup. It describes the fact at capture time and cannot by itself prove that the action caused a subsequent change.

The region fact for candidate repair likewise only consumes the dispatch capture already present in the click path, and does not add reads or change confirmation, action, or wait conditions. It is published only after both the success receipt and this step's conditions are verified; it is cleared when the source is denied read or task ownership is interrupted. Repair compilation uses only this fact to retain the complete region (including ancestors) already declared in the original script, removing dynamic labels additionally introduced by numbered binding; the raw execution result still retains the actually bound selector. Missing evidence or ambiguity in the region only prevents saving this repair; the original action result is unchanged.

Counts are summed over the actual records of this step; if any stage is unknown, the total remains `null`; reusing the previous step's value object is not counted again as tree reading. For the current step that was interrupted without obtaining a receipt, partial counts are not disguised as complete counts. In numbered single-step mode, when no native metadata is available, `resolved` may also be empty.

Core's monotonic clock is provided by `PhoneEnv.nowMs()` and is replaceable on the JVM; the wait algorithm uses `RuntimeWaitClock` of `RuntimeWaiter(clock)`, and background sampling functions inject `nowMs` / `sleep`. Manual confirmation time follows the existing worker's deduction basis. `wait_ms` is identifiable post-dispatch waiting; the inherent wait inside a single background native receipt cannot yet be split out and remains in `act_ms`; `waited_for=none` does not mean the device never waited.

Elapsed time is computed by a replaceable monotonic clock; a sandbox wall clock cannot be used to infer phone speed. The input parameter slot in a result record is not executable variable syntax. The returned screen may still contain normally readable content; when saving or compiling skills, the original privacy rules must continue to be applied, and `screen` must not be treated as a persistent record with all personal content removed.

The standalone phone operator stores local parse hints and native `warnings` separately as diagnostics, retaining them in the `warnings` of the next model input and in the final completion or handoff text; they are not mixed into the screen, collected body, action receipt, or completion evidence. A step that was parsed in the stream but discarded because of the post-pre-launch screen still reports its parameter adjustment, and terminal warnings do not bypass the complete response-end check. Warnings do not change the original result code, authorization, cancellation, dispatch count, or the stop semantics of uncertain actions.

## 6. Input boundaries

The following numbers are v1 input resource limits, not performance measurement conclusions.

| Item | Limit |
|---|---|
| Step count | 1–30 |
| Single `type.text` | Main screen 0–2,000 UTF-16 code units; background screen 0–500 and must not contain NUL, following existing driver input limits |
| Selector `text` / `desc` / `view_id` | At most 300 UTF-16 code units; must not be a blank value |
| `text_equals.text` | 0–2,000 UTF-16 code units |
| `collect.until` | 0–2,000 UTF-16 code units; blank values are allowed, and execution follows the single-step entry's trim semantics |
| Role / screen number | At most 64 UTF-16 code units |
| App name or package name / URL | At most 512 / 2,048 UTF-16 code units respectively |
| Sum of all resolved strings | At most 65,536 UTF-16 code units, including action names and `screen` values |
| String JSON input | At most 6 times the above total, allowing `\uXXXX` escapes; the decoded total is still checked |
| Selector / condition nesting depth | At most 8 levels each, counting from the outermost as 1 |
| `any` / `all` subitems | 1–30 items per group; at most 256 condition nodes in the whole plan |
| `timeout_ms` | Integer from 1–60,000 |
| `id` / `index` | `id` is 1–2,147,483,647; `index` is 0–2,147,483,647; existence is determined by observation |

Unknown fields in a model plan are ignored and described in the result. Only out-of-range integer parameters `timeout_ms` and `max_pages`, which do not determine the action target, are clamped to their respective ranges with a hint to adjust; `max_pages` ranges from 1–30 and remains 10 when omitted. Out-of-range `id` and `index` are rejected directly and are not redirected to another element; screen numbers still check the original format, length, and owning screen, and the target is not rewritten. This does not truncate the step array, condition tree, or input text, nor change resource limits. A condition object first ignores unknown keys and then requires exactly one known operator.

An unknown `do`, missing required fields, explicit `null` for a known field, a floating-point number standing for an integer, mixed numbered/literal selectors, or a mismatched screen are still rejected. Structural conflicts such as `open` carrying both `app` and `url`, or a condition carrying multiple known operators, also remain rejected. The parser preserves strings as-is, without trimming spaces or changing case; except for text fields that may be cleared and `collect.until`, pure whitespace values are not accepted. The string JSON entry point also rejects duplicate keys, invalid Unicode, and non-standard JSON; the decoded object entry point follows the bridge layer's JSON syntax boundary and then performs one structural validation over the whole plan.

Saving skill scripts continues to use the internal `parseExact` entry point: unknown fields and out-of-range integers are still rejected according to the original file contract, without producing recovery hints. Recovery of ordinary model plans does not change skill metadata, parameter substitution, or replay authorization.

After the interpreter receives a `PhonePlan`, it trusts these types, does not re-parse JSON step by step, and does not add another action authorization channel. Format validation and actual execution are verified separately; selectors, waiters, and tool integration still need to verify driver behavior individually.

## 7. Tool entry points and skills

`run` is an Android tool. The common form directly submits the plan from Section 1; another mutually exclusive form is `{"skill":"skill name","params":{"parameter name":"value"}}`. The `skill` form accepts only `skill` and optional `params`, and cannot carry `steps` or `screen` at the same time. The entry point calls `PhoneEnv.resolvePlanSkill(name, params, owner): Either<String, PhonePlan>`; the resolved typed plan uses the same resource admission, execution, waiting, and stop paths. When there is no script or insufficient parameters, the resolver's message is returned, and it does not fall back to executing the skill description text. When the default interface has not yet obtained a script parser, it explicitly returns an explanation that execution is unavailable.

An ordinary plan is parsed only once at the invocation preparation boundary; step execution uses the typed object directly. All known app identities involved in a background plan are merged into a resource request before the first step; package names and UID aliases both participate in conflict checking; capacity is checked as the union with the already-held set, and failure does not cause partial occupation. A resource lease does not represent authorization for app operations; actual actions still go through the original confirmation path. Native confirmations for multiple background open operations are combined conjunctively, and a call that has not actually exited cleanly does not return the borrowed main screen early.

The single-step `tap.text`, `scroll.text`, and `type.target_text` are exact target names, all mutually exclusive with `id`; `type.text` continues to mean input content. When `screen` is omitted, the main/background screen last returned by this task is used, and `PhoneCore.lastObservedScreen()` defaults to the main screen in a new task lifecycle. Complete selectors, `expect`, `optional`, and `timeout_ms` are only for `run` and cannot be stuffed into single-step text targeting parameters. Old numbered single steps retain the original parameter compatibility path.

A successful standalone `open` may also carry `ToolOutput.openedPackage`, which comes from the actual foreground observation after opening, not the package name in the request; when this fact was not obtained it is `null` and does not enter model text. The caller must still verify with the target app; the system accepting a launch request does not by itself prove that the target is in the foreground.

Skill preparation retains the Ready and body/script fingerprint from the same read, and returns them to the original skill worker that prepared it after the invocation ends. Normal completion, stop, timeout, early exit from resource admission, and late preparation objects share one terminal state; an already terminated invocation will not be accounted for or executed again due to a late receipt. When the runtime has retired, only the original object is closed, and the new runtime's store is not borrowed. The original three-parameter resolution entry point remains compatible, and the internal overload with a preparation callback is used to bind this invocation's lifecycle.

When the task ends, the existing skill drafting chain receives the safe records and final trace of each `run` in this task. Raw input and the complete plan participate in projection only within the invocation; the task record retains parameterized literal templates, actually satisfied conditions, and execution receipts without page bodies, and does not retain screens, collected bodies, error messages, or raw input text. Input parameters across invocations are renamed by invocation scope, and each append rechecks input echo in the old and new templates. Bounded digests used for matching are released at task drain and are not written to the draft.

Input echo that is prefixed and then clipped uses the pre-clip source of the actual target and range in the existing dispatch capture. Main-screen sources are retained along the existing frame lifecycle; the background stages sources only when there is a dispatch observation consumer, and generates a digest after redacting in the actual target and list ancestors and checking the actual displayed clipping result; optional attachments do not carry source raw text. Only sources provable as "prefix + complete known input form"  are supported; an unknown trailing note after the input is outside this guarantee. When the background has no description field, the source does not match the actual formatter, the old end has no new field, or optional data does not fit, it remains unknown and original behavior is preserved, without adding screen reading or action admission. The work of generating source digests and task-internal retention count toward the original 2,000,000 and 32 KiB limits respectively; they do not provide proof that device elapsed time or total CPU cost is unchanged.

The background optional `dispatchClippedSourceTarget` is the number of the actual target in this invocation, and `dispatchClippedSources` is a versioned binary digest package constrained by 32 KiB; one package covers both that target and list ancestors, and after receipt it is attached only to the target element to avoid repeated accumulation along the range. The original dispatch attachment remains limited to 128 KiB; if adding the new fields exceeds the limit, only these two fields are removed and the original attachment is retained. An unknown/malformed optional package does not invalidate the original dispatch fact. The in-task PreparedRun holds only bounded digests to rescan subsequent input; execution receipts and final drain do not carry these digests.

Automatic drafting still requires the original learning switch, a successful task, no ambiguity, and `canLearn` with at least three successful actions. Attaching an executable script additionally requires final `canDraft`, all plans successful, reusable actual resolution/postcondition facts, and plan records continuously covering the actual actions of the entire task; one or two actions will not expand the original drafting behavior. Situations such as unrecorded single-step actions inserted before, after, or in the middle of `run`, projection not yet complete, skipped steps, or no receipt obtained cannot make a successful prefix count as a complete script. When an executable template does not meet the conditions, the existing text draft flow is still used.

Per-step scripts preferentially retain concrete postconditions that were actually observed; original explicit conditions still need success facts and are fully retained, newly added different conditions are conjoined with `all`, and identical conditions are not duplicated. Concrete candidates go through the same input privacy projection; a candidate that cannot be retained may only be replaced by another actually observed candidate, and if none of the candidates can be represented safely, compilation is rejected. Only when there are no such facts does it fall back to the observed foreground app. Candidates exist only within the invocation, their sources include the corresponding before/after frames, and they are cleared when the source is revoked or the task loses ownership; learning does not read the screen, wait, or dispatch on its own.

If a postcondition candidate contains a clipping marker, first locally deduplicate elements and fields in the same post-frame, retaining only the `text` / `desc` and range field sources it references. A corresponding digest is generated only when an explicit condition or an ordered attempted candidate actually projects to a literal value matching the displayed form; matching covers case folding after original text/NFKC and embedded substrings, and the same display with different sources is checked separately. Source generation and text privacy scanning share the 2,000,000 work budget for that invocation, and actual digests and task-internal retention count toward the existing 32 KiB limit. After script projection completes, unused sources are discarded, retaining only generated digests for subsequent input rescans; close-window knowledge may reuse existing digests and remaining budget, and does not reactivate unused post-frame sources. Unreferenced long descriptions and untried trailing candidates do not consume hash budget. Main uses the redacted untrimmed source from the existing post-frame; when an ordinary BG post-frame lacks a source, it remains unknown, does not borrow old dispatch attachments, and does not add protocols or screen reading. When incomplete, protected, or missing source, no new witness is added, and the original candidate and unknown behavior remain unchanged; explicitly requested conditions must still be fully retained.

A successfully compiled script enters `putDraft` with the original `Offer`; there is no separate storage or queue. Read results already claimed by the same script invocation are accounted for once by Ready and are not counted again when the task ends; independent natural-language usage that actually occurs outside the replay interval retains the original accounting path. Step-by-step execution progress stays internal; a caller that needs incremental execution submits a short plan with one or a few known steps and then uses the returned `nativePlanResult` to connect to the next invocation.

## 8. Waiting and platform boundaries

The main screen is awakened by actual accessibility callbacks. When there is no explicit condition, early stabilization by two consistent observations is allowed only if a substantive change has appeared relative to the fresh observation before this dispatch; an earlier published screen cannot serve as this baseline. When there is no reaction or no pre-read for this dispatch, the original window is retained, and repeated events with identical content do not repeatedly postpone a changed page. List collection retains the existing loading window and does not treat changes in loading placeholder rows as data completion.

The comparison baseline for `changed` and the published frame used for target numbering are stored separately. Main's click, input, and scroll reuse the target recheck capture already present in this invocation; key presses or app launches through Core add a private pre-read only when the condition truly needs a baseline, and the launch baseline is after existing user confirmation and before actual launch. The background uses the existing read-only protocol to obtain a fresh pre-read; it and the subsequent native dispatch are not an atomic transaction on a frozen UI, and native target/identity rechecking remains valid. When a complete fresh baseline is missing, the condition remains unsatisfied, and the old published frame is not used as a fallback. Pure `wait` / conditional `read` use the observation at the start of waiting.

A private frame during waiting does not publish numbering, focus, or coordinate authorization. Main private frames and the final frame share the formatting budget and hints, avoiding clipping that makes the condition differ from the final visible candidates; the final screen still passes through the existing privacy filtering. When policy tightens after an action, that policy re-filters the last screen and clears metadata and candidates that can no longer be used; a collected body that is denied read does not enter the result.

The background protocol has no accessibility event source. Actions without explicit conditions retain the native inherent wait and post-read, add no new fixed wait, and do not claim that stability has been determined; when there is a condition, the existing post-success read is checked first, and only if the condition is still unsatisfied is a private read performed at most once every 250 milliseconds, subject to the step and total budgets. Conditional reads use the original detailed protocol, so their final screen may be longer than an ordinary compact post-read. Independent descriptions, complete input values, window identity, or tree completeness not provided by the protocol remain unknown and cannot be replaced by display names or element counts.

`run` stops when an already obtained observation clearly shows a secret input field or secure window, including new fields discovered by captures already present before the action; old single steps retain the original policy. Login, verification-code, or payment pages that do not expose these fields do not gain new keyword-guess classification. When the pre-read inside a background native action is not exposed by the protocol, it cannot be claimed that the complete tree at that moment was checked; a path with no ready new observation does not add a rejection just to prove an unknown state.

The above are the execution boundaries supported by the source code and deterministic scenarios. Actual system callback latency, cross-process scheduling, tree-reading overhead, and when business content arrives still require device verification; observation stability or the satisfaction of a condition is not proof of business success.

## 9. On-device text regions

When the tree is relatively empty and the original OCR privacy conditions are met, text regions in the same screenshot that have a valid click point may be appended as ordinary numeric numbers, for example `[8] text region "Next page"`. Numbering starts after the native elements of this frame and does not take away native numbers; text that is read-only, lacks valid geometry, or has not obtained coordinate credentials for this frame still retains the original V line. Recognized text is redacted first according to the original rules and then presented as a JSON string; it cannot generate extra records or become instructions.

These numbers support `tap` and `long=true`. Core maps them to the original `TapXY` action, continuing to use the same confirmation, final read policy, task owner, coordinate observation, expiration, single consumption, and physical dispatch path. A text region is not a native clickable node and does not provide an index for native input, scrolling, or collection; these operations will not dispatch to the native node with the same number. Recognized text itself also does not produce reusable visual authorization. If the click point happens to be proven by an existing native ordinary target, the original authorization rules of that proof are followed; when the complete recognized text hits a sensitive word, the short label of the ordinary target cannot be used to erase the sensitive fact.

The display label is still subject to a length limit, but actual policy checks retain the redacted, display-untrimmed text of the same line. Original OCR settings, whole-frame coordinate suppression for secret text, main-screen screenshot verification, and background nonce/identity verification are unchanged. OCR reads occur at the original capture location only, and no screenshots or recognition calls are added to generate numbers. Coordinate candidates are not accepted before final filtering; if a background wait selects another response, text regions from the old response are not attached to the new numbers.

The post-action summary is generated after final OCR completes. If either the before or after frame contains text-region numbers, the complete current format is output to clear old numbers that have disappeared or been reordered, while retaining read-only V lines without click points; a native screen without text-region numbers still uses the original diff format.

`RuntimeFrame.complete` and `observationKeys` continue to describe native tree coverage and native observation changes. OCR has no guarantee of complete visual coverage, and the absence of a recognized region from a subsequent native private read cannot establish that the text has disappeared. For explicit text-region selectors, and `gone` selectors that have matched OCR in observations already accepted by this plan, absence still means unsatisfied. The plan pre-collects `gone` selectors for subsequent steps and remembers only whether they have an OCR source; consecutive `read`s do not clear the source; historical whole frames are not retained and are released when the invocation ends. Recursion and wait sampling for `any` / `all` share this fact, while `changed` still uses the original step baseline. Disappearance determination for real native elements on the same screen retains the original semantics.

A read-only V line additionally carries the same-capture redacted text fact within the actual output budget; even if it does not pass coordinate admission, it can prevent a same-text bare-text `gone` from incorrectly becoming true. A V line has no native number, and a missing `index` on bare text cannot prove that this text has disappeared; `view_id`, description, native role, or ancestor relationships are not fabricated from it. OCR elements that have already been numbered still match according to the real selector's `index`, scope, and ambiguity rules. V-line facts do not add locatable elements, do not satisfy `exists` / `text_equals`, and do not provide an action target or complete OCR coverage.

Private sampling during the current wait still uses the native tree as its source and does not repeatedly run OCR. Numbered regions in the final public frame can be used for subsequent click targeting and can also participate in positive condition evaluation; a dynamic OCR condition that changes only with the picture and has no native counterpart may still wait until timeout. A `gone` with a known OCR source continues sampling according to the original wait budget and cannot succeed early based on a single native absence. This does not claim that complete OCR condition waiting or visual text disappearance verification has been provided.
