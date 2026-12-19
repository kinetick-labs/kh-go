# dsh-go Pet System Design

> 2026-10-25. This document is the official version of the pet system implementation spec; changes made relative to the spec are consolidated in §12.
> Assets: Deepy the Little Whale (Clawd on Desk theme pack), Whale Girl (sprite sequence); source files are in `app/tool/pet_src/`, and authorship/licensing are in `ASSETS.md` at the repository root.

## 0. Conclusion

- **The protocol matches Clawd on Desk.** State names, event mappings, priorities, and the split between one-shot and persistent states all follow Clawd, so both asset sets can be used directly. Codex Pet is deferred to Phase 2 as an import format.
- **The pet is a status indicator, not a raising sim.** It only expresses what the agent is doing and whether something is waiting for you. It has no hunger, affection, or similar stats, does not proactively call the model, and does not access the network on its own; "ask a question" is user-triggered and reuses the chat send path. dsh-pet calls the model to speak every 5 minutes, which is an explicit counterexample of what we will not do.
- **One mascot per screen.** When the pet stands on the activity bar, it takes over the whale tail; the static whale tail in the empty state is also hidden when the pet is enabled.
- **Remind about the same thing only once.** When the pet is on screen, its bubble replaces the existing glass banner. The conversation currently being viewed gets no bubble, only an animation. System notifications are still sent as usual in the background.
- **Do not get in the way.** The hit area covers only the body and avoids the "back to bottom" button; it yields when an input popup is open; the list bottom reserves height for the pet; the floating window fades in place when idle.
- **Pixels must be crisp.** Each art pixel maps to an integer number of **physical** pixels, and positions are also aligned to physical pixels. Sizes are grouped into small, standard, and large by body height, plus "Custom" (see the note under §2.10).
- **Make the floating window an optional feature that can degrade gracefully.** It is off by default, and permission is requested only when the user enables it. If permission is denied, it is hidden by the system, or it is killed by the ROM, it falls back to the in-app pet plus system notifications without reporting an error.

## 1. Research: What to Adopt and What to Avoid

### 1.1 Product-by-Product Review

| Product | What it is | Adopt | Avoid |
|---|---|---|---|
| **Clawd on Desk** (rullerzhou-afk, AGPL-3.0, artwork separately licensed) | A pixel desktop pet for coding agents such as Claude Code and Codex, driven by agent hooks through 12 states | State set and event mappings; priority table (error 8, notification 7, sweeping 6, attention 5, carrying / juggling 4, working 3, thinking 2, idle / roam 1, sleeping 0). One-shot and persistent states are separated: attention, error, sweeping, notification, and carrying are one-shot. Tiers by conversation count, with `minDisplay` / `autoReturn` controlling dwell time. Stop first holds as working for a while, and only escalates to attention if there is no subsequent progress, avoiding repeated celebration across consecutive turns. Hit boxes come in default, wide, and sleeping variants and can be overridden per animation. Falls asleep after 60 seconds of no interaction and plays waking when woken. mini mode peeks in from the screen edge. Adjustable size, anchored by `contentBox` and `baseline` | Putting "Allow / Deny" directly in a permission bubble: with keyboard and mouse on desktop it is relatively safe, but approving with one tap in a phone floating window has too much risk of accidental taps and clickjacking. Eye tracking depends on SVG and the mouse, and phones have no pointer |
| **Codex Pets** (OpenAI Codex) | Codex's built-in floating companion, expressing only three things: running, waiting for your input, and ready for review | Very few states, understandable at a glance. Use `/pet`, the settings page, or the command palette to tuck it away or bring it back at any time. Simple sprite-sheet format: 8 columns × 9 rows, each cell 192×208, with a `pet.json`. codex-pet-web's random idle actions average once every 120 seconds, with a minimum of 45 seconds and maximum of 300 seconds, triggered only when the pet is idle and visible | The 9-row sprite sheet has no states such as sleeping or error tiers, so imports can only be mapped with degradation (§3.5) |
| **dsh-pet** (npm 0.3.8, code MIT, assets non-commercial) | A big fat fish desktop pet in the KH Go web page, with 97 webm clips and an Electron desktop window | The pet window opens as a small local window and never fills the screen; only the body hit area is interactive. Target continuation runs are judged separately and not treated as complete. Work state is aggregated directly from conversation events without calling the model | Chatter is on by default and calls the current model every 5 minutes, about 288 times a day, even when nobody is watching. Routes are unauthenticated, so any app on the phone can call its `/chat`. Default width 462px, wider than a phone screen. Assets cannot be used commercially |
| **Shimeji** | Characters that walk, climb, and get picked up and flung across the entire desktop | Has a dedicated pose when picked up, with landing feedback on release. Data-driven animations | Full-screen roaming and multiple copies, which on a phone amounts to covering the whole screen |
| **VPet Virtual Pet** | Open-source WPF desktop pet; animations are split into three segments: "start → loop → end" | Long tasks use the loop segment and play the end segment on completion. The same action can swap frame sets by state without changing the logic | Stats such as hunger and thirst induce guilt and are unsuitable for a tool |
| **Desktop Goose** | A goose that deliberately causes trouble, grabbing the mouse and dragging windows around | Personality can be expressed through small gestures | Any behavior that steals input, blocks actions, or must be dealt with before continuing |
| **Bongo Cat** | A kitten that taps the desk along with keyboard presses | Its presence comes from "responding to you," not "seeking you out." Proactive behavior is extremely rare, so it is not annoying even when running all day | Idle-game mechanics such as unlock-by-count |
| **RunCat** | A cat in the menu bar that runs faster as CPU usage rises | Uses one continuous quantity to drive animation intensity, readable out of the corner of your eye. Our busy tiers (1 / 2 / 3+ conversations) follow the same idea | Packing too many meanings into one animation |
| **Pixel Pals** (iOS Dynamic Island) | Small pets that live on the Dynamic Island and lock screen | Lives persistently at the edge of the system UI, extremely small, and normally expresses only one state | Live Activities last at most 8 hours before the system takes them away. Something persistent must be able to disappear at any time without making people feel occupied |
| **Finch** | Raise a little bird by completing goals you set for yourself | Gentle tone; the pet's state is tied to real progress | Turning things the user did not do into punishment for the pet |
| **Duolingo's Duo** | Anthropomorphic push reminders | Rotates multiple copy variants, down-weights recently used lines, and avoids saying the same sentence every time | Threatening or guilt-inducing copy, and notification fatigue |
| **Clippy / BonziBuddy** | Office assistant and desktop adware | Cautionary tales | Interrupts you based on guessing what you are doing; too large; cannot be turned off; steals focus; and has advertising and privacy problems |
| **Phone floating ball, Messenger chat heads, Android Bubbles** | System-level floating entry points | Snaps to the screen edge, fades when idle, drag to the "×" at the bottom to close, tap to expand | Full-screen transparent floating windows, stealing foreground from the background, and half-hiding off-screen when idle (making the pet look cut in half) |

### 1.2 Principles for Us

1. **React more, initiate less.** The pet's actions are almost all responses to agent events or user touches. The only proactive behaviors are idle micro-animations and roaming, and they are sparse.
2. **Speak only when there is something to say.** Bubbles are used only for the four categories: done, error, waiting for your confirmation, or waiting for your answer, and the same thing is said only once. No small talk, no reminders to come back.
3. **Easy to hide, always possible to turn off.** The long-press menu has "Hide for 1 hour." Drag the floating window to the bottom to close it, and there is a one-tap "Don't show" in settings.
4. **Do not get in the way.** Do not cover the input box, buttons, or content; do not steal focus; do not hijack touch.
5. **Small and clear.** The standard body height is about 30dp, with crisp pixel edges.
6. **Power saving is the default.** Do not draw when off screen; when idle, stay on a still frame and redraw only when the frame number changes.

## 2. Product Rules

### 2.1 Entry Points and Defaults

- Add a "Pet" group under Settings › Theme; tapping it opens the pet page. The pet page includes:
  - Choose pet: Deepy the Little Whale, Whale Girl, or Don't show, with live preview;
  - Size: Small, Standard, Large, Custom (selecting Custom expands a preview and slider below);
  - Quiet mode;
  - Show outside app;
  - Author and source as a small line of text at the bottom of the page.
- Defaults: Deepy the Little Whale, Standard size, standing on the input box. Quiet mode off, Show outside app off.
- Phase 2 will add importing Clawd on Desk theme zips and Codex Pet zips; §3.5 defines the mapping first.

### 2.2 Perch

- **Perch** is a set of horizontal capsule tops in the chat page: the input box, plus the activity bar, todo bar, and goal bar above it. Each capsule registers itself with the `PetPerch` registry using a key. The pet always stands on the top edge of the **topmost visible capsule currently present**, with its feet on the edge.
- **Foot line**: after multiplying `anchor.baseline` by the scale factor, it must land on the capsule's top edge with an error of no more than 0.5 logical pixels. When following, attach a `CompositedTransformFollower` to the capsule's `LayerLink`; do not read the rectangle of a `GlobalKey` every frame. Per-frame reads lag by one frame, and in the keyboard-rise animation you can see the feet leave the edge.
- **Changing perch**: when a bar appears or disappears, the pet plays hop to jump to the new top edge, preserving its horizontal position proportionally. The duration and curve of hop use `AppMotion`.
- **The default horizontal position is at 1/4 from the left.** The right side is where the "back to bottom" button and the pending-confirmation capsule sit (`chat_list.dart`, bottom right, 12dp above the input box).
- **Exclusion zone**: when the "back to bottom" button or capsule is visible, its rectangle expanded 8dp on each side is the exclusion zone. The pet does not stand inside the exclusion zone; if dragged into it and released, it snaps to the nearest position outside the zone. If the button appears while the pet happens to be in the exclusion zone, it walks away.
- **Dragging**: plays the drag animation while dragging; on release, snaps to the current perch, and the position is stored proportionally.
- **Yielding**: the pet fades out and does not occupy the hit area in the following cases: when the slash panel, @ mention, attachment panel, or voice panel is open; in multi-select or edit mode; or in read-only conversations. It fades back in after those popups close.
- **Do not cover content**: when the pet is enabled, add the pet's height above the perch to the chat list's bottom padding, i.e. the distance from the top of `contentBox` to `baseline` multiplied by the scale factor. This way, when scrolled to the bottom, the last line of text is not covered by the pet.
- **Hit area**: only the current animation's hit boxes (§3.2's `hitBoxes`) count; touches outside the boxes pass through entirely to the list and buttons below.

### 2.3 One Mascot per Screen

- When the pet is enabled and standing on the activity bar, the whale tail in the activity bar is hidden, its space collapses, the text shifts left, and the left/right padding remains symmetrical. The pet's animations take over from the whale tail in expressing status.
- When the pet is enabled, the static whale tail in the empty state (`empty_state.dart:170`) is also hidden. The pet itself is already standing on the input box; two whales are not needed.
- When the pet is turned off or hidden, the whale tail returns as before.

### 2.4 Idle, Roaming, Sleeping

- **Idle**: randomly play idle animations according to the weights and durations in `idlePool`. Deepy's `idle-follow.svg` (eyes following the mouse) is not used on phones; idle uses `idle.apng`.
- **Roaming**:
  - On average once every 2 minutes, with intervals randomized between 45 seconds and 5 minutes, triggered only when idle;
  - Walk a short distance along the current perch, without entering the exclusion zone or going past either end of the capsule, flipping according to direction;
  - Do not roam while the input box has focus, the list is scrolling, or a bubble is showing.
- **Sleeping**: the pet falls asleep when idle and there has been no touch in the app for 60 seconds. Any touch or event wakes it: it first plays waking, then enters the appropriate state. When the app is in the background, the threshold becomes 5 minutes without touch before sleeping (`PetTimings.away`); taps, drags, and long presses on the floating window all count as touch (the native side reports them to Dart via `touch`).
- **Reduced motion**: when the system disables animations, `AppMotion` durations are zero. In this case the pet stays on the first frame of each state, teleports directly when changing perch, does not roam, and does not play hop.

### 2.5 Interactions (In-App)

| Gesture | Response |
|---|---|
| Tap the left or right half of the body | Play the `tapLeft` or `tapRight` reaction respectively, then return to the previous state after one playthrough |
| Tap 3 times within 1.1 seconds | Tickle (`tickle`); continuing to tap during the sequence extends it |
| Continue tapping up to 6 times (still within 1.1 seconds) | If the pack has an `annoyed` reaction, play it and reset the tap count; otherwise continue playing `tickle` |
| Press and move more than 6dp | Drag, play `drag`, and snap on release |
| Long press | Small menu: change pet, hide for 1 hour, pet settings |
| Tap while the pet is in the notification state | Do not play a poke reaction; instead perform "go take a look": if it is the current conversation, scroll to the pending-confirmation card; otherwise open that conversation |
| Tap while the pet is sleeping | Only wake it up; do not play a poke reaction |

Tickle changed from the spec's "tap 4 times in a row" to "3 times within 1.1 seconds," matching Whale Girl's original page. The target on a phone is small, and tapping 4 times in a row is easy to miss. The 4th and 5th taps are still part of tickle; only the 6th counts as "annoyed": if the pack has `annoyed`, play it and reset the count (the next tap starts over), otherwise continue playing `tickle`.

### 2.6 Bubble Alerts (In-App)

Existing alerts have three paths (`deliveryFor` in `notify_state.dart`): the conversation currently being viewed gets no alert, the foreground shows a glass banner, and the background sends a system notification. With the pet integrated:

| Scenario | Now | With the pet |
|---|---|---|
| Event occurs in the conversation being viewed | No alert | No bubble; the pet only animates: attention, error, notification. Pending confirmations continue to be handled by the "back to bottom" capsule; tapping the pet is equivalent to tapping that capsule |
| Foreground, another conversation, chat page visible, pet visible, not quiet mode | Glass banner | **The pet bubble replaces the banner**, and the same thing is not shown twice |
| Foreground, another conversation, but not on the chat page, pet hidden, or quiet mode | Glass banner | Unchanged |
| Background | System notification | Unchanged; if the floating window is on, see also §2.7 |

To support this, add a `pet` value to `AlertDelivery`. When all conditions are met, alerts that would have shown a banner go through the pet instead.

Bubble rules:

- **Content**: one line; the body is only one of four: "Done", "Error", "Waiting for your confirmation", "Waiting for your answer". Events from other conversations are prefixed with the title, written as "Title · Done". The title first goes through `secret_mask`; truncate after 12 characters.
- **Merging**: if multiple things arrive within 2 seconds, merge them into one bubble, e.g. "3 conversations done". Items waiting for your confirmation or answer take precedence, and only one pending bubble is kept at a time.
- **Dwell**: Done 4 seconds, Error 6 seconds, Waiting for confirmation or answer 8 seconds. Before confirmation or answer, the pet keeps the notification animation. Tapping dismisses early; swiping up dismisses without navigating.
- **Tap**: open that conversation and scroll to the corresponding approval card or question card.
- **Things that do not alert**: stopped turns (`stopped`), compaction completion, and disconnections do not alert.
- **Accessibility**: bubbles have `liveRegion` semantics, are announced by screen readers, can receive focus, and can be tapped. The pet itself is decorative and is not in the semantics tree. Because the bubble replaces the banner, it must provide the banner's original accessibility.

### 2.7 Out-of-App Floating Window

**When it appears**

- **Default mode "Show when there is something"**: the floating window appears when the app is in the background and a conversation is running or something is waiting for you. When the app returns to the foreground, it hides and the stage is handed back to the pet on the chat page.
- **"Always show" mode**: shown whenever the app is not in the foreground.
- **Auto-hide**: 5 minutes after the last thing ends, if there are no new events, the floating window hides. "Always show" mode does not auto-hide.
- **Other cases**: pause when the screen turns off; the system does not show such windows on the lock screen anyway. Sensitive interfaces (such as permission dialogs or banking apps) can call `setHideOverlayWindows(true)` to hide the floating window; in that case we wait for it to become visible again, without reporting an error or adding the window repeatedly.

**Interactions**

| Gesture | Behavior |
|---|---|
| Drag | Follows the finger; on release, snaps to the nearest left or right screen edge, and the vertical position is remembered |
| Drag to the "×" at the bottom center of the screen | Do not show again today. This "×" appears only while dragging, the same as chat heads |
| Tap | Tease it: the pixel pet plays `tapLeft` / `tapRight` based on the left/right half of its body; when the floating window shows a companion, use the hut's tap reaction (see companion-floating.md). The first three taps show a "Double-tap to open conversation" hint; after double-tapping once, it no longer appears |
| Double-tap | Open the most relevant conversation; see below. Detection uses the system double-tap timeout and slop; the accessibility click action opens it directly |
| Long press and slide | Expand a half-wheel inward; slide toward a function and release to execute, slide back onto the pet or outside the wheel and release to cancel; release in place leaves the wheel open for selection. Accessibility long press can select directly |
| Idle for 10 seconds after no activity | Stay always-on during activity (`PetPush.active`); after activity ends, start the timer, and repeated idle-state pushes do not extend it. After 10 seconds of idle, fade in place to 60% opacity, while still tappable and draggable, and idle micro-animations keep playing (companions drop to 12 fps); restore on touch, a new bubble, a result, or a request. If "Fade when idle" is disabled in settings (`PetPush.fade`), it never fades |
| Idle for 30 seconds after no activity | Both the pixel pet and companion tuck into the edge they are attached to, half off-screen (`EdgeSnap.tucked` / `EdgeSnap.hug`): the pixel pet leans against the edge at an 8° angle, while the companion leans its head and shoulders over on stage; every 8–20 seconds it peeks out about one fifth of the way to look at the screen, then tucks back (`EdgePeek`), and it does not peek while asleep. Flinging it toward an edge also tucks it in this way; it comes out on touch, a new bubble, or when there is something to do |

**Most relevant conversation**, taking the first match in the following order:

1. A conversation waiting for your confirmation or answer (the one that has waited longest);
2. A conversation that just errored and has not been viewed yet;
3. A conversation that just finished and has not been viewed yet;
4. A conversation that is running and has had recent activity;
5. The most recently viewed conversation.

The Dart side computes it and pushes it along with the state to Kotlin; Kotlin only calls `EntryActivity.openChat`.

**Bubbles**

- Copy and merging rules are the same as §2.6. Floating-window bubbles show only the title and never show conversation content.
- The bubble is a separate small window; it can be tapped while shown, and the window is removed when dismissed.
- Position matches in-app: place it **above the current image**, i.e. the union of the body box and the current animation's frame cell, so a jumping body, thought cloud, or "!" stays below the bubble and does not poke out behind it. It is better to be a bit taller than the body box alone (Deepy's happy is about 21 art pixels, about 80 physical pixels at standard size) than to cover the pet. Horizontally, the inner edge still aligns with the body and extends toward the center of the screen, with the tail pointing at the body's centerline. When the animation changes, the bubble smoothly moves with the new image within 200ms, without jumping.
- If there is not enough room above (when attached to the top of the screen), place it on the side of the image facing the center of the screen, at the same height as the body's centerline, with the tail pointing sideways back at the pet; if the side does not fit either, place it below the image. In all cases it stays within the screen's safe area and does not cover the status bar or navigation bar. See `EdgeSnap.bubble` for the implementation.
- **The floating bubble offers "Allow this time / Deny" only when it fully displays the approval content.** The 2026-10-30 "ask a question" extension supersedes the previous rule of never providing buttons, and the exact boundaries are in §14. In-app bubbles still only open the corresponding card.

**Relationship with system notifications**: system notifications are still sent, with no reduction in count. When the floating window is visible, the screen is on, and the bubble has not been dismissed, notifications in the "Done" and "Error" categories become silent (no banner, no sound, `ResultSilence`), because the floating-window bubble says it once. "Waiting for your confirmation" and "Waiting for your answer" remain unchanged.

For the two silent categories, the bubble supplies the alert (`PetAlert`): the bubble pops out with a bounce, then gives a slight nudge after a moment; at the same time, the app's own "done / error" sound plays at notification volume, followed by two vibrations (three for errors) using notification-class vibration. Ringer mode, Do Not Disturb, and the app's "Sound" and "Haptics" switches still govern them. Out-of-app result bubbles stay for at least 15 seconds (`BubbleSlot.RESULT_HOLD_MS`); even when Dart's 4 seconds are up, they are not dismissed.

As a result, the bubble is the only alert at that moment, and the pet in the background must be able to see the turn end. When the chat page tells the pet the current conversation's state (`_FocusReporter`), it uses a provider subscription rather than relying on page rebuilds: when the app is in the background, Flutter does not produce frames, and relying on rebuilds would make the pet think the conversation is still running, swallowing "Done" as the start of a new turn; since notifications are also silent, neither path would alert (fixed 2026-11-01, `test/pets/pet_focus_background_test.dart`).

**Behavioral Boundaries**

- The floating window does not roam; it only plays animations in place. Walking around over other apps would make it Desktop Goose.
- Does not steal focus, does not pop an Activity, and does not automatically expand anything over other apps.

### 2.8 Quiet Mode and Hiding

- **Quiet mode**: only animates, no bubbles, both in-app and in the floating window. Alerts that would have been handled by pet bubbles fall back to glass banners or system notifications; the alert itself is not lost.
- **Hide for 1 hour**: hidden during this period, the whale tail returns, and alerts use the original banner; it reappears automatically after 1 hour.
- **Don't show again today**: applies only to the floating window and resets at 0:00 the next day.

### 2.9 Web Mode

The chat page in web mode has no native pet. Users can install dsh-pet themselves in the web page (for risks, see the comparison table in §1.1). The floating window works in both modes, and the data comes from the same `PetMood`.

### 2.10 Sizes

- Sizes are tiered by **body height**, not canvas size, so both pets look the same size:

  | Tier | Target body height |
  |---|---|
  | Small | 22dp |
  | Standard | 30dp |
  | Large | 40dp |

  Body height is taken from `contentBox.h`.
- The scale factor `k` is defined as: how many **physical pixels** each art pixel occupies. Pixel-art packs require `k` to be an integer: first compute `max(1, round(target dp × devicePixelRatio ÷ contentBox.h))`, then make small, standard, and large **differ by at least 1 each** (`medium = max(small + 1,...)`, `large = max(medium + 1,...)`). Without this step, on a phone with dpr 2.75, 22/30/40dp would all land as 1/2/2, the three tiers would be indistinguishable in size, and the floating window would be one tier smaller than in-app.
- "Custom" (2026-11-15): body height 15–90dp, i.e. 50%–300% of standard; the slider steps by 5% of standard and displays as a percentage. It rounds independently with `max(1, round(height × dpr ÷ contentBox.h))` and does not participate in the three-tier "differ by at least 1" rule. While dragging, only the preview in the settings page is redrawn; the value is saved on release (`pet.custom_height`), and the chat page and floating window update accordingly; when switching back to the three tiers, this height is retained, so it is still there next time Custom is selected. The floating window receives `size: custom` and `bodyHeight`, which become the size key `custom:<dp>` on the native side; if the height changes, textures are reloaded. This is useful because some pet packs still look too small or too large after being tiered by `contentBox`.
- For non-pixel-art packs (`pixelArt: false`), `k` is not restricted to an integer: `k = target dp × devicePixelRatio ÷ contentBox.h`.
- Both the pet's top-left corner and foot line are aligned to physical pixels.
- The floating window and in-app use the same tier, i.e. the same `k`: in-app it is `petDevicePixels` in `pet_sprite.dart`, and in the floating window it is Kotlin `PetPack.devicePixels`; each side has a unit test aligned value-by-value (`pet_pixel_test.dart`, `PetPackTest.kt`).

## 3. Pet Pack Format

### 3.1 Directory

```
app/assets/pets/<id>/pack.json
app/assets/pets/<id>/<anim>.png # sprite-sequence image, a single-row horizontal strip by default; use a grid when there are many frames or a high scale factor (see cols)
```

### 3.2 pack.json (schema 1)

Below is the actual content of `deepy-whale` (`animations` lists only one entry, and `frames` is truncated). For the complete format and the parsing rules for each field, `app/lib/pets/pet_pack.dart` is authoritative; the generation tool is `app/tool/make_pet_pack.py`.

```json
{
  "schema": 1,
  "id": "deepy-whale",
  "name": "Deepy the Little Whale",
  "author": "DSH-TUI",
  "license": "DSH-TUI mascot, authorized by the author for use by dsh-go",
  "source": "DSH-TUI (Clawd on Desk theme pack v1.0.0)",
  "pixelArt": true,
  "scale": 5,
  "canvas": {"w": 52, "h": 52},
  "anchor": {"x": 28, "baseline": 48},
  "contentBox": {"x": 12, "y": 26, "w": 36, "h": 22},
  "hitBoxes": {
    "default": {"x": 12, "y": 26, "w": 33, "h": 22},
    "wide": {"x": 8, "y": 18, "w": 44, "h": 31},
    "sleeping": {"x": 7, "y": 23, "w": 39, "h": 25},
    "byAnim": {
      "typing": {"x": 0, "y": 26, "w": 52, "h": 23},
      "conducting": {"x": 3, "y": 27, "w": 39, "h": 22},
      "react-drag": {"x": 12, "y": 6, "w": 37, "h": 26}
    },
    "wideAnims": ["idle-spout", "building", "music", "error", "happy", "notification", "carrying", "waking", "roam-hop", "react-double"],
    "sleepingAnims": ["sleeping"]
  },
  "animations": {
    "idle": {"sheet": "idle.png", "frameW": 180, "frameH": 120, "cols": 21,
             "box": {"x": 12, "y": 26, "w": 36, "h": 24}, "loop": true, "ms": 2400,
             "frames": [{"i": 0, "ms": 50}, {"i": 1, "ms": 50}, {"i": 2, "ms": 50}]}
  },
  "idlePool": {
    "everyMs": {"mean": 120000, "min": 45000, "max": 300000},
    "anims": [{"anim": "idle-look", "ms": 6800, "weight": 1}, {"anim": "idle-spout", "ms": 6400, "weight": 1}]
  },
  "states": {
    "idle": ["idle"], "thinking": ["thinking"], "working": ["typing"], "juggling": ["music"],
    "error": ["error"], "attention": ["happy"], "notification": ["notification"],
    "sweeping": ["compacting"], "carrying": ["carrying"],
    "sleeping": ["sleeping"], "waking": ["waking"]
  },
  "bonus": {},
  "tiers": {
    "working": [{"min": 3, "anim": "building"}, {"min": 2, "anim": "music"}, {"min": 1, "anim": "typing"}],
    "juggling": [{"min": 2, "anim": "conducting"}, {"min": 1, "anim": "music"}]
  },
  "timings": {
    "minDisplay": {"attention": 5200, "error": 4800, "sweeping": 5600, "notification": 3200,
                   "carrying": 3200, "working": 1000, "thinking": 1000},
    "autoReturn": {"attention": 5200, "error": 4800, "sweeping": 300000, "carrying": 3200},
    "wakeMs": 1500
  },
  "reactions": {"tapLeft": "react-left", "tapRight": "react-right",
                "tickle": "react-double", "drag": "react-drag"},
  "roam": {"anim": "roam-hop", "faces": "left"},
  "sleep": {"afterMs": 60000}
}
```

Field descriptions (fields added or changed relative to the spec are marked ★):

- ★ **`scale`**: the scale of the source image relative to logical pixels; always write it out. Store at 1x only if scaling back to 1x is lossless; otherwise keep the original scale.
  - Whale Girl is 1.
  - Deepy is 5: the body is drawn on half-pixels; breathing and squashing change in 1/5-pixel increments, so scaling back to 1x would lose detail.
- ★ **`anchor`**: `baseline` is the foot line, i.e. the bottom edge of the lowest opaque row of the body, placed at the top edge of the stance capsule; `x` is the body's horizontal center, and also the mirror axis.
  - Deepy is 48 and 28, not 48.5 and 27 as written in the Clawd theme. 48.5 is the centerline of the shadow; the shadow falls below the foot line and presses on the capsule as a contact shadow. 27.75 is the average of the centroids of the idle frames.
  - Whale Girl is 60 and 35.5.
- ★ **`cols`**: how many frames to place per row in one image; defaults to the frame count, i.e. a single-row horizontal strip. Constraints:
  - Neither side of each image may exceed 4096 physical pixels;
  - A decoded single animation segment is recommended not to exceed 8 MB. Deepy has 6 exceptions (8.8–12.9 MB), kept lossless at 5x;
  - Deepy has at most 68 frames per segment: at 5x, a single row is 17,680 pixels wide, which exceeds the texture limit of many GPUs. So keep 5x, use a grid layout (`cols`), and deduplicate.
- ★ **`box`**: each animation's frame cell is cropped only to the range where that animation actually has pixels; `box` is where the frame cell is pasted back onto the canvas (logical pixels). `frameW = box.w × scale`.
- **`frames`**: each item is `{i, ms}`, and `i` points to which cell in the image. Identical frames are stored only once and referenced repeatedly via `i`. Deepy is a uniform 20fps, and frames are held longer; deduplication saves quite a bit.
- ★ **`hitBoxes`**: the structure matches Clawd's classification: `default`, `wide`, and `sleeping` box types, plus `byAnim` for per-animation boxes, in logical pixels. The boxes for both packages are measured from the frames, not inherited from the theme:
  - For each frame, take only the largest connected region as the body; detached props such as thought clouds, Zzz, and music notes do not count;
  - Only cells that are the body for at least 25% of an animation count toward that animation's body box;
  - Animations that exceed `default` by a lot go into `wideAnims`; those too far from `default` or lifted up get individual boxes in `byAnim`;
  - The box looked up for each animation covers at least 90% of its body.
  - Lookup order: `byAnim` → `sleepingAnims` → `wideAnims` → `default`.
- ★ **`idlePool`**: random idle; it is an object:
  - `everyMs` is the interspersed-animation interval: average 120 seconds, minimum 45 seconds, maximum 300 seconds; counted only while idle and visible;
  - `anims` is the idle pool, and each item carries a duration and weight.
  - The base idle loop is in `states.idle[0]` and is not put into the pool.
  - Durations are all exactly 2 loops: Deepy's values match Clawd's `idleAnimations.duration`; Whale Girl's are calculated from the original page's loop duration.
- ★ **`bonus`**: when entering each non-idle state, roll an easter egg by `chance`; if it hits, play this segment first (`playMs` or one loop's duration), then return to that state's main animation. Idle micro-motions are managed by `idlePool` and do not go through `bonus`. If a package does not write `bonus` for a state and `states.<state>` still has other animations, pick one of them with 1/3 probability. Whale Girl's `smile-hearts` and `thumbs-up` are under attention, with probability 0.2; Deepy has no easter eggs, so write `{}`.
- ★ **`reactions`**: reaction name (`tapLeft`, `tapRight`, `tickle`, `annoyed`, `drag`, etc.) → animation name. Each reaction can have multiple animations; the cross-version syntax is "base name + number":
  - `"tickle": "a", "tickle2": "b", "tickle3": "c"`: the old App reads only the base name and ignores numbered keys, and still works; when the base name exists, the current App merges `tickle2`, `tickle3`... into `tickle` in order of appearance, randomly picking one for each playback (`reaction()` takes the first item; `reactionOutOf()` picks one).
  - When the base name does not exist, numbered keys remain as independent reactions (`reaction('tickle2')` is still readable) and are not silently dropped.
  - Arrays such as `"tickle": ["a", "b"]` are readable only inside the App; export and marketplace normalization both downgrade them to the numbered syntax above; arrays must not be used as a cross-version sharing format.
  - Places that need a fixed pose outside the state (such as `drag` while dragging) read only the first item.
  - An empty array is equivalent to not writing the reaction; no error. If any item in an array or numbered key is not an existing animation name, reject the entire package.
- ★ **`roam.faces`**: which way the art itself faces; takes `"left"`, `"right"`, or `"front"`. It replaces the ambiguous `flip`.
  - `left`, `right`: when walking in the opposite direction, mirror around `anchor.x`. Deepy's `roamFlipAssets: true` means the art faces left, so it is `left`.
  - `front`: front-facing, no mirroring. Whale Girl is `front`; mirroring would swap the sides of her hair flower and tail.
- **`timings`**:
  - Deepy's values match the Clawd theme, only removing notification's `autoReturn`.
  - Whale Girl's are converted from the held-loop counts in the original page's event table: error 1 loop, 1480ms; happy 2 loops, 3040ms; carrying 2 loops, 2240ms; waking 1 loop, 1880ms; notification 3 loops, 2640ms, only as `minDisplay`.
  - Whale Girl's compression animation in the original page is held until the next event and has no loop count written, so sweeping's `minDisplay` takes 1 loop, 1740ms.
  - notification does not set `autoReturn`; see §4.
  - working / thinking's 1000 is debounce; sweeping `autoReturn`'s 300000 is a safety upper limit; both packages are the same.
- **Fallbacks for omitted fields** (old packages and hand-written packages need not write all new fields):
  - States not written in `states` play `states.idle[0]`; when `tiers` is missing, play the state's main animation, without tiering;
  - When `bonus` is not written, that state has no easter egg (when `states.<state>` has a second animation, pick one of them with 1/3 probability); when `idlePool` is not written, idle micro-motions take animations from the second one onward in `states.idle`;
  - When a `reactions` key is not written, the corresponding tap is silently skipped, with no error and no crash; when `hitBoxes` is not written, use `contentBox` as the hit area; when `timings` is not written, use the default durations.
- State names always use Clawd's. Animation names use the package's own: Whale Girl's reactions are called `poke-left`, `poke-right`, `tickle`, `drag`, and roaming is called `swim`.
- `author`, `license`, and `source` must be filled in truthfully and are displayed as-is at the bottom of the pet page; see §9. Both are KH Go-TUI mascots; for author and license, see `ASSETS.md` in the repository root.

### 3.3 Runtime loading

- The App decodes only the current segment at a time, plus the resident `states.idle[0]`; the rest are decoded on demand, with an LRU cache of at most 2 segments. Decoding all of Deepy takes about 139 MB, so the whole package cannot be predecoded.
- The floating window decodes with downsampling according to the display size on the Kotlin side; for example, Deepy is downsampled to 2 pixels per logical pixel, reducing the largest segment from 12.9 MB to about 2.1 MB.
- The Flutter side and the Kotlin side read the same `app/assets/pets/<id>/`; Kotlin reads from the APK's `flutter_assets`.

### 3.4 Two asset sets

| | Deepy Little Whale | Whale Girl |
|---|---|---|
| Source | Clawd theme: 20 APNG segments, 260×260, exported at 5x, 20fps with a uniform 50ms per frame, 894 frames total (825 cells after dedup); plus 1 SVG, unused | 22 segments at 1x horizontal strips, single frame 69×66, per-frame durations vary, 268 frames total (250 cells after dedup); plus an 8x GIF and layered source images |
| Canvas, anchor | 52×52; scale 5; anchor x 28, baseline 48; contentBox (12, 26, 36, 22) | 69×66; scale 1; anchor x 35.5, baseline 60; contentBox (12, 12, 52, 49) |
| Semi-transparency | The shadow is truly semi-transparent, 22% opaque, falling 2 logical pixels below the foot line | Pure pixels, no semi-transparency |
| Idle | idle loop; idle-look and idle-spout go into `idlePool` (does not use idle-follow.svg) | Same as left |
| Roaming | roam-hop, art faces left | swim, front-facing |
| Easter eggs | None | smile-hearts, thumbs-up |
| Package size | Approx. 422 KB | Approx. 57 KB |

### 3.5 Codex Pet Import Mapping (C901)

Codex Pet zip reuses `PetLibrary.install`; only when there is no `pack.json` does it recognize `pet.json` in a unique top level or one-level folder. Without a version number, assume v1; the v1 atlas is 1536×1872, default 8 columns × 9 rows, each cell 192×208; the v2 atlas is 1536×2288, fixed 8 columns × 11 rows. Read local PNG or static WebP; convert WebP to PNG while preserving the original pixel grid. The conversion result generates schema 1 according to the table below, with `pixelArt: false` and `scale: 1`, then goes through the same complete validation as a normal pack.

| Our state or reaction | Codex row |
|---|---|
| idle | idle |
| thinking | waiting |
| working (all tiers) | running |
| juggling | running |
| notification | waiting |
| attention | review |
| error | failed |
| sweeping, carrying | running |
| sleeping | idle (stays on the first frame) |
| waking | jumping |
| roam | running-right; the current runtime mirrors the same track to the left and has not selected an independent running-left |
| tapLeft, tapRight | waving |
| tickle | jumping |
| drag | running-right; the current runtime has no entry point for switching tracks based on drag direction |

Conversion preserves Codex's default per-frame durations and track aliases. v1 can override animations, frame grids, and a restricted fps, but the atlas dimensions must match exactly; v2 custom grids/animations are rejected. The extra look row in v2 is not bound; sleeping uses idle's first frame, and KH Go loops in persistent states, which differs from Codex playing non-idle three rounds before returning to idle. Each of these losses is written to `codexImport.warnings`, and the source image digest is written to `codexImport.sourceSha256` for the mainline import result page to display; no upload or network image fetching occurs. Author, license, and source are kept in their original fields; missing values are only hints, and public publishability is not inferred.

Importing a Clawd theme zip goes through the pet pack conversion tool (`app/tool/make_pet_pack.py`); before running on mobile, it is necessary to first determine how APNG and GIF are decoded.

### 3.6 Importing Your Own Pet Pack (Done)

The last slot in the pet settings selector is "Import", which accepts schema 1 or the aforementioned Codex Pet zip. The implementation is in `app/lib/pets/pet_library.dart`.

- **zip structure**: `pack.json` is placed at the top level of the zip, or in a one-level folder, and the candidate must be unique; when a Schema-1 manifest is present, it takes precedence, and a bad pack does not fall back to a Codex manifest present at the same time. Reject path traversal, duplicate file names and Unicode 15 NFC/full-casefold alias conflicts, encryption, links/non-regular files, and overlapping ZIP entries; do not extract directly by archive path. Keep only the manifest and the images it references. The archive compressed size and declared uncompressed size must each not exceed 64 MiB, with at most 256 entries, and actual member extraction is also subject to the quota.
- **Checks**:
  - JSON must be strict UTF-8; reject duplicate keys after unescaping, lone surrogate code points, non-finite numbers, and excessively deep nesting; then pass through `PetPack.parse`, using the same parsing as built-in pets.
  - Then pass through the stricter parsing used by the floating window (`PetPack.kt`): `scale`, `canvas`, frame cell width/height, `cols`, and each frame's `i` and `ms` must be integers; `frames` must not contain items with missing fields (the App skips them, while the floating window rejects the entire pack); `frameW` and `frameH` must exactly equal the truncated value of `box × scale` under Kotlin Float32 arithmetic. Follow the limits from c76c0db2: scale/frame cell/cols at most 4096; canvas and frame i/ms at most 2³⁰.
  - Sprite sheet images must be PNG file names tiled at the same level, must not contain paths, and must not start with `.`.
  - Each image must be no more than 4096 pixels per side, no more than 16 MB after decoding, and no more than 8 MB compressed.
  - PNG must be fully read once: valid and ordered IHDR/PLTE/tRNS, all CRCs, consecutive IDAT, exact zlib EOF/Adler32, and Adam7 or normal scanline lengths and filter values must all pass; reject APNG, unknown critical chunks, and trailing data. Ancillary compressed metadata has a separate decompression budget. Finally, use the actual pixel decoder to validate the chunks needed for rendering, while still retaining the original verified PNG bytes. Truncated/corrupt images will not replace an existing pet.
  - Every frame of each animation must fall within the image.
  - The whole pack may contain at most 64 images, totaling no more than 48 MB.
- **Storage**: install to `<app support directory>/pets/user-<id>/` and rewrite the `id` in pack.json to this value; write `scale` and `pixelArt` explicitly according to how the App reads them (the floating window requires `scale`; when `pixelArt` is missing, the two sides have opposite defaults). On Android this is `files/pets/<id>/`; the floating window (`sourceFor` in `PetSprites.kt`) reads from here when it cannot find the pet in APK resources, so the App and the floating window see the same pet.
- **id**: if the `id` in pack.json is itself a valid folder name (lowercase letters, digits, `-`, no more than 48 characters), keep it as-is; if it already has the `user-` prefix, do not add it again; otherwise convert it to a valid folder name and append the first 8 characters of the SHA-256 of the original id. Thus "kitten" and "puppy", `my cat` and `my-cat`, are two different pets. Importing the same id again is still the same pet.
- **Installation method**: first write into `.staging-*`, rename the old directory to `.old-<time>-<id>`, rename the new directory into place, then delete the old directory; if the id is the same, overwrite it with the new version. Failure to delete the old directory does not count as an import failure. Install, delete, list, and read do only one thing at a time.
- **Interruption recovery**: clean up before each list or read: if `.old-*` exists but the official directory does not, it means the process was killed halfway through the swap; rename the old one back. If the official directory exists, it means the swap completed; delete `.old-*`. Delete `.staging-*` and `.trash-*` directly. When renaming back, notify the floating window to re-read, so it does not read at the moment the pet is absent and record it as a bad pack.
- **Loading**: `PetPack.dir` points to this directory, and `PetSheets` decodes from files. When re-importing or deleting, call `PetSheets.forget` to clear the old decode cache; old images being decoded are invalidated and will not be written back to the cache. At the same time, notify the floating window via `reloadPack`; it caches only by id and size, so without notification it will keep showing the old image.
- **Deletion**: long-press an imported pet in the selector. If the deleted pet is exactly the currently selected one, switch back to the default pet. Deletion first backs up this pet's `.old-*`, then renames the directory itself to `.trash-*` and moves it away (if the backup were kept, the next cleanup would treat it as a pet whose swap was interrupted and restore it). On failure, the pet remains intact, the selection state is restored, and "Could not delete" is shown. Temporarily switching to the default pet during deletion and switching back after failure do not count as the user's own selection; "Hide for 1 hour" remains unchanged. If this pet is selected again during deletion, switch to the default pet after deletion completes. When the floating window receives `reloadPack`, it also drops the cache for this pet even if it is not being displayed, and the live activity pet avatar cache is invalidated as well.
- **Author and license**: the bottom of the pet page displays the pack's `author · license` as-is (§9).
- **Shared entry point**: Codex Pet import (§3.5) and marketplace downloads both call `PetLibrary.install`. Conversion warnings are already stored in the manifest; the mainline is responsible for displaying them on the result page; cache invalidation and `reloadPack` keep the existing flow. Marketplace-normalized outputs must also pass the current App import gate and cannot merely satisfy the rounding rules of the old low-level parser.

### 3.7 Compatibility Conventions for Player-Made Packs

Pet packs circulate across App versions (marketplace downloads, exported shares, old phones). The following conventions ensure older App versions do not reject an entire pack because of a newer format:

- **Unknown fields are ignored.** Parsing reads only recognized fields; the rest (author comments, keys from other formats, future extensions) do not affect loading and are dropped on export. The App and the floating window read the same pack; the import gate performs stricter checks (integers, frame cell dimensions, etc.) but also does not reject because of extra fields.
- **The cross-version format of `reactions` is "base name + number".** `"tickle": "a", "tickle2": "b", "tickle3": "c"`: older versions play only the base name and ignore numbered keys; the current App merges them into a list and picks randomly. In the future, add candidates only by appending numbers and leaving the base name unchanged, so older versions can still run.
- **Arrays are not suitable for cross-version sharing.** `"tickle": ["a", "b"]` is readable only within the current App; exporting to the marketplace and marketplace normalization both downgrade it to the numbered form. Handwritten or tool-generated packs intended for sharing should directly use the numbered form.
- **Numbers are merged only when the base name exists.** A standalone `tickle2` (without `tickle`) is kept as an independent reaction name instead of being silently dropped, so incorrectly numbered packs reveal the problem.
- **Missing fields have deterministic fallbacks.** A missing state plays idle, a missing `tiers` means no tiering, and a missing `reactions` key skips that gesture; see the end of §3.2. Older packs are not rejected because of omitted fields.

### 3.8 Asset Conversion Tool (2026-11-15)

app/tool/pet_theme_convert.py converts assets into a schema 1 pet pack, auto-detecting by directory contents:

- clawd-on-desk theme: theme.json + APNG; the CSS/SVG for idle/roam/drag is rasterized by pet_svg_frames.py;
  states, tiers, idleAnimations, reactions, timings are all derived from theme.json.
- Images: GIF / APNG / WebP / PNG, one animation per file; file names are matched to states by Chinese and English keywords (idle, thinking,
  working, error, done, sleep, walk, poke, drag, tickle, etc.); anything unrecognized goes into the idle sideshow.
- Frame directories (walk/01.png) and Aseprite JSON exports (split into animations by frameTags); a single image becomes a static idle.

    python3 tool/pet_theme_convert.py --input DIR --out DIR [--id ID] [--input-name NAME] [--source URL] [--crisp]
    python3 -I tool/test_pet_theme_convert.py

The skill app/assets/skills/pet-theme/ is installed along with the App (the script is a copy of app/tool; tests check consistency),
and the pet page's "Let AI make a pet" fills /pet-theme into a new conversation.

Two fixed decisions (read §5 Rendering before changing them):

- **Pixel art stays at its original size and is drawn sharp; other assets use 144×144, pixelArt: false**. Small images and hard-edged assets go through pixel-art
  integer scaling at their original size; assets with sub-pixel movement or anti-aliasing (the clawd theme is exported at 12x) scaled down to 2x and then integer-scaled will "stay still for a few frames then
  jump a notch", so use a 144 canvas + area averaging + smooth interpolation (centroid second-order difference 1.609%, 288 source 1.610%, 91% of distinct frames retained). --crisp forces the former.
- **tickle2 / tickle3 are numbered rather than an array**: older App versions read only tickle and ignore numbered keys; the new version merges them into a candidate list, so one pack
  works for both old and new.

Known limitations: the clawd theme only takes the main file per tier (the files variants in tiers are not exported); the SVG CSS keyframe parameters are hard-coded in
pet_svg_frames.py; a whole sprite sheet must be split into frames first or exported as Aseprite JSON.

## 4. State reduction `PetMood`

`PetMood` is a pure Dart function, implemented only once and unit-testable. The Kotlin side of the floating window only receives the reduced result and does not reimplement it.

### 4.1 Inputs and scope

Inputs: runtime snapshots of all conversations on all hosts, including `runActivityOf`, pending confirmations, the `AlertKind` event stream, subagent count, and compaction state; plus the conversation currently being viewed and the time of the most recent touch.

**Whichever one it sits on, it speaks for that one:**

| Where the pet is | Base state taken from |
|---|---|
| On the activity bar, indicating the current conversation is running | Current conversation (takes over the whale tail, must match the activity bar) |
| On the input box, indicating the current conversation is idle | Global: the highest priority among all conversations |
| Floating window | Global |

Tiers are always counted globally. Bubbles are not scope-limited: events from any conversation can raise a bubble; see §2.6 for the rules.

### 4.2 Signals to states

| Pet state | Our signal | Type |
|---|---|---|
| idle | No running turn within scope | Continuous |
| thinking | `ActivityKind` is waiting or thinking, or retrying | Continuous |
| working | `ActivityKind` is tool or writing. Tiered by the number of running conversations globally: 1, 2, 3 or more | Continuous |
| juggling | Subagents are running. Tiered by subagent count: 1, 2 or more | Continuous |
| sweeping | Compaction in progress | Continuous, with a 300-second `autoReturn` fallback |
| notification | There are items pending confirmation or answer (approval, question) | **Continuous until resolved** |
| attention | `AlertKind.done`, and the same conversation has not started a new round within 1.5 seconds | One-shot |
| error | `AlertKind.failed` | One-shot |
| carrying | Importing a pet pack: during `UserPetsController.import()` (also resets if the import fails) | One-shot |
| sleeping | Idle, and no touch for 60 seconds | Continuous |
| waking | Touched while asleep or an event arrives | One-shot, `wakeMs` |
| roam | Triggered randomly during idle | One-shot |

The following situations do not change state: `ActivityKind.stopping` keeps the current state; `AlertKind.stopped` quietly returns to idle, neither celebrating nor reporting an error; compression completion does not celebrate; a disconnected connection or engine restart does not enter error.

### 4.3 Priority and Duration

- **Priority** follows Clawd: error 8 > notification 7 > sweeping 6 > attention 5 > carrying 4 = juggling 4 > working 3 > thinking 2 > idle 1 = roam 1 > sleeping 0. When multiple conversations merge, take the highest; on a tie, take the one that occurred most recently.
- **One-shot states**: display at least `minDisplay`; after `autoReturn`, return to the current continuous state. A new lower-priority state cannot interrupt a higher-priority one-shot state.
- **Completion debounce**: the done event is held first; if the same conversation starts a new round within 1.5 seconds, discard it; only if not, promote it to attention. This way, when the target continues running, it does not drop confetti every round. dsh-pet and Clawd both handle this case separately.
- **Busy tier**: tier upgrades take effect immediately; downgrades wait until the tier stays below the current tier for 5 seconds. When switching between thinking and working, each displays at least `minDisplay`; for Deepy it is 1 second.
- **Interaction reaction**: temporarily play on top of idle, thinking, working, juggling, sleeping, then return to the original state after playing; while asleep, play waking first. In the notification state, a single tap changes to 'go take a look', see §2.5.

### 4.4 Output

`PetMood`'s output includes:

- `state`: state enum;
- `tier`: tier;
- `bubble?`: bubble, including kind, title, target conversation, and merged count;
- `target?`: the most relevant conversation, used when the floating window is clicked.

For specific types, see `app/lib/pets/pet_overlay_bridge.dart`. The channel `dsh/pet_overlay` pushes content in the form `{state, tier, bubble?, target?, packId, size, quiet}`.

## 5. Rendering

- **Pixel-art packs** (`pixelArt: true` and `scale: 1`): nearest-neighbor sampling, `FilterQuality.none`, drawn with integer `k` per §2.10, top-left aligned to physical pixels.
- **High-scale packs** (`scale > 1` or `pixelArt: false`): use `FilterQuality.medium`; `k` does not need to be an integer, but the anchor point still aligns to physical pixels.
- **Transition when changing animations** (2026-11-20): packs with `pixelArt: false` fade from the frame where the previous animation stopped into the new animation over 180ms (Dart's `petBlend`, Kotlin `PetView`'s `BLEND_MS`). The two are composited in the same layer as `old × (1 − t) + new × t`; the body does not become transparent midway. Pixel-art packs still switch directly; fading would blur hard edges. Do not fade when changing pets, when system animations are off, when paused, or when only the first frame is displayed. When a longer transition is needed (a hand reaching up from the bottom edge, lying down), write a `bonus` segment for that state in the pack with `chance: 1`; when entering the state, play it first, then connect to the loop.
- Use `CustomPainter` or `RawImage` to draw the current frame; redraw only when the frame number changes, not every vsync; during the 180ms fade, redraw every frame.
- Isolate the pet's subtree with `RepaintBoundary`; when the pet moves, the chat list must not redraw along with it.
- Do not outline or recolor the pet in either light or dark theme. Bubbles use the existing glass surface tokens and follow the App font size.

## 6. Floating Window (Kotlin) Technical Specification

### 6.1 Window

| Item | Specification |
|---|---|
| Type | Default to `TYPE_APPLICATION_OVERLAY`, requires `SYSTEM_ALERT_WINDOW`. When the user has enabled the accessibility service for phone control, reuse `TYPE_ACCESSIBILITY_OVERLAY`; no extra permission needed |
| Accessibility host | API 30+ derives an independent display/window context from the connected service, with the current connection providing the overlay token. After an add failure, cool down for 60 seconds; a change of service instance allows retry; during cooldown, fall back to the app overlay only when `canDrawOverlays` explicitly permits it. If delayed removal is still not complete, wait by polling; do not spin in the next frame callback |
| Flags | `FLAG_NOT_FOCUSABLE`, `FLAG_LAYOUT_NO_LIMITS`; **do not add** `FLAG_NOT_TOUCHABLE` |
| Size | Normally the window equals the pet's `hitBoxes.wide` unioned with the frame box of the first idle animation, then multiplied by `k`; it is not the whole canvas, much less the full screen. The hit box measures the body and would miss the bottom row of the idle image (the whale girl's outline, Deepy's shadow), so the frame box must be unioned in. Content beyond the normal window is not clipped; see the 'Lifted' and 'Content beyond the normal window' rows |
| Lifted | While dragging, the pet switches to the `drag` reaction pose and the whole body is lifted: Deepy's `react-drag` body reaches y 4.4, 13.6 art pixels above the top edge of the wide hit box, about 52 physical pixels at standard size, so the normal window would cut off half the body. Therefore, when the press starts the drag, the window grows once to 'normal window ∪ drag frame box'; after release, switch back to the normal image and then shrink back; if that segment's image needs to be decoded again, wait for the new image to appear before shrinking. Growth and shrink both use the normal window's top-left corner as the origin; the pet does not move on screen. During dragging, ensure the entire grown window stays within the screen and within the status bar and navigation bar; on release, snapping is still calculated from the position the finger moved the normal window to; the rules are unchanged. See `PetFrames.kt` for the implementation |
| Content beyond the normal window | For any animation the floating window will play (animations and tiers for each state, easter eggs, the idle pool, tap reactions; except roaming — the floating window does not roam), when the frame box exceeds the normal window, the window temporarily grows during playback to 'normal window ∪ that segment's frame box'; when switching to another image, it shrinks back, with the same origin and the pet not moving. The frame box itself is already cropped only to the range where all frames of that animation actually have pixels (§3.2's `box`; Deepy is a 5x image, rounded to logical pixels, at most less than 1 art pixel extra), so what grows out is exactly that image itself. Take the union and grow only in the directions that exceed: Deepy's typing grows only 8 art pixels to the left and 1 upward; thinking's thought cloud grows 12 upward and 8 to the left; conducting grows 18 upward and 7 to the left; the whale girl's thinking grows 11 upward and 3 to the right; conducting grows 11 upward, 10 to the left, and 4 to the right. Before 2026-11-01, only the first segment of attention, waking, and working did this; the rest were clipped to the normal window. At standard size and dpr 2.75: Deepy's thinking was clipped 45 physical pixels above and 31 on the left; music (1 subagent) 32 above and 24 left; conducting (2 or more) 72 above and 28 left; the whale girl's thinking 22 above and 6 right; conducting 22 above, 20 left, and 8 right. When snapping, reserve space according to 'normal window ∪ all grown windows', so the grown window stays on screen at any snap position without pressing on the status bar or navigation bar. Cost one: more space is reserved at edges — Deepy stays about 8 art pixels farther from the left edge and about 18 lower from the top (originally 14); the whale girl stays 10 farther from the left, 4 farther from the right, and 11 lower from the top (originally 5, 0, 8). Cost two: the transparent parts that grow out still block taps on the app below during playback; thinking, juggling, notification, and sleeping can all last a long time, so grow only in the directions and range needed by that image, not to the maximum bounding box of all animations. See `PetFrames.kt` for the implementation; `PetFramesTest` decodes PNGs to verify the opaque pixels of every frame of every animation in every built-in pack |
| Hit testing | Touches recognize only the body: the normal window unioned with the current animation's hit box (§3.2's `hitBoxes`, same rule as the chat page's `hitBoxFor`: `byAnim` → `sleepingAnims` → `wideAnims` → `default`). The rest of the grown window (thought cloud, Zzz, musical notes, the part that rises above the normal window when jumping) is drawn but not recognized; a touch starting there does nothing: that tap would not have reached the app below anyway (the window took it), and the intent is most likely to tap a button below, so it should not turn into opening a conversation. Deepy typing's computer is in its `byAnim` box and can still be tapped and dragged as usual; the part of happy and waking that rises above the normal window does not count as a hit, just like on the chat page (the chat page also uses that animation's hit box and does not follow the jump). See `PetFrames.hit` for the implementation |
| Movement | The window position is moved only by us: during dragging, each touch event computes the position directly from the finger; on release, snapping uses its own animation. When the window's size and position change together in the same layout pass (grow on lift, shrink on release, growing for the three animation segments), the system by default adds about a 0.4-second move animation and ignores subsequent position updates during it: after lifting, the pet can lag up to 220 pixels and 440 ms behind the finger, then jump over. So turn it off for every floating window: from API 34, `setCanPlayMoveAnimation(false)`; on earlier systems, set the same private flag `PRIVATE_FLAG_NO_MOVE_ANIMATION` |
| Pass-through | No pixel-level pass-through. From Android 12, for an untrusted floating window with `FLAG_NOT_TOUCHABLE`, if the window alpha is higher than `InputManager.getMaximumObscuringOpacityForTouch()` (default 0.8), the system blocks touches that fall through it, and the pet cannot be made semi-transparent. So the window must be made small, and all touches within the window are handled by us. Also because of this, the window cannot be enlarged from the start to the maximum bounding box of all poses: transparent parts would still block taps on the app below, and neither limiting the touchable area nor splitting into two windows avoids it (the determination looks at the window frame, not the touchable area). Grow temporarily only while dragging (the finger is already on the pet) and while 'content beyond the normal window' is playing, and only in the directions needed. A separate non-touchable window dedicated to drawing the overflow was also investigated (2026-11-01): the accessibility host's `TYPE_ACCESSIBILITY_OVERLAY` is a trusted window and is not subject to this restriction; but for `TYPE_APPLICATION_OVERLAY` to let touches pass through, that window's alpha can only be 0.8, and thought clouds and props crossing the normal window edge would show a light/dark seam at the edge, and the two windows would need to move in frame-by-frame sync during dragging and snap sliding. So it was not adopted |
| Bubble | Open a separate small window; it can be tapped and is removed when collapsed |
| Animation | Driven by `Choreographer`, but call `invalidate` only when the frame number changes |

### 6.2 Power Saving

- When the screen turns off, idle dimming occurs, or the App returns to the foreground, stop drawing completely (except for the 0.4-second fade-out of the dimming itself).
- In standby, do not save power by lowering the frame rate, because lowering the frame rate makes motion stutter. Instead, stay on a still frame and play one full idle micro-animation every 8 to 15 seconds.
- When there is an event, play at normal speed.
- Automatically collapse after 5 minutes of inactivity, see §2.7.

### 6.3 Process and Foreground Service

- The Flutter engine is cached and is not destroyed with the Activity (`MainActivity.shouldDestroyEngineWithHost = false`). So as long as the process is alive, `PetMood` is running.
- When the local engine is running, the floating window is attached to `DshService`. When only connecting to a remote host, use the floating window's own foreground service, with type `specialUse` (the manifest already declares `FOREGROUND_SERVICE_SPECIAL_USE`).
- The current `targetSdk` is 28. Android 15's tightening of "starting foreground services in the background via SAW" takes effect by target; it is not affected for now, but when raising target in the future, the floating window must be made visible first. Note this in the target upgrade checklist in `docs/architecture.md`.

### 6.4 Permission guidance

1. When the user turns on "Show outside App": if the accessibility service is already enabled, use the accessibility floating window directly and do not request permission again; otherwise jump to `ACTION_MANAGE_OVERLAY_PERMISSION`.
2. On devices running Android 13 or later where the app was sideloaded from a browser or file manager: the floating window is a "restricted setting", explicitly included in the Android 15 CDD. Follow the restricted settings guidance: first open the app info page and allow restricted settings.
3. vivo and OriginOS have their own floating window switch, which is off by default. On some models, `ACTION_MANAGE_OVERLAY_PERMISSION` only opens the main list; verify the entry location on a real device. On older systems, `canDrawOverlays()` is unreliable; determine authorization by whether `addView` succeeds. If it is not enabled, stay on the guidance page and do not report an error.
4. When denied, the switch reverts to off; the row on the pet page shows "Not authorized"; tapping it starts the guidance again.
5. vivo and Xiaomi also have a "background pop-up interface" permission. A single tap on the floating window to launch an Activity may be blocked; if blocked, fall back to sending a tappable notification, following `SystemActions.kt:263-268`.

## 7. Privacy and cost

- The pet does not proactively call the model or connect to the network independently. Titles pass through `secret_mask` first; only after a user-initiated "Ask" completes does it show the beginning of the reply. For approvals and single-choice questions, display the required content in full per §14.
- The pet only adds an unsent "Ask" draft (App-private preferences) and these settings: which pet is selected, size, position ratio, floating window position, several switches, and the expiration time for "Hide" and "Don't show today".

## 8. Copy

| Location | Copy |
|---|---|
| Bubble | Done · Error · Waiting for your confirmation · Waiting for your answer · Title · Done · 3 conversations done |
| Long-press menu (in App) | Change pet · Hide for 1 hour · Pet settings |
| Long-press half wheel (floating window) | Ask · Screenshot and ask KH Go-Go · New conversation · Stop current task (running) · Switch host (multiple) · Don't show again today · Pet settings |
| Pet page | Pet · Size (Small / Standard / Large / Custom) · Quiet mode · Show outside App (Show when there's something / Always show) · Not authorized |

- Do not write explanatory paragraphs, do not add exclamation marks, do not use emoji, do not act cute, and do not write nagging or guilt-inducing language.
- The quiet mode description takes only one line: "Only animate, no bubbles".

## 9. Assets and licenses

- See `ASSETS.md` in the repository root for the authors and licenses of the two pets. Fill in `author`, `license`, and `source` in `pack.json` truthfully, display them as-is at the bottom of the pet page, and note "unofficial".
- dsh-pet assets must not be used commercially and must not be bundled into the App.

## 10. Files involved

Besides the pet's own code, the rules in this document will also change these files:

| File | What changes |
|---|---|
| `app/lib/state/notify_state.dart` | Add `pet` to `AlertDelivery`; `deliveryFor` reads whether the pet is visible |
| `app/lib/ui/notify/chat_alert_host.dart` | When going through `pet`, no longer insert a banner |
| `app/lib/ui/chat/chat_list.dart` | Add the pet height to the list's bottom padding; report the rectangle of the "Back to bottom" button as a no-go zone |
| `app/lib/ui/chat/empty_state.dart` | Hide the static whale tail when the pet is enabled |
| `app/lib/ui/chat/widgets/activity_strip.dart` | When taken over, collapse the whale tail's position and keep left and right padding symmetric |
| `app/android/.../notify/ChatNotifier.kt` | When the floating window is visible, silence done and failed notifications (not yet implemented; see §12 item 5) |

## 11. Acceptance

- **Reducer** unit tests must cover:
  - every row of §4.2;
  - priority merging;
  - completion debounce (do not celebrate on continuation rounds);
  - upgrade immediately, downgrade delayed by 5 seconds;
  - minimum display and automatic fallback for one-shot states;
  - notification persists until handled;
  - stopped does not celebrate;
  - position scope: on the activity strip, look at the current conversation; on the input box, look at the global state.
- **Position geometry tests**:
  - the error between the foot line and the top edge of the capsule must not exceed 0.5 logical pixels, and this must hold for every frame during the keyboard-rise animation;
  - snapping is correct after dragging;
  - dragging into the no-go zone pushes it out;
  - taps outside the hit box can reach the input box, buttons, and list;
  - the pet does not consume touches when a popup layer is open.
- **Sharpness**: screenshot and zoom in at devicePixelRatio 2.0, 2.625, 2.75, 3.0, and 3.5; every art pixel must be an equal-width integer number of physical pixels, with no blurry edges.
- **Alerts**:
  - when the app is in the foreground on the chat page and the pet is visible, other conversations finishing only show a pet bubble, not a banner;
  - in quiet mode and when the pet is hidden, fall back to the banner;
  - the conversation currently being viewed does not show a bubble.
- **Floating window**: run through each of the following cases in Kotlin JVM tests and on the emulator:
  - permission denied;
  - screen off;
  - App returns to the foreground;
  - only the foreground service remains in the process;
  - hidden by `setHideOverlayWindows`;
  - fades when idle;
  - dragged to the "×" to close;
  - automatically collapses after 5 minutes;
  - at the same size tier, the pet's body height in the floating window matches the chat page (two pets × small/standard/large × dpr 2.0/2.625/2.75/3.0/3.5);
  - for every built-in pack, every animation segment the floating window plays, and every frame, the opaque pixels are inside the window at the time it plays and within the area reserved by snapping (verified by decoding PNGs in JVM tests); the hit area does not exceed the normal window and the hit box of the current animation.
- **Performance**: when the pet is idle, the chat page must not repaint every frame because of the pet; when the floating window is idle, the number of repaints per minute must match the cadence in §6.2.
- **Real device**: accept on a real vivo device.

## 12. Changes relative to the 2026-10-25 spec

| # | Change | Reason | Affected parts |
|---|---|---|---|
| 1 | Integer multiples are calculated in **physical pixels**, and positions are aligned to physical pixels; sizes are divided into three tiers—small, standard, and large—by body height | At a device pixel ratio of 2.75, an integer multiple calculated in logical pixels lands on physical pixels as 5.5×, making pixels uneven in width and causing edges to flicker | Chat page, floating window |
| 2 | Add `cols` so frames can be arranged in a grid. Each image side must not exceed 4096 pixels, and a single animation segment after decoding is recommended to stay under 8 MB (except Deepy's 6 segments; in the App only the current segment plus the resident idle are decoded, with at most 2 segments cached; the floating window decodes with downsampling), decoding on demand | When Deepy keeps 5×, a single-row strip is 17,680 pixels wide, and one segment decodes to about 18 MB | Pet packs, chat page, floating window |
| 3 | When the pet stands on the activity strip, it speaks for the current conversation; when on the input box and in the floating window, it looks at the global state | The spec does not say which conversation the pet reflects. Taking over the whale tail requires consistency with the activity strip | Chat page |
| 4 | When the pet is visible, bubbles **replace** the existing glass banner; the conversation currently being viewed does not show a bubble | The existing foreground banner and the pet bubble would each alert once for the same event | Chat page, and notify_state |
| 5 | When the floating window is visible, done and failed system notifications become silent (`ResultSilence`; the spec says "send as usual, do not reduce") | A floating window bubble plus a system banner would again alert twice for the same event. The count is not reduced; it just does not pop a banner or make a sound | Floating window |
| 6 | Completion debounce of 1.5 seconds; stopped does not celebrate; upgrades are immediate and downgrades are delayed by 5 seconds | When the goal continues, confetti is emitted every round; the spec only says not to jump back and forth within 5 seconds | Chat page |
| 7 | notification is a persistent state until handled, and no longer automatically falls back | Clawd also locks notification while there is a permission request. Something waiting for you cannot be treated as if it never happened after 3 seconds | Chat page, pet packs (notification does not write `autoReturn`) |
| 8 | By default it stands at the left 1/4 position; the "Back to bottom" button is a no-go zone; the pet yields when a popup layer is open; the bottom of the list reserves height for the pet; it does not roam while the input box has focus; roaming averages once every 2 minutes | The spec did not account for the "Back to bottom" button and capsule in the lower right, and the pet can also cover the last line of body text | Chat page, and chat_list |
| 9 | Follow the capsule using `LayerLink`, not by reading `GlobalKey` every frame | During the keyboard animation it would lag by one frame, and the feet would leave the capsule edge | Chat page |
| 10 | The floating window equals the wide hit box and does not pass through touches; bubbles open their own window; when idle it fades in place instead of half-hiding off-screen (10-30 owner: half-hiding looks like being cut in half); drag to the "×" at the bottom to close; the floating window does not roam | Android 12's touch pass-through rules for untrusted floating windows; Clawd's mini mode and the common approach for floating balls | Floating window |
| 11 | Power saving does not rely on lowering the frame rate, but on a still frame plus playing an idle action every 8 to 15 seconds | Lowering the frame rate makes animations stutter, while a still frame costs almost nothing | Floating window |
| 12 | Define "most relevant conversation", computed in Dart and pushed to Kotlin with the state (add `target` to the channel) | The spec only says "most relevant" without defining it | Chat page, floating window |
| 13 | The initial version only shows titles; the explicit interaction extension from 2026-10-30 is in §14. Titles still pass through `secret_mask`, and the pet does not proactively call the model | The floating window is visible over other Apps and during screenshots and screen recordings; tapping once on the floating window to approve carries clickjacking risk; dsh-pet's chatter is a counterexample | Chat page, floating window |
| 14 | Add `hitBoxes`, `idlePool`, `bonus`, `roam.faces`, `scale`, and `cols` to pack.json | The spec requires "the hit area only counts the body" but has no hit box field; the meaning of `flip` is unclear; there is nowhere to put the whale girl's easter egg animation | Pet packs, chat page, floating window |
| 15 | When reduced motion is on, stop at the first frame and teleport; bubbles carry `liveRegion` | The spec does not say. After bubbles replace banners, the banner's original accessibility must be preserved | Chat page |
| 16 | Tickling is changed to 3 taps within 1.1 seconds | Matches the whale girl's original page; 4 taps on a small target is too hard | Chat page |
| 17 | Hide the static whale tail in the empty state when the pet is enabled | One mascot per screen | empty_state |
| 18 | Asset licenses must be filled in truthfully | See `ASSETS.md` | Pet packs |
| 19 | Align the floating window's `k` value by value with the App's `petDevicePixels`: pixel-art packs (including Deepy with scale > 1) always use integers, and small, standard, and large must differ by at least 1 each (2026-11-01, fixing "the whale girl in the floating window is especially small") | The floating window previously rounded only once, and only rounded for scale = 1: the whale girl's "large" was only 2/3 of the App's at dpr 1.84–3.06, and "standard" was only half at dpr < 2.45; Deepy was also 5–12% smaller. The document has always said "the floating window and the App use the same tier" | Floating window |
| 20 | Every animation segment is drawn in full in the overlay: for animations whose frame grid extends beyond the normal window, the window grows during playback to 'normal window ∪ that segment's frame grid', no longer limited to happy, waking, and typing; touch only recognizes the normal window and the current animation's hit box (2026-11-01, fixes 'subagent and thinking images not fully displayed outside the app') | §6.1 originally accepted 'crop the effects for other states', which resulted in juggling notes and props and thinking's thought cloud being cropped significantly (18 art pixels above Deepy's conducting). Growing the window with the visuals and only in the directions needed is a compromise between full display and blocking less of the app below; a separate non-touchable window for the overflow can only be drawn at 80% opacity on the app overlay, so it was not adopted | Overlay |
| 21 | 2026-11-14: each `reactions` reaction can have multiple animations: cross-version uses 'base name + index' notation (`tickle`, `tickle2`...), the array is readable only inside the app; one is randomly selected each playback. `bonus` is generalized from applying only to attention to all non-idle states; if clicked 6 times within 1.1 seconds and the pack has `annoyed`, plays 'annoyed' and clears the count; `carrying` is wired to real import (during `UserPetsController.import()`) | A reaction can only specify one animation, so tap feedback for the same pack is completely repetitive; the bonus only applies to attention, and extra animations in other states can only be state variants; after more than 3 consecutive taps it stays at tickle forever, with no escalation feedback; `carrying` has always been a reserved field, with neither animation nor state reduction when importing a pet pack | Pet pack (`reactions` can be an array or indexed keys, `bonus` applies to all non-idle states), chat page (random reaction, all-state bonus, 6th-tap annoyed in `pet_stage.dart`), pet signals (`petCarryingProvider` in `pet_signals.dart`), export and marketplace normalization (downgraded to indexed notation) |
| 22 | 2026-11-14: legacy app compatibility fallback—exported packs and marketplace normalization downgrade `reactions` arrays to base name + index string notation; when an old pack is missing states, `tiers`, or the `reactions` key, it is read according to the fallback rules at the end of §3.2 / §3.7 | Users require old app versions to read packs exported by the new version: the old parser only accepts strings for `reactions`, and an array causes the whole pack to be rejected. Base name + index lets old versions play only the first and ignore the rest, while new versions can still randomize; fallback rules ensure packs that only specify `idle` are not rejected | Pet pack parsing (`reactionMap` in `pet_pack.dart`), export (`pet_library_export.dart`), marketplace normalization (`_marketManifest` in `pet_pack_validator.dart`), docs §3.2 / §3.7 |

## 13. Phase 2 and not doing

- **Phase 2**:
  - Import Clawd theme zips and Codex Pet zips;
  - positioning in landscape and on tablets;
  - pet looks toward the touch point (replacing eye tracking on desktop);
  - multi-version copy rotation for overlay bubbles.
- **Not doing**:
  - raising stats;
  - muttering and small talk;
  - multiple pets on the same screen;
  - full-screen roaming;
  - using the pet to remind users to come back to the app.


## 14. Overlay 'Ask a question', request handling, and voice (2026-10-30)

### 14.1 Ask a question and targets

The first item in the long-press menu opens a separate small input window that can receive focus only while open. It shows the target conversation and host and provides a 'New conversation' toggle; the back key or tapping outside the window dismisses it and keeps the draft. The IME lifts based on the input window's actual screen position and local overlap; repeated insets do not accumulate offsets that have not yet been laid out; after the keyboard disappears, it returns to the original docked position.

The target is preferentially the conversation currently represented by the pet, on the current host, known idle and available; otherwise create a new conversation on the current host. The pet may be indicating another still-connected local machine, in which case it will not silently switch the global host. 'Switch host' in the menu lets the user choose explicitly; SSH lists only hosts with pinned host fingerprints, and KH Go Remote lists only trusted hosts.

`askTarget` creates an offer bound to host, connection, connection generation, and session; it revalidates on send. If the host changes, reconnects, or the session enters running/approval/question-waiting state, sending is rejected and the text is retained. New conversations reuse `SessionsController.create`, then go through `ChatController.waitForSync/send`, preserving normal chat history, requestId, and sync semantics. If sending fails after creation, retry reuses the same session and does not create another empty conversation.

After a successful send, thinking/working is driven by real session events; when that turn completes, the bubble shows a masked beginning of the reply (at most two lines natively), and tapping opens the full conversation. Completion of other conversations does not leak content; a bubble merging multiple sessions does not show a single reply.

The native input draft is saved to app-private preferences each time. When Flutter is not attached or there is no action handler, the text is passed through the protected `EntryActivity` to the foreground new-conversation input box, **without auto-sending**. If launching fails, the native draft is retained; if the ROM blocks background pop-ups, the existing notification entry still remains. When the engine is not connected, the input window clearly indicates this and does not directly launch the engine or pretend the send succeeded.

### 14.2 Bubble approvals and questions

Approval only allows `allowOnce` and `reject`, and does not provide 'always allow'. Native buttons reuse `PromptInputPolicy`: enabled after a delay when shown, reject obscured touches and known auto-injection, and preserve the TalkBack path. Dart uses the notification's `ChatAlertsController` and the original request, and answers through the corresponding host client; host, root session, eventId, and request-generation token must all match; a button on a withdrawn, reconnected, or old window cannot approve a new request.

Only complete, short tool names with no secret masking and no direction-control characters and **all JSON parameters** can be approved; a command's cwd, written content, and replacement text are not reduced to just the file path. If the character limit is exceeded or the actual bubble cannot fit in four lines, the only option is 'Go confirm'. Critical steps in phone control continue to use the existing `PhonePrompt` explicit confirmation flow and do not go through the desktop pet's simplified approval.

Single-select questions are answered directly only when there is one question, at most three non-duplicate short options, no option descriptions, details, or plan-review semantics, and the question is fully visible. Otherwise 'Go answer' enters chat. Options are displayed with wrapping, and selection is still allowed without truncation; custom answers, multiple selection, and plan approval all remain in chat.

### 14.3 Offline voice and foreground fallback

The microphone in the input window records while held, transcribes on release, and cancels when sliding out. Recording uses `WavRecorder` and `MicArbiter`, and audio is sent only to the **local** `sensevoice-local` and `host-local` providers; audio is not sent to a remote or cloud provider because the current host or default voice selection changes. If the model is not ready, it prompts the user to download it in the app.

When there is no microphone permission, recording startup is rejected by the system, or Android's `AudioRecordingConfiguration.isClientSilenced` indicates that background recording is silenced, open a separate voice dialog in the foreground. Reuse the chat's `VoiceInputController`, force the local offline provider, and do not overwrite the existing chat draft. After recognition completes or the user taps 'Back to Desktop Pet', the text is returned to the native draft, the app returns to the background and reopens the input bar, and the user still must tap send.

No new permissions or microphone foreground service types are added: the existing desktop pet service continues to use `specialUse`, and the local engine service declaration is unchanged. On 2026-10-31, on an API 35 x86_64 emulator (App targetSdk 28), native recording was measured to produce a 47,660-byte WAV, with `configs=1 silenced=false`, and the desktop pet foreground service type was `specialUse`; the local test Host always returned transcription text, verifying backfill and user-confirmed sending, but the recognition model was not verified. API 34, OEM background policies, and foreground fallback after permission denial/silencing have still not been tested. Acceptance must record: recording service type when the app is not visible, whether audio was obtained/was silenced, startup exceptions, foreground permission grant, transcription backfill, and return to desktop pet; test API 34/35 separately, and do not treat emulator muted input as permission passing.

### 14.4 Half wheel and screenshots (2026-11-04)

The long-press menu outside the app is changed to a half wheel facing the inside of the screen, mirrored for left and right docking. The original touch stream continues to be routed to the wheel after a long press, without requiring a new press; sliding toward an option continuously highlights it, slightly enlarges it, and protrudes it outward, and releasing executes it. It does not execute in the central dead zone, outside the outer ring, on system cancellation, multi-finger interruption, or window/generation invalidation. Normal tap/drag is unchanged; accessibility long-press provides clickable buttons, and on extremely small screens/large fonts, complete label reachability is prioritized. Expand and selection feedback use short ease-out/frame-by-frame interpolation, follow the system animation-off setting, and do not rebuild animations on every move.

2026-11-11 redraw (`PetMenuView.kt`, `PetWheelGeometry.kt`):

- **Shape**: square buttons are replaced with 52dp circular icons, each button occupies 62dp of arc length, radius 112–138dp (previously 172–220dp), reachable by thumb from the pet. Names are drawn on the same ray outside the button so they remain visible when a finger covers the icon; the center tooltip is removed.
- **Background**: the entire ring is drawn on a theme-following soft glow (light `#EDF1FA`, dark `#12151B`, left empty over the pet and fading out beyond the labels), readable over any app. The window is therefore one size larger than the buttons, and touches within the ring belong to the wheel.
- **Feel**: button size changes continuously with the finger's angle, and pushes the buttons on both sides apart along the arc instead of jumping cell by cell; selected items and haptic feedback are still determined discretely by sector, with the original angular hysteresis. It blooms from the center to both ends on entry, using a spring with a small amount of bounce; retraction is the reverse. On execution, that item stays in place, enlarges and fades out, with an outward stroke ring. Everything is advanced by the same frame-by-frame loop, and goes directly to the final position when animations are off.
- **Keep on release in place**: if you release without sliding after a long press, the wheel stays (previously only the list fallback did this). Subsequent touches are handled by the wheel window itself: tap a button to execute, you can press and slide to another button, and tapping elsewhere dismisses it. Auto-dismiss after 8 seconds of inactivity remains the same.
- **Cancel zone**: no item is selected within less than half the radius (at least 52dp) from the pet center.
'Screenshot and ask KH Go-Go' is a user-initiated action and does not go through the AI phone-control tool: on Android 11+ with the accessibility service connected, first hide the pet, wheel, and phone-control overlay, capture the current main screen, then automatically return to the app. During the screenshot, state refreshes are prevented from showing the pet again; after failure or action invalidation, the overlays are restored and the private cache is cleared. On secure windows, missing accessibility, or unsupported systems, a stable localized error is shown, without bypassing permissions or screenshot protection.

The screenshot enters Flutter through a private temporary directory and the protected `EntryActivity` / `ShortcutsPlugin`, with the message `{kind: screenshot, path}`; native code simultaneously verifies the process token and cache path, and an external Intent cannot attach arbitrary private files. `SystemEntryHost` reuses `ComposeRequest.fromShare` validation, reads and deletes the temporary copy, and returns to the new-conversation input area. Old conversation drafts are untouched, and existing text and attachments in the new conversation are merged under the original budget; native backfill does not create a model request, auto-send, or upload images; web mode reuses the existing shared-attachment path and also does not submit a question. If the background launch is blocked by the ROM, the notification entry is used as before.

### 14.5 Verification entry

- Dart: `flutter test --no-pub test/pets/overlay/pet_actions_test.dart test/notify/notify_action_test.dart test/pets test/links test/chat/voice_model_route_test.dart test/chat/voice_fallback_test.dart`, and related analyze.
- Kotlin: `JAVA_HOME=/path/to/jdk-17./gradlew:app:testX64DebugUnitTest --tests '*pet.*' --tests '*ProcessLaunchGuardTest'`. `PetActionsTest` covers the full request/generation, single-choice degradation, input state, menu, position and held-window policy; the original window owner and policy tests are regressed alongside.
- Emulator: send one round each for real local/remote sessions; keep text across host/reconnect/send failure; stop affects only the target at the time the menu was opened; short approval, long approval, phone key steps, four-option question; no microphone permission and background silenced foreground return. `PET_PROBE --es cmd ask` can open the input window; `requestToken` is only for fake-bubble screenshots and does not mean the real approval has been accepted.

Native action probes use the development entry `lib/dev/pet_actions_probe_main.dart` and must not be used as a release entry. First compile the standalone UI reading helper with `ANDROID_HOME=/path/to/android-sdk JAVA_HOME=/path/to/jdk-17 bash app/tool/build_pet_ui_dump.sh /tmp/pet-ui-dump`. On a dedicated debug emulator run `adb -s emulator-5556 root`, and after disabling the Gboard handwriting tutorial popup with `adb -s emulator-5556 shell settings put secure stylus_handwriting_enabled 0`, then run `python3 app/tool/pet_actions_probe.py --serial emulator-5556 --ui-dump-dex /tmp/pet-ui-dump/classes.dex --output /tmp/pet-actions-device.json`. The helper uses `FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES` to read real windows; a normal `uiautomator dump` pauses the accessibility service under test and cannot be used in this acceptance chain. The probe waits for the coordinates of the App's controls to stabilize before tapping; approval operations still go through the dedicated emulator's actual evdev touch device, and the production input policy remains unchanged.
