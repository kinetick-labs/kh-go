import 'dsh_glyphs.dart';

/// Icon vocabulary: **Phosphor Regular** (1.5 stroke, round caps, geometric); selected / lit / on states use the same
/// The skeleton's **Fill**. See `docs/design/polish-guide.md` §1 for the spec.
///
/// - Name by **role**, not by shape: the same shape can serve several roles (`regenerate` and `refresh`
///   are all clockwise arrows), one character has only one graphic. Business code only writes `AppIcons.xxx`, not
///   `Icons.*`, nor write `DshGlyphs.*`. Change a glyph by editing one line here; change the whole set by regenerating only [DshGlyphs].
/// - Glyphs come from the bundled subset font `assets/fonts/DshIcons.ttf`. Phosphor leaves more whitespace in the grid than
///   More Material; in the font it has already been uniformly enlarged by 10%, so the same `size:` and a Material icon occupy the same
///   cells and the same visual size. Colors and sizes go through `IconTheme` / `DshColors`.
/// - Adding a character: add a line below `static const foo = DshGlyphs.barBaz;` (Phosphor name
///   camelCase, `...Fill` takes Fill), then run `python3 tool/make_icon_font.py` under `app/`.
abstract final class AppIcons {
  // ── Navigation and shell ──────────────────────────────────────────────
  static const back = DshGlyphs.arrowLeft;
  static const forward = DshGlyphs.arrowRight;
  static const close = DshGlyphs.x;
  static const menu = DshGlyphs.list;
  static const more = DshGlyphs.dotsThree;

  /// System "⋮"  menu (only pointed out to users in onboarding).
  static const moreVertical = DshGlyphs.dotsThreeVertical;

  /// End-of-line "Enter", breadcrumb separator.
  static const disclosure = DshGlyphs.caretRight;
  static const expand = DshGlyphs.caretDown;
  static const collapse = DshGlyphs.caretUp;

  /// Switchable selector: host, workspace, balance.
  static const dropdown = DshGlyphs.caretUpDown;
  static const openExternal = DshGlyphs.arrowSquareOut;

  /// View charts, function graphs, and tables full screen.
  static const fullscreen = DshGlyphs.scan;
  static const openLink = DshGlyphs.arrowUpRight;
  static const openWith = DshGlyphs.dotsNine;
  static const allFeatures = DshGlyphs.dotsNine;
  static const browser = DshGlyphs.browser;
  static const scrollToBottom = DshGlyphs.arrowDown;
  static const scrollToTop = DshGlyphs.arrowUp;
  static const sidebar = DshGlyphs.sidebarSimpleRight;
  static const dragHandle = DshGlyphs.dotsSixVertical;
  static const swap = DshGlyphs.arrowsLeftRight;

  /// Enter hint in the terminal direction keys and completion panel.
  static const keyUp = DshGlyphs.caretUp;
  static const keyDown = DshGlyphs.caretDown;
  static const keyLeft = DshGlyphs.caretLeft;
  static const keyRight = DshGlyphs.caretRight;
  static const enterKey = DshGlyphs.arrowElbowDownLeft;

  /// Paging (plugin carousel): previous page / next page. Previous page must be mirrored in right-to-left languages.
  static const pagePrevious = DshGlyphs.caretLeft;
  static const pageNext = DshGlyphs.caretRight;

  // ── Input field ──────────────────────────────────────────────────
  static const send = DshGlyphs.arrowUp;

  /// Stop in the input box's round button (generation, voice): solid square.
  static const stopGenerating = DshGlyphs.stopFill;
  static const voice = DshGlyphs.microphone;

  /// Interjection: sent during the current turn.
  static const steer = DshGlyphs.arrowElbowDownRight;

  /// Queued: sent after this turn ends.
  static const queued = DshGlyphs.clock;

  /// Interrupt: stop this round before sending.
  static const interrupt = DshGlyphs.stopCircle;
  static const camera = DshGlyphs.camera;
  static const gallery = DshGlyphs.images;
  static const files = DshGlyphs.folderOpen;
  static const addImage = DshGlyphs.image;

  ///  "Send file to computer"  (Remote workspace upload).
  static const uploadToHost = DshGlyphs.boxArrowUp;

  // ── Message actions ────────────────────────────────────────
  static const copy = DshGlyphs.copy;
  static const quote = DshGlyphs.quotes;
  static const share = DshGlyphs.export;
  static const qrCode = DshGlyphs.qrCode;
  static const shareImage = DshGlyphs.image;

  /// The other two destinations of the share panel: file, text.
  static const shareFile = DshGlyphs.fileText;
  static const shareText = DshGlyphs.textAlignLeft;

  /// The "Stop sharing"  on the newly generated link.
  static const stopSharing = DshGlyphs.linkBreak;

  /// Shared content has keys and personal paths hidden.
  static const redacted = DshGlyphs.shieldCheck;

  static const selectText = DshGlyphs.textT;
  static const fork = DshGlyphs.gitFork;
  static const regenerate = DshGlyphs.arrowClockwise;
  static const edit = DshGlyphs.pencilSimple;
  static const reply = DshGlyphs.arrowBendUpLeft;

  /// Toggle word wrap for code and diffs.
  static const wrapLines = DshGlyphs.textWrap;
  static const save = DshGlyphs.downloadSimple;
  static const preview = DshGlyphs.eye;

  /// An SVG preview's backdrop: light, dark, checkered.
  static const previewBackdrop = DshGlyphs.circleHalf;
  static const skipBack = DshGlyphs.arrowCounterClockwise;
  static const skipForward = DshGlyphs.arrowClockwise;

  /// Receipt for completed action: copied, saved.
  static const done = DshGlyphs.check;

  // ── General actions ────────────────────────────────────────
  static const add = DshGlyphs.plus;

  /// The "Add this item"  at the end of the input box.
  static const addEntry = DshGlyphs.plusCircleFill;
  static const increment = DshGlyphs.plus;
  static const decrement = DshGlyphs.minus;
  static const remove = DshGlyphs.minusCircle;
  static const rename = DshGlyphs.pencilSimpleLine;
  static const delete = DshGlyphs.trash;

  /// Placeholder for a file that has been deleted.
  static const deleted = DshGlyphs.trash;

  /// Clear the input field.
  static const clear = DshGlyphs.xCircleFill;
  static const clearAll = DshGlyphs.broom;
  static const paste = DshGlyphs.clipboard;
  static const download = DshGlyphs.downloadSimple;
  static const refresh = DshGlyphs.arrowClockwise;
  static const retry = DshGlyphs.arrowClockwise;
  static const restart = DshGlyphs.arrowCounterClockwise;
  static const search = DshGlyphs.magnifyingGlass;
  static const configure = DshGlyphs.slidersHorizontal;
  static const settings = DshGlyphs.gearSix;
  static const link = DshGlyphs.link;
  static const showSecret = DshGlyphs.eye;
  static const hideSecret = DshGlyphs.eyeSlash;
  static const newChat = DshGlyphs.notePencil;
  static const newFolder = DshGlyphs.folderPlus;
  static const newPost = DshGlyphs.notePencil;
  static const moveToFolder = DshGlyphs.folderArrowRight;
  static const multiSelect = DshGlyphs.checkCircle;
  static const archive = DshGlyphs.archive;
  static const unarchive = DshGlyphs.boxArrowUp;
  static const exportLog = DshGlyphs.archive;
  static const pin = DshGlyphs.pushPin;
  static const pinActive = DshGlyphs.pushPinFill;
  static const logout = DshGlyphs.signOut;
  static const power = DshGlyphs.power;

  /// Start / pause / stop in the row and pill: use outlines like other actions.
  static const play = DshGlyphs.play;
  static const pause = DshGlyphs.pause;
  static const stop = DshGlyphs.stop;

  /// Replay play button: media controls conventionally use solid fill.
  static const mediaPlay = DshGlyphs.playFill;
  static const mediaPause = DshGlyphs.pauseFill;

  /// Replay from the beginning after playback finishes.
  static const replay = DshGlyphs.arrowCounterClockwise;

  /// The "Full text"  on the playback page.
  static const fullText = DshGlyphs.article;
  static const enterPath = DshGlyphs.cursorText;
  static const viewConfig = DshGlyphs.fileText;

  /// Get a command to run in the terminal.
  static const command = DshGlyphs.terminalWindow;
  static const fetchModels = DshGlyphs.cloudArrowDown;
  static const testConnection = DshGlyphs.broadcast;
  static const markAllRead = DshGlyphs.checks;
  static const manageFolders = DshGlyphs.arrowsDownUp;

  /// /compact: compress the context.
  static const compact = DshGlyphs.arrowsInLineVertical;

  /// After completion, collapse thinking and tool calls into one line.
  static const foldTurns = DshGlyphs.arrowsInLineVertical;

  // ── Selection and switches (use Fill for selected / on states)──────────────────────
  /// The currently selected item in the list.
  static const selected = DshGlyphs.check;
  static const allowed = DshGlyphs.check;
  static const radioOn = DshGlyphs.checkCircleFill;
  static const radioOff = DshGlyphs.circle;
  static const checkboxOn = DshGlyphs.checkSquareFill;
  static const checkboxOff = DshGlyphs.square;
  static const isDefault = DshGlyphs.checkCircleFill;
  static const setDefault = DshGlyphs.checkCircle;
  static const favorite = DshGlyphs.star;
  static const favoriteActive = DshGlyphs.starFill;
  static const bookmark = DshGlyphs.bookmarkSimple;
  static const bookmarkActive = DshGlyphs.bookmarkSimpleFill;
  static const postLike = DshGlyphs.heart;
  static const postLikeActive = DshGlyphs.heartFill;
  static const notifications = DshGlyphs.bell;
  static const notificationsOn = DshGlyphs.bellFill;
  static const notificationsOff = DshGlyphs.bellSlash;

  // ── State ────────────────────────────────────────────────────
  static const success = DshGlyphs.checkCircleFill;
  static const completed = DshGlyphs.checkCircle;
  static const error = DshGlyphs.warningCircle;
  static const warning = DshGlyphs.warning;
  static const info = DshGlyphs.info;
  static const question = DshGlyphs.question;
  static const attention = DshGlyphs.exclamationMark;
  static const caution = DshGlyphs.warningOctagon;

  /// Failure cross for tool calls, etc. (paired with danger color).
  static const failed = DshGlyphs.x;
  static const stopped = DshGlyphs.stopCircle;
  static const paused = DshGlyphs.pauseCircle;
  static const blocked = DshGlyphs.prohibit;
  static const pending = DshGlyphs.circle;
  static const inProgress = DshGlyphs.radioButton;
  static const stepFailed = DshGlyphs.xCircleFill;
  static const stepSkipped = DshGlyphs.minusCircle;
  static const loading = DshGlyphs.hourglass;
  static const waiting = DshGlyphs.hourglassHigh;
  static const expired = DshGlyphs.timer;
  static const running = DshGlyphs.lightning;
  static const cannotDisplay = DshGlyphs.prohibit;
  static const empty = DshGlyphs.tray;
  static const toConfirm = DshGlyphs.checkCircle;
  static const allRead = DshGlyphs.checks;
  static const outputLimit = DshGlyphs.textAlignLeft;
  static const imageBroken = DshGlyphs.imageBroken;
  static const noResults = DshGlyphs.magnifyingGlassX;
  static const noMatches = DshGlyphs.funnelX;
  static const noFolder = DshGlyphs.folderSlash;

  /// The host or version does not support this capability.
  static const unsupported = DshGlyphs.puzzlePieceSlash;
  static const taskBlocked = DshGlyphs.lockSimple;

  // ── Connection, host, and engine ────────────────────────────────────────
  static const offline = DshGlyphs.cloudSlash;
  static const disconnected = DshGlyphs.linkBreak;
  static const reconnecting = DshGlyphs.arrowsClockwise;
  static const engine = DshGlyphs.cpu;
  static const engineStarting = DshGlyphs.lightning;
  static const autoSwitch = DshGlyphs.arrowsClockwise;
  static const cloud = DshGlyphs.cloud;
  static const computer = DshGlyphs.laptop;
  static const thisPhone = DshGlyphs.deviceMobile;
  static const sshHost = DshGlyphs.terminalWindow;
  static const remoteHost = DshGlyphs.devices;
  static const remoteHosts = DshGlyphs.devices;

  /// How a paired device is reached: the same network, straight across, through a relay.
  static const pathLan = DshGlyphs.broadcast;
  static const pathDirect = DshGlyphs.link;
  static const pathRelay = DshGlyphs.cloud;
  static const webConsole = DshGlyphs.globe;
  static const checkUpdate = DshGlyphs.arrowCircleUp;
  static const autoUpdate = DshGlyphs.clockClockwise;

  // ── Security and permissions ──────────────────────────────────────────────
  static const lock = DshGlyphs.lockSimple;
  static const lockActive = DshGlyphs.lockSimpleFill;
  static const unlock = DshGlyphs.lockSimpleOpen;

  /// Credentials stay on this device only.
  static const localOnly = DshGlyphs.lockKey;
  static const approval = DshGlyphs.shieldWarning;
  static const securityWarning = DshGlyphs.shieldWarning;
  static const permissions = DshGlyphs.shield;
  static const safeMode = DshGlyphs.shieldPlus;
  static const verified = DshGlyphs.shieldCheck;
  static const fingerprint = DshGlyphs.fingerprint;
  static const apiKey = DshGlyphs.key;
  static const noApiKey = DshGlyphs.keySlash;
  static const autoApprove = DshGlyphs.checks;

  // ── Files and content ──────────────────────────────────────────────
  static const folder = DshGlyphs.folder;

  /// Solid folder with group color (drawer folders, file lists).
  static const folderMark = DshGlyphs.folderFill;
  static const folderOpen = DshGlyphs.folderOpen;
  static const workspace = DshGlyphs.folder;
  static const workspaceGroup = DshGlyphs.folders;
  static const defaultFolder = DshGlyphs.folderStar;
  static const sharedStorage = DshGlyphs.folderUser;
  static const home = DshGlyphs.house;
  static const phoneStorage = DshGlyphs.deviceMobile;
  static const downloads = DshGlyphs.downloadSimple;
  static const document = DshGlyphs.fileText;
  static const instructions = DshGlyphs.fileText;
  static const file = DshGlyphs.file;
  static const fileNew = DshGlyphs.filePlus;
  static const diff = DshGlyphs.gitDiff;

  /// PRs for workspace branches (sidebar info): use this for open, draft, and closed, distinguished by color; for merged use
  /// [pullRequestMerged]。
  static const pullRequest = DshGlyphs.gitPullRequest;
  static const pullRequestMerged = DshGlyphs.gitMerge;
  static const pdf = DshGlyphs.filePdf;
  static const image = DshGlyphs.image;
  static const videoFile = DshGlyphs.fileVideo;
  static const video = DshGlyphs.filmStrip;
  static const audioFile = DshGlyphs.fileAudio;
  static const audio = DshGlyphs.musicNote;
  static const zip = DshGlyphs.fileZip;
  static const slides = DshGlyphs.slideshow;
  static const spreadsheet = DshGlyphs.table;
  static const article = DshGlyphs.article;
  static const plainText = DshGlyphs.textAlignLeft;
  static const summary = DshGlyphs.textAlignLeft;
  static const code = DshGlyphs.code;
  static const diagram = DshGlyphs.graph;
  static const artifacts = DshGlyphs.package;
  static const shareBundle = DshGlyphs.package;

  /// The file is still being generated.
  static const generating = DshGlyphs.sparkle;

  // ── Image and video generation (docs/design/media-generation.md) ──────────────
  /// The "Generate"  tile in the ＋ panel, Settings › Images & Video.
  static const generateMedia = DshGlyphs.magicWand;

  /// Mode capsule, parameter popover: image / video.
  static const generateImage = DshGlyphs.image;
  static const generateVideo = DshGlyphs.filmStrip;

  /// Viewer:  "Details".
  static const mediaDetails = DshGlyphs.info;

  /// Viewer: variants, edit, zoom.
  static const mediaVary = DshGlyphs.stack;
  static const mediaEdit = DshGlyphs.pencilSimple;
  static const mediaUpscale = DshGlyphs.arrowsInLineVertical;

  /// Permission pill: more permissive than in-workspace changes.
  static const permissionRisky = DshGlyphs.warning;
  static const web = DshGlyphs.globe;
  static const readText = DshGlyphs.note;

  // ── Features ────────────────────────────────────────────────────
  static const terminal = DshGlyphs.terminalWindow;
  static const plugin = DshGlyphs.puzzlePiece;
  static const pluginInventory = DshGlyphs.listBullets;
  static const skill = DshGlyphs.bookOpen;
  static const model = DshGlyphs.cpu;
  static const providers = DshGlyphs.sparkle;

  /// A model in the model list.
  static const modelItem = DshGlyphs.cpu;
  static const subagents = DshGlyphs.treeStructure;
  static const workflow = DshGlyphs.flowArrow;
  static const todo = DshGlyphs.listChecks;
  /// KH Go 0.3 Timeline: the agent's task tree for a long task (dock bar, sheet).
  static const timeline = DshGlyphs.treeStructure;
  static const goal = DshGlyphs.flag;

  /// Creative Workshop: the place itself, and reporting an item there (ui/workshop).
  static const workshop = DshGlyphs.package;
  static const report = DshGlyphs.flag;
  static const plan = DshGlyphs.mapTrifold;
  static const planMode = DshGlyphs.mapTrifold;
  static const jobs = DshGlyphs.clipboardText;
  static const automation = DshGlyphs.alarm;
  static const recurring = DshGlyphs.repeat;
  static const scheduled = DshGlyphs.clock;
  static const time = DshGlyphs.clock;
  static const timeZone = DshGlyphs.globe;
  static const commandTimeout = DshGlyphs.timer;
  static const agentLoop = DshGlyphs.arrowsClockwise;
  static const webSearch = DshGlyphs.globeHemisphereWest;
  static const webApp = DshGlyphs.globe;

  /// Tavern Settings › Power-saving rendering.
  static const lowPower = DshGlyphs.batteryPlus;
  static const mention = DshGlyphs.at;
  static const translate = DshGlyphs.translate;
  static const history = DshGlyphs.clockCounterClockwise;
  static const sessionDetails = DshGlyphs.chartLineUp;
  static const trajectory = DshGlyphs.path;
  static const diagnostics = DshGlyphs.stethoscope;
  static const cordis = DshGlyphs.squaresFour;

  /// Interactive panel sent by the Bot.
  static const panel = DshGlyphs.squaresFour;
  static const feedback = DshGlyphs.chatCenteredDots;
  static const tool = DshGlyphs.wrench;
  static const tip = DshGlyphs.lightbulb;

  /// Companion Cottage: she now and then asks you to rest with her (companion_page.dart).
  static const companionInvite = DshGlyphs.chatTeardropText;

  /// Companion room: her words read aloud (companion_voice.dart). Not the microphone: that is the person's voice.
  static const companionVoice = DshGlyphs.musicNote;

  /// Read aloud: a reply read aloud (speech/read_aloud.dart); also the loudspeaker during a call.
  static const readAloud = DshGlyphs.speakerHigh;

  /// Voice call: start a call with the conversation (speech/call/).
  static const call = DshGlyphs.phone;

  /// Voice call: hang up.
  static const hangUp = DshGlyphs.phoneDisconnect;

  /// Voice call: the call's captions in full (as Replay's Full text).
  static const callTranscript = DshGlyphs.article;

  /// Voice call: the microphone is muted.
  static const micMuted = DshGlyphs.microphoneSlash;

  /// Voice call: the voice plays at the ear (earpiece), not on the loudspeaker.
  static const earpiece = DshGlyphs.ear;

  ///  "Ask AI": a question about the app for the agent (ui/common/ask_ai.dart).
  static const askAi = DshGlyphs.sparkle;

  ///  "Star dsh-go": the project on GitHub (ui/star/).
  static const starProject = DshGlyphs.star;

  /// Whale Island: the little cabin a stargazer owns (ui/whale_island/).
  static const whaleIsland = DshGlyphs.house;

  /// Companion Cottage's porch: neighbors, their companions' visits, her outfit card (ui/companion/social/).
  static const porch = DshGlyphs.doorOpen;
  static const porchActive = DshGlyphs.doorOpenFill;

  /// Porch: the postcards neighbors' companions left.
  static const postcards = DshGlyphs.envelopeOpen;
  static const important = DshGlyphs.sealWarning;
  static const theme = DshGlyphs.palette;
  static const textSize = DshGlyphs.textAa;
  static const phoneLayout = DshGlyphs.deviceMobile;
  static const account = DshGlyphs.userCircle;
  static const profile = DshGlyphs.user;
  static const avatar = DshGlyphs.userFill;
  static const balance = DshGlyphs.wallet;
  static const shareConfig = DshGlyphs.export;
  static const chart = DshGlyphs.chartBar;

  /// Settings › Pet.
  static const pet = DshGlyphs.smiley;

  /// Lite mode's Partner Hut (the mode keeps [pet]).
  static const companionRoom = DshGlyphs.heart;

  /// Compact mode: what is put away, swept aside.
  static const slimMode = DshGlyphs.broom;

  /// Mode › Tavern (role play).
  static const tavern = DshGlyphs.bookOpen;
  static const lorebook = DshGlyphs.globe;
  static const textSpeed = DshGlyphs.cursorText;
  static const tavernContext = DshGlyphs.clockCounterClockwise;
  static const tavernReplyLength = DshGlyphs.textAlignLeft;
  static const tavernTemperature = DshGlyphs.slidersHorizontal;

  /// The drawer's key to Mode.
  static const modes = DshGlyphs.stack;

  /// Settings › Privacy & Sharing.
  static const privacy = DshGlyphs.lockKey;

  // ── Phone control ──────────────────────────────────────────
  static const phoneControl = DshGlyphs.handTap;
  static const readScreen = DshGlyphs.scan;
  static const askFirst = DshGlyphs.handPalm;
  static const askPerTask = DshGlyphs.circleHalf;
  static const noConfirm = DshGlyphs.lightning;
  static const appRules = DshGlyphs.listChecks;
  static const dndMode = DshGlyphs.stack;
  static const keepAlive = DshGlyphs.batteryPlus;
  static const operate = DshGlyphs.handPointing;
  static const alarmClock = DshGlyphs.alarm;
  static const returnToApp = DshGlyphs.arrowBendUpLeft;
  static const backgroundPrompt = DshGlyphs.bell;
  static const overlayOpacity = DshGlyphs.slidersHorizontal;
  static const overlayBall = DshGlyphs.radioButton;
  static const edgeGlow = DshGlyphs.sparkle;

  /// Displayed with the system Dynamic Island: the island at the top of the screen.
  static const systemIsland = DshGlyphs.deviceMobile;

  /// Lift restrictions, its "Restrictions lifted"  tag, and its three rules.
  static const unlocks = DshGlyphs.lockSimpleOpen;
  static const unlockSystem = DshGlyphs.gearSix;
  static const unlockSecrets = DshGlyphs.key;
  static const unlockOwnApp = DshGlyphs.browser;

  /// The 'Remove restrictions' confirmation page: what can go wrong, and the disclaimer.
  static const riskWarning = DshGlyphs.shieldWarning;

  // ── System permissions (first-launch "Enable by feature" and Settings › System permissions) ──────
  static const systemAccess = DshGlyphs.shieldCheck;
  static const fileAccess = DshGlyphs.folderUser;
  static const accessibility = DshGlyphs.scan;
  static const overlayPermission = DshGlyphs.stack;
  static const highPower = DshGlyphs.lightning;
  static const autostart = DshGlyphs.power;
  static const backgroundPopUp = DshGlyphs.boxArrowUp;

  // ── DS Bot and group chat ───────────────────────────────────────────
  static const bot = DshGlyphs.robot;
  static const groupChat = DshGlyphs.chats;
  static const newGroupChat = DshGlyphs.userPlus;
  static const addMember = DshGlyphs.userPlus;
  static const removeMember = DshGlyphs.userMinus;
  static const makeAdmin = DshGlyphs.crownSimple;
  static const team = DshGlyphs.usersThree;

  /// 蜂巢:各台设备上的 Agent 和它们之间的来往。
  static const hive = DshGlyphs.graph;
  static const conversations = DshGlyphs.chats;
  static const chat = DshGlyphs.chatCircle;
  static const announcement = DshGlyphs.megaphone;
  static const nameTag = DshGlyphs.identificationBadge;
  static const botRole = DshGlyphs.briefcase;
  static const color = DshGlyphs.palette;
  static const today = DshGlyphs.calendarDot;
  static const lastWeek = DshGlyphs.calendarDots;
  static const lastMonth = DshGlyphs.calendar;
  static const fullLog = DshGlyphs.receipt;
  static const working = DshGlyphs.hammer;
  static const presetStandard = DshGlyphs.wrench;
  static const presetMinimal = DshGlyphs.square;
  static const presetCordis = DshGlyphs.magicWand;
  static const presetPtc = DshGlyphs.cards;

  // ── Forums and community ──────────────────────────────────────────────
  static const forum = DshGlyphs.chats;
  static const community = DshGlyphs.usersFour;
  static const newTopic = DshGlyphs.chatTeardropText;
  static const moved = DshGlyphs.folderArrowRight;
  static const invite = DshGlyphs.userPlus;
  static const reminder = DshGlyphs.alarm;
  static const reaction = DshGlyphs.smiley;
  static const badgeEarned = DshGlyphs.medal;
  static const poll = DshGlyphs.chartBar;
  static const playVideo = DshGlyphs.playCircle;
  static const mail = DshGlyphs.envelopeSimple;
  static const write = DshGlyphs.notePencil;

  /// Keep writing: the reply keeps talking (not an arrow, which reads as send).
  static const continueReply = DshGlyphs.chatCenteredDots;
  static const featured = DshGlyphs.sparkle;
  static const bug = DshGlyphs.bug;
  static const school = DshGlyphs.graduationCap;
  static const travel = DshGlyphs.suitcase;
  static const calendar = DshGlyphs.calendarBlank;

  /// External channels in the community.
  static const wechat = DshGlyphs.chatCircleFill;
  static const qq = DshGlyphs.usersThreeFill;
  static const telegram = DshGlyphs.paperPlaneRight;
  static const discord = DshGlyphs.headset;
}
