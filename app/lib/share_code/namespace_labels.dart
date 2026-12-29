// Product names for DSH settings namespaces (the Loader entry ids
// `settings/describe` reports), for the share checklist and the import diff.
// Unknown namespaces show their id.

import '../l10n/l10n.dart';

Map<String, String> _labels(L10n l10n) => {
  'agent-default-model': l10n.pluginsNamespaceDefaultModel,
  'agent-preset-registry': l10n.pluginsNamespaceDefaultPreset,
  'agent-loop': l10n.pluginsNamespaceAgent,
  'subagent': l10n.pluginsNamespaceSubagent,
  'subagent-model-selection-settings': l10n.pluginsNamespaceSubagentModels,
  'llm-deepseek': l10n.pluginsNamespaceDeepSeekModel,
  'llm-deepseek-account': l10n.pluginsNamespaceAccountModel,
  'llm-pi-ai': l10n.pluginsNamespaceCustomModels,
  'web': l10n.pluginsNamespaceNetwork,
  'web-search-deepseek': l10n.pluginsNamespaceWebSearch,
  'web-deepseek-api': l10n.pluginsNamespaceSearchApi,
  'bash-sandbox': l10n.pluginsNamespaceCommands,
  'permission': l10n.pluginsNamespacePermissions,
  'cot-translation': l10n.pluginsNamespaceThinkingTranslation,
  'translator': l10n.pluginsNamespaceTranslation,
  'locale': l10n.pluginsNamespaceLanguage,
  'ui-theme': l10n.pluginsNamespaceWebAppearance,
  'ui-chat': l10n.pluginsNamespaceWebChat,
  'ui-conversation': l10n.pluginsNamespaceWebInput,
  'ui-settings': l10n.pluginsNamespaceWebSettings,
  'ui-settings-general': l10n.pluginsNamespaceWebGeneral,
  'auto-review': l10n.pluginsNamespaceAutoReview,
  'agent-team': l10n.pluginsNamespaceAgentTeam,
  'speech-to-text': l10n.pluginsNamespaceVoiceInput,
};

/// 「子代理」 for `subagent`; the id itself when unknown.
String namespaceLabel(String ns, {L10n? l10n}) => (_labels(l10n ?? appL10n))[ns] ?? ns;

/// Whether [ns] has a product name (unknown ones are drawn in mono).
bool hasNamespaceLabel(String ns) => _labels(appL10n).containsKey(ns);
