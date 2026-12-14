// If Chinese characters make up ≥ 20% of "Chinese + letters" in the title + body, or Chinese characters ≥ 12, return Chinese.
// First strip template comments, code blocks, and URLs to avoid API names inflating the Latin-letter count.
export function detectReplyLocale(title, body) {
  const text = `${title || ''}\n${body || ''}`
    .replace(/<!--[\s\S]*?-->/g, ' ')
    .replace(/```[\s\S]*?```/g, ' ')
    .replace(/`[^`]+`/g, ' ')
    .replace(/https?:\/\/\S+/g, ' ')
  const cjk = (text.match(/\p{Script=Han}/gu) || []).length
  const latin = (text.match(/[A-Za-z]/g) || []).length
  if (cjk === 0) return 'en'
  if (latin === 0) return 'zh'
  return (cjk / (cjk + latin) >= 0.2 || cjk >= 12) ? 'zh' : 'en'
}
