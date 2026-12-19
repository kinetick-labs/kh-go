export function closeMessage({ locale, prAuthor, repoUrl }) {
  const zh = [
    `Hi @${prAuthor}，感谢关注 dsh-Go。`,
    '',
    '"dsh-Go currently **does not accept any external Pull Requests** (no code, docs, config, or templates), so this PR will be automatically closed."',
    '"You may keep or delete your branch; closure reflects repository policy only and does not reject your work."',
    '',
    `有功能建议、改进想法或 bug 反馈，请开 issue：${repoUrl}/issues/new/choose`,
    '"Clearly describe the use case and expected behavior; for bugs, include the App version, Android version, device model, and minimal reproducible steps."',
    '',
    '"Maintainers will manually reopen when they explicitly need this implementation; reopen by anyone else will be closed again."',
    '',
    `政策见 ${repoUrl}/blob/main/CONTRIBUTING.md 与 ${repoUrl}/blob/main/AGENTS.md`,
  ]
  const en = [
    `Hi @${prAuthor}, thanks for your interest in dsh-Go.`,
    '',
    'dsh-Go currently does **not accept any external pull requests** (code, docs, configuration or templates), so this PR is being closed automatically.',
    'Your branch is yours to keep or delete; closing only reflects the repository policy.',
    '',
    `For feature ideas, improvements or bug reports, please open an issue: ${repoUrl}/issues/new/choose`,
    'Describe the use case and expected behavior; for bugs include the app version, Android version, device model and minimal reproducible steps.',
    '',
    'If the maintainer explicitly wants this implementation, they can reopen the PR; reopening by anyone else will be closed again.',
    '',
    `Policy: ${repoUrl}/blob/main/CONTRIBUTING.md and ${repoUrl}/blob/main/AGENTS.md`,
  ]
  return (locale === 'zh' ? zh : en).join('\n')
}
