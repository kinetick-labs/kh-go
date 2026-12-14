// Chinese titles and enum labels for popular plugins, checked against the published version
// noted on each namespace. Copy only: no defaults, aliases or units.
import 'schema_fields.dart';

// l10n:keep-begin Chinese-only data; namespace_copy excludes this table in English.
const pluginNamespaceTitlesZh = <String, String>{
  'dsh-context': 'Context management',
  'imagegen': 'Image Generation Workbench',
  'auto-review': 'AI automatic review',
  'furongjun1999-dsh-memory': 'Lingshu Memory',
  'agent-teams': 'Agent team',
  'mobile-access': 'Mobile access',
  'anime-find': 'Anime search',
  'dsh-media': 'Images and Video',
  'univer': 'Tables and Documents',
  'speech-to-text-sensevoice': 'SenseVoice local recognition',
};

const pluginNamespaceCopyZh = <String, Map<String, FieldCopy>>{
  // dsh-context 0.78.2; bundle row: dsh-context.
  'dsh-context': {
    'maxRequestSteps': FieldCopy(label: 'Request step retention limit'),
    'maxKeptTurns': FieldCopy(label: 'Conversation turn retention limit'),
    'maxEvents': FieldCopy(label: 'Event retention limit'),
    'maxNodes': FieldCopy(label: 'Node retention limit'),
    'maxArchiveNodes': FieldCopy(label: 'Archived node retention limit'),
    'maxFileOps': FieldCopy(label: 'File operation retention limit'),
    'maxCommands': FieldCopy(label: 'Command retention limit'),
    'maxCommandChars': FieldCopy(label: 'Command character limit'),
    'defaultPlacement': FieldCopy(
      label: 'Context panel entry',
      choices: {'all': 'All', 'tab': 'Tab', 'sidebar': 'Sidebar', 'hide': 'Hide'},
    ),
    'defaultGranularity': FieldCopy(
      label: 'Trend chart · Granularity',
      choices: {'step': 'Step', 'turn': 'Round'},
    ),
    'defaultTrendMode': FieldCopy(
      label: 'Trend chart · Display mode',
      choices: {'total': 'Full', 'delta': 'Incremental'},
    ),
    'defaultDeltaBase': FieldCopy(
      label: 'Context browser · comparison baseline',
      choices: {'step': 'Step', 'turn': 'Round'},
    ),
    'defaultToolSort': FieldCopy(
      label: 'Tool definitions · Sorting',
      choices: {'size': 'By size', 'count': 'By count', 'name': 'By name'},
    ),
    'defaultFileSort': FieldCopy(
      label: 'File activity · Sorting',
      choices: {
        'count': 'By count',
        'lines': 'By lines',
        'latest': 'By latest',
        'path': 'By path',
        'name': 'By file name',
      },
    ),
    'insightsEntry': FieldCopy(
      label: 'Context insights',
      choices: {'show': 'Show', 'hide': 'Hide'},
    ),
    'defaultDurationCurve': FieldCopy(
      label: 'Trend chart · Duration curve',
      choices: {'show': 'Show', 'hide': 'Hide'},
    ),
    'overviewAutoSteps': FieldCopy(
      label: 'Trend chart · Auto overview',
      choices: {'100': '100 steps', '200': '200 steps', '300': '300 steps', 'off': 'Disabled'},
    ),
    'defaultOverviewRange': FieldCopy(
      label: 'Context insights · Default time range',
      choices: {'today': 'Today', '7d': 'Last 7 days', '30d': 'Last 30 days', 'all': 'All'},
    ),
    'fleetTab': FieldCopy(
      label: 'Formation tabs',
      choices: {'show': 'Show', 'hide': 'Hide'},
    ),
    'promptPrefix': FieldCopy(label: 'System prompt prefix', hint: 'Prepend to the system prompt'),
    'promptSuffix': FieldCopy(label: 'System prompt suffix', hint: 'Append to the system prompt'),
  },
  // @dickpy/dsh-imagegen 1.10.0; bundle row: imagegen.
  'imagegen': {
    'enabled': FieldCopy(label: 'Enable plugin', hint: 'The image generation panel will be unavailable after disabling'),
    'announceToAgent': FieldCopy(label: 'Announce this plugin to the Agent', hint: 'Write capabilities into the system prompt'),
    'allowAgentImageGeneration': FieldCopy(
      label: 'Allow the Agent to call image generation',
      hint: 'The sidebar workbench is not affected by this switch',
    ),
    'channels': FieldCopy(label: 'Provider channels', hint: 'Image service and model configuration'),
    'defaultChannelId': FieldCopy(label: 'Default channel ID'),
    'defaultModel': FieldCopy(label: 'Default model'),
    'promptApiUrl': FieldCopy(label: 'Chat API URL'),
    'promptApiKey': FieldCopy(label: 'Chat API key (optional)'),
    'promptModel': FieldCopy(label: 'Chat model'),
    'localStoragePath': FieldCopy(label: 'Local image storage directory'),
    'storageEnabled': FieldCopy(label: 'Enable object storage sync', hint: 'Asynchronously sync local images to object storage'),
    'storageEndpoint': FieldCopy(label: 'Endpoint (including bucket)'),
  },
  // dsh-auto-review 0.15.0; bundle row: auto-review.
  'auto-review': {
    'enableByDefault': FieldCopy(label: 'Enable automatic review by default'),
    'toolsPolicy.default': FieldCopy(
      label: 'Default tool review policy',
      hint: 'Applies to tools not configured separately',
      choices: {'ai': 'Reviewed by AI', 'human': 'Hand over for manual review', 'never': 'Reject approval request'},
    ),
    'reviewerModel': FieldCopy(label: 'Review model'),
    'reviewerModelProvider': FieldCopy(label: 'Review model provider'),
    'reviewerTimeoutMs': FieldCopy(label: 'Review timeout'),
    'reviewerGuidance': FieldCopy(label: 'Review guidance text'),
    'maxReviewsPerTurn': FieldCopy(label: 'Max reviews per round'),
    'maxFailuresPerTurn': FieldCopy(label: 'Max failures per round'),
    'contextBudget.turns': FieldCopy(label: 'Review context rounds'),
    'contextBudget.maxChars': FieldCopy(label: 'Review context character limit'),
    'language': FieldCopy(label: 'Review language', choices: {'en': 'English', 'zh': 'Chinese'}),
  },
  // @furongjun1999/dsh-memory 0.9.17; bundle row: furongjun1999-dsh-memory.
  'furongjun1999-dsh-memory': {
    'serverName': FieldCopy(label: 'Memory service name'),
    'python': FieldCopy(label: 'Python program path'),
    'dbPath': FieldCopy(label: 'Memory database path'),
    'identity': FieldCopy(label: 'Identity name'),
    'toolAliases': FieldCopy(label: 'Compatible tool alias', hint: 'Keep old tool name aliases'),
    'memory.userMessage': FieldCopy(label: 'Save user messages as memories'),
    'memory.assistantMessage': FieldCopy(label: 'Save assistant messages as memories'),
    'memory.toolResult': FieldCopy(label: 'Save tool results as memories'),
    'memory.autoRecall': FieldCopy(label: 'Automatically recall memory'),
    'memory.autoRecallLimit': FieldCopy(label: 'Max automatic recall count'),
    'memory.contextWindow.enabled': FieldCopy(
      label: 'Short-term conversation window',
      hint: 'Control window recording and context injection',
    ),
    'memory.contextWindow.turns': FieldCopy(
      label: 'Records kept in window',
      hint: 'Counted by number of records, not conversation turns',
    ),
    'toolCallTimeoutMs': FieldCopy(label: 'Tool call timeout'),
  },
  // @nanmicoder/dsh-agent-teams 0.1.27; bundle row: agent-teams.
  'agent-teams': {
    'stateDir': FieldCopy(label: 'Team status directory', hint: 'Save team and message state'),
    'memberProvider': FieldCopy(label: 'Member startup method'),
    'memberModel': FieldCopy(label: 'Member model'),
    'memberLlmProvider': FieldCopy(label: 'Member model provider'),
    'executionPrompt': FieldCopy(label: 'Member execution prompt'),
    'maxMembers': FieldCopy(label: 'Member limit'),
    'memberMaxDepth': FieldCopy(label: 'Maximum member subagent depth', hint: '0 means no further subagents may be created'),
    'profiles': FieldCopy(label: 'Team configuration plan'),
    'slashCommand': FieldCopy(label: 'Slash command entry'),
  },
  // dsh-mobile 0.7.0; bundle row: mobile-access.
  'mobile-access': {
    'listenHost': FieldCopy(label: 'Listen address'),
    'listenPort': FieldCopy(label: 'Listen port'),
    'publicOrigin': FieldCopy(label: 'Public access address'),
    'upstreamOrigin': FieldCopy(label: 'Upstream service address'),
    'setupFile': FieldCopy(label: 'Access settings file'),
    'stateFile': FieldCopy(label: 'Device status file'),
    'customCssFile': FieldCopy(label: 'Custom style file'),
    'customScriptFile': FieldCopy(label: 'Custom script file'),
    'maxDevices': FieldCopy(label: 'Device limit'),
    'maxSessions': FieldCopy(label: 'Conversation limit'),
    'maxConnections': FieldCopy(label: 'Connection limit'),
    'upstreamTimeoutMs': FieldCopy(label: 'Upstream request timeout'),
  },
  // @cocofhu/anime-find 0.1.12; bundle row: anime-find.
  'anime-find': {
    'mikanHost': FieldCopy(label: 'Mikan site'),
    'anibtHost': FieldCopy(label: 'AniBT site'),
    'gardenHost': FieldCopy(label: 'AnimeGarden API'),
    'timeoutMs': FieldCopy(label: 'Upstream request timeout'),
    'userAgent': FieldCopy(label: 'Request UA'),
    'maxResults': FieldCopy(label: 'Search result limit'),
    'sources': FieldCopy(label: 'Enabled search sources'),
    'streamEnabled': FieldCopy(label: 'Enable streaming playback'),
    'streamRules': FieldCopy(label: 'Streaming rules', hint: 'CSS, XPath, or selector script'),
  },
  // @ccch1mneyyy/dsh-media 0.2.1; bundle row: dsh-media.
  'dsh-media': {
    'services': FieldCopy(label: 'Media service'),
    'defaults.serviceId': FieldCopy(label: 'Default service ID', hint: 'Leave blank to use the first configured service'),
    'defaults.modelId': FieldCopy(label: 'Default model ID', hint: 'Leave blank to use the first item of the selected service'),
    'limits.maxVideoBytes': FieldCopy(label: 'Video original byte limit'),
    'limits.maxImages': FieldCopy(label: 'Max images per request'),
    'limits.maxImageBytes': FieldCopy(label: 'Max bytes per original file'),
    'limits.maxResponseBytes': FieldCopy(label: 'Service response byte limit'),
    'limits.maxTotalImageBytes': FieldCopy(label: 'Maximum total bytes per original file'),
  },
  // dsh-univer-office 0.3.9; bundle row: univer.
  'univer': {
    'autoOpenLivePreview': FieldCopy(label: 'Automatically open live preview'),
    'conversationReviewCards': FieldCopy(label: 'Conversation review card'),
    'gatewayPort': FieldCopy(label: 'Collaboration gateway port'),
    'autoStartGateway': FieldCopy(label: 'Automatically start collaboration gateway'),
    'gatewayStartupTimeoutMs': FieldCopy(label: 'Gateway startup timeout'),
    'gatewayRequestTimeoutMs': FieldCopy(label: 'Gateway request timeout'),
    'screenshotMaxPages': FieldCopy(label: 'Screenshot page limit'),
    'screenshotMaxPixels': FieldCopy(label: 'Screenshot pixel limit'),
    'browserExecutablePath': FieldCopy(label: 'Browser executable path'),
    'resourceCacheRoot': FieldCopy(label: 'Resource cache directory'),
  },
  // @deepseek-ai/dsh-experimental-speech-to-text-sensevoice unknown (owning bundle is 0.2.1-rc.4); bundle row: speech-to-text-sensevoice.
  'speech-to-text-sensevoice': {
    'providerId': FieldCopy(label: 'Recognition service ID'),
    'dataRoot': FieldCopy(label: 'Recognition service data directory'),
    'modelDirectory': FieldCopy(label: 'Model directory'),
    'vadModelPath': FieldCopy(label: 'Voice activity detection model path'),
    'precision': FieldCopy(
      label: 'Model precision',
      choices: {'int8': 'INT8 quantization', 'fp32': 'FP32 floating point'},
    ),
    'threads': FieldCopy(label: 'Recognition threads'),
    'maxAudioBytes': FieldCopy(label: 'Recording size limit (bytes)'),
    'inferenceTimeoutMs': FieldCopy(label: 'Recognition timeout'),
  },
};
// l10n:keep-end
