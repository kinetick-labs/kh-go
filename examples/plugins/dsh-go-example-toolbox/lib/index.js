// dsh-go-example-toolbox: the newer native places, each in a few lines.
//
//   composer.tools Select template opens a panel as a sheet (no host code); character count reads the draft
//   session.actions Mark this conversation acts on the whole chat, from Info in the side panel
//   turn.note         a few characters at the end of each turn's footnote
//   placement plugin Status shows on the detail page of the plugin itself
//
// `caps.surfaces` keeps it honest on an older app, which has none of these.
export const name = 'dsh-go-example-toolbox'

const TEMPLATES = [
  { id: 'daily', title: '"Daily report"', text: '"Write a daily report covering what you did today, what problems you encountered, and what you will do tomorrow."' },
  { id: 'review', title: '"Code review"', text: '"Review this change and start with the highest-risk issues."' },
]

export function apply(ctx) {
  ctx.inject(['dshGo'], (ctx) => {
    const marked = new Set()

    ctx.dshGo.on('count', (scope) => ({ toast: `输入框里有 ${[...(scope.draft ?? '')].length} 个字` }))

    ctx.dshGo.on('mark', (scope) => {
      marked.add(scope.sessionId)
      ctx.dshGo.refresh('about')
      return { toast: '"Marked"' }
    })

    // The demo says which turn it is, for the first 20. A real plugin pushes what it measured: cost,
    // cache hits. Older bridges have no turnNote, and the panels below must still register there.
    if (typeof ctx.dshGo.turnNote === 'function') {
      ctx.dshGo.turnNote('turn', (scope, emit) => {
        emit(Object.fromEntries(Array.from({ length: 20 }, (_, i) => [i + 1, { text: `第 ${i + 1} 轮` }])))
        return () => {}
      })
    }

    ctx.dshGo.panel('picker', {
      view: {
        type: 'list',
        items: TEMPLATES.map((t) => ({ title: t.title, action: { id: 'use', args: { id: t.id } } })),
      },
      actions: {
        use: (scope, event) => ({ insert: TEMPLATES.find((t) => t.id === event.value?.id)?.text ?? '' }),
      },
    })

    ctx.dshGo.panel('about', {
      view: (scope, caps) => ({
        type: 'stack',
        children: [
          { type: 'metric', label: '"Marked conversations"', value: String(marked.size) },
          ...(caps.surfaces?.includes('session.actions') ? [] : [{ type: 'callout', tone: 'info', text: '"After updating the App, you can mark conversations in the right sidebar."' }]),
        ],
      }),
    })
  })
}
