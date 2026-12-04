import 'dart:async';
import 'core/platform/app_platform.dart';

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'core/app_state.dart';
import 'core/device_profile.dart';
import 'core/ui/emoji_font.dart';
import 'core/tv/tv_directional_focus.dart';
import 'core/localization/localized.dart';
import 'core/store/entitlement_manager.dart';
import 'core/store/free_uses.dart';
import 'core/store/store_manager.dart';
import 'data/game_content/language_pack.dart';
import 'domain/models/app_language.dart';
import 'features/character/character_onboarding_view.dart';
import 'features/character/character_view.dart';
import 'features/character/player_character_store.dart';
import 'features/home/home_view.dart';
import 'features/parent/parent_text.dart';
import 'services/audio/child_name_voice.dart';
import 'services/audio/kids_voice.dart';
import 'services/progress/child_profile_files.dart';
import 'services/progress/progress_service.dart';
import 'services/update/app_update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ParentPlatformText.configure(android: AppPlatform.isAndroid);
  PlayerCharacterStore.defaultRenderer = CharacterPortrait.render;
  await Future.wait([
    AppTextCatalog.load(),
    LanguagePack.loadAll(),
    ChildProfileFiles.load(),
    initializeDateFormatting(),
  ]);

  final progress = ProgressService();
  await progress.load();
  final device = await DeviceProfile.load();
  EmojiFont.configure(isAndroid: AppPlatform.isAndroid, androidSdk: await DeviceProfile.androidSdk());
  // A TV has no touchscreen: always show which button the remote is on.
  if (device.isTv) FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  final appState = AppState();
  final entitlements = EntitlementManager();
  final freeUses = FreeUses();
  await Future.wait([entitlements.load(), freeUses.load(), appState.languageOrder.load(), KidsVoice.load()]);

  runApp(ChihChiApp(
    appState: appState,
    progress: progress,
    entitlements: entitlements,
    store: StoreManager(entitlements),
    freeUses: freeUses,
    device: device,
  ));
}

class ChihChiApp extends StatefulWidget {
  const ChihChiApp({
    super.key,
    required this.appState,
    required this.progress,
    required this.entitlements,
    required this.store,
    required this.freeUses,
    this.device = DeviceProfile.handheld,
  });

  final AppState appState;
  final ProgressService progress;
  final EntitlementManager entitlements;
  final StoreManager store;
  final FreeUses freeUses;
  final DeviceProfile device;

  @override
  State<ChihChiApp> createState() => _ChihChiAppState();
}

class _ChihChiAppState extends State<ChihChiApp> with WidgetsBindingObserver {
  final _updates = AppUpdateService();
  late PlayerCharacterStore _characters = PlayerCharacterStore();
  // Set in initState: a lazy `late` initialiser would first run after a switch and read the new id.
  late String _activeProfile;
  bool _needsChildName = false;

  @override
  void initState() {
    super.initState();
    _activeProfile = widget.progress.activeProfileID;
    WidgetsBinding.instance.addObserver(this);
    _configureServices();
    widget.progress.addListener(_progressChanged);
    // The store: what this account owns, plus later purchases. Works offline from the store's own
    // record; never blocks the games from starting.
    unawaited(widget.store.start());
  }

  void _configureServices() {
    final appState = widget.appState;
    final p = widget.progress.progress;
    appState.setLanguage(p.language);
    appState.setWorld(p.worldID);
    final audio = appState.audioService;
    audio.musicEnabled = p.musicEnabled;
    audio.soundEnabled = p.soundEnabled;
    audio.voiceEnabled = p.voiceEnabled;
    audio.hapticsEnabled = p.hapticsEnabled;
    audio.musicTrack = widget.progress.musicTrack;
    // First launch: ask the child's name. A recorded name counts as having a name.
    _needsChildName = p.childName.isEmpty && !ChildNameVoice.hasSavedVoice();
    // Last, so nothing above waits on the network.
    unawaited(_updates.checkForUpdate());
  }

  void _progressChanged() {
    // Another child is playing: their own character and world.
    final id = widget.progress.activeProfileID;
    if (id == _activeProfile) return;
    _activeProfile = id;
    setState(() => _characters = PlayerCharacterStore());
    widget.appState.setWorld(widget.progress.progress.worldID);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Throttled inside the service; quietly does nothing when offline.
    if (state == AppLifecycleState.resumed) unawaited(_updates.checkForUpdate());
    if (state == AppLifecycleState.resumed) widget.appState.audioService.setAppInForeground(true);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      widget.appState.audioService.setAppInForeground(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.progress.removeListener(_progressChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<DeviceProfile>.value(value: widget.device),
        ChangeNotifierProvider.value(value: widget.appState),
        ChangeNotifierProvider.value(value: widget.progress),
        ChangeNotifierProvider.value(value: _updates),
        ChangeNotifierProvider.value(value: _characters),
        ChangeNotifierProvider.value(value: widget.entitlements),
        ChangeNotifierProvider.value(value: widget.store),
        ChangeNotifierProvider.value(value: widget.freeUses),
      ],
      child: Consumer<AppState>(
        builder: (context, appState, _) => MaterialApp(
          navigatorKey: _navigator,
          title: 'ChihChi',
          debugShowCheckedModeBanner: false,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          locale: Locale(appState.language.code),
          supportedLocales: [for (final l in AppLanguage.values) Locale(l.code)],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // TV: arrows also scroll long lists to reach buttons not yet on screen.
          actions: widget.device.isTv
              ? {...WidgetsApp.defaultActions, DirectionalFocusIntent: TvDirectionalFocusAction()}
              : null,
          // Samsung/LG TVs (web app): a browser's default keys scroll with the arrows and ignore
          // OK; on a TV they move between buttons and press, as on Android TV.
          shortcuts: widget.device.isTv && AppPlatform.isWeb ? _webTvShortcuts : null,
          builder: (context, child) => Directionality(
            textDirection: appState.language.isRightToLeft ? TextDirection.rtl : TextDirection.ltr,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: widget.device.isTv
                  ? _TvRoot(lowPower: widget.device.isLowPower, onBack: _webTvBack, child: child!)
                  : child!,
            ),
          ),
          home: _needsChildName
              ? FirstLaunchFlow(onFinished: () => setState(() => _needsChildName = false))
              : const HomeView(),
        ),
      ),
    );
  }

  final _navigator = GlobalKey<NavigatorState>();

  static final _webTvShortcuts = <ShortcutActivator, Intent>{
    ...WidgetsApp.defaultShortcuts,
    const SingleActivator(LogicalKeyboardKey.arrowUp): const DirectionalFocusIntent(TraversalDirection.up),
    const SingleActivator(LogicalKeyboardKey.arrowDown): const DirectionalFocusIntent(TraversalDirection.down),
    const SingleActivator(LogicalKeyboardKey.arrowLeft): const DirectionalFocusIntent(TraversalDirection.left),
    const SingleActivator(LogicalKeyboardKey.arrowRight): const DirectionalFocusIntent(TraversalDirection.right),
    const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
    const SingleActivator(LogicalKeyboardKey.numpadEnter): const ActivateIntent(),
    const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
    const SingleActivator(LogicalKeyboardKey.space): const ActivateIntent(),
  };

  /// Samsung/LG TVs (web app): Back that no screen used goes back a screen, and on the first
  /// screen leaves the app, as both TV stores require. Android TV gets this from Android itself.
  void Function()? get _webTvBack => AppPlatform.isWeb
      ? () async {
          final navigator = _navigator.currentState;
          if (navigator == null) return;
          if (!await navigator.maybePop()) AppPlatform.exitApp();
        }
      : null;

  static ThemeData _theme(Brightness brightness) => ThemeData(
        brightness: brightness,
        // Older Android: the bundled colour emoji, so no emoji shows as an empty box.
        fontFamilyFallback: EmojiFont.fallback,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7A5AF8), brightness: brightness),
        useMaterial3: true,
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        }),
      );
}

/// What a TV needs around the whole app:
/// - A TV gives apps a short 960 × 540 screen; the app's screens were made for tall phones and got
///   cut off. On a TV the app is laid out on a 1280 × 720 canvas and scaled to fit, so every screen
///   has a third more room (cards and buttons fit) and still fills the TV.
/// - Some TVs crop the picture's edges, so the safe area grows to Google's 5% TV margins;
///   the app's own SafeAreas then keep buttons and text in view while backgrounds fill the screen.
/// - On older, slower TVs the app's existing Reduce Motion look is used (no moving backgrounds).
/// - A new screen starts with nothing chosen, so the first remote press chooses its first button
///   (instead of doing nothing or only scrolling).
class _TvRoot extends StatelessWidget {
  const _TvRoot({required this.child, this.lowPower = false, this.onBack});
  final Widget child;
  final bool lowPower;

  /// Back that reached the top unused (web app only; see `_webTvBack`).
  final void Function()? onBack;

  static final _backKeys = {LogicalKeyboardKey.escape, LogicalKeyboardKey.goBack, LogicalKeyboardKey.browserBack};

  /// The height the app is laid out for on a TV.
  static const _canvasHeight = 720.0;

  static final _remoteKeys = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.gameButtonA,
  };

  /// Reached only when no button on the screen has focus (the key bubbled up to here).
  static KeyEventResult _chooseFirstButton(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_remoteKeys.contains(event.logicalKey)) return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus;
    if (focused != null && focused is! FocusScopeNode) return KeyEventResult.ignored;
    final scope = focused as FocusScopeNode? ?? FocusManager.instance.rootScope;
    return scope.nextFocus() ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  static EdgeInsets _atLeast(EdgeInsets e, EdgeInsets margins) => EdgeInsets.fromLTRB(
        e.left < margins.left ? margins.left : e.left,
        e.top < margins.top ? margins.top : e.top,
        e.right < margins.right ? margins.right : e.right,
        e.bottom < margins.bottom ? margins.bottom : e.bottom,
      );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scale = media.size.height > _canvasHeight ? 1.0 : media.size.height / _canvasHeight;
    final canvas = media.size / scale;
    final margins = EdgeInsets.symmetric(horizontal: canvas.width * 0.05, vertical: canvas.height * 0.05);
    final data = media.copyWith(
      size: canvas,
      padding: _atLeast(media.padding / scale, margins),
      viewPadding: _atLeast(media.viewPadding / scale, margins),
      disableAnimations: media.disableAnimations || lowPower,
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (onBack != null && _backKeys.contains(event.logicalKey)) {
          if (event is KeyDownEvent) onBack!();
          return KeyEventResult.handled;
        }
        return _chooseFirstButton(node, event);
      },
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: canvas, child: MediaQuery(data: data, child: child)),
      ),
    );
  }
}
