# Deepy the Little Whale: A Clawd on Desk Theme Pack

This is a pixel-art little whale desktop pet for DeepSeek-powered coding agents, a counterpart to Clawd's little crab. It is an unofficial fan theme and is not affiliated with DeepSeek or Anthropic.

- The canvas `viewBox` is 52×52 (logical pixels). The animation assets are 260×260 APNGs (5× export, with real semi-transparent shadows), at 20 fps.
- The idle state uses `idle-follow.svg`, which contains three groups: `#eyes-js`, `#body-js`, and `#shadow-js`. The eyes follow the mouse, and it also has CSS breathing, blinking, and tail wagging.
- It has been validated with Clawd's built-in `scripts/validate-theme.js`, and all checks pass. It has also been strictly loaded with its `theme-loader`; after the SVG passes through the sanitizer, the content is unchanged.

## Installation

1. Copy the entire `deepy-whale/` folder (with `theme.json` directly at the top level) into the following directory:
   - Windows: `%APPDATA%/clawd-on-desk/themes/deepy-whale/`
   - macOS: `~/Library/Application Support/clawd-on-desk/themes/deepy-whale/`
   - Linux: `~/.config/clawd-on-desk/themes/deepy-whale/`
2. In Clawd, open `Settings...` → `Theme` and select **Deepy the Little Whale**. If it isn't in the list, restart Clawd once.
3. To make the little whale work with DeepSeek, connect DeepSeek Harness in `Settings...` → `Agents` (experimental). Other supported agents can drive it too.

## State mapping

| Clawd state / slot | Trigger event | File | Action |
|---|---|---|---|
| idle | No task | idle-follow.svg | Eyes follow the mouse, breathing, blinking, tail wagging |
| idleAnimations | Random idle | idle.apng / idle-look.apng / idle-spout.apng | Breathing, looking around, happy water spout |
| thinking | UserPromptSubmit | thinking.apng | Thought cloud, bouncing wave dots, a flash of inspiration |
| working (1 session) | PreToolUse / PostToolUse | typing.apng | Lying behind the keyboard writing code, doing a little hop after finishing a segment |
| working (2 sessions) | Same as above | music.apng | Wearing headphones and grooving |
| working (3 or more sessions) | Same as above | building.apng | Wearing a hard hat and pushing falling bricks back upright |
| juggling (1 subagent) | SubagentStart | music.apng | Wearing headphones and grooving |
| juggling (2 or more subagents) | SubagentStart | conducting.apng | Keeping time with its tail, with three little whale clones working |
| error | PostToolUseFailure | error.apng | Startled shaking, ✕, smoke, stars in eyes |
| attention | Stop / PostCompact | happy.apng | Somersault celebration, confetti, ✓ |
| notification | PermissionRequest | notification.apng | Exclamation bubble ringing a bell, hopping while swinging its tail |
| sweeping | PreCompact | compacting.apng | Sucks in context fragments, compresses them into blocks, and spits them out |
| carrying | WorktreeCreate | carrying.apng | Hurries along hopping with a box on its head |
| sleeping | 60 seconds of inactivity | sleeping.apng | Nightcap, snot bubble, Zzz |
| waking | Move the mouse while sleeping | waking.apng | Wakes with a start and springs up, nightcap flying off |
| roam | Free roam | roam-hop.apng | Bounces forward on its belly (`roamFlipAssets: true`) |
| reactions.clickLeft / clickRight | Double-click the left half / right half | react-left.apng / react-right.apng | Jelly-like bounce back, hearts pop out |
| reactions.double | Click quickly 4 times | react-double.apng | Gets tickled and shakes with laughter |
| reactions.drag | Drag | react-drag.apng | Picked up, swings like a pendulum, flails in panic |

## Currently unsupported features

- Mini mode (`miniMode.supported: false`). Enabling it would require drawing 8 more mini states.
- Headwear and mouth accessory catalog (`customization.accessories`).
- The sleep sequence uses `direct` mode: after 60 seconds of inactivity it goes directly to `sleeping`, and plays `waking` when awakened.
