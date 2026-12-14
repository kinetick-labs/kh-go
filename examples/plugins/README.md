# Example Plugin

[English](#english)

| Plugin | Shows | Needs the bridge |
|---|---|---|
| [`dsh-go-example-weather`](dsh-go-example-weather/) | Tool card: tool result drawn as a native weather card (`presentationMeta`) | No, any host |
| [`dsh-go-example-usage`](dsh-go-example-usage/) | Status strip + panel + live data: tokens of this chat / today | Yes |
| [`dsh-go-example-quick`](dsh-go-example-quick/) | Capsules (static and invoked) + reply menu + deferred result (clipboard translated by the default model) | Yes |
| [`dsh-go-example-readaloud`](dsh-go-example-readaloud/) | v1.2 capabilities: read a reply aloud, stop on speech, 10-per-second caption, floating caption | Yes |
| [`dsh-go-example-styles`](dsh-go-example-styles/) | View v2: semantic text, spans, readable colors, cards and proportional columns with v1 text fallbacks | Yes |
| [`dsh-go-example-album`](dsh-go-example-album/) | Chat page's Plugins sheet: gallery, empty state, ring and trend, in the app's palette | Yes |
| [`dsh-go-example-toolbox`](dsh-go-example-toolbox/) | Newer places: plus panel tools, chat actions, turn notes, panel on the plugin page, panel as a sheet | Yes |
| [`dsh-go-example-overlay`](dsh-go-example-overlay/) | Web seams: opt-in draggable / tappable overlay + three single-package entries (sidebar footer, settings tab, detail section); no extra dependencies or build chain | For app seams; not required in KH Go Web |

Install: `dsh plugin --profile web add /absolute/path/to/<plugin>`. End to end: `e2e/host-e2e.sh` (real KH Go + bridge, installs the three the way a person does). MIT © KH Go-TUI (ccch1mneyyy).
