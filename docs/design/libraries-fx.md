# How Libraries.dev effects are used in dsh-go

2026-11-14. The user said, "reference Libraries.dev effects to enrich the voice module and other applicable places; MIT, use freely, but it must fit the overall style, not gaudy, and be high-end, elegant, and refined."

The source is https://github.com/Jakubantalik/Libraries.dev (MIT, commit `387b049`). The nine libraries were translated as-is from the author's TypeScript, Swift, and Metal into `app/lib/ui/fx/`, with shaders in `app/shaders/fx/`. Every port was compared frame by frame with the original.

Not integrated:
- "Magnetic UI" and "voice position": the underlying model files are governed by `LICENSE-MODEL.md`, and commercial use requires payment.
- Pro presets: outside the scope of MIT.

## Rules (the author's usage rules, followed as-is)

- Waits shorter than 2 seconds add nothing; at 2 seconds or more, show a thinking orb with text beside it; after 3 seconds, add a border shimmer to the element that is doing work.
- Only one effect per area; do not stack two effects on the same element or on adjacent elements.
- Metal appears only once per page.
- Colors default to theme colors: analogous hues, low saturation; the author's presets remain optional.
- When the system "Reduce Motion" setting is on: always show a static frame, or degrade to a fade.

## Where they go

| Effect | Location | File |
|---|---|---|
| Thinking orb `ThinkingOrb` | Waiting for the first character (`TypingIndicator`, `breathing`); the graphic inside the thinking pill while thinking; while a tool is running (command = solving, editing files = composing, reading and searching = searching, subtask = working, todo = weaving, other = connecting); "typing" for bots, tavern, and companions | `ui/common/typing_indicator.dart`, `chat/widgets/thinking_pill.dart`, `tool_row.dart` |
| Voice ring `VoiceRing` | Center of the call page; optional ring, thin line, or orb (the original glass ball); screen-edge glow is kept only when the orb is selected | `ui/speech/voice_call_page.dart` |
| Voice glow `VoiceBeam` | During dictation, inside the composer glass, in a layer beneath the text, rising with the voice; sweeps left and right while recognizing | `ui/chat/composer.dart` |
| Bot avatar `BotAvatar` | DS bots without a photo (a fixed one per id, using its own color); agents (a fixed one per name); jumps while running. Stacked group avatars still use initials | `ui/bots/bot_avatar.dart`, `ui/agents/agent_widgets.dart` |
| Edge color band (Distortion waves rim) | During phone control, a soft, uneven color band stays along the screen edge, with bulges slowly drifting and breathing; native Kotlin implementation (`phone/a11y/EdgeBeam.kt`, Android 13+ uses AGSL); hidden during screenshots and gesture injection | `docs/design/phone-control.md` |
| Liquid metal | Welcome page title, "New version" badge | `onboarding/welcome_page.dart`, `update/update_tiles.dart` |
| Liquid `Liquid` | When Dynamic effects are enabled, the slider of the segmented control (the author's tab bar parameters) | `ui/common/segmented_pill.dart` |
| Image `ImageGeneration` | Placeholder while image generation is in progress: a theme-colored pixel mosaic with progress text on top | `chat/media/media_card.dart` |
| Distortion waves | When switching to the companion cabin or tavern, the new page pushes up with a theme-colored ripple; chromatic aberration adjusted from 0.78 to 0.35 | `ui/modes/mode_switch.dart` |

## Not verified on real devices

- Whether the shaders appear upside down on the GLES backend.
- Frame rate on low- and mid-range devices.
- How the phone-control edge color band looks at real screen rounded corners.
- How the ripple screenshot behaves when it encounters a platform view (WebView).
