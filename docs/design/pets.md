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
| **dsh-pet** (npm 0.3.8, code MIT, assets non-commercial) | A big fat fish desktop pet in the DSH web page, with 97 webm clips and an Electron desktop window | The pet window opens as a small local window and never fills the screen; only the body hit area is interactive. Target continuation runs are judged separately and not treated as complete. Work state is aggregated directly from conversation events without calling the model | Chatter is on by default and calls the current model every 5 minutes, about 288 times a day, even when nobody is watching. Routes are unauthenticated, so any app on the phone can call its `/chat`. Default width 462px, wider than a phone screen. Assets cannot be used commercially |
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

字段说明（相对规格新增或改动的字段标 ★）：

- ★ **`scale`**：源图相对逻辑像素的倍率，总是写出来。缩回 1 倍无损才存 1 倍，否则保留原倍率。
  - 鲸娘是 1。
  - Deepy 是 5：身体画在半像素上，呼吸和压扁按 1/5 像素变化，缩回 1 倍会丢细节。
- ★ **`anchor`**：`baseline` 是脚线，即身体最低不透明行的下沿，放到站位胶囊的上沿；`x` 是身体水平中心，也是镜像轴。
  - Deepy 是 48 和 28，不是 Clawd 主题写的 48.5 和 27。48.5 是阴影的中线，阴影落在脚线下方，压在胶囊上做接触阴影；27.75 是待机各帧质心的平均。
  - 鲸娘是 60 和 35.5。
- ★ **`cols`**：一张图里每行放几帧，默认等于帧数，也就是单行横条。约束：
  - 每张图的任一边不超过 4096 物理像素；
  - 单段动画解码后建议不超过 8 MB。Deepy 有 6 段例外（8.8～12.9 MB），保持 5 倍无损；
  - Deepy 一段最多 68 帧：5 倍时单行宽 17,680 像素，会超过很多 GPU 的纹理上限。所以保持 5 倍，用网格排列（`cols`）并去重。
- ★ **`box`**：每段动画的帧格只裁到这段动画实际有像素的范围，`box` 是帧格贴回画布的位置（逻辑像素）。`frameW = box.w × scale`。
- **`frames`**：每项是 `{i, ms}`，`i` 指向图里的第几格。相同的帧只存一格，靠 `i` 重复引用。Deepy 是统一 20fps，持帧多，去重能省下不少。
- ★ **`hitBoxes`**：结构与 Clawd 的分类一致：`default`、`wide`、`sleeping` 三类框，加上 `byAnim` 单独给框，单位是逻辑像素。两个包的框都从帧里量出来，不沿用主题：
  - 每帧只取最大的一块连通区域当身体，思考云、Zzz、音符这类脱离身体的道具不算；
  - 一段动画里至少 25 % 时间是身体的格子，才算进这段的身体框；
  - 超出 `default` 较多的动画进 `wideAnims`；离 `default` 太远或被拎起来的，在 `byAnim` 里单独给框；
  - 每段动画查到的框至少框住它 90 % 的身体。
  - 查找顺序：`byAnim` → `sleepingAnims` → `wideAnims` → `default`。
- ★ **`idlePool`**：随机待机，是对象：
  - `everyMs` 是插播间隔：平均 120 秒，最短 45 秒，最长 300 秒，只在空闲且可见时计时；
  - `anims` 是待机池，每项带时长和权重。
  - 基础待机循环在 `states.idle[0]`，不放进池子。
  - 时长都是整 2 遍：Deepy 的取值与 Clawd 的 `idleAnimations.duration` 一致，鲸娘按原页的循环时长算。
- ★ **`bonus`**：每个非 idle 状态进入时按 `chance` 抽一次彩蛋，抽中就先播这一段（`playMs` 或一遍的时长），播完回到该状态的主动画。idle 的小动作由 `idlePool` 管，不走 `bonus`。包里没给某个状态写 `bonus`、而 `states.<状态>` 还有别的动画时，按 1/3 概率抽其中一段。鲸娘的 `smile-hearts`、`thumbs-up` 放在 attention 下，概率 0.2；Deepy 没有彩蛋，写 `{}`。
- ★ **`reactions`**：反应名（`tapLeft`、`tapRight`、`tickle`、`annoyed`、`drag` 等）→ 动画名。每个反应可以有多个动画，跨版本的写法是「基础名 + 编号」：
  - `"tickle": "a", "tickle2": "b", "tickle3": "c"`：旧版 App 只读基础名、忽略带编号的键，照样能玩；当前 App 在基础名存在时把 `tickle2`、`tickle3`… 按出现顺序并进 `tickle`，每次播放随机抽一段（`reaction()` 取第一项，`reactionOutOf()` 抽一项）。
  - 基础名不存在时，带编号的键保留成独立反应（`reaction('tickle2')` 仍可读），不会被静默丢掉。
  - `"tickle": ["a", "b"]` 这种数组只在 App 内可读；导出和市场规范化都会降级成上面的编号写法，不能把数组当作跨版本分享格式。
  - 需要在状态外保持固定姿势的地方（如拖动时的 `drag`）只读第一项。
  - 空数组等于没写这个反应，不报错；数组或编号键里有一项不是已有动画名时整包拒绝。
- ★ **`roam.faces`**：美术本身朝哪边，取 `"left"`、`"right"` 或 `"front"`。它取代含义不清的 `flip`。
  - `left`、`right`：往反方向走时以 `anchor.x` 为轴镜像。Deepy 的 `roamFlipAssets: true` 表示美术朝左，所以是 `left`。
  - `front`：正面，不镜像。鲸娘是 `front`，镜像会把发花和尾巴换边。
- **`timings`**：
  - Deepy 的取值与 Clawd 主题一致，只去掉 notification 的 `autoReturn`。
  - 鲸娘按原页事件表的保持遍数换算：error 1 遍，1480ms；happy 2 遍，3040ms；carrying 2 遍，2240ms；waking 1 遍，1880ms；notification 3 遍，2640ms，只作 `minDisplay`。
  - 鲸娘的压缩动画在原页里一直保持到下一个事件，没写遍数，所以 sweeping 的 `minDisplay` 取 1 遍，1740ms。
  - notification 不设 `autoReturn`，见 §4。
  - working / thinking 的 1000 是去抖，sweeping `autoReturn` 的 300000 是保险上限，两个包一样。
- **缺省字段的回退**（旧包和手写包不必写全新字段）：
  - `states` 没写的状态播 `states.idle[0]`；缺 `tiers` 时按该状态的主动画播，不分档；
  - 没写 `bonus` 时该状态没有彩蛋（`states.<状态>` 有第二段动画时按 1/3 概率抽其中一段）；没写 `idlePool` 时待机小动作取 `states.idle` 第二段起的动画；
  - 没写某个 `reactions` 键时对应的点按静默跳过，不报错也不崩；没写 `hitBoxes` 时用 `contentBox` 当命中区，没写 `timings` 时用默认时长。
- 状态名一律用 Clawd 的。动画名用包自己的：鲸娘的反应叫 `poke-left`、`poke-right`、`tickle`、`drag`，游走叫 `swim`。
- `author`、`license`、`source` 必须如实填写，宠物页底部原样显示，见 §9。两只都是 DSH-TUI 的吉祥物，作者与授权见仓库根目录的 `ASSETS.md`。

### 3.3 运行时加载

- App 内同一时间只解码当前这一段，加上常驻的 `states.idle[0]`；其余按需解码，用 LRU 缓存最多 2 段。Deepy 全部解码约 139 MB，不能整包预解码。
- 悬浮窗在 Kotlin 侧按显示尺寸降采样解码，比如 Deepy 降到每逻辑像素 2 个像素，最大一段从 12.9 MB 降到约 2.1 MB。
- Flutter 端和 Kotlin 端读的是同一份 `app/assets/pets/<id>/`，Kotlin 从 APK 的 `flutter_assets` 里读。

### 3.4 两套素材

| | Deepy 小鲸鱼 | 鲸娘 |
|---|---|---|
| 来源 | Clawd 主题：20 段 APNG，260×260，5 倍导出，20fps 统一每帧 50ms，共 894 帧（去重后存 825 格）；另有 1 个 SVG，不用 | 22 段 1 倍横条，单帧 69×66，逐帧时长不等，共 268 帧（去重后存 250 格）；另有 8 倍 GIF 和分层原图 |
| 画布、锚点 | 52×52；scale 5；anchor x 28、baseline 48；contentBox (12, 26, 36, 22) | 69×66；scale 1；anchor x 35.5、baseline 60；contentBox (12, 12, 52, 49) |
| 半透明 | 阴影是真半透明，22 % 不透明，落在脚线下方 2 个逻辑像素 | 纯像素，没有半透明 |
| 待机 | idle 循环，idle-look、idle-spout 进 `idlePool`（不用 idle-follow.svg） | 同左 |
| 游走 | roam-hop，美术朝左 | swim，正面 |
| 彩蛋 | 无 | smile-hearts、thumbs-up |
| 包体积 | 约 422 KB | 约 57 KB |

### 3.5 Codex Pet 导入映射（C901）

Codex Pet zip 复用 `PetLibrary.install`，无 `pack.json` 时才识别唯一顶层或一层文件夹中的 `pet.json`。无版本号按 v1；v1 图集 1536×1872，默认 8 列 × 9 行，每格 192×208；v2 图集 1536×2288，固定 8 列 × 11 行。读取本地 PNG 或静态 WebP；WebP 转成 PNG，保持原像素网格。转换结果按下表生成 schema 1，`pixelArt: false`、`scale: 1`，再走与普通包相同的完整校验。

| 我们的状态或反应 | Codex 行 |
|---|---|
| idle | idle |
| thinking | waiting |
| working（所有档位） | running |
| juggling | running |
| notification | waiting |
| attention | review |
| error | failed |
| sweeping、carrying | running |
| sleeping | idle（停在首帧） |
| waking | jumping |
| roam | running-right；当前运行时向左镜像同一轨道，未选择独立 running-left |
| tapLeft、tapRight | waving |
| tickle | jumping |
| drag | running-right；当前运行时没有按拖动方向切轨道的入口 |

转换保留 Codex 默认逐帧时长和轨道别名。v1 可覆盖动画、帧网格及受限 fps，但图集尺寸必须精确匹配；v2 自定义网格/动画拒绝。v2 多出的 look 行不绑定；sleeping 使用 idle 首帧，DSH 持续态循环，和 Codex 非 idle 播三轮后回 idle 有差别。每个这些损失都写进 `codexImport.warnings`，来源图摘要写进 `codexImport.sourceSha256`，供主线导入结果页展示；没有上传或联网取图。作者、授权、来源按原字段保留，缺失仅作提示，不推断可公开发布。

Clawd 主题 zip 的导入走宠物包转换工具（`app/tool/make_pet_pack.py`），在手机端运行之前要先确定 APNG 和 GIF 怎么解码。

### 3.6 导入自己的宠物包（已做）

宠物设置的选择器最后一格是「导入」，收 schema 1 或上述 Codex Pet zip。实现在 `app/lib/pets/pet_library.dart`。

- **zip 结构**：`pack.json` 放在 zip 顶层，或一层文件夹中，候选必须唯一；有 Schema-1 清单时以它为准，坏包不回退到同时出现的 Codex 清单。拒绝路径穿越、重复文件名和 Unicode 15 NFC/full-casefold 别名冲突、加密、链接/非普通文件和重叠的 ZIP 条目；不按归档路径直接解压。仅保留清单和它引用的图。归档压缩及声明展开量各不超过 64 MiB、最多 256 条目，实际成员解压也受配额约束。
- **检查**：
  - JSON 严格 UTF-8，拒绝转义后重复键、孤立代理码点、非有限数和过深嵌套；再过 `PetPack.parse`，和内置宠物用同一套解析。
  - 再过悬浮窗那套更严的解析（`PetPack.kt`）：`scale`、`canvas`、帧格宽高、`cols`、每帧的 `i` 和 `ms` 必须是整数；`frames` 里不能有缺字段的项（App 会跳过，悬浮窗会整包拒绝）；`frameW`、`frameH` 必须正好等于 Kotlin Float32 算法下 `box × scale` 的截断值。沿用 c76c0db2 的限值：scale/帧格/cols 最多 4096，canvas 及帧 i/ms 最多 2³⁰。
  - 序列帧图必须是平铺在同一层的 PNG 文件名，不能有路径，不能以 `.` 开头。
  - 每张图每边不超过 4096 像素，解码后不超过 16 MB，压缩后不超过 8 MB。
  - PNG 要完整读一遍：合法且有序的 IHDR/PLTE/tRNS，所有 CRC、连续 IDAT、精确 zlib EOF/Adler32、Adam7 或普通扫描行长度及过滤值都要通过；拒绝 APNG、未知关键块、尾随数据。附属压缩元数据有独立解压预算。最后用实际像素解码器校验绘制所需块，仍保留原验证后的 PNG 字节。截断/损坏图不会替换已有宠物。
  - 每段动画的每一帧都必须落在图内。
  - 整包最多 64 张图，合计不超过 48 MB。
- **存放**：装到 `<应用支持目录>/pets/user-<id>/`，并把 pack.json 里的 `id` 改写成这个值；`scale` 和 `pixelArt` 按 App 的读法写明（悬浮窗要求有 `scale`，缺 `pixelArt` 时两边默认值相反）。在 Android 上这就是 `files/pets/<id>/`，悬浮窗（`PetSprites.kt` 的 `sourceFor`）在 APK 资源里找不到时就读这里，所以 App 内和悬浮窗看到的是同一只。
- **id**：pack.json 的 `id` 本身就是合法文件夹名（小写字母、数字、`-`，不超过 48 个字符）时原样保留，已带 `user-` 前缀的不再加；否则转成合法文件夹名，后面加原 id 的 SHA-256 前 8 位，所以「小猫」和「小狗」、`my cat` 和 `my-cat` 是两只。同一个 id 再导入还是同一只。
- **安装方式**：先写进 `.staging-*`，旧目录改名成 `.old-<时间>-<id>`，新目录改名进去，再删旧目录；id 相同就覆盖成新版。删旧目录失败不算导入失败。安装、删除、列出、读取一次只做一件。
- **中断恢复**：每次列出或读取前先收拾：有 `.old-*` 而正式目录不在，说明换到一半被杀，把旧的改回来；正式目录在，说明已经换好，删掉 `.old-*`。`.staging-*` 和 `.trash-*` 直接删。改回来时通知悬浮窗重读，免得它在宠物不在的那一刻读过、记成坏包。
- **加载**：`PetPack.dir` 指向这个目录，`PetSheets` 从文件解码。重新导入或删除时调用 `PetSheets.forget`，清掉旧的解码缓存，正在解码的旧图作废，不会再写回缓存；同时经 `reloadPack` 通知悬浮窗，它只按 id 和大小缓存，不通知就会一直显示旧图。
- **删除**：在选择器里长按导入的宠物。删掉的如果正是当前选中的那只，就换回默认宠物。删除先把这只的 `.old-*` 备份、再把目录本身改名成 `.trash-*` 移走（备份留着的话，下次收拾会把它当成换到一半的宠物恢复回来），失败时宠物完整留着、选中状态恢复，并提示「没能删除」。删除时临时换成默认宠物和失败后换回来都不算用户自己选，「藏起来 1 小时」保持不变；删除期间又选回这只的，删完换成默认宠物。悬浮窗收到 `reloadPack` 时，没在显示的这只也丢掉缓存，实时活动的宠物头像缓存一起作废。
- **作者与授权**：宠物页底部原样显示包里的 `author · license`（§9）。
- **共用入口**：Codex Pet 导入（§3.5）与市场下载都调用 `PetLibrary.install`。转换提示已保存在清单，主线负责结果页展示；缓存失效及 `reloadPack` 保持现有流程。市场规范化产物也必须通过当前 App 导入门，不能仅满足旧底层解析器的取整规则。

### 3.7 玩家自制包的兼容性约定

宠物包会跨 App 版本流传（市场下载、导出分享、旧手机），下面的约定保证旧版 App 不会因为新版格式整包拒绝：

- **未知字段被忽略。** 解析只读认识的字段，其余（作者注释、其他格式的键、将来的扩展）不影响加载，导出时会被丢掉；App 内和悬浮窗读同一份包，导入门的检查更严（整数、帧格尺寸等），但也不会因为多写的字段拒绝。
- **`reactions` 的跨版本格式是「基础名 + 编号」。** `"tickle": "a", "tickle2": "b", "tickle3": "c"`：旧版只播基础名、忽略编号键；当前 App 合并成列表随机抽。以后加候选只追加编号、基础名不动，旧版就还能跑。
- **数组不适合跨版本分享。** `"tickle": ["a", "b"]` 只在当前 App 内可读；导出到市场和市场规范化都会降级成编号写法。手写或工具生成的、要分享的包直接写编号形式。
- **编号只在基础名存在时合并。** 孤立出现的 `tickle2`（没有 `tickle`）保留为独立反应名，不被静默丢掉，误编号的包能看出问题。
- **缺省字段有确定回退。** 缺状态播 idle、缺 `tiers` 不分档、缺 `reactions` 键跳过该手势，见 §3.2 末尾；旧包不会因为少写字段被拒。

### 3.8 素材转换工具（2026-11-15）

app/tool/pet_theme_convert.py 把素材转成 schema 1 宠物包，按目录内容自动识别：

- clawd-on-desk 主题：theme.json + APNG，idle/roam/drag 的 CSS/SVG 由 pet_svg_frames.py 光栅化；
  states、tiers、idleAnimations、reactions、timings 全从 theme.json 推导。
- 图片：GIF / APNG / WebP / PNG，一个文件一个动画；文件名按中英文关键词认状态（idle、thinking、
  working、error、done、sleep、walk、poke、drag、tickle 等），认不出来的进待机小剧场。
- 逐帧目录（walk/01.png）与 Aseprite JSON 导出（按 frameTags 分动画）；单张图片做成静态待机。

    python3 tool/pet_theme_convert.py --input DIR --out DIR [--id ID] [--input-name NAME] [--source URL] [--crisp]
    python3 -I tool/test_pet_theme_convert.py

技能 app/assets/skills/pet-theme/ 随 App 安装（脚本是 app/tool 的副本，测试会查一致性），
宠物页的「让 AI 做一只宠物」把 /pet-theme 填进新对话。

两个固定决定（改之前先看 §5 渲染）：

- **像素画保持原尺寸锐利绘制，其它素材用 144×144、pixelArt: false**。小图、硬边素材按原尺寸走像素画
  整数放大；带亚像素位移或抗锯齿的素材（clawd 主题是 12 倍导出）降到 2 倍再整数放大会「几帧不动再
  跳一格」，改成 144 画布 + 面积平均 + 平滑插值（质心二阶差分 1.609%，288 原图 1.610%，不同帧保留
  91%）。--crisp 强制前者。
- **tickle2 / tickle3 编号而不是数组**：旧版 App 只读 tickle、忽略编号键，新版合并成候选列表，一份包
  通吃新旧。

已知限制：clawd 主题每档只取主文件（tiers 的 files 变体不导出）；SVG 的 CSS 关键帧参数写死在
pet_svg_frames.py；整张精灵表要先拆帧或导出 Aseprite JSON。

## 4. 状态归约 `PetMood`

`PetMood` 是 Dart 纯函数，只实现这一份，可单测。悬浮窗的 Kotlin 端只接收归约后的结果，不重复实现。

### 4.1 输入与范围

输入：所有主机上所有对话的运行快照，包括 `runActivityOf`、待确认事项、`AlertKind` 事件流、子代理数和压缩状态；另外还有当前在看的对话，以及最近一次触摸的时间。

**站在谁身上，就替谁说话：**

| 宠物在哪 | 基础状态取自 |
|---|---|
| 活动条上，表示当前对话在跑 | 当前对话（接管鲸尾，必须和活动条一致） |
| 输入框上，表示当前对话空闲 | 全局：所有对话按优先级取最高 |
| 悬浮窗 | 全局 |

档位永远按全局计数。气泡不受范围限制：任何对话的事件都可能冒气泡，规则见 §2.6。

### 4.2 信号到状态

| 宠物状态 | 我们的信号 | 类型 |
|---|---|---|
| idle | 范围内没有在跑的轮 | 持续 |
| thinking | `ActivityKind` 为 waiting、thinking，或者在重试 | 持续 |
| working | `ActivityKind` 为 tool、writing。按全局在跑的对话数分档：1、2、3 个及以上 | 持续 |
| juggling | 有子代理在跑。按子代理数分档：1、2 个及以上 | 持续 |
| sweeping | 正在压缩（compaction） | 持续，`autoReturn` 300 秒兜底 |
| notification | 有待确认或待回答的事（approval、question） | **持续，直到处理完** |
| attention | `AlertKind.done`，并且 1.5 秒内同一对话没有开始新的一轮 | 一次性 |
| error | `AlertKind.failed` | 一次性 |
| carrying | 导入宠物包：`UserPetsController.import()` 期间（导入失败也会复位） | 一次性 |
| sleeping | 空闲，并且 60 秒没有触摸 | 持续 |
| waking | 睡着时被触摸或来了事件 | 一次性，`wakeMs` |
| roam | 空闲期间随机触发 | 一次性 |

下面几种情况不改变状态：`ActivityKind.stopping` 保持原状态；`AlertKind.stopped` 安静地回到 idle，既不庆祝也不报错；压缩完成不庆祝；连接断开或引擎重启不进 error。

### 4.3 优先级与时长

- **优先级**照 Clawd：error 8 > notification 7 > sweeping 6 > attention 5 > carrying 4 = juggling 4 > working 3 > thinking 2 > idle 1 = roam 1 > sleeping 0。多个对话合并时取最高的；并列时取最近发生的那个。
- **一次性态**：至少显示 `minDisplay`，到 `autoReturn` 后回到当前的持续态。低优先级的新状态不能打断高优先级的一次性态。
- **完成去抖**：done 事件先压住，1.5 秒内同一对话有新一轮开始就丢掉，没有才升成 attention。这样目标续跑时不会每轮放一次彩纸。dsh-pet 和 Clawd 都单独处理了这种情况。
- **忙碌档**：升档立即生效，降档要等档位持续 5 秒低于当前档才降。thinking 和 working 之间互相切换时，各自至少显示 `minDisplay`，Deepy 是 1 秒。
- **互动反应**：在 idle、thinking、working、juggling、sleeping 之上临时播放，播完回到原状态；睡着时先播 waking。在 notification 状态下，单击改为「去看看」，见 §2.5。

### 4.4 输出

`PetMood` 的输出包括：

- `state`：状态枚举；
- `tier`：档位；
- `bubble?`：气泡，包含种类、标题、目标对话和合并数量；
- `target?`：最相关的对话，悬浮窗点击时用。

具体类型见 `app/lib/pets/pet_overlay_bridge.dart`。通道 `dsh/pet_overlay` 推送的内容是 `{state, tier, bubble?, target?, packId, size, quiet}`。

## 5. 渲染

- **像素画包**（`pixelArt: true` 且 `scale: 1`）：最近邻采样，`FilterQuality.none`，按 §2.10 的整数 `k` 绘制，左上角对齐物理像素。
- **高倍率包**（`scale > 1` 或 `pixelArt: false`）：用 `FilterQuality.medium`，`k` 不要求是整数，但锚点仍然对齐物理像素。
- **换动画时的过渡**（2026-11-20）：`pixelArt: false` 的包从上一段动画停住的那一帧淡入到新动画，用时 180ms（Dart 的 `petBlend`、Kotlin `PetView` 的 `BLEND_MS`），两张在同一图层里按 `旧 × (1 − t) + 新 × t` 叠加，身体中途不会变透明。像素画包照旧直接切，淡入会把硬边糊掉。换宠物、系统关了动画、暂停或只显示首帧时不淡入。需要更长的过渡（手从下沿伸上来、躺下去）时，在包里给该状态写一段 `bonus`，`chance: 1`，进入状态时先播它再接循环。
- 用 `CustomPainter` 或 `RawImage` 画当前帧，只在帧号变化时重绘，不要每个 vsync 都重绘；淡入的 180ms 里每帧重绘。
- 宠物所在的子树用 `RepaintBoundary` 隔开，宠物动起来时不能让聊天列表跟着重绘。
- 浅色和深色主题下都不给宠物描边、不调色。气泡用现有的玻璃表面令牌，跟随 App 字号。

## 6. 悬浮窗（Kotlin）技术规范

### 6.1 窗口

| 项 | 规定 |
|---|---|
| 类型 | 默认用 `TYPE_APPLICATION_OVERLAY`，需要 `SYSTEM_ALERT_WINDOW`。用户已为手机操控开了无障碍服务时，复用 `TYPE_ACCESSIBILITY_OVERLAY`，不需要额外授权 |
| 无障碍宿主 | API 30+ 从已连接服务派生独立 display/window context，由当前连接提供 overlay token。添加失败冷却 60 秒，服务实例变化可重新尝试；冷却期间仅在 `canDrawOverlays` 明确允许时回退应用悬浮窗。延迟移除仍未完成时等待轮询，不在下一帧回调中自旋 |
| 标志 | `FLAG_NOT_FOCUSABLE`、`FLAG_LAYOUT_NO_LIMITS`；**不加** `FLAG_NOT_TOUCHABLE` |
| 大小 | 平时窗口等于宠物 `hitBoxes.wide` 并上待机首段动画的帧格，再乘以 `k`，不是整个画布，更不铺满屏幕。命中框量的是身体，会漏掉待机图最下面一行（鲸娘的轮廓、Deepy 的阴影），所以要并上帧格。超出平时窗口的画面不裁，见「被拎起」「超出平时窗口的画面」两行 |
| 被拎起 | 拖动时宠物换成 `drag` 反应的姿势，身体整个被提起来：Deepy 的 `react-drag` 身体顶到 y 4.4，比宽命中框的上沿高 13.6 个美术像素，标准尺寸下约 52 物理像素，按平时的窗口会被截掉半个身子。所以按下开始拖时，窗口一次性长到「平时窗口 ∪ drag 帧格」，松手后换回平时的画面再缩回去；如果那一段的图要重新解码，等新画面出来再缩。长大和缩回都以平时窗口的左上角为原点，宠物在屏幕上不动。拖动中保证长大后的整个窗口留在屏幕和状态栏、导航栏之内；松手的吸附仍按手指带着平时窗口走到的位置计算，规则不变。实现见 `PetFrames.kt` |
| 超出平时窗口的画面 | 悬浮窗会播的任何一段动画（各状态的动画和分档、彩蛋、待机池、点按反应；游走除外，悬浮窗不游走），帧格超出平时窗口时，播放期间窗口临时长到「平时窗口 ∪ 该段帧格」，换成别的画面就缩回，原点同上，宠物不动。帧格本来就只裁到这段动画所有帧实际有像素的范围（§3.2 的 `box`；Deepy 是 5 倍图，取整到逻辑像素，最多多出不到 1 个美术像素），所以长出去的就是这段画面本身。取并集，只朝超出的方向长：Deepy 的 typing 只向左长 8 个美术像素、向上长 1 个，thinking 的思考云向上 12、向左 8，conducting 向上 18、向左 7；鲸娘的 thinking 向上 11、向右 3，conducting 向上 11、向左 10、向右 4。2026-11-01 之前只有 attention、waking、working 三个状态的首段这样做，其余的按平时窗口截掉，标准尺寸、dpr 2.75 下：Deepy 的 thinking 上方截掉 45 物理像素、左边 31，music（1 个子代理）上 32、左 24，conducting（2 个以上）上 72、左 28；鲸娘的 thinking 上 22、右 6，conducting 上 22、左 20、右 8。吸附时按「平时窗口 ∪ 所有长大的窗口」留位置，长大的窗口在任何吸附位置都在屏幕内，不压状态栏和导航栏。代价一：贴边留的位置更多，Deepy 贴左离边多约 8 个美术像素、贴顶低约 18 个（原来 14 个）；鲸娘贴左多 10 个、贴右多 4 个、贴顶低 11 个（原来 5、0、8）。代价二：长出去的透明部分在播放期间一样挡住下面 App 的点击；thinking、juggling、notification、sleeping 都可能持续很久，所以只长这段画面需要的方向和范围，不按所有动画的最大包围盒长。实现见 `PetFrames.kt`，每个内置包每段动画每一帧的不透明像素都由 `PetFramesTest` 解码 PNG 核对 |
| 命中 | 触摸只认身体：平时窗口，并上当前动画的命中框（§3.2 的 `hitBoxes`，与聊天页 `hitBoxFor` 同一规则：`byAnim` → `sleepingAnims` → `wideAnims` → `default`）。长大的窗口里其余部分（思考云、Zzz、音符、跳起时高出平时窗口的那一截）只画不认，从那里开始的触摸什么都不做：这一下本来就到不了下面的 App（窗口收走了），本意多半是点下面的按钮，不应该变成打开对话。Deepy typing 的电脑在它的 `byAnim` 框里，照常能点能拖；happy、waking 高出平时窗口的那一截，和聊天页一样不算命中（聊天页也按这段动画的命中框，不跟着跳）。实现见 `PetFrames.hit` |
| 移动 | 窗口位置只由我们自己动：拖动时每个触摸事件都按手指直接算出位置，松手吸附用自己的动画。窗口的大小和位置在同一次布局里一起变时（拎起长大、松手缩回、三段动画长大），系统默认会放约 0.4 秒的移动动画，其间不理后面的位置更新：拎起后宠物最多落后手指 220 像素、440 ms，再一下跳过去。所以每个悬浮窗都关掉它：API 34 起 `setCanPlayMoveAnimation(false)`，更早的系统设同一个私有标志 `PRIVATE_FLAG_NO_MOVE_ANIMATION` |
| 穿透 | 不做像素级穿透。Android 12 起，带 `FLAG_NOT_TOUCHABLE` 的不可信悬浮窗，如果窗口 alpha 高于 `InputManager.getMaximumObscuringOpacityForTouch()`（默认 0.8），系统会拦掉落在它下面的触摸，宠物又不能做成半透明。所以窗口要做小，窗口内的触摸都由我们自己处理。也因为这一条，不能一开始就按所有姿势的最大包围盒把窗口开大：透明的部分一样会挡住下面 App 的点击，限制可触摸区域或拆成两层窗口都绕不开（判定看的是窗口框，不是可触摸区域）。只在拖动时（手指本来就按在宠物上）和「超出平时窗口的画面」播放时临时长大，而且只朝需要的方向长。另开一个不可触摸的窗口专画溢出部分也查过（2026-11-01）：无障碍宿主的 `TYPE_ACCESSIBILITY_OVERLAY` 是可信窗口，不受这条限制；但 `TYPE_APPLICATION_OVERLAY` 要让触摸穿过，那个窗口的 alpha 只能到 0.8，跨过平时窗口边缘的思考云、道具会在边上出现一道明暗接缝，而且两个窗口要在拖动和吸附滑动时逐帧同步移动。所以没有采用 |
| 气泡 | 单独开一个小窗，可以点，收起即移除 |
| 动画 | 用 `Choreographer` 驱动，但只在帧号变化时 `invalidate` |

### 6.2 省电

- 灭屏、空闲变淡、App 回到前台时，完全停止绘制（变淡本身的 0.4 秒淡出除外）。
- 待机时不靠降帧来省电，因为降帧会让动作发卡。做法是停在静帧，每隔 8 到 15 秒完整播一次待机小动作。
- 有事件时按原速播放。
- 5 分钟无事自动收起，见 §2.7。

### 6.3 进程与前台服务

- Flutter 引擎被缓存，不随 Activity 销毁（`MainActivity.shouldDestroyEngineWithHost = false`）。所以只要进程还在，`PetMood` 就在跑。
- 本机引擎在跑时，悬浮窗挂在 `DshService` 上。只连远程主机时，用悬浮窗自己的前台服务，类型是 `specialUse`（manifest 里已经声明了 `FOREGROUND_SERVICE_SPECIAL_USE`）。
- 当前 `targetSdk` 是 28。Android 15 对「凭 SAW 在后台启动前台服务」的收紧按 target 生效，眼下不受影响，但将来提高 target 时必须先保证悬浮窗可见。在 `docs/architecture.md` 的 target 升级清单里记一笔。

### 6.4 权限引导

1. 用户打开「App 外显示」时：如果无障碍服务已开，直接用无障碍悬浮窗，不再申请权限；否则跳转 `ACTION_MANAGE_OVERLAY_PERMISSION`。
2. 从浏览器或文件管理器侧载安装、并且是 Android 13 及以上的机器：悬浮窗属于「受限设置」，Android 15 CDD 明确列入。按受限设置的引导，先打开应用信息页，允许受限制的设置。
3. vivo 和 OriginOS 另有自己的悬浮窗开关，默认关闭。`ACTION_MANAGE_OVERLAY_PERMISSION` 在部分机型上只跳到总列表，入口位置要真机核实。旧版系统上 `canDrawOverlays()` 不可靠，判断是否授权以 `addView` 成功为准。没开就停在引导页，不报错。
4. 被拒绝时开关退回关闭，宠物页那一行显示「未授权」，点它重新引导。
5. vivo 和小米另有「后台弹出界面」权限。单击悬浮窗去拉起 Activity 时可能被拦，被拦就退回发一条可点的通知，做法照 `SystemActions.kt:263-268`。

## 7. 隐私与成本

- 宠物不主动调用模型，不独立联网。标题先过 `secret_mask`；只有用户主动发出的「问一句」完成后显示回复开头。审批和单选问题按 §14 完整显示所需内容。
- 宠物只新增未发送的「问一句」草稿（App 私有 preferences），以及这些设置：选了哪只、大小、站位比例、悬浮窗位置、几个开关，以及「藏起来」「今天不显示」的截止时间。

## 8. 文案

| 位置 | 文案 |
|---|---|
| 气泡 | 做完了 · 出错了 · 等你确认 · 等你回答 · 标题 · 做完了 · 3 个对话做完了 |
| 长按菜单（App 内） | 换宠物 · 藏起来 1 小时 · 宠物设置 |
| 长按半轮盘（悬浮窗） | 问一句 · 截图并问 DSH-Go · 新对话 · 停止当前任务（运行中）· 切换主机（多个）· 今天不再显示 · 宠物设置 |
| 宠物页 | 宠物 · 大小（小 / 标准 / 大 / 自定义）· 安静模式 · App 外显示（有事时显示 / 一直显示）· 未授权 |

- 不写解释段落，不加感叹号，不用表情符号，不卖萌，不写催促或内疚式的话。
- 安静模式的说明只占一行：「只做动作，不冒气泡」。

## 9. 素材与许可

- 两只宠物的作者与授权见仓库根目录的 `ASSETS.md`。`pack.json` 的 `author`、`license`、`source` 如实填写，宠物页底部原样显示，并注明「非官方」。
- dsh-pet 的素材禁止商用，不打进 App。

## 10. 涉及的文件

本文的规则除了宠物自己的代码，还会改到这些文件：

| 文件 | 改什么 |
|---|---|
| `app/lib/state/notify_state.dart` | `AlertDelivery` 增加 `pet`，`deliveryFor` 读取宠物是否可见 |
| `app/lib/ui/notify/chat_alert_host.dart` | 走 `pet` 时不再插入横幅 |
| `app/lib/ui/chat/chat_list.dart` | 列表底部内边距加上宠物高度；把「回到底部」按钮的矩形上报为禁区 |
| `app/lib/ui/chat/empty_state.dart` | 宠物开启时隐藏静止的鲸尾 |
| `app/lib/ui/chat/widgets/activity_strip.dart` | 被接管时收起鲸尾的位置，左右内边距保持对称 |
| `app/android/.../notify/ChatNotifier.kt` | 悬浮窗可见时，done 和 failed 通知静默（还没有实现，见 §12 第 5 条） |

## 11. 验收

- **归约器**单测要覆盖：
  - §4.2 的每一行；
  - 优先级合并；
  - 完成去抖（续跑轮不庆祝）；
  - 升档立即、降档延迟 5 秒；
  - 一次性态的最短显示和自动回落；
  - notification 持续到处理完；
  - stopped 不庆祝；
  - 站位范围：在活动条上看当前对话，在输入框上看全局。
- **站位几何测试**：
  - 脚线和胶囊上沿的误差不超过 0.5 逻辑像素，键盘升起的动画中每一帧都要满足；
  - 拖动后吸附正确；
  - 拖进禁区会被推出；
  - 命中框外的点按能到达输入框、按钮和列表；
  - 弹出层打开时宠物不吃触摸。
- **清晰度**：在 devicePixelRatio 为 2.0、2.625、2.75、3.0、3.5 下截图并放大，每个美术像素都是等宽的整数个物理像素，边缘不糊。
- **提醒**：
  - 前台在聊天页、宠物可见时，别的对话做完只出宠物气泡，不出横幅；
  - 安静模式和宠物藏起来时，退回横幅；
  - 正在看的对话不冒气泡。
- **悬浮窗**：以下几种情况，在 Kotlin JVM 测试和模拟器里各走一遍：
  - 权限被拒；
  - 灭屏；
  - App 回到前台；
  - 进程只剩前台服务；
  - 被 `setHideOverlayWindows` 藏掉；
  - 空闲变淡；
  - 拖到「×」关闭；
  - 5 分钟自动收起；
  - 同一档位下，悬浮窗里宠物的身体高度与聊天页一致（两只宠物 × 小/标准/大 × dpr 2.0/2.625/2.75/3.0/3.5）；
  - 每个内置包、悬浮窗会播的每段动画、每一帧的不透明像素，都在它播放时的窗口里，也在吸附留出的范围里（JVM 测试解码 PNG 核对）；命中区不超出平时窗口和当前动画的命中框。
- **性能**：宠物待机时，聊天页不能因为宠物而每帧重绘；悬浮窗待机时，每分钟重绘的次数要和 §6.2 的节奏一致。
- **真机**：在 vivo 真机上验收。

## 12. 相对 2026-10-25 规格的改动

| # | 改动 | 原因 | 影响的部分 |
|---|---|---|---|
| 1 | 整数倍按**物理像素**算，位置对齐物理像素；尺寸按身体高度分小、标准、大三档 | 设备像素比 2.75 时，按逻辑像素算的整数倍落到物理像素上是 5.5 倍，像素宽窄不一，边缘会闪 | 聊天页、悬浮窗 |
| 2 | 加入 `cols`，可以用网格排帧。单图每边不超过 4096 像素，单段动画解码后建议不超过 8 MB（Deepy 6 段例外；App 内只解当前段加常驻 idle，缓存最多 2 段；悬浮窗降采样解码），按需解码 | Deepy 保留 5 倍时，单行横条宽 17,680 像素，一段解码约 18 MB | 宠物包、聊天页、悬浮窗 |
| 3 | 宠物站在活动条上时替当前对话说话，站在输入框上和在悬浮窗里时看全局 | 规格没说宠物反映哪个对话。接管鲸尾就必须和活动条一致 | 聊天页 |
| 4 | 宠物可见时，气泡**替代**现有的玻璃横幅；正在看的对话不冒气泡 | 现有前台横幅和宠物气泡会对同一件事各提醒一次 | 聊天页，以及 notify_state |
| 5 | 悬浮窗可见时，done 和 failed 的系统通知改为静默（`ResultSilence`；规格写的是「照常发，不减少」） | 悬浮窗气泡加系统横幅，又是对同一件事提醒两次。条数不减，只是不弹横幅、不响 | 悬浮窗 |
| 6 | 完成去抖 1.5 秒；stopped 不庆祝；升档立即、降档延迟 5 秒 | 目标续跑时每轮都会放彩纸；规格只说了 5 秒内不来回跳 | 聊天页 |
| 7 | notification 是持续态，直到处理完，不再自动回落 | Clawd 也是在有权限请求时锁定 notification。等你的事，不能 3 秒后就当没发生 | 聊天页、宠物包（notification 不写 `autoReturn`） |
| 8 | 默认站在左边 1/4 处；「回到底部」按钮是禁区；弹出层打开时宠物让位；列表底部给宠物留高度；输入框有焦点时不游走；游走平均 2 分钟一次 | 规格没有考虑右下角的「回到底部」按钮和胶囊，宠物也会盖住最后一行正文 | 聊天页，以及 chat_list |
| 9 | 跟随胶囊用 `LayerLink`，不逐帧读 `GlobalKey` | 键盘动画时会晚一帧，脚离开胶囊边 | 聊天页 |
| 10 | 悬浮窗窗口等于宽命中框，不做穿透；气泡单独开窗；空闲时原地变淡，不半藏到屏幕外（10-30 owner：半藏看起来像被切成两半）；拖到底部「×」关闭；悬浮窗不游走 | Android 12 起不可信悬浮窗的穿透规则；Clawd 的 mini 模式和悬浮球的通用做法 | 悬浮窗 |
| 11 | 省电不靠降帧，而是静帧加每隔 8 到 15 秒播一次待机动作 | 降帧会让动作发卡，静帧几乎零开销 | 悬浮窗 |
| 12 | 定义「最相关的对话」，由 Dart 算好随状态推给 Kotlin（通道里加 `target`） | 规格只写了「最相关」，没有定义 | 聊天页、悬浮窗 |
| 13 | 初版仅显示标题；2026-10-30 的显式交互扩展见 §14。标题仍过 `secret_mask`，宠物不主动调模型 | 悬浮窗在别的 App 上空、截屏和录屏时都看得见；悬浮窗上一点就批有点击劫持风险；dsh-pet 的碎碎念是反例 | 聊天页、悬浮窗 |
| 14 | pack.json 增加 `hitBoxes`、`idlePool`、`bonus`、`roam.faces`、`scale`、`cols` | 规格要求「命中区只算身体」，却没有命中框字段；`flip` 的含义不清；鲸娘的彩蛋动画没有地方放 | 宠物包、聊天页、悬浮窗 |
| 15 | 减弱动效时停在首帧、瞬移；气泡带 `liveRegion` | 规格没写。气泡替代横幅后，必须保留横幅原有的可访问性 | 聊天页 |
| 16 | 挠痒痒改为 1.1 秒内连点 3 下 | 和鲸娘原页一致，小目标上连点 4 下太难 | 聊天页 |
| 17 | 宠物开启时隐藏空状态里的静止鲸尾 | 一屏一个吉祥物 | empty_state |
| 18 | 素材许可要如实填写 | 见 `ASSETS.md` | 宠物包 |
| 19 | 悬浮窗的 `k` 与 App 内 `petDevicePixels` 逐值对齐：像素画包（含 scale > 1 的 Deepy）一律取整数，并保持小、标准、大至少各差 1（2026-11-01，修「悬浮窗里的鲸娘特别小」） | 悬浮窗原来只四舍五入一次，且只对 scale = 1 取整：鲸娘「大」在 dpr 1.84–3.06 只有 App 内的 2/3，「标准」在 dpr < 2.45 只有一半；Deepy 也小 5–12%。文档一直写着「悬浮窗和 App 内用同一档位」 | 悬浮窗 |
| 20 | 悬浮窗里每段动画都画全：帧格超出平时窗口的动画，播放期间窗口长到「平时窗口 ∪ 该段帧格」，不再只限 happy、waking、typing 三段；触摸只认平时窗口和当前动画的命中框（2026-11-01，修「子代理、思考的图在 App 外显示不全」） | §6.1 原来接受「其余状态的特效裁掉」，结果 juggling 的音符和道具、thinking 的思考云被截掉一大截（Deepy 的 conducting 上方 18 个美术像素）。窗口跟着画面长、并只朝需要的方向长，是在显示完整和少挡下面 App 之间的折中；溢出部分单开不可触摸窗口在应用悬浮窗上只能画成 80% 不透明，没有采用 | 悬浮窗 |
| 21 | 2026-11-14：`reactions` 每个反应可以有多个动画：跨版本用「基础名 + 编号」写法（`tickle`、`tickle2`…），数组只在 App 内可读；每次播放随机抽一段。`bonus` 从只对 attention 生效推广到所有非 idle 状态；1.1 秒内连点到第 6 下且包里有 `annoyed` 时播「烦了」并清空计数；`carrying` 接上真实导入（`UserPetsController.import()` 期间） | 一条反应只能写一个动画，同一个包的点按反馈完全重复；彩蛋只有 attention 用得上，其他状态多出来的动画只能当状态变体；连点超过 3 下后永远停在挠痒痒，没有升级反馈；`carrying` 一直只是预留字段，导入宠物包时既没有动画也不进状态归约 | 宠物包（`reactions` 可写数组或编号键、`bonus` 适用所有非 idle 状态）、聊天页（`pet_stage.dart` 的随机反应、全状态彩蛋、第 6 下 annoyed）、宠物信号（`pet_signals.dart` 的 `petCarryingProvider`）、导出与市场规范化（降到编号写法） |
| 22 | 2026-11-14：旧版 App 兼容回退——导出的包和市场规范化把 `reactions` 数组降级成基础名 + 编号的字符串写法；旧包缺状态、缺 `tiers`、缺 `reactions` 键时按 §3.2 末尾 / §3.7 的回退规则读 | 用户要求旧版 App 能读新版导出的包：旧版解析器对 `reactions` 只认字符串，数组会让整包被拒。基础名 + 编号让旧版只播第一个、忽略其余，新版仍能随机；回退规则保证只写了 `idle` 的包不被拒 | 宠物包解析（`pet_pack.dart` 的 `reactionMap`）、导出（`pet_library_export.dart`）、市场规范化（`pet_pack_validator.dart` 的 `_marketManifest`）、文档 §3.2 / §3.7 |

## 13. 第二期与不做

- **第二期**：
  - 导入 Clawd 主题 zip 和 Codex Pet zip；
  - 横屏和平板上的站位；
  - 宠物看向触摸点（替代桌面上的眼睛跟随）；
  - 悬浮窗气泡的多版本文案轮换。
- **不做**：
  - 养成数值；
  - 碎碎念和闲聊；
  - 多只宠物同屏；
  - 全屏游走；
  - 用宠物提醒用户回来用 App。


## 14. 悬浮窗「问一句」、请求处理与语音（2026-10-30）

### 14.1 问一句和目标

长按菜单的首项打开单独的、仅在打开期间可获焦点的小输入窗。显示目标对话与主机，提供「新对话」切换；返回键、点窗外收起并保留草稿。IME 根据输入窗实际屏幕位置和局部重叠量抬升，重复 inset 不累计尚未布局的偏移；键盘消失后回到原停靠位置。

目标优先为宠物当前代表、位于当前主机、已知空闲且可用的对话；其他情况新建当前主机对话。宠物可能正在提示另一台仍连接的本机，此时不会悄悄切换全局主机。菜单中的「切换主机」供用户明确选择，SSH 仅列已固定主机指纹的主机，DSH Remote 仅列已信任的主机。

`askTarget` 创建 offer，绑定 host、connection、连接代次和 session；发送时重新验证。主机变化、重连、会话进入运行/审批/问题等待状态时拒绝发送并保留文本。新对话复用 `SessionsController.create`，再走 `ChatController.waitForSync/send`，保留正式聊天的历史、requestId 与同步语义。新建后发送失败的重试复用同一 session，不重复建空对话。

发送成功后由真实会话事件驱动 thinking/working；该轮完成的气泡显示经过掩码的回复开头（原生最多两行），点击打开完整对话。其他对话完成不泄漏正文；合并多个会话的气泡不显示单条回复。

原生输入草稿逐次保存到 App 私有 preferences。Flutter 未附着或没有 action handler 时，通过受保护的 `EntryActivity` 将文字交给前台新对话输入框，**不自动发送**。拉起失败时保留原生草稿；ROM 阻挡后台弹出时仍有现有通知入口。引擎未连接时输入窗明确提示，不直接拉起引擎或假装发送成功。

### 14.2 气泡审批和问题

批准只允许 `allowOnce` 与 `reject`，不提供「以后都允许」。原生按钮复用 `PromptInputPolicy`：出现后延迟启用、拒绝遮挡触摸和已知自动注入，保留 TalkBack 路径。Dart 使用通知的 `ChatAlertsController` 和原始 request，通过对应 host client 回答；host、root session、eventId、请求代次 token 必须全部吻合，撤回、重连或旧窗口上的按钮无法批准新请求。

只有完整、短小、没有秘密掩码和方向控制字符的工具名及 **全部 JSON 参数** 可批准；命令的 cwd、写入内容、替换文本不会只缩成文件路径。超过字符上限或实际气泡四行容纳不下时只能「去确认」。手机操控关键步骤继续使用已有 `PhonePrompt` 明确确认链路，不经桌宠简化审批。

单选问题只在一题、最多三个不重复的短选项、没有选项说明、详情或计划审查语义且题目完整可见时直接答。否则「去回答」进入聊天。选项换行显示，不截断后仍允许选择；自定义答案、多选与计划批准均留在聊天。

### 14.3 离线语音与前台降级

输入窗的麦克风按住录音、松开转写，滑出取消。录音沿用 `WavRecorder` 和 `MicArbiter`，音频只交给 **本机** 的 `sensevoice-local`、`host-local` provider；不会因为当前主机或语音默认选择变化而把音频交给远端或云 provider。模型未准备好时提示到 App 下载。

没有麦克风权限、录音启动被系统拒绝，或 Android 的 `AudioRecordingConfiguration.isClientSilenced` 表明后台录音被静音时，前台打开独立语音对话框。复用聊天的 `VoiceInputController`，强制本机离线 provider，不覆盖已有聊天草稿。识别完成或点击「返回桌宠」后把文本交回原生草稿，App 返回后台并重开输入条，仍须用户点击发送。

不新增权限或 microphone 前台服务类型：现有桌宠服务继续 `specialUse`，本机引擎服务声明不变。2026-10-31 在 API 35 x86_64 模拟器（App targetSdk 28）实测原生录音得到 47,660 字节 WAV，`configs=1 silenced=false`，桌宠前台服务类型为 `specialUse`；本地测试 Host 固定返回转写文本，验证了回填和用户确认发送，没有验证识别模型。API 34、OEM 后台政策和权限拒绝／静音后的前台降级仍未实测。验收必须记录：App 不可见时录音 service 类型、是否拿到音频/被 silenced、启动异常、前台权限授予、转写回填和返回桌宠；分别测试 API 34/35，勿把模拟器静音输入当作权限通过。

### 14.4 半轮盘与截图（2026-11-04）

App 外长按菜单改为朝屏幕内侧的半轮盘，左右停靠镜像。原始触摸流在长按后继续路由到轮盘，不要求重新按下；滑向选项连续高亮、轻微放大并向外凸出，松手执行。中心死区、外圈之外、系统取消、多指打断、窗口/代次失效时不执行。普通单击/拖拽不变；无障碍长按提供可点选按钮，极小屏/极大字体优先保证完整标签可达。展开与选中反馈使用短缓出/逐帧插值，跟随系统关闭动画设置，不按每次 move 重建动画。

2026-11-11 重画（`PetMenuView.kt`、`PetWheelGeometry.kt`）：

- **形状**：方块按钮换成 52dp 的圆形图标，每个按钮占 62dp 弧长，半径 112–138dp（原 172–220dp），拇指从宠物身上够得到。名字画在按钮外侧同一条射线上，手指盖住图标时仍看得见；中间的提示框去掉。
- **底**：整圈画在一层跟主题走的柔光上（浅色 `#EDF1FA`、深色 `#12151B`，宠物身上留空，标签之外淡出），盖在任何应用上都读得清。窗口因此比按钮大一圈，圈内的触摸归轮盘。
- **手感**：按钮的大小跟着手指的角度连续变化，并把两侧的按钮沿弧线挤开，不再一格一格跳；选中项和触感反馈仍按扇区离散判定，带原来的角度迟滞。出场从中间向两头绽开，用带少量回弹的弹簧；收起反向。执行时那一颗留在原地放大淡出，外加一圈向外的描边。全部由同一个逐帧循环推进，关闭动画时直接到位。
- **原地松手保留**：长按后没有滑动就松手，轮盘留着（以前只有列表降级这样）。之后的触摸由轮盘窗口自己处理：点按钮执行，可以按住再滑到别的按钮，点别处收起。8 秒无操作自动收起照旧。
- **取消区**：离宠物中心不到半径一半（至少 52dp）的范围内不选中任何项。
「截图并问 DSH-Go」是用户主动操作，不经过 AI 手机操控工具：Android 11+ 已连接无障碍服务时，先隐藏宠物、轮盘及手机操控浮层，截取当前主屏，再自动返回 App。截图期间禁止状态刷新重新显示宠物；失败或操作失效后恢复浮层并清理私有缓存。安全窗口、缺少无障碍或系统不支持时显示稳定的本地化错误，不绕过权限和截图保护。

截图经私有临时目录与受保护的 `EntryActivity` / `ShortcutsPlugin` 进入 Flutter，消息为 `{kind: screenshot, path}`；原生同时验证进程 token 与缓存路径，不能用外部 Intent 附加任意私有文件。`SystemEntryHost` 复用 `ComposeRequest.fromShare` 校验、读取并删除临时副本，回到新对话输入区。旧对话草稿不动，新对话已有文字与附件按原预算合并；原生回填不创建模型请求、不自动发送或上传图片；网页模式沿用已有分享附件通路，也不提交提问。后台拉起被 ROM 阻挡时沿用通知入口。

### 14.5 验证入口

- Dart：`flutter test --no-pub test/pets/overlay/pet_actions_test.dart test/notify/notify_action_test.dart test/pets test/links test/chat/voice_model_route_test.dart test/chat/voice_fallback_test.dart`，及相关 analyze。
- Kotlin：`JAVA_HOME=/path/to/jdk-17 ./gradlew :app:testX64DebugUnitTest --tests '*pet.*' --tests '*ProcessLaunchGuardTest'`。`PetActionsTest` 覆盖完整请求/代次、单选退化、输入状态、菜单、位置和持有窗口策略；原窗口 owner 与政策测试一并回归。
- 模拟器：真实本机/远端 session 各发一轮；跨 host/重连/发送失败保留文字；停止只作用于菜单打开时的目标；短审批、长审批、手机关键步骤、四选项问题；无麦克风权限及后台 silenced 前台返回。`PET_PROBE --es cmd ask` 可打开输入窗，`requestToken` 仅用于假气泡截图，不代表真实审批已验收。

原生动作探针使用开发入口 `lib/dev/pet_actions_probe_main.dart`，不可作为发布入口。先以 `ANDROID_HOME=/path/to/android-sdk JAVA_HOME=/path/to/jdk-17 bash app/tool/build_pet_ui_dump.sh /tmp/pet-ui-dump` 编译独立 UI 读取 helper。在专用 debug 模拟器执行 `adb -s emulator-5556 root`，并以 `adb -s emulator-5556 shell settings put secure stylus_handwriting_enabled 0` 关闭 Gboard 手写教学弹层后，再运行 `python3 app/tool/pet_actions_probe.py --serial emulator-5556 --ui-dump-dex /tmp/pet-ui-dump/classes.dex --output /tmp/pet-actions-device.json`。helper 使用 `FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES` 读取真实窗口；普通 `uiautomator dump` 会暂停待测无障碍服务，不能用于这条验收链。探针等待 App 所属控件坐标稳定后点击，审批操作仍通过专用模拟器的实际 evdev 触摸设备，生产输入策略保持原样。
