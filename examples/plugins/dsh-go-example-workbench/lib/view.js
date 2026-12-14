// Plain JSON keeps this example installable without a runtime SDK dependency.
const b = (path) => ({ $: `data.${path}` })
const text = (text, style) => ({ type: 'text', text, ...(style ? { style } : {}) })
const input = (type, key, label, props = {}) => ({ type, label, bind: `data.form.${key}`, ...props })
const png = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aDQAAAABJRU5ErkJggg=='

export function workbenchView(_scope, caps = {}) {
  const en = caps.locale?.startsWith('en') === true
  const t = (zh, english) => en ? english : zh
  if (!caps.components?.includes('textField') || !caps.components?.includes('form')) {
    return {
      v: 1, type: 'stack', title: t('Workbench', 'Workbench'), children: [
        text(t('The current app shows a settings summary.', 'This app displays the settings summary.')),
        { type: 'keyValue', items: [[t('Name', 'Name'), b('form.name')], [t('Quantity', 'Count'), b('form.count')], [t('Amount', 'Amount'), b('form.amount')]] },
      ],
    }
  }
  return {
    v: 2, type: 'stack', accent: '#3D6F9C', title: t('Workbench', 'Workbench'), style: { gap: 'L' }, children: [
      text(t('Leave settings here', 'Make it your workspace'), { size: 'title', weight: 'semibold', color: 'accent' }),
      {
        type: 'text', text: t('Edits are local and sync after saving.', 'Edit locally, then save to sync.'),
        spans: [{ text: t('Local draft', 'Local draft'), weight: 'bold', background: 'blue' }, { text: t(' · Sync after saving', ' · sync on save'), color: 'gray' }],
      },
      { type: 'tabs', items: [
        { label: t('Settings', 'Settings'), children: [{ type: 'form', label: t('Preferences', 'Preferences'), submit: 'save', submitLabel: t('Save settings', 'Save settings'), children: [
          input('textField', 'name', t('Name', 'Name'), { required: true, minLength: 2, maxLength: 80, placeholder: t('Name the workbench', 'Name your workspace') }),
          input('textField', 'notes', t('Note', 'Notes'), { multiline: true, maxLines: 4, maxLength: 500 }),
          input('number', 'amount', t('Unit price', 'Unit price'), { min: 0, max: 10000, required: true }),
          input('stepper', 'count', t('Quantity', 'Count'), { min: 1, max: 20 }),
          input('toggle', 'enabled', t('Enable reminders', 'Enable reminders'), { onChange: 'change' }),
          input('slider', 'level', t('Intensity', 'Intensity'), { min: 0, max: 100, step: 5, onChange: 'change' }),
          input('slider', 'range', t('Range', 'Range'), { min: 0, max: 100, step: 5, range: true }),
          input('select', 'category', t('Category', 'Category'), { options: [{ label: t('Personal', 'Personal'), value: 'personal' }, { label: t('Team', 'Team'), value: 'team' }] }),
          input('segmented', 'mode', t('Mode', 'Mode'), { options: [{ label: t('Focus', 'Focused'), value: 'focused' }, { label: t('Relaxed', 'Relaxed'), value: 'relaxed' }] }),
          input('chips', 'tags', t('Tag', 'Tags'), { multi: true, options: ['design', 'writing', 'code'] }),
          input('date', 'date', t('Date', 'Date')),
          input('time', 'time', t('Time', 'Time')),
          input('rating', 'rating', t('Rating', 'Rating'), { max: 5 }),
          { type: 'metric', label: t('Total', 'Total'), value: { '=': 'data.form.amount * data.form.count' }, caption: t('Update with local input', 'Updates with local edits') },
        ] }] },
        { label: t('Preview', 'Preview'), children: [
          { type: 'grid', columns: 2, children: [
            { type: 'stack', style: { card: 'outlined', padding: 'M' }, children: [{ type: 'badge', text: t('Connected', 'Connected') }, { type: 'metric', label: t('Saved', 'Saves'), value: b('saves') }] },
            { type: 'stack', style: { card: 'tinted', padding: 'M' }, children: [{ type: 'avatar', src: png, alt: t('Sample avatar', 'Example avatar') }, { type: 'tag', text: 'native' }] },
          ] },
          { type: 'divider' },
          { type: 'carousel', items: [
            { label: t('Local', 'Local'), children: [text(t('Input is kept in the App first.', 'Inputs stay in the app first.'))] },
            { label: t('Sync', 'Sync'), children: [text(t('Saving goes through invoke; the result is written back via patch.', 'Save invokes the plugin; patch writes the result back.'))] },
          ] },
          { type: 'accordion', items: [
            { label: t('Data format', 'Data format'), children: [{ type: 'codeBlock', language: 'javascript', code: 'return { patch: { form: validatedValues } };' }] },
            { label: t('Resource boundaries', 'Resource limits'), children: [text(t('No external images, and scripts are not executed.', 'No external images or script execution.'))] },
          ] },
          { type: 'collapsible', label: t('More info', 'More details'), children: [text(t('This example uses in-process data and restores initial values after reload.', 'This example stores data in memory and resets when reloaded.'), { size: 'caption', italic: true })] },
          { type: 'timeline', items: [
            { label: t('Edit', 'Edit'), children: [text(t('Update the local view immediately.', 'Update the local view immediately.'))] },
            { label: t('Verify', 'Validate'), children: [text(t('The app and plugin each verify separately.', 'The app and plugin validate independently.'))] },
            { label: t('Save', 'Save'), children: [text(t('Use the write-back value after confirmation.', 'Adopt returned values after confirmation.'))] },
          ] },
          { type: 'spacer', size: 'S' },
        ] },
      ] },
    ],
  }
}
