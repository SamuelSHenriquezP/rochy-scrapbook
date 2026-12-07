import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/bento_node.dart';
import '../../models/photo_tone.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../services/location_service.dart';
import '../../services/media_and_auth_service.dart';
import '../../services/rochy_notification_service.dart';
import '../../services/rochy_protected_media.dart';
import '../../theme/rochy_theme.dart';
import '../bento_size_picker.dart';
import '../audio_playlist_player.dart';
import '../editorial_image.dart';
import '../playlist_record.dart';
import '../waveform_painter.dart';
import '../cards/bento_card_shell.dart' show BentoRelationHighlight;
import '../cards/photo_strip_card_widget.dart'
    show PhotoStripCardWidget, PhotoStripTile;
import '../map_location_picker_sheet.dart';
import '../rochy_color_picker.dart';
import '../rochy_sketch_pad.dart';
import '../staggered_bento_grid.dart';
import 'keepsake_entries_editor.dart';
import 'module_history_dialog.dart';
import 'music_song_editor.dart';
import 'node_editor_draft_history.dart';
import 'personal_keepsake_editor.dart';
import 'photo_strip_preview_tile.dart';
import 'rochy_photo_crop_sheet.dart';
import 'rochy_video_trim_sheet.dart';

/// Editor en dos pestañas con vista previa opcional,
/// selector directo "Del teléfono / Por link" y alta personalización visual.
Future<void> showNodeEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  required BentoNodeType type,
  BentoNode? existingNode,
  PickedMapLocation? initialLocation,
}) async {
  final theme = ref.read(activeRochyThemeProvider);
  final canvas = ref.read(bentoCanvasProvider);
  if (canvas.isActiveNotebookReadOnly ||
      (existingNode != null &&
          canvas.isHiddenSurpriseForViewer(existingNode))) {
    return;
  }
  final messenger = ScaffoldMessenger.maybeOf(context);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return DraggableScrollableSheet(
        initialChildSize: 0.91,
        minChildSize: 0.58,
        maxChildSize: 0.96,
        builder: (context, scrollController) {
          return _NodeEditorSheetBody(
            type: existingNode?.type ?? type,
            existingNode: existingNode,
            initialLocation: initialLocation,
            theme: theme,
            scrollController: scrollController,
            onHistory: existingNode == null
                ? null
                : () async {
                    final notifier = ref.read(bentoCanvasProvider.notifier);
                    final restored = await showModuleHistory(
                        sheetContext, notifier,
                        module: existingNode);
                    if (restored == null ||
                        !sheetContext.mounted ||
                        ref.read(bentoCanvasProvider).activeNotebookId !=
                            canvas.activeNotebookId) {
                      return;
                    }
                    notifier.updateNode(restored);
                    Navigator.of(sheetContext).pop();
                  },
            onSave: (node) {
              final notifier = ref.read(bentoCanvasProvider.notifier);
              if (existingNode == null) {
                notifier.addNode(node);
              } else {
                notifier.updateNode(node);
              }
              Navigator.of(sheetContext).pop();
            },
            onDelete: existingNode == null
                ? null
                : () {
                    final notifier = ref.read(bentoCanvasProvider.notifier);
                    final removed = notifier.deleteNode(existingNode.id);
                    Navigator.of(sheetContext).pop();
                    if (removed != null && messenger != null) {
                      messenger.clearSnackBars();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            'Eliminado: ${removed.node.displayTitle}',
                          ),
                          action: SnackBarAction(
                            label: 'Deshacer',
                            onPressed: () {
                              notifier.restoreDeletedNode(
                                removed.node,
                                removed.index,
                              );
                            },
                          ),
                        ),
                      );
                    }
                  },
          );
        },
      );
    },
  );
}

class _NodeEditorSheetBody extends ConsumerStatefulWidget {
  const _NodeEditorSheetBody({
    required this.type,
    required this.existingNode,
    this.initialLocation,
    required this.theme,
    required this.scrollController,
    required this.onSave,
    this.onDelete,
    this.onHistory,
  });

  final BentoNodeType type;
  final BentoNode? existingNode;
  final PickedMapLocation? initialLocation;
  final RochyThemeData theme;
  final ScrollController scrollController;
  final ValueChanged<BentoNode> onSave;
  final VoidCallback? onDelete;
  final VoidCallback? onHistory;

  @override
  ConsumerState<_NodeEditorSheetBody> createState() =>
      _NodeEditorSheetBodyState();
}

typedef _EditorRevision = ({
  BentoNode node,
  List<TextEditingValue> text,
  bool manualSize,
  bool useLinkSource,
  String videoSource,
  String rawVideo,
  int selectedPhoto,
});

class _NodeEditorSheetBodyState extends ConsumerState<_NodeEditorSheetBody> {
  NodeEditorDraftHistory<_EditorRevision>? _draftHistory;
  late final DateTime _draftCreatedAt;
  bool _updatingDraft = false;
  bool _restoringDraft = false;
  int _draftRestoreGeneration = 0;
  Object? _editGroup;
  Object? _textEditGroup;
  Timer? _textEditTimer;
  int _step = 0; // 0 = Contenido, 1 = Estilo & Diseño
  bool _useLinkSource = false;

  late int _colSpan;
  late int _rowSpan;
  late BentoColorTheme _colorTheme;
  int? _customBgColorHex;
  late bool _useGradient;
  late BentoGradientDirection _gradientDirection;
  late double _borderRadius;
  late BentoCardDesign _cardDesign;
  late BentoCardDetails _cardDetails;
  late BentoFontStyle _fontStyle;
  late BentoTextAlign _textAlign;
  late double _titleScale;
  late bool _isTitleBold;
  late String _authorId;
  late bool _isSurprise;

  final _titleCtrl = TextEditingController();
  final _secondaryCtrl = TextEditingController();
  final _tertiaryCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _photographerNoteCtrl = TextEditingController();
  final _videoPosterCtrl = TextEditingController();
  final _mediaLinkCtrl = TextEditingController();
  final _flipImageCtrl = TextEditingController();
  final _itemsCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  late String _iconKey;
  late LocationPinStyle _pinStyle;
  late int _starCount;
  late String _countMode;
  bool _repeatDateYearly = false;
  int? _reminderDaysBefore;
  int _reminderMinuteOfDay = 540;
  late DateTime _targetDate;
  late String _bookOrMovie;
  late int _rating;
  late List<int> _paletteHexes;
  int _activePaletteIndex = 0;
  int _designPage = 0;
  int? _customTextColorHex;
  List<String> _stripImages = <String>[];
  String _stripLayout = 'collage';
  int _stripColumns = 0;
  List<int> _stripRows = [];
  int _stripGap = 4;
  int _stripMargin = 0;
  int? _stripBackgroundHex;
  int _selectedStripPhoto = 0;
  bool _pickingStripPhotos = false;
  bool _previewStripLayout = false;
  final _stripPreviewKey = GlobalKey();
  List<PhotoStripFrame> _stripFrames = [];
  List<String> _stripCaptions = [];
  List<int> _stripWidths = [];
  List<double>? _lastStripColor;
  String? _lastStripColorSource;
  bool _applyingStripColor = false;
  bool _showPreview = false;
  bool _manualSize = false;
  String _moodKey = 'sunny';
  int _energyLevel = 4;
  String _cravingCategory = 'drink';
  bool _planRedeemed = false;
  DateTime? _planCalendarDate;
  bool _quotePlainText = false;
  List<SketchStroke> _sketchStrokes = <SketchStroke>[];
  List<PolaroidThreadItem> _threadPhotos = <PolaroidThreadItem>[];
  final List<TextEditingController> _threadCaptionCtrls =
      <TextEditingController>[];
  String _threadStyle = 'jute';
  List<PassportStamp> _passportStamps = [];
  List<SavedChatMessage> _chatMessages = const [
    SavedChatMessage(sender: '', text: '', timeLabel: '12:00'),
    SavedChatMessage(sender: '', text: '', timeLabel: '12:01', isRight: true),
  ];
  String _vintageTicketKind = 'cinema';
  final List<TextEditingController> _aboutPrefixCtrls =
      <TextEditingController>[];
  final List<TextEditingController> _aboutDetailCtrls =
      <TextEditingController>[];
  final _topSizeCtrl = TextEditingController();
  final _bottomSizeCtrl = TextEditingController();
  final _shoeSizeCtrl = TextEditingController();
  final _accSizeCtrl = TextEditingController();
  List<WardrobeSizeEntry> _wardrobeSizes = <WardrobeSizeEntry>[];
  final List<int> _wardrobeSizeRowIds = <int>[];
  int _nextWardrobeSizeRowId = 0;
  List<WardrobeItem> _wardrobeItems = <WardrobeItem>[];
  late String _videoSource;
  String _rawPickedVideoPath = '';
  int _videoDurationSeconds = 12;
  late PhotoStripFrame _mediaFrame;
  late bool _showMediaLabels;
  List<CheckListItem> _checkItems = [];
  DateTime? _surpriseUnlockAt;
  String _answerSamuel = '';
  String _answerRochy = '';
  late String _localAudioPath;
  List<RochyAudioTrack> _audioTracks = [];
  bool _autoAdvanceAudio = true;
  late final MediaAndAuthService _audioRecordingService;
  bool _audioBusy = false;
  bool _recordingPaused = false;
  Timer? _recordingClock;
  final _recordingElapsed = Stopwatch();
  static const _meterInterval = Duration(milliseconds: 125);
  static const _meterBars = 32;
  final _liveRecording =
      ValueNotifier<({Duration elapsed, List<double> levels})>(
    (elapsed: Duration.zero, levels: const []),
  );
  final _recordingPeaks = <double>[];
  int _peakBinMs = _meterInterval.inMilliseconds;
  bool _readingRecordingLevel = false;
  String? _latestTakeId;
  late bool _autoPlayMuted;
  double? _latitude;
  double? _longitude;
  bool _isLocatingGps = false;
  bool _isRecordingAudio = false;
  String _lastInspectedMediaUrl = '';
  Timer? _linkInspectDebounce;

  @override
  void initState() {
    super.initState();
    _audioRecordingService = ref.read(mediaAndAuthServiceProvider);
    _draftCreatedAt = widget.existingNode?.createdAt ?? DateTime.now();
    _loadDraft(widget.existingNode);
    for (final controller in _draftControllers) {
      controller.addListener(() => _refreshPreview(controller));
    }
    _draftHistory = NodeEditorDraftHistory(_captureDraft(), _sameDraft);
  }

  List<TextEditingController> get _draftControllers => [
        _titleCtrl,
        _secondaryCtrl,
        _tertiaryCtrl,
        _bodyCtrl,
        _photographerNoteCtrl,
        _videoPosterCtrl,
        _mediaLinkCtrl,
        _itemsCtrl,
        _tagsCtrl,
        _topSizeCtrl,
        _bottomSizeCtrl,
        _shoeSizeCtrl,
        _accSizeCtrl,
      ];

  TextEditingController _trackedText([String text = '']) {
    final controller = TextEditingController(text: text);
    controller.addListener(() => _refreshPreview(controller));
    return controller;
  }

  _EditorRevision _captureDraft() => (
        node: _buildDraftNode(forHistory: true),
        text: [for (final controller in _draftControllers) controller.value],
        manualSize: _manualSize,
        useLinkSource: _useLinkSource,
        videoSource: _videoSource,
        rawVideo: _rawPickedVideoPath,
        selectedPhoto: _selectedStripPhoto,
      );

  bool _sameDraft(_EditorRevision a, _EditorRevision b) =>
      a.manualSize == b.manualSize &&
      a.useLinkSource == b.useLinkSource &&
      a.videoSource == b.videoSource &&
      a.rawVideo == b.rawVideo &&
      sameEditorValue(a.text.map((value) => value.text).toList(),
          b.text.map((value) => value.text).toList()) &&
      sameEditorValue(a.node.toJson(), b.node.toJson());

  @override
  void setState(VoidCallback update) {
    if (_updatingDraft) {
      update();
      return;
    }
    super.setState(() {
      _updatingDraft = true;
      try {
        update();
      } finally {
        _updatingDraft = false;
      }
      final history = _draftHistory;
      if (history != null && !_restoringDraft) {
        history.record(_captureDraft(), group: _editGroup ?? _textEditGroup);
      }
    });
  }

  void _beginDraftGesture() {
    _textEditTimer?.cancel();
    _editGroup = Object();
  }

  void _endDraftGesture() {
    _editGroup = null;
    _draftHistory?.endGroup();
  }

  void _restoreDraftHistory({required bool redo}) {
    final snapshot = redo ? _draftHistory?.redo() : _draftHistory?.undo();
    if (snapshot == null) return;
    _linkInspectDebounce?.cancel();
    _textEditTimer?.cancel();
    _endDraftGesture();
    _restoringDraft = true;
    try {
      FocusScope.of(context).unfocus();
      setState(() {
        final oldControllers = [
          ..._threadCaptionCtrls,
          ..._aboutPrefixCtrls,
          ..._aboutDetailCtrls,
        ];
        _threadCaptionCtrls.clear();
        _aboutPrefixCtrls.clear();
        _aboutDetailCtrls.clear();
        _wardrobeSizeRowIds.clear();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final controller in oldControllers) {
            controller.dispose();
          }
        });
        _loadDraft(snapshot.node, snapshot: snapshot);
        _draftRestoreGeneration++;
      });
    } finally {
      _restoringDraft = false;
    }
  }

  void _loadDraft(BentoNode? existing, {_EditorRevision? snapshot}) {
    _colSpan = existing?.colSpan ?? _defaultColSpan(widget.type);
    _rowSpan = existing?.rowSpan ?? _defaultRowSpan(widget.type);
    _manualSize = existing != null;
    _mediaFrame = existing?.mediaFrame ?? const PhotoStripFrame();
    _showMediaLabels = existing?.showMediaLabels ?? true;
    _colorTheme = existing?.colorTheme ?? _defaultColor(widget.type);
    _customBgColorHex = existing?.customBgColorHex;
    _useGradient = existing?.useGradient ?? false;
    _gradientDirection =
        existing?.gradientDirection ?? BentoGradientDirection.diagonal;
    _borderRadius = (existing?.borderRadius ?? 24.0).clamp(0.0, 36.0);
    _customTextColorHex = existing?.customTextColorHex;
    _cardDesign = existing?.cardDesign ?? BentoCardDesign.editorial;
    _cardDetails = existing?.cardDetails ?? const BentoCardDetails();
    _fontStyle = existing?.fontStyle ?? BentoFontStyle.editorialSerif;
    _textAlign = existing?.textAlign ?? BentoTextAlign.left;
    _titleScale = (existing?.titleScale ?? 1.0).clamp(.85, 1.25);
    _isTitleBold = existing?.isTitleBold ?? true;
    final canvas = ref.read(bentoCanvasProvider);
    _authorId = (existing?.authorId.isNotEmpty == true)
        ? existing!.authorId
        : canvas.viewerAuthor;
    _isSurprise = existing?.isSurprise ?? false;
    _surpriseUnlockAt = existing?.surpriseUnlockAt;

    _iconKey = 'coffee';
    _pinStyle = LocationPinStyle.polaroid;
    _starCount = 5;
    _countMode = 'since';
    _repeatDateYearly = false;
    _reminderDaysBefore = null;
    _reminderMinuteOfDay = 540;
    _targetDate = DateTime.now();
    _bookOrMovie = 'book';
    _rating = 5;
    _paletteHexes = <int>[0xFFA85338, 0xFF5B6E58, 0xFFE2B89B, 0xFF6B3D22];
    _videoSource = '';
    _localAudioPath = '';
    _autoPlayMuted = true;

    String t = '';
    String sec = '';
    String ter = '';
    String body = '';
    String media = '';
    String items = '';

    String topSize = '';
    String bottomSize = '';
    String shoeSize = '';
    String accSize = '';

    final payload = existing?.payload;
    if (payload == null && widget.initialLocation != null) {
      final loc = widget.initialLocation!;
      _latitude = loc.latitude;
      _longitude = loc.longitude;
      if (widget.type == BentoNodeType.locationPin) {
        t = loc.placeName;
        ter = loc.coordinatesLabel;
      } else {
        ter = loc.placeName;
      }
    }
    if (payload != null) {
      switch (payload) {
        case final TravelPassportPayload p:
          t = p.title;
          _passportStamps = List<PassportStamp>.of(p.stamps);
        case final SavedChatPayload p:
          t = p.title;
          _chatMessages = List<SavedChatMessage>.of(p.messages);
        case final VintageTicketPayload p:
          t = p.title;
          ter = p.code;
          body = p.note;
          _targetDate = p.date;
          _rating = p.rating.clamp(1, 5);
          _vintageTicketKind = p.kind;
        case final PhotoHeroPayload p:
          t = p.title;
          sec = p.dateLabel;
          ter = p.locationLabel;
          body = p.storyBody;
          media = p.imageUrl;
          _localAudioPath = p.voiceNoteSource;
          _latitude = p.latitude;
          _longitude = p.longitude;
        case final VideoMemoryPayload p:
          t = p.title;
          sec = p.dateLabel;
          ter = p.locationLabel;
          body = p.caption;
          _videoSource = p.videoSource;
          _videoDurationSeconds =
              p.durationSeconds > 0 ? p.durationSeconds : 12;
          if (p.videoSource.startsWith('http://') ||
              p.videoSource.startsWith('https://')) {
            media = p.videoSource;
            _videoSource = '';
          }
          _autoPlayMuted = p.autoPlayMuted;
          _latitude = p.latitude;
          _longitude = p.longitude;
        case final FlipDetailPayload p:
          t = p.title;
          sec = p.microText;
          ter = p.recordedDateLabel;
          body = p.backSubtitle;
          media = p.voiceNoteLabel;
          _iconKey = p.iconKey;
          _localAudioPath = p.localAudioPath;
          _flipImageCtrl.text = p.imageUrl;
        case final QuotePayload p:
          t = p.quoteText;
          sec = p.contextLabel;
          _quotePlainText = p.isPlainText;
        case final AudioNotePayload p:
          t = p.title;
          sec = p.subtitle;
          ter = p.recordedAtLabel;
          media = p.coverImageUrl;
          _audioTracks = List.of(p.effectiveTracks);
          _autoAdvanceAudio = p.playContinuously;
        case final MusicPlaylistPayload p:
          t = p.title;
          sec = p.subtitle;
          media = p.coverImageUrl;
          _audioTracks = List.of(p.tracks);
          _autoAdvanceAudio = p.playContinuously;
        case final CheckListPayload p:
          t = p.title;
          sec = p.footerHint;
          _checkItems = List.of(p.items);
        case final LocationPinPayload p:
          t = p.placeName;
          sec = p.caption;
          ter = p.coordinatesLabel;
          body = p.memoryNote;
          media = p.imageUrl;
          _pinStyle = p.style;
          _starCount = p.starCount.clamp(1, 5);
          _latitude = p.latitude;
          _longitude = p.longitude;
        case final CountdownPayload p:
          t = p.title;
          sec = p.subtitle;
          _targetDate = p.targetDate;
          _countMode = p.countMode;
          _repeatDateYearly = p.repeatYearly;
          _reminderDaysBefore = p.reminderDaysBefore;
          _reminderMinuteOfDay = p.reminderMinuteOfDay;
        case final PaletteMoodPayload p:
          t = p.title;
          sec = p.scentNote;
          items = p.moodWords.join(', ');
          _paletteHexes = List<int>.of(p.swatchHexes);
          while (_paletteHexes.length < 2) {
            _paletteHexes.add(0xFFA85338);
          }
          _activePaletteIndex = 0;
        case final BookMoviePayload p:
          t = p.title;
          sec = p.creator;
          body = p.personalNote;
          media = p.imageUrl;
          _bookOrMovie = p.kind;
          _rating = p.rating;
        case final GiftWishPayload p:
          t = p.title;
          _checkItems = List.of(p.items);
        case final LoveLetterPayload p:
          t = p.title;
          sec = p.previewLine;
          body = p.letterBody;
          ter = p.signature;
        case final HabitChipsPayload p:
          t = p.title;
          sec = p.footnote;
          items = p.habits.join('\n');
        case final PhotoStripPayload p:
          final photos = p.withAvailablePhotos;
          t = p.title;
          sec = p.caption;
          _stripImages = List.of(photos.imageUrls);
          _stripLayout = p.layoutMode;
          _stripColumns = p.collageColumns;
          _stripRows = List.of(p.collageRows);
          _stripGap = p.photoGap;
          _stripMargin = p.photoMargin;
          _stripBackgroundHex = p.photoBackgroundHex;
          _stripFrames = List.generate(_stripImages.length, photos.frameAt);
          _stripCaptions = List.generate(_stripImages.length, photos.captionAt);
          _stripWidths = List.generate(_stripImages.length, photos.widthAt);
        case final MoodPulsePayload p:
          t = p.title;
          sec = p.dateLabel;
          body = p.note;
          _moodKey = p.moodKey;
          _energyLevel = p.energyLevel.clamp(1, 5);
        case final CravingRecipePayload p:
          t = p.title;
          sec = p.placeNote;
          media = p.imageUrl;
          items = p.details.join('\n');
          _cravingCategory = p.category;
        case final PlanTicketPayload p:
          t = p.title;
          sec = p.whenLabel;
          ter = p.placeLabel;
          body = p.promiseNote;
          _planRedeemed = p.isRedeemed;
          _planCalendarDate = p.calendarDate;
          _latitude = p.latitude;
          _longitude = p.longitude;
        case final SketchDoodlePayload p:
          t = p.title;
          _sketchStrokes = List<SketchStroke>.of(p.strokes);
        case final PolaroidThreadPayload p:
          t = p.title;
          sec = p.note;
          _threadPhotos = List<PolaroidThreadItem>.of(p.items);
          _threadStyle = p.threadStyle;
          for (final item in _threadPhotos) {
            _threadCaptionCtrls.add(
              _trackedText(item.caption),
            );
          }
        case final CoupleQuestionPayload p:
          t = p.question;
          _answerSamuel = p.answerSamuel;
          _answerRochy = p.answerRochy;
        case final AboutHerPayload p:
          t = p.title;
          for (final entry in p.entries) {
            _aboutPrefixCtrls.add(
              _trackedText(entry.prefix),
            );
            _aboutDetailCtrls.add(
              _trackedText(entry.detail),
            );
          }
        case final WardrobeClosetPayload p:
          t = p.title;
          topSize = p.topSize;
          bottomSize = p.bottomSize;
          shoeSize = p.shoeSize;
          accSize = p.accessorySize;
          _wardrobeSizes = List.of(
              snapshot == null ? p.effectiveSizeEntries : p.sizeEntries);
          _wardrobeItems = List<WardrobeItem>.of(p.items);
        case final ComfortKitPayload p:
          t = p.title;
          items =
              p.entries.map((e) => '${e.moodLabel}: ${e.whatHelps}').join('\n');
        case final HerManualPayload p:
          t = p.title;
          items = p.entries.map((e) => '${e.label}: ${e.value}').join('\n');
        case final RemindsMeOfYouPayload p:
          t = p.title;
          media = p.items.isNotEmpty ? p.items.first.imageUrl : '';
          items = p.items.map((e) => e.note).join('\n');
        case final OurDictionaryPayload p:
          t = p.title;
          items = p.entries
              .map(
                (e) => e.origin.isNotEmpty
                    ? '${e.term}: ${e.meaning} | ${e.origin}'
                    : '${e.term}: ${e.meaning}',
              )
              .join('\n');
        case final BucketListPayload p:
          t = p.title;
          items = p.goals
              .map(
                (g) => g.stage.isNotEmpty ? '${g.text} | ${g.stage}' : g.text,
              )
              .join('\n');
        case final ReasonJarPayload p:
          t = p.title;
          items = p.reasons.join('\n');
        case final TogetherProjectsPayload p:
          t = p.title;
          items = p.items.map((e) => '${e.title} | ${e.eagerness}').join('\n');
        case final WatchReadListPayload p:
          t = p.title;
          items = p.entries
              .map((e) => '${e.title} | ${e.kind} | ${e.status}')
              .join('\n');
        case final DreamHomePayload p:
          t = p.title;
          media = p.ideas
              .map((e) => e.imageUrl)
              .firstWhere((u) => u.trim().isNotEmpty, orElse: () => '');
          items = p.ideas.map((e) => '${e.room}: ${e.idea}').join('\n');
        case final CareNotesPayload p:
          t = p.title;
          items = p.items.map((e) => '${e.category}: ${e.text}').join('\n');
        case final HerFlowersPayload p:
          t = p.title;
          sec = p.preferredColors;
          ter = p.floristNote;
          media = p.imageUrl;
          items = p.favoriteFlowers.join('\n');
        case final CareCyclePayload p:
          t = p.title;
          _targetDate = p.lastStartDate;
          sec = '${p.cycleLengthDays}';
          body = p.careNote;
          items = p.comfortCravings.join('\n');
        case final HerDreamsPayload p:
          t = p.title;
          items = p.dreams
              .map(
                (e) => e.howToSupport.isNotEmpty
                    ? '${e.dream}: ${e.howToSupport}'
                    : e.dream,
              )
              .join('\n');
        case final ProudMomentsPayload p:
          t = p.title;
          media = p.entries
              .map((e) => e.imageUrl)
              .firstWhere((u) => u.trim().isNotEmpty, orElse: () => '');
          items = p.entries
              .map(
                (e) => e.dateLabel.isNotEmpty
                    ? '${e.title}: ${e.note} | ${e.dateLabel}'
                    : (e.note.isNotEmpty ? '${e.title}: ${e.note}' : e.title),
              )
              .join('\n');
        case final BookHighlightsPayload p:
          t = p.title;
          items = p.entries
              .map(
                (e) => e.page.isNotEmpty
                    ? '${e.quote}: ${e.bookTitle} | ${e.page}'
                    : '${e.quote}: ${e.bookTitle}',
              )
              .join('\n');
      }
    } else if (widget.type == BentoNodeType.wardrobeCloset) {
      final aboutHim = canvas.isTalkingAboutHim;
      _wardrobeSizes = <WardrobeSizeEntry>[
        WardrobeSizeEntry(
          typeName: aboutHim ? 'Camisa / Suéter' : 'Blusa / Suéter',
          size: '',
        ),
        WardrobeSizeEntry(
          typeName: aboutHim ? 'Pantalón / Jean' : 'Pantalón / Falda',
          size: '',
        ),
        const WardrobeSizeEntry(typeName: 'Calzado', size: ''),
      ];
    } else if (widget.type == BentoNodeType.aboutHer) {
      final aboutHim = canvas.isTalkingAboutHim;
      final prefixes = aboutHim
          ? const <String>['Él es', 'Él tiene', 'Él siempre']
          : const <String>['Ella es', 'Ella tiene', 'Ella siempre'];
      for (final prefix in prefixes) {
        _aboutPrefixCtrls.add(
          _trackedText(prefix),
        );
        _aboutDetailCtrls.add(
          _trackedText(),
        );
      }
    }

    _useLinkSource =
        media.startsWith('http://') || media.startsWith('https://');
    _lastInspectedMediaUrl = existing != null ? media.trim() : '';

    final controllers = _draftControllers;
    if (snapshot != null) {
      _manualSize = snapshot.manualSize;
      _useLinkSource = snapshot.useLinkSource;
      _videoSource = snapshot.videoSource;
      _rawPickedVideoPath = snapshot.rawVideo;
      _selectedStripPhoto = snapshot.selectedPhoto;
      for (var i = 0; i < controllers.length; i++) {
        controllers[i].value = snapshot.text[i];
      }
      _lastInspectedMediaUrl = _mediaLinkCtrl.text.trim();
      return;
    }
    final values = [
      t,
      sec,
      ter,
      body,
      if (payload is PhotoHeroPayload) payload.photographerNote else '',
      if (payload is VideoMemoryPayload) payload.thumbnailUrl else '',
      media,
      items,
      existing?.tags.join(', ') ?? '',
      topSize,
      bottomSize,
      shoeSize,
      accSize,
    ];
    for (var i = 0; i < controllers.length; i++) {
      controllers[i].text = values[i];
    }
  }

  void _refreshPreview([Object? controller]) {
    if (_restoringDraft) return;
    if (_useLinkSource &&
        (widget.type == BentoNodeType.photoHero ||
            widget.type == BentoNodeType.videoMemory)) {
      final url = _mediaLinkCtrl.text.trim();
      if (url != _lastInspectedMediaUrl) {
        _lastInspectedMediaUrl = url;
        _scheduleLinkAspectDetect(url);
      }
    }
    if (!mounted) return;
    _textEditGroup = controller;
    try {
      setState(() {});
    } finally {
      _textEditGroup = null;
    }
    if (controller != null) {
      _textEditTimer?.cancel();
      _textEditTimer = Timer(
          const Duration(milliseconds: 650), () => _draftHistory?.endGroup());
    }
  }

  void _scheduleLinkAspectDetect(String url) {
    _linkInspectDebounce?.cancel();
    if (!url.startsWith('http://') && !url.startsWith('https://')) return;
    _linkInspectDebounce = Timer(const Duration(milliseconds: 650), () async {
      final service = ref.read(mediaAndAuthServiceProvider);
      final ratio = widget.type == BentoNodeType.videoMemory
          ? await service.detectVideoAspectRatio(url)
          : await service.detectImageAspectRatio(url);
      if (mounted && _useLinkSource && _mediaLinkCtrl.text.trim() == url) {
        _applyAspectRatioToGrid(ratio);
      }
    });
  }

  @override
  void dispose() {
    _recordingClock?.cancel();
    _liveRecording.dispose();
    if (_isRecordingAudio && !_audioBusy) {
      unawaited(_audioRecordingService.cancelVoiceRecording());
    }
    _linkInspectDebounce?.cancel();
    _textEditTimer?.cancel();
    _titleCtrl.dispose();
    _secondaryCtrl.dispose();
    _tertiaryCtrl.dispose();
    _bodyCtrl.dispose();
    _photographerNoteCtrl.dispose();
    _videoPosterCtrl.dispose();
    _mediaLinkCtrl.dispose();
    _flipImageCtrl.dispose();
    _itemsCtrl.dispose();
    _tagsCtrl.dispose();
    for (final c in _threadCaptionCtrls) {
      c.dispose();
    }
    for (final c in _aboutPrefixCtrls) {
      c.dispose();
    }
    for (final c in _aboutDetailCtrls) {
      c.dispose();
    }
    _topSizeCtrl.dispose();
    _bottomSizeCtrl.dispose();
    _shoeSizeCtrl.dispose();
    _accSizeCtrl.dispose();
    super.dispose();
  }

  List<AboutHerEntry> _currentAboutHerEntries({bool forHistory = false}) {
    final len = math.min(_aboutPrefixCtrls.length, _aboutDetailCtrls.length);
    final entries = <AboutHerEntry>[];
    for (var i = 0; i < len; i++) {
      final rawPrefix = _aboutPrefixCtrls[i].text;
      final rawDetail = _aboutDetailCtrls[i].text;
      final prefix = forHistory ? rawPrefix : rawPrefix.trim();
      final detail = forHistory ? rawDetail : rawDetail.trim();
      if (forHistory || prefix.isNotEmpty || detail.isNotEmpty) {
        entries.add(AboutHerEntry(prefix: prefix, detail: detail));
      }
    }
    return entries;
  }

  List<PolaroidThreadItem> _currentThreadItems({bool forHistory = false}) {
    return List<PolaroidThreadItem>.generate(_threadPhotos.length, (i) {
      final cap = i < _threadCaptionCtrls.length
          ? _threadCaptionCtrls[i].text
          : _threadPhotos[i].caption;
      return _threadPhotos[i].copyWith(caption: forHistory ? cap : cap.trim());
    });
  }

  int _defaultColSpan(BentoNodeType t) => (t == BentoNodeType.photoHero ||
          t == BentoNodeType.videoMemory ||
          t == BentoNodeType.polaroidThread ||
          t == BentoNodeType.travelPassport ||
          t == BentoNodeType.savedChat ||
          t == BentoNodeType.coupleQuestion ||
          t == BentoNodeType.wardrobeCloset ||
          t == BentoNodeType.comfortKit ||
          t == BentoNodeType.herManual ||
          t == BentoNodeType.bucketList ||
          t == BentoNodeType.togetherProjects ||
          t == BentoNodeType.watchReadList ||
          t == BentoNodeType.dreamHome ||
          t == BentoNodeType.careCycle ||
          t == BentoNodeType.herDreams)
      ? 2
      : 1;

  int _defaultRowSpan(BentoNodeType t) => switch (t) {
        BentoNodeType.travelPassport ||
        BentoNodeType.savedChat ||
        BentoNodeType.vintageTicket ||
        BentoNodeType.coupleQuestion ||
        BentoNodeType.herManual ||
        BentoNodeType.bucketList ||
        BentoNodeType.watchReadList ||
        BentoNodeType.dreamHome =>
          3,
        BentoNodeType.checkList ||
        BentoNodeType.giftWish ||
        BentoNodeType.musicPlaylist ||
        BentoNodeType.photoStrip ||
        BentoNodeType.comfortKit ||
        BentoNodeType.remindsMeOfYou ||
        BentoNodeType.togetherProjects ||
        BentoNodeType.herDreams =>
          3,
        BentoNodeType.locationPin => 1,
        _ => 2,
      };

  BentoColorTheme _defaultColor(BentoNodeType t) => switch (t) {
        BentoNodeType.quote ||
        BentoNodeType.countdown ||
        BentoNodeType.moodPulse =>
          BentoColorTheme.terracotta,
        BentoNodeType.flipDetail ||
        BentoNodeType.photoHero ||
        BentoNodeType.videoMemory =>
          BentoColorTheme.espresso,
        BentoNodeType.locationPin ||
        BentoNodeType.habitChips ||
        BentoNodeType.planTicket =>
          BentoColorTheme.sage,
        BentoNodeType.polaroidThread ||
        BentoNodeType.vintageTicket =>
          BentoColorTheme.sand,
        _ => BentoColorTheme.ivory,
      };

  void _applyAspectRatioToGrid(double? ratio) {
    if (_manualSize) return;
    if (ratio == null) return;
    setState(() {
      if (ratio < 0.85) {
        // Vertical (9:16, 3:4): ocupa 1 columna x altura 3
        _colSpan = 1;
        _rowSpan = 3;
      } else if (ratio > 1.25) {
        // Horizontal (16:9, 4:3): ocupa 2 columnas x altura 2
        _colSpan = 2;
        _rowSpan = 2;
      } else {
        // Cuadrada (1:1): 1 columna x altura 2
        _colSpan = 1;
        _rowSpan = 2;
      }
    });
  }

  List<String> _parseLines(String raw) {
    return raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  List<CheckListItem> get _savedCheckItems => [
        for (final item in _checkItems)
          if (item.text.trim().isNotEmpty)
            item.copyWith(text: item.text.trim()),
      ];

  BentoPayload _buildPayload({bool forHistory = false}) {
    final t = _titleCtrl.text.trim();
    final sec = _secondaryCtrl.text.trim();
    final ter = _tertiaryCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    final media = _mediaLinkCtrl.text.trim();
    final existingPayload = widget.existingNode?.payload;

    return switch (widget.type) {
      BentoNodeType.travelPassport => TravelPassportPayload(
          title: t, stamps: List<PassportStamp>.of(_passportStamps)),
      BentoNodeType.savedChat => SavedChatPayload(
          title: t, messages: List<SavedChatMessage>.of(_chatMessages)),
      BentoNodeType.vintageTicket => VintageTicketPayload(
          title: t,
          date: _targetDate,
          code: ter,
          rating: _rating,
          note: body,
          kind: _vintageTicketKind),
      BentoNodeType.photoHero => PhotoHeroPayload(
          imageUrl: media,
          title: t,
          dateLabel: sec,
          locationLabel: ter,
          storyBody: body,
          photographerNote: _photographerNoteCtrl.text.trim(),
          voiceNoteSource: _localAudioPath,
          latitude: _latitude,
          longitude: _longitude,
        ),
      BentoNodeType.videoMemory => VideoMemoryPayload(
          title: t,
          videoSource: _useLinkSource ? media : _videoSource,
          dateLabel: sec,
          locationLabel: ter,
          caption: body,
          thumbnailUrl: _videoPosterCtrl.text.trim(),
          durationSeconds: _videoDurationSeconds,
          autoPlayMuted: _autoPlayMuted,
          latitude: _latitude,
          longitude: _longitude,
        ),
      BentoNodeType.flipDetail => () {
          final prev =
              existingPayload is FlipDetailPayload ? existingPayload : null;
          return FlipDetailPayload(
            title: t,
            microText: sec,
            iconKey: _iconKey,
            voiceNoteLabel: media,
            recordedDateLabel: ter.isEmpty
                ? (_localAudioPath.isNotEmpty ? 'Audio guardado' : '')
                : ter,
            durationSeconds: prev?.durationSeconds ?? 18,
            backSubtitle: body,
            localAudioPath: _localAudioPath,
            imageUrl: _flipImageCtrl.text.trim(),
            waveformSamples: prev?.waveformSamples ??
                const <double>[
                  0.30,
                  0.56,
                  0.80,
                  0.45,
                  0.92,
                  0.64,
                  0.38,
                  0.85,
                  0.90,
                  0.52,
                  0.40,
                  0.74,
                  0.58,
                  0.34,
                  0.68,
                  0.46,
                  0.82,
                  0.48,
                ],
          );
        }(),
      BentoNodeType.quote => () {
          final prev = existingPayload is QuotePayload ? existingPayload : null;
          return QuotePayload(
            quoteText: t,
            contextLabel: sec,
            isLoved: prev?.isLoved ?? true,
            loveCount: prev?.loveCount ?? 1,
            isPlainText: _quotePlainText,
          );
        }(),
      BentoNodeType.audioNote => () {
          final prev =
              existingPayload is AudioNotePayload ? existingPayload : null;
          return AudioNotePayload(
            title: t,
            subtitle: sec,
            coverImageUrl: media,
            durationSeconds: _audioTracks.firstOrNull?.durationSeconds ??
                prev?.durationSeconds ??
                0,
            recordedAtLabel: ter,
            localAudioPath: _audioTracks.firstOrNull?.source ?? '',
            tracks: List.of(_audioTracks),
            playContinuously: _autoAdvanceAudio,
            waveformSamples: prev?.waveformSamples ??
                const <double>[
                  0.24,
                  0.38,
                  0.65,
                  0.50,
                  0.88,
                  0.95,
                  0.70,
                  0.58,
                  0.86,
                  0.60,
                  0.42,
                  0.78,
                  0.90,
                  0.54,
                  0.38,
                  0.66,
                  0.44,
                  0.28,
                  0.48,
                  0.32,
                ],
          );
        }(),
      BentoNodeType.musicPlaylist => MusicPlaylistPayload(
          title: t,
          subtitle: sec,
          coverImageUrl: media,
          tracks: List.of(_audioTracks),
          playContinuously: _autoAdvanceAudio,
        ),
      BentoNodeType.checkList => CheckListPayload(
          title: t,
          footerHint: sec,
          items: forHistory ? List.of(_checkItems) : _savedCheckItems,
        ),
      BentoNodeType.locationPin => () {
          final prev =
              existingPayload is LocationPinPayload ? existingPayload : null;
          return LocationPinPayload(
            placeName: t,
            caption: sec,
            coordinatesLabel:
                ter.isEmpty && _latitude != null && _longitude != null
                    ? LocationService.formatCoordinates(_latitude!, _longitude!)
                    : ter,
            style: _pinStyle,
            imageUrl: media,
            starCount: _starCount,
            tiltAngle: prev?.tiltAngle ?? -0.04,
            memoryNote: body,
            latitude: _latitude,
            longitude: _longitude,
          );
        }(),
      BentoNodeType.countdown => CountdownPayload(
          title: t,
          targetDate: _targetDate,
          subtitle: sec,
          countMode: _countMode,
          repeatYearly: _repeatDateYearly,
          reminderDaysBefore: _reminderDaysBefore,
          reminderMinuteOfDay: _reminderMinuteOfDay,
        ),
      BentoNodeType.paletteMood => PaletteMoodPayload(
          title: t,
          scentNote: sec,
          swatchHexes: List.of(_paletteHexes),
          moodWords: _itemsCtrl.text
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(),
        ),
      BentoNodeType.bookMovie => BookMoviePayload(
          title: t,
          creator: sec,
          kind: _bookOrMovie,
          personalNote: body,
          rating: _rating,
          imageUrl: media,
        ),
      BentoNodeType.giftWish => GiftWishPayload(
          title: t,
          items: forHistory ? List.of(_checkItems) : _savedCheckItems,
        ),
      BentoNodeType.loveLetter => LoveLetterPayload(
          title: t,
          previewLine: sec,
          letterBody: body,
          signature: ter,
        ),
      BentoNodeType.habitChips => HabitChipsPayload(
          title: t,
          habits: _parseLines(_itemsCtrl.text),
          footnote: sec,
        ),
      BentoNodeType.photoStrip => PhotoStripPayload(
          title: t,
          imageUrls: List.of(_stripImages),
          caption: sec,
          layoutMode: _stripLayout,
          collageColumns: _stripColumns,
          collageRows: List.of(_stripRows),
          photoGap: _stripGap,
          photoMargin: _stripMargin,
          photoBackgroundHex: _stripBackgroundHex,
          frames: List.of(_stripFrames),
          photoCaptions: List.of(_stripCaptions),
          photoWidths: List.of(_stripWidths),
        ),
      BentoNodeType.moodPulse => MoodPulsePayload(
          title: t,
          moodKey: _moodKey,
          energyLevel: _energyLevel,
          note: body,
          dateLabel: sec,
        ),
      BentoNodeType.cravingRecipe => CravingRecipePayload(
          title: t,
          category: _cravingCategory,
          details: _parseLines(_itemsCtrl.text),
          placeNote: sec,
          imageUrl: media,
        ),
      BentoNodeType.planTicket => PlanTicketPayload(
          title: t,
          whenLabel: sec,
          calendarDate: _planCalendarDate,
          placeLabel: ter,
          promiseNote: body,
          isRedeemed: _planRedeemed,
          latitude: _latitude,
          longitude: _longitude,
        ),
      BentoNodeType.sketchDoodle => SketchDoodlePayload(
          title: t,
          strokes: List.of(_sketchStrokes),
        ),
      BentoNodeType.polaroidThread => PolaroidThreadPayload(
          title: t,
          items: _currentThreadItems(forHistory: forHistory),
          threadStyle: _threadStyle,
          note: sec,
        ),
      BentoNodeType.coupleQuestion => CoupleQuestionPayload(
          question: t,
          answerSamuel: forHistory ? _answerSamuel : _answerSamuel.trim(),
          answerRochy: forHistory ? _answerRochy : _answerRochy.trim(),
        ),
      BentoNodeType.aboutHer => AboutHerPayload(
          title: t,
          entries: _currentAboutHerEntries(forHistory: forHistory),
        ),
      BentoNodeType.wardrobeCloset => WardrobeClosetPayload(
          title: t,
          sizeEntries: forHistory
              ? List.of(_wardrobeSizes)
              : _wardrobeSizes
                  .where(
                    (e) =>
                        e.typeName.trim().isNotEmpty ||
                        e.size.trim().isNotEmpty,
                  )
                  .map(
                    (e) => WardrobeSizeEntry(
                      typeName: e.typeName.trim(),
                      size: e.size.trim(),
                    ),
                  )
                  .toList(),
          items: List<WardrobeItem>.of(_wardrobeItems),
        ),
      BentoNodeType.comfortKit => ComfortKitPayload(
          title: t.isNotEmpty ? t : 'Botiquín emocional',
          entries: _parseLines(_itemsCtrl.text).map((line) {
            final idx = line.indexOf(':');
            final mood =
                idx > 0 ? line.substring(0, idx).trim() : 'Cuando lo necesite';
            final help = idx > 0 ? line.substring(idx + 1).trim() : line;
            final lower = mood.toLowerCase();
            final emoji = lower.contains('triste')
                ? '🌧️'
                : lower.contains('estres') || lower.contains('ansie')
                    ? '🌿'
                    : lower.contains('feliz') || lower.contains('alegr')
                        ? '☀️'
                        : lower.contains('cans')
                            ? '🌙'
                            : '🤍';
            return ComfortKitEntry(
              moodLabel: mood,
              whatHelps: help,
              emoji: emoji,
            );
          }).toList(),
        ),
      BentoNodeType.herManual => HerManualPayload(
          title: t.isNotEmpty ? t : 'Manual de esencia',
          entries: _parseLines(_itemsCtrl.text).map((line) {
            final idx = line.indexOf(':');
            return HerManualEntry(
              label: idx > 0 ? line.substring(0, idx).trim() : 'Favorito',
              value: idx > 0 ? line.substring(idx + 1).trim() : line,
            );
          }).toList(),
        ),
      BentoNodeType.remindsMeOfYou => () {
          final parsed = _parseLines(_itemsCtrl.text);
          return RemindsMeOfYouPayload(
            title: t.isNotEmpty ? t : 'Me recordó a ti',
            items: parsed.isEmpty && media.isNotEmpty
                ? <RemindsMeItem>[
                    RemindsMeItem(
                      note: 'Vi esto y pensé en ti',
                      imageUrl: media,
                    ),
                  ]
                : parsed.asMap().entries.map((entry) {
                    return RemindsMeItem(
                      note: entry.value,
                      imageUrl: entry.key == 0 ? media : '',
                    );
                  }).toList(),
          );
        }(),
      BentoNodeType.ourDictionary => OurDictionaryPayload(
          title: t.isNotEmpty ? t : 'Diccionario nuestro',
          entries: _parseLines(_itemsCtrl.text).map((line) {
            final pipe = line.indexOf('|');
            final mainPart = pipe > 0 ? line.substring(0, pipe).trim() : line;
            final origin = pipe > 0 ? line.substring(pipe + 1).trim() : '';
            final colon = mainPart.indexOf(':');
            return DictionaryEntry(
              term: colon > 0 ? mainPart.substring(0, colon).trim() : mainPart,
              meaning: colon > 0 ? mainPart.substring(colon + 1).trim() : '',
              origin: origin,
            );
          }).toList(),
        ),
      BentoNodeType.bucketList => () {
          final prevPayload = widget.existingNode?.payload;
          final prevGoals = prevPayload is BucketListPayload
              ? prevPayload.goals
              : const <BucketGoalItem>[];
          return BucketListPayload(
            title: t.isNotEmpty ? t : 'Sueños & Metas',
            goals: _parseLines(_itemsCtrl.text).asMap().entries.map((entry) {
              final raw = entry.value;
              final pipe = raw.indexOf('|');
              final text = pipe > 0 ? raw.substring(0, pipe).trim() : raw;
              final stage =
                  pipe > 0 ? raw.substring(pipe + 1).trim() : 'Pronto';
              final prev =
                  prevGoals.where((g) => g.text.trim() == text).firstOrNull;
              return BucketGoalItem(
                id: prev?.id ?? 'goal_${entry.key}',
                text: text,
                stage: stage,
                isDone: prev?.isDone ?? false,
                photoUrl: prev?.photoUrl ?? '',
              );
            }).toList(),
          );
        }(),
      BentoNodeType.reasonJar => ReasonJarPayload(
          title: t.isNotEmpty ? t : 'Tarro de razones',
          reasons: _parseLines(_itemsCtrl.text),
        ),
      BentoNodeType.togetherProjects => () {
          final prevPayload = widget.existingNode?.payload;
          final prevItems = prevPayload is TogetherProjectsPayload
              ? prevPayload.items
              : const <TogetherProjectItem>[];
          return TogetherProjectsPayload(
            title: t.isNotEmpty ? t : 'Proyectos juntos',
            items: _parseLines(_itemsCtrl.text).asMap().entries.map((entry) {
              final raw = entry.value;
              final pipe = raw.indexOf('|');
              final title = pipe > 0 ? raw.substring(0, pipe).trim() : raw;
              final eager = pipe > 0
                  ? (int.tryParse(raw.substring(pipe + 1).trim()) ?? 4)
                      .clamp(1, 5)
                  : 4;
              final prev = prevItems
                  .where((e) => e.title.trim() == title)
                  .firstOrNull;
              return TogetherProjectItem(
                id: prev?.id ?? 'proj_${entry.key}',
                title: title,
                eagerness: eager,
                isDone: prev?.isDone ?? false,
                photoUrl: prev?.photoUrl ?? '',
              );
            }).toList(),
          );
        }(),
      BentoNodeType.watchReadList => WatchReadListPayload(
          title: t.isNotEmpty ? t : 'Por ver & Leer',
          entries: _parseLines(_itemsCtrl.text).asMap().entries.map((entry) {
            final parts =
                entry.value.split('|').map((s) => s.trim()).toList();
            return WatchReadEntry(
              id: 'wr_${entry.key}',
              title: parts.isNotEmpty ? parts[0] : entry.value,
              kind: parts.length > 1 && parts[1].isNotEmpty
                  ? parts[1]
                  : 'movie',
              status: parts.length > 2 && parts[2].isNotEmpty
                  ? parts[2]
                  : 'todo',
            );
          }).toList(),
        ),
      BentoNodeType.dreamHome => DreamHomePayload(
          title: t.isNotEmpty ? t : 'Nuestra futura casa',
          ideas: _parseLines(_itemsCtrl.text).asMap().entries.map((entry) {
            final line = entry.value;
            final idx = line.indexOf(':');
            return DreamHomeIdea(
              room: idx > 0 ? line.substring(0, idx).trim() : 'Sala',
              idea: idx > 0 ? line.substring(idx + 1).trim() : line,
              imageUrl: entry.key == 0 ? media : '',
            );
          }).toList(),
        ),
      BentoNodeType.careNotes => CareNotesPayload(
          title: t.isNotEmpty ? t : 'No olvidar & Alergias',
          items: _parseLines(_itemsCtrl.text).map((line) {
            final idx = line.indexOf(':');
            return CareNoteItem(
              category: idx > 0 ? line.substring(0, idx).trim() : 'remember',
              text: idx > 0 ? line.substring(idx + 1).trim() : line,
            );
          }).toList(),
        ),
      BentoNodeType.herFlowers => HerFlowersPayload(
          title: t.isNotEmpty ? t : 'Sus flores favoritas',
          favoriteFlowers: _parseLines(_itemsCtrl.text),
          preferredColors: sec,
          floristNote: ter,
          imageUrl: media,
        ),
      BentoNodeType.careCycle => CareCyclePayload(
          title: t.isNotEmpty ? t : 'Ciclo & Mimos',
          lastStartDate: _targetDate,
          cycleLengthDays: (int.tryParse(sec) ?? 28).clamp(20, 45),
          comfortCravings: _parseLines(_itemsCtrl.text),
          careNote: body,
        ),
      BentoNodeType.herDreams => () {
          final prevPayload = widget.existingNode?.payload;
          final prevDreams = prevPayload is HerDreamsPayload
              ? prevPayload.dreams
              : const <PersonalDreamItem>[];
          return HerDreamsPayload(
            title: t.isNotEmpty ? t : 'Sus sueños',
            dreams: _parseLines(_itemsCtrl.text).asMap().entries.map((entry) {
              final line = entry.value;
              final idx = line.indexOf(':');
              final dream = idx > 0 ? line.substring(0, idx).trim() : line;
              final support = idx > 0 ? line.substring(idx + 1).trim() : '';
              final prev = prevDreams
                  .where((e) => e.dream.trim() == dream)
                  .firstOrNull;
              return PersonalDreamItem(
                id: prev?.id ?? 'drm_${entry.key}',
                dream: dream,
                howToSupport: support,
                isAchieved: prev?.isAchieved ?? false,
              );
            }).toList(),
          );
        }(),
      BentoNodeType.proudMoments => ProudMomentsPayload(
          title: t.isNotEmpty ? t : 'Muro de orgullo',
          entries: _parseLines(_itemsCtrl.text).asMap().entries.map((entry) {
            final line = entry.value;
            final pipe = line.indexOf('|');
            final main = pipe > 0 ? line.substring(0, pipe).trim() : line;
            final date = pipe > 0 ? line.substring(pipe + 1).trim() : '';
            final colon = main.indexOf(':');
            return ProudMomentEntry(
              title: colon > 0 ? main.substring(0, colon).trim() : main,
              note: colon > 0 ? main.substring(colon + 1).trim() : '',
              dateLabel: date,
              imageUrl: entry.key == 0 ? media : '',
            );
          }).toList(),
        ),
      BentoNodeType.bookHighlights => BookHighlightsPayload(
          title: t.isNotEmpty ? t : 'Subrayados de libros',
          entries: _parseLines(_itemsCtrl.text).map((line) {
            final pipe = line.indexOf('|');
            final main = pipe > 0 ? line.substring(0, pipe).trim() : line;
            final page = pipe > 0 ? line.substring(pipe + 1).trim() : '';
            final colon = main.indexOf(':');
            return BookHighlightEntry(
              quote: colon > 0 ? main.substring(0, colon).trim() : main,
              bookTitle: colon > 0 ? main.substring(colon + 1).trim() : '',
              page: page,
            );
          }).toList(),
        ),
    };
  }

  bool _validateKeepsake() {
    String? error;
    if (widget.type == BentoNodeType.travelPassport &&
        _passportStamps.any((stamp) => stamp.place.trim().isEmpty)) {
      error = 'Escribe la ciudad o barrio de cada sello.';
    }
    if (widget.type == BentoNodeType.savedChat &&
        (_chatMessages.length < 2 ||
            _chatMessages.length > 4 ||
            _chatMessages.any((message) =>
                message.sender.trim().isEmpty ||
                message.text.trim().isEmpty))) {
      error = 'Guarda entre 2 y 4 mensajes, cada uno con nombre y texto.';
    }
    if (error == null) return true;
    showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: const Text('Revisa el recuerdo'),
              content: Text(error!),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Entendido'))
              ],
            ));
    return false;
  }

  BentoNode _buildDraftNode({bool forHistory = false}) {
    return BentoNode(
      id: widget.existingNode?.id ??
          'node_${widget.type.name}_${_draftCreatedAt.microsecondsSinceEpoch}',
      type: widget.type,
      colSpan: _colSpan,
      rowSpan: _rowSpan,
      colorTheme: _colorTheme,
      customBgColorHex: _customBgColorHex,
      customTextColorHex: _customTextColorHex,
      useGradient: _useGradient,
      gradientDirection: _gradientDirection,
      borderRadius: _borderRadius,
      cardDesign: _cardDesign,
      cardDetails: _cardDetails,
      fontStyle: _fontStyle,
      textAlign: _textAlign,
      titleScale: _titleScale,
      isTitleBold: _isTitleBold,
      mediaFrame: _mediaFrame,
      showMediaLabels: _showMediaLabels,
      isFavorite: widget.existingNode?.isFavorite ?? false,
      authorId: _authorId,
      isSurprise: _isSurprise,
      surpriseUnlockAt: _isSurprise ? _surpriseUnlockAt : null,
      partnerReplyText: widget.existingNode?.partnerReplyText ?? '',
      partnerReplyAuthor: widget.existingNode?.partnerReplyAuthor ?? '',
      updatedAt: forHistory ? null : DateTime.now(),
      linkedNodeIds: widget.existingNode?.linkedNodeIds ?? const <String>[],
      tags: _tagsCtrl.text
          .split(',')
          .map((s) => s.trim().replaceFirst(RegExp(r'^#+'), ''))
          .where((s) => s.isNotEmpty)
          .toList(),
      payload: _buildPayload(forHistory: forHistory),
      createdAt: _draftCreatedAt,
    );
  }

  Future<String?> _pickAndCropCompressedPhoto(ImageSource source) async {
    HapticFeedback.selectionClick();
    final service = ref.read(mediaAndAuthServiceProvider);
    final rawPath = await service.pickAndPersistImage(source: source);
    if (rawPath == null || !mounted) return null;

    final cropped = await showRochyPhotoCropSheet(
      context,
      ref,
      sourcePath: rawPath,
      theme: widget.theme,
    );
    if (!mounted) return null;
    return cropped;
  }

  Future<String?> _editPhotoSource(String source,
      {ValueChanged<List<double>>? onSaveColor}) async {
    if (source.isEmpty) return null;
    HapticFeedback.selectionClick();
    return showRochyPhotoCropSheet(
      context,
      ref,
      sourcePath: source,
      theme: widget.theme,
      onSaveColor: onSaveColor,
    );
  }

  Future<void> _editCurrentPhoto(TextEditingController controller) async {
    final source = controller.text.trim();
    final edited = await _editPhotoSource(source);
    if (!mounted ||
        edited == null ||
        edited == source ||
        controller.text.trim() != source) {
      return;
    }
    setState(() {
      controller.text = edited;
      if (identical(controller, _mediaLinkCtrl)) _useLinkSource = false;
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final path = await _pickAndCropCompressedPhoto(source);
    if (path == null || !mounted) return;

    final ratio = await ref
        .read(mediaAndAuthServiceProvider)
        .detectImageAspectRatio(path);
    if (!mounted) return;
    setState(() {
      _mediaLinkCtrl.text = path;
      _useLinkSource = false;
    });
    _applyAspectRatioToGrid(ratio);
  }

  Future<void> _pickFlipImage(ImageSource source) async {
    final path = await _pickAndCropCompressedPhoto(source);
    if (path == null || !mounted) return;
    setState(() => _flipImageCtrl.text = path);
  }

  Future<void> _pickGiftItemPhoto(int index, ImageSource source) async {
    final path = await _pickAndCropCompressedPhoto(source);
    if (path == null || !mounted || index >= _checkItems.length) return;
    setState(() {
      _checkItems[index] = _checkItems[index].copyWith(imageUrl: path);
    });
  }

  Future<void> _addPhotoToStrip(ImageSource source) async {
    if (_pickingStripPhotos ||
        _stripImages.length >= PhotoStripPayload.maxPhotos) {
      return;
    }
    final path = await _pickAndCropCompressedPhoto(source);
    if (path == null || !mounted) return;
    setState(() => _appendStripPhotos([path]));
  }

  Future<void> _pickStripGallery() async {
    final remaining = PhotoStripPayload.maxPhotos - _stripImages.length;
    if (_pickingStripPhotos || remaining <= 0) return;
    setState(() => _pickingStripPhotos = true);
    try {
      final paths = await ref
          .read(mediaAndAuthServiceProvider)
          .pickAndPersistImages(limit: remaining);
      if (mounted && paths.isNotEmpty) {
        setState(() => _appendStripPhotos(paths));
      }
    } finally {
      if (mounted) setState(() => _pickingStripPhotos = false);
    }
  }

  void _appendStripPhotos(Iterable<String> paths) {
    final remaining = PhotoStripPayload.maxPhotos - _stripImages.length;
    for (final path in paths.where((path) => path.isNotEmpty).take(remaining)) {
      _stripImages.add(path);
      _stripFrames.add(const PhotoStripFrame());
      _stripCaptions.add('');
      _stripWidths.add(2);
    }
  }

  void _moveStripPhoto(int from, int to) {
    _stripImages.insert(to, _stripImages.removeAt(from));
    _stripFrames.insert(to, _stripFrames.removeAt(from));
    _stripCaptions.insert(to, _stripCaptions.removeAt(from));
    _selectedStripPhoto = to;
  }

  Widget _customStripRows() {
    final node = _buildDraftNode();
    final payload = node.payload as PhotoStripPayload;
    final columns = PhotoStripPayload.automaticColumns(
        colSpan: node.colSpan, rowSpan: node.rowSpan);
    final rows = payload.resolveCollageRows(defaultColumns: columns);
    var remaining = _stripImages.length;
    final controls = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      final limit = math.min(4, remaining);
      controls.add(SizedBox(
        width: 145,
        child: InputDecorator(
          decoration: InputDecoration(labelText: 'Fila ${i + 1}'),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              key: ValueKey('strip_row_$i'),
              isDense: true,
              isExpanded: true,
              value: rows[i],
              items: [
                for (var count = 1; count <= limit; count++)
                  DropdownMenuItem(
                    value: count,
                    child: Text(count == 1 ? '1 foto' : '$count fotos'),
                  ),
              ],
              onChanged: (count) {
                if (count == null) return;
                final updated = List<int>.of(rows)..[i] = count;
                setState(() => _stripRows = payload
                    .copyWith(collageRows: updated)
                    .resolveCollageRows(defaultColumns: columns));
              },
            ),
          ),
        ),
      ));
      remaining -= rows[i];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FilterChip(
          label: const Text('Personalizar filas'),
          selected: _stripRows.isNotEmpty,
          onSelected: (selected) => setState(() {
            _stripRows = selected ? rows : [];
            if (selected) _previewStripLayout = true;
          }),
        ),
        if (_stripRows.isNotEmpty)
          Wrap(spacing: 10, runSpacing: 8, children: controls),
      ],
    );
  }

  Widget _photoStripPreview(RochyThemeData theme) {
    final node = _buildDraftNode();
    final payload = node.payload as PhotoStripPayload;
    final selected = _selectedStripPhoto.clamp(0, payload.imageUrls.length - 1);
    final frame = payload.frameAt(selected);
    final rows = payload.resolveCollageRows(
        defaultColumns: PhotoStripPayload.automaticColumns(
            colSpan: node.colSpan, rowSpan: node.rowSpan));
    var rowEnd = 0;
    final selectedRow = rows.firstWhere((count) {
      rowEnd += count;
      return selected < rowEnd;
    }, orElse: () => 1);
    void updateFrame(PhotoStripFrame Function(PhotoStripFrame) update) =>
        setState(() => _stripFrames[selected] = update(_stripFrames[selected]));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _stripLayout == 'carousel'
              ? 'Usa las flechas para cambiar de foto y arrástrala para encuadrarla.'
              : 'Arrastra desde el icono para mover una foto. Tócala para ajustar el encuadre.',
          style: RochyTypography.metadata(theme.inkSecondary, fontSize: 12),
        ),
        const SizedBox(height: 8),
        SizedBox(
          key: _stripPreviewKey,
          width: double.infinity,
          height: 230,
          child: LayoutBuilder(builder: (context, bounds) {
            final column = (bounds.maxWidth - 13) / 2;
            return FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: node.colSpan == 2 ? bounds.maxWidth : column,
                height: bentoTileHeight(node, column),
                child: PhotoStripCardWidget(
                  node: node,
                  payload: payload,
                  theme: theme,
                  relationHighlight: BentoRelationHighlight.normal,
                  showPaperGrain: false,
                  previewPhotoIndex: selected,
                  onPreviewPageChanged: (index) =>
                      setState(() => _selectedStripPhoto = index),
                  editTile: (index, photo) => PhotoStripPreviewTile(
                    key: ValueKey('strip_preview_photo_$index'),
                    index: index,
                    photo: photo,
                    frame: payload.frameAt(index),
                    selected: index == selected,
                    accent: theme.brandAccent,
                    onSelect: () => setState(() => _selectedStripPhoto = index),
                    onFrameChanged: (frame) =>
                        setState(() => _stripFrames[index] = frame),
                    onFrameStart: _beginDraftGesture,
                    onFrameEnd: _endDraftGesture,
                    onMove: _stripLayout == 'carousel'
                        ? null
                        : (from, to) =>
                            setState(() => _moveStripPhoto(from, to)),
                  ),
                ),
              ),
            );
          }),
        ),
        if (_stripLayout == 'collage' && selectedRow > 1) ...[
          _sectionLabel('Ancho de la foto ${selected + 1}', theme),
          Slider(
            key: const ValueKey('strip_photo_width'),
            min: 1,
            max: 5,
            divisions: 4,
            value: payload.widthAt(selected).toDouble(),
            onChangeStart: (_) => _beginDraftGesture(),
            onChangeEnd: (_) => _endDraftGesture(),
            onChanged: (width) =>
                setState(() => _stripWidths[selected] = width.round()),
          ),
        ],
        _sectionLabel('Encuadre de foto ${selected + 1}', theme),
        Slider(
          key: const ValueKey('strip_preview_zoom'),
          min: .5,
          max: 3,
          value: frame.zoom,
          label: '${(frame.zoom * 100).round()} %',
          onChangeStart: (_) => _beginDraftGesture(),
          onChangeEnd: (_) => _endDraftGesture(),
          onChanged: (zoom) =>
              updateFrame((current) => current.copyWith(zoom: zoom)),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('Foto completa'),
              selected: frame.contain,
              onSelected: (value) => updateFrame((current) => value
                  ? const PhotoStripFrame(contain: true)
                  : current.copyWith(contain: false)),
            ),
            TextButton(
              onPressed: () => updateFrame(
                  (current) => current.copyWith(x: 0, y: 0, zoom: 1)),
              child: const Text('Centrar foto'),
            ),
          ],
        ),
        _stripFrameAppearance(theme),
      ],
    );
  }

  Widget _stripFrameAppearance(RochyThemeData theme) {
    Widget lengthSlider(
            String label, String key, int value, ValueChanged<int> update) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionLabel('$label · $value px', theme),
            Slider(
              key: ValueKey(key),
              value: value.toDouble(),
              max: 20,
              divisions: 20,
              label: '$value px',
              onChangeStart: (_) => _beginDraftGesture(),
              onChangeEnd: (_) => _endDraftGesture(),
              onChanged: (value) => setState(() => update(value.round())),
            ),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_stripLayout != 'carousel')
          lengthSlider('Separación entre fotos', 'strip_photo_gap', _stripGap,
              (value) => _stripGap = value),
        lengthSlider('Margen del carrete', 'strip_photo_margin', _stripMargin,
            (value) => _stripMargin = value),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final color = await _showEditorColor(
                  theme,
                  _stripBackgroundHex == null
                      ? theme.resolveNodeBackground(_buildDraftNode())
                      : Color(_stripBackgroundHex!),
                  'Fondo del carrete',
                );
                if (mounted && color != null) {
                  setState(() => _stripBackgroundHex = color.toARGB32());
                }
              },
              icon: Icon(Icons.palette_outlined,
                  color: _stripBackgroundHex == null
                      ? null
                      : Color(_stripBackgroundHex!)),
              label: const Text('Fondo del carrete'),
            ),
            if (_stripBackgroundHex != null)
              TextButton(
                onPressed: () => setState(() => _stripBackgroundHex = null),
                child: const Text('Usar fondo de la tarjeta'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _photoStripEditor(RochyThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sectionLabel(
              'Fotos del carrete · ${_stripImages.length}/${PhotoStripPayload.maxPhotos}',
              theme),
          if (_stripImages.isNotEmpty)
            ...List.generate(
                _stripImages.length,
                (index) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: SizedBox.square(
                          dimension: 48,
                          child: PhotoStripTile(
                              source: _stripImages[index],
                              frame: _stripFrames[index])),
                      title: Text('Foto ${index + 1}'),
                      subtitle: Text(
                          _stripCaptions[index].isEmpty
                              ? 'Ajustar encuadre'
                              : _stripCaptions[index],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                      onTap: () => _editStripFrame(index),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            tooltip: 'Subir foto',
                            icon: const Icon(Icons.arrow_upward),
                            onPressed: index == 0
                                ? null
                                : () => setState(
                                    () => _moveStripPhoto(index, index - 1))),
                        IconButton(
                            tooltip: 'Bajar foto',
                            icon: const Icon(Icons.arrow_downward),
                            onPressed: index + 1 == _stripImages.length
                                ? null
                                : () => setState(
                                    () => _moveStripPhoto(index, index + 1))),
                        PopupMenuButton<String>(
                          tooltip: 'Opciones de la foto',
                          onSelected: (action) =>
                              _changeStripPhoto(index, action),
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                                value: 'feature', child: Text('Destacar foto')),
                            PopupMenuItem(
                                value: 'caption',
                                child: Text('Editar pie de foto')),
                            PopupMenuItem(
                                value: 'edit',
                                child: Text('Recorte, filtros y ajustes')),
                            PopupMenuItem(
                                value: 'replace',
                                child: Text('Reemplazar desde galería')),
                            PopupMenuItem(
                                value: 'link',
                                child: Text('Reemplazar por enlace')),
                            PopupMenuItem(
                                value: 'remove', child: Text('Quitar foto')),
                          ],
                        ),
                      ]),
                    )),
          if (_stripImages.length < PhotoStripPayload.maxPhotos) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _WarmActionTile(
                    icon: Icons.photo_library_rounded,
                    label: _pickingStripPhotos ? 'Cargando…' : 'Elegir fotos',
                    theme: theme,
                    onTap: _pickStripGallery,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WarmActionTile(
                    icon: Icons.photo_camera_rounded,
                    label: 'Cámara',
                    theme: theme,
                    onTap: () => _addPhotoToStrip(ImageSource.camera),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _mediaLinkCtrl,
                    decoration: InputDecoration(
                      hintText: 'O pega un link https://…',
                      filled: true,
                      fillColor: theme.ivorySurface,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: theme.borderTint),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: theme.borderTint),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brandAccent,
                    foregroundColor: const Color(0xFFFAF7F2),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () {
                    final url = _mediaLinkCtrl.text.trim();
                    if (url.isEmpty ||
                        _stripImages.length >= PhotoStripPayload.maxPhotos) {
                      return;
                    }
                    HapticFeedback.selectionClick();
                    setState(() {
                      _appendStripPhotos([url]);
                      _mediaLinkCtrl.clear();
                    });
                  },
                  child: const Text('Sumar'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addPhotoToThread(ImageSource source) async {
    if (_threadPhotos.length >= 6) return;
    final path = await _pickAndCropCompressedPhoto(source);
    if (path == null || !mounted) return;
    _appendThreadPhoto(path);
  }

  void _appendThreadPhoto(String sourceUrl) {
    final trimmed = sourceUrl.trim();
    if (trimmed.isEmpty || _threadPhotos.length >= 6) return;
    HapticFeedback.selectionClick();
    setState(() {
      _threadPhotos = <PolaroidThreadItem>[
        ..._threadPhotos,
        PolaroidThreadItem(imageUrl: trimmed),
      ];
      _threadCaptionCtrls.add(
        _trackedText(),
      );
    });
  }

  void _removeThreadPhoto(int index) {
    if (index < 0 || index >= _threadPhotos.length) return;
    HapticFeedback.lightImpact();
    setState(() {
      final photos = List<PolaroidThreadItem>.of(_threadPhotos)
        ..removeAt(index);
      _threadPhotos = photos;
      if (index < _threadCaptionCtrls.length) {
        final removed = _threadCaptionCtrls.removeAt(index);
        removed.dispose();
      }
    });
  }

  void _moveThreadPhoto(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _threadPhotos.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      final photos = List<PolaroidThreadItem>.of(_threadPhotos);
      final moved = photos.removeAt(index);
      photos.insert(target, moved);
      _threadPhotos = photos;

      if (index < _threadCaptionCtrls.length &&
          target < _threadCaptionCtrls.length) {
        final movedCtrl = _threadCaptionCtrls.removeAt(index);
        _threadCaptionCtrls.insert(target, movedCtrl);
      }
    });
  }

  Widget _polaroidThreadEditor(RochyThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sectionLabel('Fotos colgadas en el hilo (hasta 6)', theme),
          for (var i = 0; i < _threadPhotos.length; i++) ...<Widget>[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.ivorySurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.borderTint),
              ),
              child: Row(
                children: <Widget>[
                  Tooltip(
                    message: 'Encuadrar polaroid ${i + 1}',
                    child: InkWell(
                      onTap: () => _editThreadFrame(i),
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox.square(
                        dimension: 48,
                        child: PhotoStripTile(
                          source: _threadPhotos[i].imageUrl,
                          frame: _threadPhotos[i].frame,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    tooltip: 'Editar foto de la polaroid ${i + 1}',
                    onPressed: () async {
                      final item = _threadPhotos[i];
                      final edited = await _editPhotoSource(item.imageUrl);
                      if (mounted &&
                          edited != null &&
                          edited != item.imageUrl &&
                          i < _threadPhotos.length &&
                          identical(item, _threadPhotos[i])) {
                        setState(() =>
                            _threadPhotos[i] = item.copyWith(imageUrl: edited));
                      }
                    },
                    icon: const Icon(Icons.tune_rounded, size: 19),
                  ),
                  Expanded(
                    child: TextField(
                      controller: i < _threadCaptionCtrls.length
                          ? _threadCaptionCtrls[i]
                          : null,
                      style: RochyTypography.sansBody(
                        theme.inkPrimary,
                        fontSize: 13.5,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Nota o fecha Polaroid ${i + 1}',
                        hintStyle: RochyTypography.sansBody(
                          theme.inkSecondary.withValues(alpha: 0.65),
                          fontSize: 12.5,
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.72),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: theme.borderTint),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: theme.borderTint),
                        ),
                      ),
                    ),
                  ),
                  if (_threadPhotos.length > 1) ...<Widget>[
                    const SizedBox(width: 2),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        InkWell(
                          onTap: i > 0 ? () => _moveThreadPhoto(i, -1) : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(
                              Icons.keyboard_arrow_up_rounded,
                              size: 18,
                              color: i > 0
                                  ? theme.inkPrimary
                                  : theme.inkSecondary.withValues(alpha: 0.28),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: i < _threadPhotos.length - 1
                              ? () => _moveThreadPhoto(i, 1)
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: i < _threadPhotos.length - 1
                                  ? theme.inkPrimary
                                  : theme.inkSecondary.withValues(alpha: 0.28),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: theme.inkSecondary,
                    ),
                    onPressed: () => _removeThreadPhoto(i),
                  ),
                ],
              ),
            ),
          ],
          if (_threadPhotos.length < 6) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _WarmActionTile(
                    icon: Icons.photo_library_rounded,
                    label: 'Galería',
                    theme: theme,
                    onTap: () => _addPhotoToThread(ImageSource.gallery),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WarmActionTile(
                    icon: Icons.photo_camera_rounded,
                    label: 'Cámara',
                    theme: theme,
                    onTap: () => _addPhotoToThread(ImageSource.camera),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _mediaLinkCtrl,
                    decoration: InputDecoration(
                      hintText: 'O pega un link https://…',
                      filled: true,
                      fillColor: theme.ivorySurface,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: theme.borderTint),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: theme.borderTint),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brandAccent,
                    foregroundColor: const Color(0xFFFAF7F2),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () {
                    final url = _mediaLinkCtrl.text.trim();
                    if (url.isEmpty || _threadPhotos.length >= 6) return;
                    _appendThreadPhoto(url);
                    _mediaLinkCtrl.clear();
                  },
                  child: const Text('Colgar'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openVideoTrimmerOn(String sourceVideoPath,
      {bool replacing = false}) async {
    final trimmed = await showRochyVideoTrimSheet(
      context,
      ref,
      sourcePath: sourceVideoPath,
      theme: widget.theme,
    );
    if (trimmed == null || !mounted) return;
    final service = ref.read(mediaAndAuthServiceProvider);
    final ratio = await service.detectVideoAspectRatio(trimmed.videoPath);
    if (!mounted) return;
    setState(() {
      _videoSource = trimmed.videoPath;
      _useLinkSource = false;
      if (replacing) _rawPickedVideoPath = sourceVideoPath;
      if (replacing || _videoPosterCtrl.text.isEmpty) {
        _videoPosterCtrl.text = trimmed.thumbnailPath;
      }
      _videoDurationSeconds = trimmed.durationSeconds;
    });
    _applyAspectRatioToGrid(ratio);
  }

  Future<void> _pickVideo(ImageSource source) async {
    HapticFeedback.selectionClick();
    final service = ref.read(mediaAndAuthServiceProvider);
    final path = await service.pickAndPersistVideo(source: source);
    if (path == null || !mounted) return;
    await _openVideoTrimmerOn(path, replacing: true);
  }

  bool get _isAudioPlaylist => widget.type == BentoNodeType.audioNote;

  void _addAudio(String path,
      {required bool recorded,
      int durationSeconds = 0,
      List<double> waveformSamples = const []}) {
    if (!_isAudioPlaylist) {
      _localAudioPath = path;
      return;
    }
    final prefix = recorded ? 'Grabación' : 'Audio importado';
    var number = _audioTracks.length + 1;
    final titles = _audioTracks.map((track) => track.title).toSet();
    while (titles.contains('$prefix $number')) {
      number++;
    }
    final track = RochyAudioTrack(
      id: 'audio_${DateTime.now().microsecondsSinceEpoch}',
      title: '$prefix $number',
      source: path,
      durationSeconds: durationSeconds,
      waveformSamples: waveformSamples,
    );
    _audioTracks.add(track);
    if (recorded) _latestTakeId = track.id;
  }

  Future<void> _updateRecordingMeter(Timer timer) async {
    if (_recordingPaused || _audioBusy || !mounted) return;
    final elapsed = _recordingElapsed.elapsed;
    final last = _liveRecording.value;
    _liveRecording.value = (elapsed: elapsed, levels: last.levels);
    if (_readingRecordingLevel) return;
    _readingRecordingLevel = true;
    try {
      final level = await _audioRecordingService.readVoiceRecordingLevel();
      if (level == null ||
          !mounted ||
          !timer.isActive ||
          timer != _recordingClock ||
          _recordingPaused ||
          _audioBusy) {
        return;
      }
      var bin = elapsed.inMilliseconds ~/ _peakBinMs;
      while (bin >= 72) {
        // Merge adjacent peaks so the saved waveform covers the whole take.
        for (var i = 0; i < _recordingPeaks.length; i += 2) {
          _recordingPeaks[i ~/ 2] = i + 1 < _recordingPeaks.length
              ? math.max(_recordingPeaks[i], _recordingPeaks[i + 1])
              : _recordingPeaks[i];
        }
        _recordingPeaks.length = (_recordingPeaks.length + 1) ~/ 2;
        _peakBinMs *= 2;
        bin = elapsed.inMilliseconds ~/ _peakBinMs;
      }
      while (_recordingPeaks.length <= bin) {
        _recordingPeaks.add(0);
      }
      final peak = (level * 100).round() / 100;
      _recordingPeaks[bin] = math.max(_recordingPeaks[bin], peak);
      final levels = last.levels;
      _liveRecording.value = (
        elapsed: _recordingElapsed.elapsed,
        levels: [
          ...levels.skip(math.max(0, levels.length - _meterBars + 1)),
          peak,
        ],
      );
    } finally {
      _readingRecordingLevel = false;
    }
  }

  Future<bool> _toggleVoiceRecord() async {
    if (_audioBusy) return false;
    HapticFeedback.mediumImpact();
    setState(() => _audioBusy = true);
    try {
      if (_isRecordingAudio) {
        _recordingClock?.cancel();
        _recordingElapsed.stop();
        final elapsed = _recordingElapsed.elapsed;
        final path = await _audioRecordingService.stopVoiceRecording();
        if (!mounted) return false;
        final saved = path != null && path.isNotEmpty;
        setState(() {
          _isRecordingAudio = false;
          _recordingPaused = false;
          if (saved) {
            _addAudio(path,
                recorded: true,
                durationSeconds: (elapsed.inMilliseconds / 1000).round(),
                waveformSamples: List.unmodifiable(_recordingPeaks));
          }
        });
        if (!saved) _showAudioMessage('No se pudo guardar la grabación.');
        return saved;
      }
      ref.read(bentoCanvasProvider.notifier).pauseAudio();
      final started = await _audioRecordingService.startVoiceRecording();
      if (!mounted) {
        if (started) await _audioRecordingService.cancelVoiceRecording();
        return false;
      }
      if (!started) {
        _showAudioMessage(
            'No se pudo activar el micrófono. Revisa sus permisos.');
        return false;
      }
      _recordingElapsed
        ..reset()
        ..start();
      _recordingPeaks.clear();
      _peakBinMs = _meterInterval.inMilliseconds;
      _liveRecording.value = (elapsed: Duration.zero, levels: const []);
      _recordingClock = Timer.periodic(_meterInterval, _updateRecordingMeter);
      setState(() {
        _isRecordingAudio = true;
        _recordingPaused = false;
      });
      return true;
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  Future<void> _toggleRecordingPause() async {
    if (_audioBusy || !_isRecordingAudio) return;
    final paused = !_recordingPaused;
    setState(() => _audioBusy = true);
    try {
      final changed =
          await _audioRecordingService.setVoiceRecordingPaused(paused);
      if (!mounted) return;
      if (!changed) {
        _showAudioMessage(paused
            ? 'No se pudo pausar la grabación.'
            : 'No se pudo reanudar la grabación.');
        return;
      }
      if (paused) {
        _recordingElapsed.stop();
        _liveRecording.value = (
          elapsed: _recordingElapsed.elapsed,
          levels: _liveRecording.value.levels,
        );
      } else {
        _recordingElapsed.start();
      }
      setState(() => _recordingPaused = paused);
    } finally {
      if (mounted) {
        setState(() => _audioBusy = false);
      } else {
        await _audioRecordingService.cancelVoiceRecording();
      }
    }
  }

  void _showAudioMessage(String text) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _renameTrack(RochyAudioTrack track) async {
    var title = track.title;
    final edited = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nombre del audio'),
        content: TextFormField(
          initialValue: track.title,
          autofocus: true,
          onChanged: (value) => title = value,
          onFieldSubmitted: (value) => Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(title.trim()),
              child: const Text('Aplicar')),
        ],
      ),
    );
    if (mounted && edited != null && edited.isNotEmpty) {
      final index =
          _audioTracks.indexWhere((candidate) => candidate.id == track.id);
      if (index >= 0) {
        setState(() =>
            _audioTracks[index] = _audioTracks[index].copyWith(title: edited));
      }
    }
  }

  Future<void> _editMusicSong([RochyAudioTrack? song]) async {
    final edited = await showMusicSongEditor(
      context,
      _audioRecordingService,
      song: song,
      theme: widget.theme,
      pickCover: () => _pickAndCropCompressedPhoto(ImageSource.gallery),
    );
    if (!mounted || edited == null) return;
    setState(() {
      final index = _audioTracks.indexWhere((track) => track.id == edited.id);
      if (index >= 0) {
        _audioTracks[index] = edited;
      } else {
        _audioTracks.add(edited);
      }
    });
  }

  void _selectEditorStep(int step) {
    FocusScope.of(context).unfocus();
    if (widget.scrollController.hasClients) widget.scrollController.jumpTo(0);
    setState(() {
      if (_step == 0 && step == 1) _showPreview = true;
      _step = step;
    });
  }

  void _editStripFrame(int index) {
    setState(() {
      _selectedStripPhoto = index;
      _previewStripLayout = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final previewContext = _stripPreviewKey.currentContext;
      if (previewContext != null) {
        Scrollable.ensureVisible(previewContext,
            duration: const Duration(milliseconds: 180), alignment: .12);
      }
    });
  }

  Future<void> _editThreadFrame(int index) async {
    final item = _threadPhotos[index];
    final frame = await _editMediaFrame(
      title: 'Encuadre de polaroid ${index + 1}',
      source: item.imageUrl,
      initial: item.frame,
    );
    if (mounted &&
        frame != null &&
        index < _threadPhotos.length &&
        identical(_threadPhotos[index], item)) {
      setState(() => _threadPhotos[index] = item.copyWith(frame: frame));
    }
  }

  Future<void> _changeStripPhoto(int index, String action) async {
    if (action == 'feature') {
      setState(() {
        _moveStripPhoto(index, 0);
        _stripLayout = 'feature';
      });
      return;
    }
    final source = _stripImages[index];
    if (action == 'remove') {
      setState(() {
        _stripImages.removeAt(index);
        _stripFrames.removeAt(index);
        _stripCaptions.removeAt(index);
        _stripWidths.removeAt(index);
        if (index < _selectedStripPhoto) _selectedStripPhoto--;
        _selectedStripPhoto =
            _selectedStripPhoto.clamp(0, math.max(0, _stripImages.length - 1));
      });
      return;
    }
    String? value;
    List<double>? color;
    if (action == 'replace') {
      value = await _pickAndCropCompressedPhoto(ImageSource.gallery);
    } else if (action == 'edit') {
      value = await _editPhotoSource(source,
          onSaveColor: (matrix) => color = matrix);
      if (value == source) return;
    } else {
      final caption = action == 'caption';
      var draft = caption ? _stripCaptions[index] : '';
      value = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(caption ? 'Pie de foto' : 'Enlace de la foto'),
          content: TextFormField(
            initialValue: draft,
            autofocus: true,
            maxLines: caption ? 3 : 1,
            onChanged: (text) => draft = text,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(draft.trim()),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      );
    }
    if (!mounted ||
        value == null ||
        index >= _stripImages.length ||
        _stripImages[index] != source) {
      return;
    }
    if (action == 'link') {
      final url = Uri.tryParse(value);
      if (url == null ||
          !url.hasAuthority ||
          !(url.scheme == 'https' || url.scheme == 'http')) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Escribe un enlace válido de la foto.')));
        return;
      }
    }
    setState(() {
      if (action == 'caption') {
        _stripCaptions[index] = value!;
      } else {
        _stripImages[index] = value!;
        if (action != 'edit') _stripFrames[index] = const PhotoStripFrame();
        if (color != null) {
          _lastStripColor = color;
          _lastStripColorSource = value;
        }
      }
    });
  }

  Future<void> _applyStripColorToPhotos() async {
    final color = _lastStripColor;
    if (color == null || _applyingStripColor) return;
    final sources = List<String>.of(_stripImages);
    final selected = <int>{};
    final photos = await showDialog<Set<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Aplicar color a otras fotos'),
          scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < sources.length; i++)
              if (sources[i] != _lastStripColorSource)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Foto ${i + 1}'),
                  secondary: SizedBox.square(
                    dimension: 38,
                    child: PhotoStripTile(
                        source: sources[i], frame: _stripFrames[i]),
                  ),
                  value: selected.contains(i),
                  onChanged: (value) => update(() {
                    if (value == true) {
                      selected.add(i);
                    } else {
                      selected.remove(i);
                    }
                  }),
                ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(context, selected),
                child: const Text('Aplicar')),
          ],
        ),
      ),
    );
    if (!mounted || photos == null) return;
    final media = ref.read(mediaAndAuthServiceProvider);
    final protected = ref.read(rochyProtectedMediaProvider);
    final config = ref.read(bentoCanvasProvider).cloudConfig;
    final outputs = <int, String>{};
    setState(() => _applyingStripColor = true);
    try {
      for (final index in photos) {
        if (!mounted) return;
        try {
          final source = sources[index];
          final bytes = RochyProtectedMedia.isProtected(source)
              ? await protected.bytes(source, config)
              : await media.readPhotoBytes(source);
          final image = await decodeImageFromList(bytes);
          try {
            final result = await media.saveEditedPhoto(image,
                crop: const Rect.fromLTWH(0, 0, 1, 1), colorMatrix: color);
            if (index < _stripImages.length && _stripImages[index] == source) {
              outputs[index] = result.path;
            }
          } finally {
            image.dispose();
          }
        } catch (_) {
          // Leave unavailable photos unchanged.
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _applyingStripColor = false;
          for (final entry in outputs.entries) {
            if (entry.key < _stripImages.length &&
                _stripImages[entry.key] == sources[entry.key]) {
              _stripImages[entry.key] = entry.value;
            }
          }
        });
        if (outputs.length < photos.length) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
              content:
                  Text('Algunas fotos no estaban disponibles para editar.')));
        }
      }
    }
  }

  Future<PhotoStripFrame?> _editMediaFrame({
    required String title,
    required String source,
    required PhotoStripFrame initial,
    Widget Function(PhotoStripFrame frame)? preview,
  }) {
    var draft = initial;
    final availableWidth =
        (MediaQuery.sizeOf(context).width - 128).clamp(120.0, 320.0);
    final previewWidth = _colSpan == 2 ? availableWidth : availableWidth / 1.45;
    final column = _colSpan == 2 ? previewWidth / 2 : previewWidth;
    final previewHeight = bentoTileHeight(_buildDraftNode(), column);
    final height = math.min(previewHeight, 200.0);
    final width = previewWidth * (height / previewHeight);
    return showDialog<PhotoStripFrame>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, update) {
        return AlertDialog(
          title: Text(title),
          scrollable: true,
          content: SizedBox(
              width: 320,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: width,
                  height: height,
                  child: LayoutBuilder(builder: (context, frameBox) {
                    return GestureDetector(
                      onPanUpdate: (details) => update(() {
                        draft = draft.copyWith(
                          x: (draft.x +
                                  2 * details.delta.dx / frameBox.maxWidth)
                              .clamp(-1.0, 1.0),
                          y: (draft.y +
                                  2 * details.delta.dy / frameBox.maxHeight)
                              .clamp(-1.0, 1.0),
                        );
                      }),
                      child: IgnorePointer(
                          child: preview?.call(draft) ??
                              PhotoStripTile(source: source, frame: draft)),
                    );
                  }),
                ),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mostrar foto completa'),
                    value: draft.contain,
                    onChanged: (value) => update(() => draft = value
                        ? const PhotoStripFrame(contain: true)
                        : draft.copyWith(contain: false))),
                Text('Zoom ${(draft.zoom * 100).round()} %'),
                Slider(
                    min: .5,
                    max: 3,
                    value: draft.zoom,
                    onChanged: (value) =>
                        update(() => draft = draft.copyWith(zoom: value))),
                TextButton.icon(
                    onPressed: () =>
                        update(() => draft = const PhotoStripFrame()),
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Centrar y restablecer')),
              ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, draft),
                child: const Text('Aplicar')),
          ],
        );
      }),
    );
  }

  Widget _frameControls(RochyThemeData theme, {bool video = false}) {
    final photo = video ? _videoPosterCtrl : _mediaLinkCtrl;
    final source = photo.text.trim();
    final hasMedia = source.isNotEmpty ||
        (video &&
            (_useLinkSource ? _mediaLinkCtrl.text.trim() : _videoSource)
                .isNotEmpty);
    return Wrap(spacing: 8, children: [
      if (source.isNotEmpty)
        OutlinedButton.icon(
          onPressed: () => _editCurrentPhoto(photo),
          icon: const Icon(Icons.tune_rounded),
          label: Text(video ? 'Editar foto de portada' : 'Editar foto'),
        ),
      OutlinedButton.icon(
        onPressed: !hasMedia
            ? null
            : () async {
                final draft = _buildDraftNode();
                final selected = await _editMediaFrame(
                  title: video ? 'Encuadre del video' : 'Encuadre de la imagen',
                  source: source,
                  initial: _mediaFrame,
                  preview: video && source.isEmpty
                      ? (frame) => buildPolymorphicBentoCard(
                            node: draft.copyWith(
                                mediaFrame: frame, showMediaLabels: false),
                            theme: theme,
                            showPaperGrain: false,
                          )
                      : null,
                );
                if (mounted && selected != null) {
                  setState(() => _mediaFrame = selected);
                }
              },
        icon: const Icon(Icons.center_focus_strong_outlined),
        label: Text(video ? 'Encuadrar video' : 'Encuadrar imagen'),
      ),
      if (!video && source.isNotEmpty)
        TextButton.icon(
          onPressed: () => _mediaLinkCtrl.clear(),
          icon: const Icon(Icons.hide_image_outlined),
          label: const Text('Quitar imagen'),
        ),
    ]);
  }

  Widget _mediaLabelsToggle(RochyThemeData theme) => _editorialSwitchTile(
        title: 'Mostrar título, fecha y lugar sobre la tarjeta',
        value: _showMediaLabels,
        theme: theme,
        onChanged: (value) => setState(() => _showMediaLabels = value),
      );

  Widget _checkItemsEditor(RochyThemeData theme,
      {required String label, required String addLabel}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < _checkItems.length; index++)
          _checkItemRow(theme, index, label),
        OutlinedButton.icon(
          onPressed: () => setState(() {
            _checkItems.add(CheckListItem(
              id: 'item_${DateTime.now().microsecondsSinceEpoch}_${_checkItems.length}',
              text: '',
            ));
          }),
          icon: const Icon(Icons.add_rounded),
          label: Text(addLabel),
        ),
      ],
    );
  }

  Widget _checkItemRow(RochyThemeData theme, int index, String label) {
    final item = _checkItems[index];
    final wish = widget.type == BentoNodeType.giftWish;
    void move(int offset) => setState(() {
          _checkItems.insert(index + offset, _checkItems.removeAt(index));
        });
    return Container(
      key: ValueKey('list_item_${item.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      decoration: BoxDecoration(
        color: theme.ivorySurface,
        border: Border.all(color: theme.borderTint),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: wish
                    ? (item.isHighlighted
                        ? 'Marcar pendiente'
                        : 'Marcar conseguido')
                    : (item.isHighlighted
                        ? 'Quitar destacado'
                        : 'Destacar elemento'),
                onPressed: () => setState(() => _checkItems[index] =
                    item.copyWith(isHighlighted: !item.isHighlighted)),
                icon: Icon(wish
                    ? (item.isHighlighted
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked)
                    : (item.isHighlighted
                        ? Icons.star_rounded
                        : Icons.star_border_rounded)),
                color: theme.brandAccent,
              ),
              Expanded(
                child: TextFormField(
                  initialValue: item.text,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: '$label ${index + 1}'),
                  onChanged: (text) => setState(() => _checkItems[index] =
                      _checkItems[index].copyWith(text: text)),
                ),
              ),
              if (wish && item.imageUrl.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: EditorialImage(
                        imageUrl: item.imageUrl,
                        fallbackScene: EditorialFallbackScene.handsSunday,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (wish)
                TextButton.icon(
                  onPressed: () =>
                      _pickGiftItemPhoto(index, ImageSource.gallery),
                  icon: const Icon(Icons.photo_outlined, size: 18),
                  label: Text(item.imageUrl.isEmpty ? 'Foto' : 'Cambiar foto'),
                ),
              if (wish)
                IconButton(
                  tooltip: 'Tomar foto',
                  onPressed: () =>
                      _pickGiftItemPhoto(index, ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                ),
              if (wish && item.imageUrl.isNotEmpty)
                IconButton(
                  tooltip: 'Quitar foto',
                  onPressed: () => setState(
                      () => _checkItems[index] = item.copyWith(imageUrl: '')),
                  icon: const Icon(Icons.hide_image_outlined),
                ),
              IconButton(
                tooltip: 'Subir elemento',
                onPressed: index == 0 ? null : () => move(-1),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
              IconButton(
                tooltip: 'Bajar elemento',
                onPressed:
                    index == _checkItems.length - 1 ? null : () => move(1),
                icon: const Icon(Icons.arrow_downward_rounded),
              ),
              IconButton(
                tooltip: 'Quitar elemento',
                onPressed: () => setState(() => _checkItems.removeAt(index)),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final aboutHim = ref.watch(
      bentoCanvasProvider.select((s) => s.isTalkingAboutHim),
    );
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final previewNode = _buildDraftNode();
    final showPaperGrain =
        ref.watch(bentoCanvasProvider.select((s) => s.showPaperGrain));

    return Material(
      color: theme.canvasBackground,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        side: BorderSide(color: theme.borderTint),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: theme.inkSecondary.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
          ),

          // Cabecera editorial limpia
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 14, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.existingNode == null
                            ? 'NUEVO MÓDULO'
                            : 'EDITAR MÓDULO',
                        style: RochyTypography.metadata(
                          theme.inkSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ).copyWith(letterSpacing: 0.9),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        widget.type.displayNameFor(aboutHim: aboutHim),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RochyTypography.brandTitle(theme.brandAccent)
                            .copyWith(fontSize: 22),
                      ),
                    ],
                  ),
                ),
                if (widget.onDelete != null) ...<Widget>[
                  _EditorCircleAction(
                    tooltip: 'Eliminar módulo',
                    icon: Icons.delete_outline_rounded,
                    color: theme.terracotta,
                    background: theme.terracotta.withValues(alpha: 0.10),
                    borderColor: theme.terracotta.withValues(alpha: 0.25),
                    onTap: widget.onDelete!,
                  ),
                  const SizedBox(width: 8),
                ],
                _EditorCircleAction(
                  tooltip: 'Cerrar',
                  icon: Icons.close_rounded,
                  color: theme.inkSecondary,
                  background: theme.ivorySurface,
                  borderColor: theme.borderTint,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Barra unificada de Vista previa + Cápsula de corrección (Deshacer / Rehacer / Historial)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
            child: Row(
              children: <Widget>[
                if (bottomInset == 0)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showPreview = !_showPreview);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _showPreview
                            ? theme.brandAccent.withValues(alpha: 0.13)
                            : theme.ivorySurface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _showPreview
                              ? theme.brandAccent.withValues(alpha: 0.45)
                              : theme.borderTint,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            _showPreview
                                ? Icons.visibility_rounded
                                : Icons.visibility_outlined,
                            size: 15,
                            color: _showPreview
                                ? theme.brandAccent
                                : theme.inkSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _showPreview ? 'Vista previa' : 'Ver tarjeta',
                            style: RochyTypography.metadata(
                              _showPreview
                                  ? theme.brandAccent
                                  : theme.inkPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: (_showPreview
                                      ? theme.brandAccent
                                      : theme.inkSecondary)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${previewNode.colSpan}×${previewNode.rowSpan}',
                              style: RochyTypography.metadata(
                                _showPreview
                                    ? theme.brandAccent
                                    : theme.inkSecondary,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: theme.borderTint),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 32,
                        ),
                        tooltip: 'Deshacer cambio',
                        onPressed: _draftHistory?.canUndo == true
                            ? () {
                                HapticFeedback.selectionClick();
                                _restoreDraftHistory(redo: false);
                              }
                            : null,
                        icon: Icon(
                          Icons.undo_rounded,
                          size: 18,
                          color: _draftHistory?.canUndo == true
                              ? theme.inkPrimary
                              : theme.inkSecondary.withValues(alpha: 0.35),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 16,
                        color: theme.borderTint,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 32,
                        ),
                        tooltip: 'Rehacer cambio',
                        onPressed: _draftHistory?.canRedo == true
                            ? () {
                                HapticFeedback.selectionClick();
                                _restoreDraftHistory(redo: true);
                              }
                            : null,
                        icon: Icon(
                          Icons.redo_rounded,
                          size: 18,
                          color: _draftHistory?.canRedo == true
                              ? theme.inkPrimary
                              : theme.inkSecondary.withValues(alpha: 0.35),
                        ),
                      ),
                      if (widget.onHistory != null) ...<Widget>[
                        Container(
                          width: 1,
                          height: 16,
                          color: theme.borderTint,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 32,
                          ),
                          tooltip: 'Historial de versiones',
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            widget.onHistory!();
                          },
                          icon: Icon(
                            Icons.history_rounded,
                            size: 18,
                            color: theme.brandAccent,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Escenario animado de vista previa
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: (_showPreview && bottomInset == 0)
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Container(
                      height: 152,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.canvasSecondary,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: theme.borderTint),
                      ),
                      child: Stack(
                        children: <Widget>[
                          LayoutBuilder(builder: (context, bounds) {
                            final column =
                                ((bounds.maxWidth.clamp(220.0, 540.0) - 10) /
                                    2);
                            final width = previewNode.colSpan == 2
                                ? column * 2 + 10
                                : column;
                            final height = bentoTileHeight(previewNode, column);
                            final referenceHeight = bentoTileHeight(
                                previewNode.copyWith(colSpan: 2, rowSpan: 4),
                                column);
                            final scale = math.min(
                                bounds.maxWidth / (column * 2 + 10),
                                bounds.maxHeight /
                                    math.max(height, referenceHeight));
                            return Center(
                              child: SizedBox(
                                width: width * scale,
                                height: height * scale,
                                child: FittedBox(
                                  child: SizedBox(
                                    width: width,
                                    height: height,
                                    child: IgnorePointer(
                                      child: buildPolymorphicBentoCard(
                                        node: previewNode,
                                        theme: theme,
                                        showPaperGrain: showPaperGrain,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    theme.ivorySurface.withValues(alpha: 0.90),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: theme.borderTint),
                              ),
                              child: Text(
                                '${previewNode.colSpan == 1 ? 'Medio' : 'Completo'} · Alto ${previewNode.rowSpan}',
                                style: RochyTypography.metadata(
                                  theme.inkSecondary,
                                  fontSize: 9.8,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.sandSurface,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: <Widget>[
                  _StepTabPill(
                    label: 'Contenido',
                    selected: _step == 0,
                    theme: theme,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _selectEditorStep(0);
                    },
                  ),
                  _StepTabPill(
                    label: 'Diseño y tamaño',
                    selected: _step == 1,
                    theme: theme,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _selectEditorStep(1);
                    },
                  ),
                ],
              ),
            ),
          ),

          if (_step == 1)
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: _designTabs(theme)),

          // Contenido por partes con transición animada
          Expanded(
            child: ListView(
              controller: widget.scrollController,
              padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottomInset),
              children: <Widget>[
                AnimatedSwitcher(
                  key: ValueKey(_draftRestoreGeneration),
                  duration: const Duration(milliseconds: 220),
                  child: _step == 0
                      ? Column(
                          key: const ValueKey<int>(0),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            ..._buildStep1ContentFields(theme),
                            _buildCoupleMetaControls(theme),
                            _field(
                                'Etiquetas para Momentos (separadas por coma)',
                                _tagsCtrl,
                                'Ej. viajes, favoritos',
                                theme),
                          ],
                        )
                      : Column(
                          key: const ValueKey<int>(1),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: _buildStep2DesignControls(theme),
                        ),
                ),
              ],
            ),
          ),

          // Pie con navegación rápida entre pasos y Guardar
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.canvasBackground,
              border: Border(
                top: BorderSide(color: theme.borderTint, width: 0.8),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _step == 0
                              ? theme.brandAccent
                              : theme.inkPrimary,
                          backgroundColor: theme.ivorySurface,
                          side: BorderSide(
                            color: _step == 0
                                ? theme.brandAccent.withValues(alpha: 0.35)
                                : theme.borderTint,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          _selectEditorStep(_step == 0 ? 1 : 0);
                        },
                        icon: Icon(
                          _step == 0
                              ? Icons.palette_outlined
                              : Icons.arrow_back_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _step == 0 ? 'Estilo' : 'Contenido',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.brandAccent,
                          foregroundColor: const Color(0xFFFAF7F2),
                          padding: const EdgeInsets.symmetric(vertical: 13.5),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: _audioBusy || _applyingStripColor
                            ? null
                            : () async {
                                HapticFeedback.lightImpact();
                                if (!_validateKeepsake()) return;
                                if (_isRecordingAudio &&
                                    !await _toggleVoiceRecord()) {
                                  return;
                                }
                                if (!mounted) return;
                                widget.onSave(_buildDraftNode());
                              },
                        icon: Icon(
                          widget.existingNode == null
                              ? Icons.add_rounded
                              : Icons.check_rounded,
                          size: 18,
                        ),
                        label: Text(
                          widget.existingNode == null
                              ? 'Agregar módulo'
                              : 'Guardar cambios',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoupleMetaControls(RochyThemeData theme) {
    final canvas = ref.watch(bentoCanvasProvider);
    final partnerA = canvas.partnerAName;
    final partnerB = canvas.partnerBName;
    final authorLabel = _authorId == 'rochy' ? partnerB : partnerA;
    final otherName = _authorId == 'rochy' ? partnerA : partnerB;

    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.ivorySurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.borderTint),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.favorite_rounded,
                size: 14,
                color: theme.brandAccent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'SORPRESA · ${authorLabel.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.metadata(
                    theme.brandAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ).copyWith(letterSpacing: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: _isSurprise
                  ? theme.terracotta.withValues(alpha: 0.10)
                  : theme.canvasBackground.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _isSurprise
                    ? theme.terracotta.withValues(alpha: 0.35)
                    : theme.borderTint,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: theme.terracotta,
                    title: Text(
                      '🎁 Es una sorpresa',
                      style: RochyTypography.sansTitle(
                        theme.inkPrimary,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      _isSurprise && _surpriseUnlockAt != null
                          ? 'Cápsula del tiempo: se abrirá sola el ${_surpriseUnlockAt!.day.toString().padLeft(2, '0')}/${_surpriseUnlockAt!.month.toString().padLeft(2, '0')}/${_surpriseUnlockAt!.year}.'
                          : 'Se mantiene sellada cuando $otherName mire este tablero hasta que la reveles.',
                      style: RochyTypography.metadata(
                        theme.inkSecondary,
                        fontSize: 11,
                      ),
                    ),
                    value: _isSurprise,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _isSurprise = v;
                        if (!v) _surpriseUnlockAt = null;
                      });
                    },
                  ),
                ),
                if (_isSurprise) ...<Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.terracotta,
                            side: BorderSide(
                              color: theme.terracotta.withValues(alpha: 0.45),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          onPressed: () async {
                            HapticFeedback.selectionClick();
                            final now = DateTime.now();
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _surpriseUnlockAt ??
                                  now.add(const Duration(days: 7)),
                              firstDate: DateTime(now.year - 1),
                              lastDate: DateTime(now.year + 10),
                              helpText: 'Fecha para abrir la cápsula',
                            );
                            if (picked != null && mounted) {
                              setState(() {
                                _surpriseUnlockAt = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.lock_clock_rounded, size: 16),
                          label: Text(
                            _surpriseUnlockAt == null
                                ? 'Programar fecha automática (opcional)'
                                : 'Abrir el ${_surpriseUnlockAt!.day.toString().padLeft(2, '0')}/${_surpriseUnlockAt!.month.toString().padLeft(2, '0')}/${_surpriseUnlockAt!.year}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: RochyTypography.metadata(
                              theme.terracotta,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (_surpriseUnlockAt != null) ...<Widget>[
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Quitar fecha',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              setState(() => _surpriseUnlockAt = null),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: theme.inkSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStep1ContentFields(RochyThemeData theme) {
    switch (widget.type) {
      case BentoNodeType.travelPassport:
        return [
          _field('Título del pasaporte', _titleCtrl, 'Ej. Nuestro pasaporte',
              theme),
          _sectionLabel('Lugares que visitamos juntos', theme),
          PassportEntriesEditor(
              initial: _passportStamps,
              onChanged: (stamps) {
                setState(() => _passportStamps = stamps);
              }),
        ];
      case BentoNodeType.savedChat:
        return [
          _field('Título de la conversación', _titleCtrl,
              'Ej. Ese día nos reímos mucho', theme),
          ChatMessagesEditor(
              initial: _chatMessages,
              onChanged: (messages) {
                setState(() => _chatMessages = messages);
              }),
        ];
      case BentoNodeType.vintageTicket:
        return [
          _field('Título del ticket', _titleCtrl,
              'Ej. Nuestra primera película', theme),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final entry in const {
              'cinema': 'Cine',
              'concert': 'Concierto',
              'receipt': 'Recibo'
            }.entries)
              ChoiceChip(
                  label: Text(entry.value),
                  selected: _vintageTicketKind == entry.key,
                  onSelected: (_) =>
                      setState(() => _vintageTicketKind = entry.key)),
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final chosen = await showDatePicker(
                  context: context,
                  initialDate: _targetDate,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2200, 12, 31));
              if (chosen != null && mounted) {
                setState(() => _targetDate = chosen);
              }
            },
            icon: const Icon(Icons.calendar_month_rounded),
            label: Text('Fecha del ticket: ${keepsakeDateLabel(_targetDate)}'),
          ),
          _field('Código simbólico', _tertiaryCtrl, 'Ej. AMOR-001', theme),
          _starRatingField(
              label: 'Calificación',
              value: _rating,
              theme: theme,
              onChanged: (value) => setState(() => _rating = value)),
          _field(
              'Nota al pie', _bodyCtrl, 'Qué hizo especial ese momento…', theme,
              maxLines: 3),
        ];

      case BentoNodeType.videoMemory:
        return <Widget>[
          _sourceToggle(theme,
              phoneLabel: 'Del teléfono', linkLabel: 'Por link'),
          const SizedBox(height: 12),
          if (!_useLinkSource) ...<Widget>[
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir video',
              cameraTitle: 'Grabar video',
              hasPicked:
                  _videoSource.isNotEmpty && !_videoSource.startsWith('http'),
              onGallery: () => _pickVideo(ImageSource.gallery),
              onCamera: () => _pickVideo(ImageSource.camera),
              onCropExisting:
                  (_videoSource.isNotEmpty && !_videoSource.startsWith('http'))
                      ? () => _openVideoTrimmerOn(
                            _rawPickedVideoPath.isNotEmpty
                                ? _rawPickedVideoPath
                                : _videoSource,
                          )
                      : null,
              cropLabel: 'Editar video',
            ),
          ] else
            _field(
              'Link del video (.mp4)',
              _mediaLinkCtrl,
              'https://.../video.mp4',
              theme,
            ),
          const SizedBox(height: 12),
          _field('Título', _titleCtrl, 'Ej. Bailando bajo la lluvia', theme),
          _field('Fecha (opcional)', _secondaryCtrl, 'Ej. Domingo por la tarde',
              theme),
          _field('Lugar (opcional)', _tertiaryCtrl, 'Ej. Balcón de la casa',
              theme),
          _realLocationPickerTile(theme, isLocationPin: false),
          _field('Nota breve (opcional)', _bodyCtrl, 'Qué pasó en ese clip…',
              theme,
              maxLines: 2),
          _editorialSwitchTile(
            title: 'Reproducir automáticamente y en silencio',
            value: _autoPlayMuted,
            theme: theme,
            onChanged: (v) => setState(() => _autoPlayMuted = v),
          ),
          _sectionLabel('Portada y encuadre', theme),
          _field('Imagen de portada por enlace', _videoPosterCtrl,
              'https://...', theme),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () async {
                final path =
                    await _pickAndCropCompressedPhoto(ImageSource.gallery);
                if (mounted && path != null) _videoPosterCtrl.text = path;
              },
              icon: const Icon(Icons.image_outlined),
              label: const Text('Elegir imagen de portada'),
            ),
            if (_videoPosterCtrl.text.isNotEmpty)
              TextButton.icon(
                onPressed: _videoPosterCtrl.clear,
                icon: const Icon(Icons.hide_image_outlined),
                label: const Text('Quitar portada'),
              ),
          ]),
          _frameControls(theme, video: true),
          _mediaLabelsToggle(theme),
        ];

      case BentoNodeType.photoHero:
        return <Widget>[
          _sourceToggle(theme,
              phoneLabel: 'Del teléfono', linkLabel: 'Por link'),
          const SizedBox(height: 12),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir foto',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field(
              'Link de la foto',
              _mediaLinkCtrl,
              'https://...',
              theme,
            ),
          _frameControls(theme),
          _mediaLabelsToggle(theme),
          const SizedBox(height: 12),
          _field('Título del momento', _titleCtrl, 'Ej. Mañanas de sol y café',
              theme),
          _field(
              'Fecha (opcional)', _secondaryCtrl, 'Ej. 14 de octubre', theme),
          _field('Lugar (opcional)', _tertiaryCtrl, 'Ej. Calle Baloco', theme),
          _realLocationPickerTile(theme, isLocationPin: false),
          _field('Historia corta', _bodyCtrl, 'Cuenta el recuerdo…', theme,
              maxLines: 3),
          _field('Crédito o nota de la foto', _photographerNoteCtrl,
              'Ej. Foto tomada por Rochy', theme,
              maxLines: 2),
          _sectionLabel('Nota de voz sobre la foto (opcional)', theme),
          _voiceRecorderTile(theme),
        ];

      case BentoNodeType.flipDetail:
        return <Widget>[
          _field('Título frontal', _titleCtrl, 'Ej. Su café favorito', theme),
          _field('Detalle breve', _secondaryCtrl,
              'Ej. Caramel Macchiato, extra caliente', theme),
          _sectionLabel('Imagen frontal (opcional)', theme),
          if (_flipImageCtrl.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: EditorialImage(
                    imageUrl: _flipImageCtrl.text.trim(),
                    fit: BoxFit.cover,
                    fallbackScene: EditorialFallbackScene.cafeSunlit,
                  ),
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: () => _pickFlipImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Elegir foto'),
              ),
              OutlinedButton.icon(
                onPressed: () => _pickFlipImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Tomar foto'),
              ),
              if (_flipImageCtrl.text.trim().isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _flipImageCtrl.clear()),
                  icon: const Icon(Icons.hide_image_outlined),
                  label: const Text('Quitar'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _sectionLabel('Ícono', theme),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const <({String key, String label, IconData icon})>[
              (key: 'coffee', label: 'Café', icon: Icons.coffee_rounded),
              (key: 'flower', label: 'Flor', icon: Icons.local_florist_rounded),
              (key: 'sun', label: 'Sol', icon: Icons.wb_sunny_rounded),
              (key: 'music', label: 'Música', icon: Icons.music_note_rounded),
              (key: 'book', label: 'Libro', icon: Icons.menu_book_rounded),
              (key: 'cake', label: 'Pastel', icon: Icons.cake_rounded),
              (
                key: 'camera',
                label: 'Cámara',
                icon: Icons.photo_camera_rounded
              ),
              (key: 'heart', label: 'Corazón', icon: Icons.favorite_rounded),
            ].map((item) {
              return _WarmChoicePill(
                label: item.label,
                icon: item.icon,
                selected: _iconKey == item.key,
                theme: theme,
                onTap: () => setState(() => _iconKey = item.key),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _field('Frase atrás (Cara B)', _bodyCtrl, 'Ej. “Con doble espuma”',
              theme),
          _field('Etiqueta o fecha de voz (opcional)', _tertiaryCtrl,
              'Ej. 12 oct · 0:18', theme),
          _field('Nombre de la nota de voz', _mediaLinkCtrl,
              'Ej. Su risa en el viaje', theme),
          _voiceRecorderTile(theme),
        ];

      case BentoNodeType.quote:
        return <Widget>[
          _sectionLabel('Estilo del texto', theme),
          Row(
            children: <Widget>[
              Expanded(
                child: _WarmChoicePill(
                  label: 'Cita con comillas',
                  selected: !_quotePlainText,
                  theme: theme,
                  onTap: () => setState(() => _quotePlainText = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WarmChoicePill(
                  label: 'Texto libre / Nota',
                  selected: _quotePlainText,
                  theme: theme,
                  onTap: () => setState(() => _quotePlainText = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _field(
            _quotePlainText
                ? 'Texto completo sobre ${ref.read(bentoCanvasProvider).isTalkingAboutHim ? 'él' : 'ella'}'
                : 'Frase que dijo',
            _titleCtrl,
            _quotePlainText
                ? 'Escribe libremente todo lo que quieras contar sobre ${ref.read(bentoCanvasProvider).isTalkingAboutHim ? 'él' : 'ella'}…'
                : 'Ej. En tu paz, encontré mi hogar.',
            theme,
            maxLines: _quotePlainText ? 10 : 4,
          ),
          _field(
            'Título o contexto (opcional)',
            _secondaryCtrl,
            'Ej. Lo que más admiro de ti',
            theme,
          ),
        ];

      case BentoNodeType.audioNote:
        return <Widget>[
          _field(
            'Título',
            _titleCtrl,
            'Ej. Canción que me recuerda a ${ref.read(bentoCanvasProvider).isTalkingAboutHim ? 'él' : 'ella'}',
            theme,
          ),
          _field('Artista o dedicatoria', _secondaryCtrl, 'Ej. La Vie En Rose',
              theme),
          _field('Fecha o contexto del audio', _tertiaryCtrl,
              'Ej. Nuestra primera llamada', theme),
          _voiceRecorderTile(theme),
          _sourceToggle(theme,
              phoneLabel: 'Portada del teléfono',
              linkLabel: 'Portada por link'),
          const SizedBox(height: 10),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir carátula',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field('Link de carátula', _mediaLinkCtrl, 'https://...', theme),
          _frameControls(theme),
        ];

      case BentoNodeType.musicPlaylist:
        return [
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.ivorySurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.borderTint),
            ),
            child: Row(children: [
              PlaylistRecord(
                size: 76,
                accent: theme.brandAccent,
                coverImageUrl: _mediaLinkCtrl.text.trim(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Portada de la playlist',
                        style: RochyTypography.sansTitle(theme.inkPrimary)),
                    TextButton(
                      onPressed: () async {
                        final path = await _pickAndCropCompressedPhoto(
                            ImageSource.gallery);
                        if (mounted && path != null) _mediaLinkCtrl.text = path;
                      },
                      child: Text(_mediaLinkCtrl.text.isEmpty
                          ? 'Elegir imagen'
                          : 'Cambiar imagen'),
                    ),
                  ],
                ),
              ),
              if (_mediaLinkCtrl.text.isNotEmpty)
                IconButton(
                  tooltip: 'Quitar portada',
                  onPressed: _mediaLinkCtrl.clear,
                  icon: const Icon(Icons.hide_image_outlined),
                ),
            ]),
          ),
          _field('Nombre de la playlist', _titleCtrl, 'Ej. Música que le gusta',
              theme),
          _field('Sobre esta lista (opcional)', _secondaryCtrl,
              'Ej. Canciones que siempre pone en el carro', theme,
              maxLines: 2),
          _sectionLabel('Canciones', theme),
          AudioPlaylistPlayer(
            tracks: List.of(_audioTracks),
            theme: theme,
            songList: true,
            onRename: _editMusicSong,
            onMove: (from, to) => setState(
                () => _audioTracks.insert(to, _audioTracks.removeAt(from))),
            onRemove: (index) => setState(() => _audioTracks.removeAt(index)),
          ),
          FilledButton.tonalIcon(
            onPressed: _editMusicSong,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Añadir canción'),
          ),
          if (_audioTracks.where((track) => track.source.isNotEmpty).length > 1)
            _editorialSwitchTile(
              title: 'Reproducir la siguiente canción automáticamente',
              value: _autoAdvanceAudio,
              theme: theme,
              onChanged: (value) => setState(() => _autoAdvanceAudio = value),
            ),
        ];

      case BentoNodeType.checkList:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Detalles que amo', theme),
          _checkItemsEditor(theme,
              label: 'Detalle', addLabel: 'Añadir detalle'),
          _field('Nota al pie (opcional)', _secondaryCtrl,
              'Ej. Toca un detalle para destacarlo', theme),
        ];

      case BentoNodeType.locationPin:
        return <Widget>[
          _sectionLabel('Formato', theme),
          Row(
            children: <Widget>[
              Expanded(
                child: _WarmChoicePill(
                  label: 'Polaroid',
                  selected: _pinStyle == LocationPinStyle.polaroid,
                  theme: theme,
                  onTap: () =>
                      setState(() => _pinStyle = LocationPinStyle.polaroid),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WarmChoicePill(
                  label: '5 Estrellas',
                  selected: _pinStyle == LocationPinStyle.constellationPill,
                  theme: theme,
                  onTap: () => setState(
                    () => _pinStyle = LocationPinStyle.constellationPill,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _field('Nombre del lugar', _titleCtrl, 'Ej. Café en la Calle Baloco',
              theme),
          _realLocationPickerTile(theme, isLocationPin: true),
          if (_pinStyle == LocationPinStyle.polaroid) ...<Widget>[
            _sourceToggle(theme,
                phoneLabel: 'Foto del teléfono', linkLabel: 'Foto por link'),
            const SizedBox(height: 10),
            if (!_useLinkSource)
              _phonePickerCards(
                theme: theme,
                galleryTitle: 'Elegir foto',
                cameraTitle: 'Tomar foto',
                hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                    !_mediaLinkCtrl.text.startsWith('http'),
                onGallery: () => _pickPhoto(ImageSource.gallery),
                onCamera: () => _pickPhoto(ImageSource.camera),
              )
            else
              _field('Link de foto', _mediaLinkCtrl, 'https://...', theme),
            _frameControls(theme),
            const SizedBox(height: 10),
            _field('Pie manuscrito', _secondaryCtrl, 'Ej. Caminatas de domingo',
                theme),
          ] else
            _starRatingField(
              label: 'Estrellas',
              value: _starCount,
              theme: theme,
              onChanged: (v) => setState(() => _starCount = v),
            ),
          _field('Nota del recuerdo (opcional)', _bodyCtrl,
              'Qué lo hace especial…', theme,
              maxLines: 2),
        ];

      case BentoNodeType.countdown:
        return <Widget>[
          _field('Título de la fecha', _titleCtrl, 'Ej. Nuestro primer café',
              theme),
          _field('Subtítulo', _secondaryCtrl, 'Ej. Cada día suma', theme),
          Row(
            children: <Widget>[
              Expanded(
                child: _WarmChoicePill(
                  label: 'Días desde',
                  selected: _countMode == 'since',
                  theme: theme,
                  onTap: () => setState(() => _countMode = 'since'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WarmChoicePill(
                  label: 'Días hasta',
                  selected: _countMode == 'until',
                  theme: theme,
                  onTap: () => setState(() => _countMode = 'until'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _targetDate,
                firstDate: DateTime(1960),
                lastDate: DateTime(2040),
              );
              if (picked != null) setState(() => _targetDate = picked);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: theme.ivorySurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.borderTint),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.calendar_today_rounded,
                      size: 17, color: theme.brandAccent),
                  const SizedBox(width: 10),
                  Text(
                    'Fecha: ${_targetDate.day}/${_targetDate.month}/${_targetDate.year}',
                    style: RochyTypography.sansTitle(theme.inkPrimary,
                        fontSize: 13.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _editorialSwitchTile(
            title: 'Repetir cada año',
            value: _repeatDateYearly,
            theme: theme,
            onChanged: (value) => setState(() => _repeatDateYearly = value),
          ),
          _sectionLabel('Recordatorio', theme),
          Wrap(spacing: 8, children: [
            for (final (days, label) in const [
              (null, 'Sin aviso'),
              (0, 'Ese día'),
              (1, 'Un día antes'),
              (7, 'Una semana antes'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _reminderDaysBefore == days,
                onSelected: (_) => setState(() => _reminderDaysBefore = days),
              ),
          ]),
          if (_reminderDaysBefore != null) ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule_rounded),
              label: Text(TimeOfDay(
                hour: _reminderMinuteOfDay ~/ 60,
                minute: _reminderMinuteOfDay % 60,
              ).format(context)),
              onPressed: () async {
                final time = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(
                    hour: _reminderMinuteOfDay ~/ 60,
                    minute: _reminderMinuteOfDay % 60,
                  ),
                );
                if (mounted && time != null) {
                  setState(() =>
                      _reminderMinuteOfDay = time.hour * 60 + time.minute);
                }
              },
            ),
            if (!RochyNotificationService.supportsDateReminders)
              const Text('Los avisos se reciben en la app de Android o iOS.'),
          ],
        ];

      case BentoNodeType.paletteMood:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Su esencia & colores', theme),
          _paletteSwatchEditor(theme),
          _field(
              'Aroma favorito', _secondaryCtrl, 'Ej. Vainilla y lluvia', theme),
          _field('Palabras de su vibra (por coma)', _itemsCtrl,
              'Serena, luminosa, dulce', theme),
        ];

      case BentoNodeType.bookMovie:
        return <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _WarmChoicePill(
                  label: 'Libro',
                  selected: _bookOrMovie == 'book',
                  theme: theme,
                  onTap: () => setState(() => _bookOrMovie = 'book'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WarmChoicePill(
                  label: 'Película',
                  selected: _bookOrMovie == 'movie',
                  theme: theme,
                  onTap: () => setState(() => _bookOrMovie = 'movie'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WarmChoicePill(
                  label: 'Serie',
                  selected: _bookOrMovie == 'series',
                  theme: theme,
                  onTap: () => setState(() => _bookOrMovie = 'series'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _field('Título', _titleCtrl, 'Ej. El Principito', theme),
          _field(
              'Autor o director', _secondaryCtrl, 'Ej. Saint-Exupéry', theme),
          _starRatingField(
            label: 'Calificación',
            value: _rating,
            theme: theme,
            onChanged: (v) => setState(() => _rating = v),
          ),
          _field('Por qué le gusta', _bodyCtrl, 'Su nota personal…', theme,
              maxLines: 2),
          _sourceToggle(
            theme,
            phoneLabel: 'Portada / póster del teléfono',
            linkLabel: 'Link de portada',
          ),
          const SizedBox(height: 10),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir portada',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field(
              'Link de portada o póster (opcional)',
              _mediaLinkCtrl,
              'https://...',
              theme,
            ),
          _frameControls(theme),
        ];

      case BentoNodeType.giftWish:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Flores & Deseos', theme),
          _checkItemsEditor(theme, label: 'Idea', addLabel: 'Añadir idea'),
        ];

      case BentoNodeType.loveLetter:
        return <Widget>[
          _field('Título del sobre', _titleCtrl, 'Ej. Para un día gris', theme),
          _field('Vista previa en el sobre (opcional)', _secondaryCtrl,
              'Ej. Una nota breve guardada aquí…', theme),
          _field('Carta completa', _bodyCtrl, 'Escribe lo que quieras decirle…',
              theme,
              maxLines: 5),
          _field('Firma', _tertiaryCtrl, 'Ej. Con cariño', theme),
        ];

      case BentoNodeType.habitChips:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Sus pequeñas manías', theme),
          _field('Hábitos (uno por línea)', _itemsCtrl,
              'Canta bajito\nOrdena libros por color', theme,
              maxLines: 5),
          _field('Nota al pie (opcional)', _secondaryCtrl,
              'Ej. Sus pequeños rituales', theme),
        ];

      case BentoNodeType.photoStrip:
        return <Widget>[
          _sectionLabel('Distribución de las fotos', theme),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final entry in const {
              'collage': 'Collage',
              'feature': 'Foto destacada',
              'rows': 'Filas',
              'columns': 'Columnas',
              'carousel': 'Carrusel',
            }.entries)
              ChoiceChip(
                  label: Text(entry.value),
                  selected: _stripLayout == entry.key,
                  onSelected: (_) => setState(() {
                        _stripLayout = entry.key;
                      })),
          ]),
          if (_stripLayout == 'collage') ...[
            _sectionLabel('Fotos por fila', theme),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final columns in [0, 2, 3, 4])
                ChoiceChip(
                  label:
                      Text(columns == 0 ? 'Automático' : '$columns por fila'),
                  selected: _stripColumns == columns && _stripRows.isEmpty,
                  onSelected: (_) => setState(() {
                    _stripColumns = columns;
                    _stripRows = [];
                  }),
                ),
            ]),
            if (_stripImages.isNotEmpty) _customStripRows(),
          ],
          if (_stripImages.isNotEmpty) ...[
            TextButton.icon(
              onPressed: () => setState(() {
                _previewStripLayout = !_previewStripLayout;
              }),
              icon: Icon(_previewStripLayout
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined),
              label: Text(_previewStripLayout
                  ? 'Ocultar distribución'
                  : 'Ver distribución'),
            ),
            if (_previewStripLayout) _photoStripPreview(theme),
          ],
          _photoStripEditor(theme),
          if (_lastStripColor != null &&
              _stripImages.any((source) => source != _lastStripColorSource))
            OutlinedButton.icon(
              onPressed: _applyingStripColor ? null : _applyStripColorToPhotos,
              icon: const Icon(Icons.color_lens_outlined),
              label: Text(_applyingStripColor
                  ? 'Aplicando color…'
                  : 'Aplicar último color a otras fotos'),
            ),
          _field('Título del mini-álbum', _titleCtrl,
              'Ej. Domingo en el centro', theme),
          _field('Subtítulo o fecha (opcional)', _secondaryCtrl,
              'Ej. Recuerdos de una tarde', theme),
        ];

      case BentoNodeType.moodPulse:
        final aboutHim = ref.read(bentoCanvasProvider).isTalkingAboutHim;
        return <Widget>[
          _sectionLabel('Clima emocional', theme),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <({String key, String label, IconData icon})>[
              (
                key: 'sunny',
                label: aboutHim ? 'Soleado' : 'Soleada',
                icon: Icons.wb_sunny_rounded,
              ),
              (
                key: 'serene',
                label: aboutHim ? 'Sereno' : 'Serena',
                icon: Icons.spa_rounded,
              ),
              (
                key: 'sparkling',
                label: 'Radiante',
                icon: Icons.auto_awesome_rounded,
              ),
              (
                key: 'cozy',
                label: aboutHim ? 'Acogedor' : 'Acogedora',
                icon: Icons.local_cafe_rounded,
              ),
              (
                key: 'nostalgic',
                label: aboutHim ? 'Nostálgico' : 'Nostálgica',
                icon: Icons.nights_stay_rounded,
              ),
              (
                key: 'rainy',
                label: 'Días grises',
                icon: Icons.water_drop_rounded,
              ),
            ].map((m) {
              return _WarmChoicePill(
                label: m.label,
                icon: m.icon,
                selected: _moodKey == m.key,
                theme: theme,
                onTap: () => setState(() => _moodKey = m.key),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _starRatingField(
            label: 'Nivel de energía',
            value: _energyLevel,
            theme: theme,
            onChanged: (v) => setState(() => _energyLevel = v),
          ),
          _field('Título', _titleCtrl, 'Ej. Con mucha paz hoy', theme),
          _field(
            'Nota breve',
            _bodyCtrl,
            'Cómo ${aboutHim ? 'lo' : 'la'} viste o qué pasó…',
            theme,
            maxLines: 2,
          ),
          _field('Fecha o momento (opcional)', _secondaryCtrl,
              'Ej. Hoy en la tarde', theme),
        ];

      case BentoNodeType.cravingRecipe:
        return <Widget>[
          _sectionLabel('Categoría', theme),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const <({String key, String label, IconData icon})>[
              (key: 'drink', label: 'Bebida', icon: Icons.local_cafe_rounded),
              (key: 'food', label: 'Plato', icon: Icons.restaurant_rounded),
              (
                key: 'dessert',
                label: 'Postre',
                icon: Icons.bakery_dining_rounded
              ),
              (key: 'place', label: 'Sitio', icon: Icons.storefront_rounded),
            ].map((c) {
              return _WarmChoicePill(
                label: c.label,
                icon: c.icon,
                selected: _cravingCategory == c.key,
                theme: theme,
                onTap: () => setState(() => _cravingCategory = c.key),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _field('Nombre', _titleCtrl, 'Ej. Matcha frío con avena', theme),
          _field('Pedido exacto o ingredientes (uno por línea)', _itemsCtrl,
              'Leche de avena\nPoco hielo\nToque de vainilla', theme,
              maxLines: 4),
          _field('Dónde pedirlo / truco (opcional)', _secondaryCtrl,
              'Ej. En la cafetería de la esquina', theme),
          _sourceToggle(theme,
              phoneLabel: 'Foto del teléfono', linkLabel: 'Foto por link'),
          const SizedBox(height: 10),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir foto',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field('Link de foto (opcional)', _mediaLinkCtrl, 'https://...',
                theme),
          _frameControls(theme),
        ];

      case BentoNodeType.planTicket:
        return <Widget>[
          _field('Plan o promesa', _titleCtrl, 'Ej. Picnic viendo el atardecer',
              theme),
          _field('Cuándo (opcional)', _secondaryCtrl, 'Ej. Este domingo 5 PM',
              theme),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(_planCalendarDate == null
                  ? 'Añadir fecha al calendario'
                  : keepsakeDateLabel(_planCalendarDate!)),
              onPressed: () async {
                final selected = await showDatePicker(
                  context: context,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2200),
                  initialDate: _planCalendarDate ?? DateTime.now(),
                );
                if (mounted && selected != null) {
                  setState(() => _planCalendarDate = selected);
                }
              },
            ),
            if (_planCalendarDate != null)
              TextButton(
                onPressed: () => setState(() => _planCalendarDate = null),
                child: const Text('Quitar fecha del calendario'),
              ),
          ]),
          _field('Lugar (opcional)', _tertiaryCtrl, 'Ej. Paseo de las Murallas',
              theme),
          _realLocationPickerTile(theme, isLocationPin: false),
          _field('Detalle de la promesa (opcional)', _bodyCtrl,
              'Qué vamos a llevar o hacer…', theme,
              maxLines: 2),
          _editorialSwitchTile(
            title: 'Ya lo cumplimos / canjeado',
            value: _planRedeemed,
            theme: theme,
            onChanged: (v) => setState(() => _planRedeemed = v),
          ),
        ];

      case BentoNodeType.sketchDoodle:
        return <Widget>[
          RochySketchPad(
            strokes: _sketchStrokes,
            theme: theme,
            onChanged: (next) => setState(() => _sketchStrokes = next),
          ),
          _field('Título o firma al pie (opcional)', _titleCtrl,
              'Ej. Para ti, Rochy', theme),
        ];

      case BentoNodeType.polaroidThread:
        return <Widget>[
          _field('Título del hilo (opcional)', _titleCtrl,
              'Ej. Tarde en el malecón', theme),
          _polaroidThreadEditor(theme),
          _sectionLabel('Estilo del hilo', theme),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const <({String key, String label, IconData icon})>[
              (key: 'jute', label: 'Yute', icon: Icons.gesture_rounded),
              (
                key: 'terracotta',
                label: 'Terracota',
                icon: Icons.favorite_outline_rounded,
              ),
              (key: 'gold', label: 'Dorado', icon: Icons.auto_awesome_rounded),
              (key: 'ivory', label: 'Marfil', icon: Icons.linear_scale_rounded),
            ].map((item) {
              return _WarmChoicePill(
                label: item.label,
                icon: item.icon,
                selected: _threadStyle == item.key,
                theme: theme,
                onTap: () => setState(() => _threadStyle = item.key),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _field('Nota del recuerdo (opcional)', _secondaryCtrl,
              'Historia que une estas fotos…', theme,
              maxLines: 2),
        ];

      case BentoNodeType.comfortKit:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Botiquín emocional', theme),
          _sectionLabel('Momentos y qué la calma o alegra', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.comfortKit,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.herManual:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Manual de Rochy', theme),
          _sectionLabel('Sus favoritos y esencia', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.herManual,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.remindsMeOfYou:
        return <Widget>[
          _field(
            'Título',
            _titleCtrl,
            'Ej. Pequeñas cosas que me recuerdan a ti',
            theme,
          ),
          _sourceToggle(
            theme,
            phoneLabel: 'Foto del teléfono',
            linkLabel: 'Foto por link',
          ),
          const SizedBox(height: 10),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir foto',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field(
              'Link de foto (opcional)',
              _mediaLinkCtrl,
              'https://...',
              theme,
            ),
          const SizedBox(height: 10),
          _sectionLabel('Hallazgos', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.remindsMeOfYou,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.ourDictionary:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Diccionario nuestro', theme),
          _sectionLabel('Apodos y chistes internos', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.ourDictionary,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.bucketList:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Sueños y metas juntos', theme),
          _sectionLabel('Sueños por etapas', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.bucketList,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.reasonJar:
        return <Widget>[
          _field('Título del tarro', _titleCtrl, 'Ej. Tarro de razones', theme),
          _sectionLabel('Papelitos dentro del tarro', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.reasonJar,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.togetherProjects:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Cosas que quiero hacer contigo',
              theme),
          _sectionLabel('Proyectos y nivel de ganas', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.togetherProjects,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.watchReadList:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Por ver & Leer juntos', theme),
          _sectionLabel('Películas, series y libros', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.watchReadList,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.dreamHome:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Nuestra futura casa', theme),
          _sourceToggle(
            theme,
            phoneLabel: 'Foto de inspiración',
            linkLabel: 'Foto por link',
          ),
          const SizedBox(height: 10),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir foto',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field('Link de foto (opcional)', _mediaLinkCtrl, 'https://...',
                theme),
          const SizedBox(height: 10),
          _sectionLabel('Ideas por ambiente', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.dreamHome,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.careNotes:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. No olvidar & Alergias', theme),
          _sectionLabel('Detalles clave para cuidarla', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.careNotes,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.herFlowers:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Sus flores favoritas', theme),
          _sourceToggle(
            theme,
            phoneLabel: 'Foto de referencia',
            linkLabel: 'Foto por link',
          ),
          const SizedBox(height: 10),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir foto',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field('Link de foto (opcional)', _mediaLinkCtrl, 'https://...',
                theme),
          const SizedBox(height: 10),
          _sectionLabel('Flores y plantas que ama', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.herFlowers,
            controller: _itemsCtrl,
            theme: theme,
          ),
          _field('Colores preferidos', _secondaryCtrl,
              'Ej. Amarillo girasol, blanco y tonos pastel', theme),
          _field('Floristería o truco (opcional)', _tertiaryCtrl,
              'Ej. Sin demasiado relleno verde', theme),
        ];

      case BentoNodeType.careCycle:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Ciclo & Mimos', theme),
          _sectionLabel('Último día de inicio', theme),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.brandAccent,
              side: BorderSide(color: theme.borderTint),
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _targetDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null && mounted) {
                setState(() => _targetDate = picked);
              }
            },
            icon: const Icon(Icons.calendar_today_rounded, size: 15),
            label: Text(
              'Inicio: ${_targetDate.day.toString().padLeft(2, '0')}/${_targetDate.month.toString().padLeft(2, '0')}/${_targetDate.year}',
            ),
          ),
          const SizedBox(height: 12),
          _field('Duración promedio del ciclo (días)', _secondaryCtrl, '28',
              theme),
          _sectionLabel('Antojos y mimos que ayudan', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.careCycle,
            controller: _itemsCtrl,
            theme: theme,
          ),
          _field('Nota de cuidado (opcional)', _bodyCtrl,
              'Ej. Bolsa térmica, chocolate oscuro y abrazos tranquilos', theme,
              maxLines: 2),
        ];

      case BentoNodeType.herDreams:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Sus sueños personales', theme),
          _sectionLabel('Metas suyas y cómo apoyarla', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.herDreams,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.proudMoments:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Muro de orgullo', theme),
          _sourceToggle(
            theme,
            phoneLabel: 'Foto del logro',
            linkLabel: 'Foto por link',
          ),
          const SizedBox(height: 10),
          if (!_useLinkSource)
            _phonePickerCards(
              theme: theme,
              galleryTitle: 'Elegir foto',
              cameraTitle: 'Tomar foto',
              hasPicked: _mediaLinkCtrl.text.isNotEmpty &&
                  !_mediaLinkCtrl.text.startsWith('http'),
              onGallery: () => _pickPhoto(ImageSource.gallery),
              onCamera: () => _pickPhoto(ImageSource.camera),
            )
          else
            _field('Link de foto (opcional)', _mediaLinkCtrl, 'https://...',
                theme),
          const SizedBox(height: 10),
          _sectionLabel('Logros y momentos de orgullo', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.proudMoments,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.bookHighlights:
        return <Widget>[
          _field('Título', _titleCtrl, 'Ej. Subrayados de libros', theme),
          _sectionLabel('Citas subrayadas', theme),
          PersonalKeepsakeLinesEditor(
            type: BentoNodeType.bookHighlights,
            controller: _itemsCtrl,
            theme: theme,
          ),
        ];

      case BentoNodeType.coupleQuestion:
        final canvas = ref.read(bentoCanvasProvider);
        final isRochyViewer = canvas.viewerAuthor == 'rochy';
        final partnerLabel =
            isRochyViewer ? canvas.partnerAName : canvas.partnerBName;
        final partnerAnswered = isRochyViewer
            ? _answerSamuel.trim().isNotEmpty
            : _answerRochy.trim().isNotEmpty;
        return <Widget>[
          _field(
            'Pregunta para los dos',
            _titleCtrl,
            'Ej. ¿Cuál fue nuestra mejor noche juntos?',
            theme,
            maxLines: 3,
          ),
          _sectionLabel('Ideas rápidas', theme),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const <String>[
              '¿Qué canción te recuerda a nosotros?',
              '¿Cuál es tu recuerdo favorito nuestro?',
              '¿Qué viaje soñamos hacer pronto?',
              '¿Qué detalle mío te hace sonreír?',
            ].map((idea) {
              return ActionChip(
                backgroundColor: theme.ivorySurface,
                label: Text(
                  idea,
                  style:
                      RochyTypography.metadata(theme.inkPrimary, fontSize: 11),
                ),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _titleCtrl.text = idea;
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          TextFormField(
            initialValue: isRochyViewer ? _answerRochy : _answerSamuel,
            maxLines: 3,
            style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13.5),
            decoration: InputDecoration(
              labelText: 'Tu respuesta (${canvas.viewerDisplayName})',
              hintText:
                  'Escríbela aquí; $partnerLabel la verá cuando también responda.',
              filled: true,
              fillColor: theme.ivorySurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onChanged: (v) {
              setState(() {
                if (isRochyViewer) {
                  _answerRochy = v;
                } else {
                  _answerSamuel = v;
                }
              });
            },
          ),
          if (partnerAnswered) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              '♥ $partnerLabel ya dejó su respuesta en esta pregunta.',
              style: RochyTypography.metadata(
                theme.sage,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ];

      case BentoNodeType.aboutHer:
        final canvas = ref.read(bentoCanvasProvider);
        return <Widget>[
          _field(
            'Título (opcional)',
            _titleCtrl,
            'Ej. Así es ${canvas.personalTargetDisplayName}',
            theme,
          ),
          _aboutHerEditor(theme),
        ];

      case BentoNodeType.wardrobeCloset:
        return <Widget>[
          _field('Título (opcional)', _titleCtrl, 'Ej. Su Clóset', theme),
          _wardrobeClosetEditor(theme),
        ];
    }
  }

  final List<int> _wardrobeRowIds = <int>[];
  int _nextWardrobeRowId = 0;

  int _wardrobeRowKey(int index) {
    while (_wardrobeRowIds.length <= index) {
      _wardrobeRowIds.add(_nextWardrobeRowId++);
    }
    return _wardrobeRowIds[index];
  }

  int _wardrobeSizeRowKey(int index) {
    while (_wardrobeSizeRowIds.length <= index) {
      _wardrobeSizeRowIds.add(_nextWardrobeSizeRowId++);
    }
    return _wardrobeSizeRowIds[index];
  }

  String _previewResolvedSize(WardrobeItem item) {
    if (item.sizeOverride.trim().isNotEmpty) return item.sizeOverride.trim();
    final target = item.garmentType.trim().toLowerCase();
    for (final entry in _wardrobeSizes) {
      if (entry.typeName.trim().toLowerCase() == target &&
          entry.size.trim().isNotEmpty) {
        return entry.size.trim();
      }
    }
    return '';
  }

  Future<void> _pickWardrobeItemPhoto(int index, ImageSource source) async {
    final path = await _pickAndCropCompressedPhoto(source);
    if (path == null || !mounted || index >= _wardrobeItems.length) return;
    setState(() {
      final copy = List<WardrobeItem>.of(_wardrobeItems);
      copy[index] = copy[index].copyWith(imageUrl: path);
      _wardrobeItems = copy;
    });
  }

  Widget _wardrobeClosetEditor(RochyThemeData theme) {
    final garmentOptions = <String>[];
    final seenLower = <String>{};
    for (final e in _wardrobeSizes) {
      final name = e.typeName.trim();
      if (name.isEmpty) continue;
      if (seenLower.add(name.toLowerCase())) {
        garmentOptions.add(name);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sectionLabel('Tus tipos de prenda y sus tallas', theme),
          for (var i = 0; i < _wardrobeSizes.length; i++) ...<Widget>[
            Builder(
              builder: (_) {
                final entry = _wardrobeSizes[i];
                final sKey = _wardrobeSizeRowKey(i);
                return Padding(
                  key: ValueKey('wd_srow_$sKey'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          key: ValueKey('wd_stype_$sKey'),
                          initialValue: entry.typeName,
                          style: RochyTypography.sansBody(
                            theme.inkPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Tipo de prenda',
                            hintText: 'Ej. Vestidos, Tenis',
                            isDense: true,
                            filled: true,
                            fillColor: theme.ivorySurface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: theme.borderTint),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: theme.borderTint),
                            ),
                          ),
                          onChanged: (v) {
                            setState(() {
                              final copy =
                                  List<WardrobeSizeEntry>.of(_wardrobeSizes);
                              copy[i] = entry.copyWith(typeName: v);
                              _wardrobeSizes = copy;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          key: ValueKey('wd_ssize_$sKey'),
                          initialValue: entry.size,
                          style: RochyTypography.sansBody(
                            theme.inkPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Talla',
                            hintText: 'Ej. S, 37',
                            isDense: true,
                            filled: true,
                            fillColor: theme.ivorySurface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: theme.borderTint),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: theme.borderTint),
                            ),
                          ),
                          onChanged: (v) {
                            setState(() {
                              final copy =
                                  List<WardrobeSizeEntry>.of(_wardrobeSizes);
                              copy[i] = entry.copyWith(size: v);
                              _wardrobeSizes = copy;
                            });
                          },
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          setState(() {
                            final copy =
                                List<WardrobeSizeEntry>.of(_wardrobeSizes)
                                  ..removeAt(i);
                            _wardrobeSizes = copy;
                            if (i < _wardrobeSizeRowIds.length) {
                              _wardrobeSizeRowIds.removeAt(i);
                            }
                          });
                        },
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: theme.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _wardrobeSizes = <WardrobeSizeEntry>[
                    ..._wardrobeSizes,
                    const WardrobeSizeEntry(typeName: '', size: ''),
                  ];
                });
              },
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Agregar tipo de prenda'),
            ),
          ),
          const SizedBox(height: 6),
          _sectionLabel('Prendas y Outfits (polaroids)', theme),
          for (var i = 0; i < _wardrobeItems.length; i++) ...<Widget>[
            Builder(
              builder: (_) {
                final item = _wardrobeItems[i];
                final rowKey = _wardrobeRowKey(i);
                final autoSize = _previewResolvedSize(item);
                return Container(
                  key: ValueKey('wd_card_$rowKey'),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: theme.borderTint),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: item.imageUrl.trim().isNotEmpty
                                  ? EditorialImage(
                                      imageUrl: item.imageUrl,
                                      fallbackScene:
                                          EditorialFallbackScene.cafeSunlit,
                                    )
                                  : Container(
                                      color: theme.brandAccent
                                          .withValues(alpha: 0.12),
                                      child: Icon(
                                        Icons.checkroom_rounded,
                                        color: theme.brandAccent,
                                        size: 20,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Prenda ${i + 1}',
                                  style: RochyTypography.sansTitle(
                                    theme.inkPrimary,
                                    fontSize: 13.5,
                                  ),
                                ),
                                if (autoSize.isNotEmpty)
                                  Text(
                                    'Talla automática: $autoSize',
                                    style: RochyTypography.metadata(
                                      theme.brandAccent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              setState(() {
                                final copy =
                                    List<WardrobeItem>.of(_wardrobeItems)
                                      ..removeAt(i);
                                _wardrobeItems = copy;
                                if (i < _wardrobeRowIds.length) {
                                  _wardrobeRowIds.removeAt(i);
                                }
                              });
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: theme.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: const <({String key, String label})>[
                          (key: 'uses', label: 'Lo usa'),
                          (key: 'likes', label: 'Le gusta'),
                          (key: 'gift', label: 'Idea regalo'),
                        ].map((c) {
                          return _WarmChoicePill(
                            label: c.label,
                            selected: item.category == c.key,
                            theme: theme,
                            onTap: () => setState(() {
                              final copy =
                                  List<WardrobeItem>.of(_wardrobeItems);
                              copy[i] = item.copyWith(category: c.key);
                              _wardrobeItems = copy;
                            }),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 6),
                      if (garmentOptions.isEmpty)
                        Text(
                          'Agrega arriba los tipos de prenda para elegir su talla.',
                          style: RochyTypography.metadata(
                            theme.inkSecondary,
                            fontSize: 11.5,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: garmentOptions.map((g) {
                            return _WarmChoicePill(
                              label: g,
                              selected: item.garmentType.trim().toLowerCase() ==
                                  g.toLowerCase(),
                              theme: theme,
                              onTap: () => setState(() {
                                final copy =
                                    List<WardrobeItem>.of(_wardrobeItems);
                                copy[i] = item.copyWith(garmentType: g);
                                _wardrobeItems = copy;
                              }),
                            );
                          }).toList(),
                        ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: ValueKey('wd_name_$rowKey'),
                        initialValue: item.name,
                        onChanged: (v) {
                          final copy = List<WardrobeItem>.of(_wardrobeItems);
                          copy[i] = copy[i].copyWith(name: v);
                          _wardrobeItems = copy;
                        },
                        decoration: InputDecoration(
                          hintText: 'Nombre (ej. Suéter beige, Tenis blancos)',
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.72),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: theme.borderTint),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: theme.borderTint),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              key: ValueKey('wd_size_$rowKey'),
                              initialValue: item.sizeOverride,
                              onChanged: (v) {
                                final copy =
                                    List<WardrobeItem>.of(_wardrobeItems);
                                copy[i] = copy[i].copyWith(sizeOverride: v);
                                _wardrobeItems = copy;
                              },
                              decoration: InputDecoration(
                                hintText: autoSize.isNotEmpty
                                    ? 'Talla ($autoSize)'
                                    : 'Talla puntual',
                                isDense: true,
                                filled: true,
                                fillColor: Colors.white.withValues(alpha: 0.72),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 9,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      BorderSide(color: theme.borderTint),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      BorderSide(color: theme.borderTint),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              key: ValueKey('wd_note_$rowKey'),
                              initialValue: item.note,
                              onChanged: (v) {
                                final copy =
                                    List<WardrobeItem>.of(_wardrobeItems);
                                copy[i] = copy[i].copyWith(note: v);
                                _wardrobeItems = copy;
                              },
                              decoration: InputDecoration(
                                hintText: 'Nota (opcional)',
                                isDense: true,
                                filled: true,
                                fillColor: Colors.white.withValues(alpha: 0.72),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 9,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      BorderSide(color: theme.borderTint),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      BorderSide(color: theme.borderTint),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _WarmActionTile(
                              icon: Icons.photo_library_rounded,
                              label: 'Galería',
                              theme: theme,
                              onTap: () => _pickWardrobeItemPhoto(
                                  i, ImageSource.gallery),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _WarmActionTile(
                              icon: Icons.photo_camera_rounded,
                              label: 'Cámara',
                              theme: theme,
                              onTap: () =>
                                  _pickWardrobeItemPhoto(i, ImageSource.camera),
                            ),
                          ),
                          if (item.imageUrl.trim().isNotEmpty) ...<Widget>[
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Quitar foto',
                              onPressed: () => setState(() {
                                final copy =
                                    List<WardrobeItem>.of(_wardrobeItems);
                                copy[i] = item.copyWith(imageUrl: '');
                                _wardrobeItems = copy;
                              }),
                              icon: Icon(
                                Icons.hide_image_rounded,
                                size: 18,
                                color: theme.inkSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.brandAccent,
                side: BorderSide(
                  color: theme.brandAccent.withValues(alpha: 0.45),
                ),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _wardrobeItems = <WardrobeItem>[
                    ..._wardrobeItems,
                    const WardrobeItem(name: ''),
                  ];
                });
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Agregar prenda u outfit'),
            ),
          ),
        ],
      ),
    );
  }

  void _addAboutHerRow(String prefix) {
    HapticFeedback.selectionClick();
    setState(() {
      _aboutPrefixCtrls.add(
        _trackedText(prefix),
      );
      _aboutDetailCtrls.add(
        _trackedText(),
      );
    });
  }

  void _removeAboutHerRow(int index) {
    if (index < 0 || index >= _aboutPrefixCtrls.length) return;
    HapticFeedback.lightImpact();
    setState(() {
      _aboutPrefixCtrls.removeAt(index).dispose();
      if (index < _aboutDetailCtrls.length) {
        _aboutDetailCtrls.removeAt(index).dispose();
      }
    });
  }

  Widget _aboutHerEditor(RochyThemeData theme) {
    final aboutHim = ref.watch(
      bentoCanvasProvider.select((s) => s.isTalkingAboutHim),
    );
    final pronoun = aboutHim ? 'Él' : 'Ella';
    final count = math.min(_aboutPrefixCtrls.length, _aboutDetailCtrls.length);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sectionLabel('Frases sobre ${aboutHim ? 'él' : 'ella'}', theme),
          for (var i = 0; i < count; i++) ...<Widget>[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.ivorySurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.borderTint),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 108,
                    child: TextField(
                      controller: _aboutPrefixCtrls[i],
                      style: RochyTypography.metadata(
                        theme.brandAccent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        hintText: '$pronoun es…',
                        isDense: true,
                        filled: true,
                        fillColor: theme.brandAccent.withValues(alpha: 0.08),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 9,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _aboutDetailCtrls[i],
                      maxLines: 3,
                      minLines: 1,
                      style: RochyTypography.sansBody(
                        theme.inkPrimary,
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        hintText: 'lo que quieres decir…',
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.72),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: theme.borderTint),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: theme.borderTint),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _removeAboutHerRow(i),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: theme.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: (aboutHim
                    ? const <String>[
                        'Él es',
                        'Él tiene',
                        'Él ama',
                        'Él siempre',
                        'Él sueña',
                        'Otro…',
                      ]
                    : const <String>[
                        'Ella es',
                        'Ella tiene',
                        'Ella ama',
                        'Ella siempre',
                        'Ella sueña',
                        'Otro…',
                      ])
                .map((label) {
              return ActionChip(
                backgroundColor: theme.ivorySurface,
                side: BorderSide(color: theme.borderTint),
                avatar: Icon(
                  Icons.add_rounded,
                  size: 15,
                  color: theme.brandAccent,
                ),
                label: Text(
                  label,
                  style: RochyTypography.metadata(
                    theme.inkPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () => _addAboutHerRow(label == 'Otro…' ? '' : label),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  bool get _hasMediaOverlay =>
      widget.type == BentoNodeType.photoHero ||
      widget.type == BentoNodeType.videoMemory;

  Color _designInk(RochyThemeData theme, BentoNode node) => _hasMediaOverlay
      ? theme.resolveMediaOverlayInk(node)
      : theme.resolveNodePrimaryInk(node);

  Future<void> _chooseDesignColor(RochyThemeData theme,
      {required bool ink}) async {
    final node = _buildDraftNode();
    final color =
        ink ? _designInk(theme, node) : theme.resolveNodeBackground(node);
    final chosen = await _showEditorColor(
        theme,
        color,
        ink
            ? 'Color del texto'
            : _hasMediaOverlay
                ? 'Color del marco'
                : 'Color del fondo');
    if (!mounted || chosen == null) return;
    setState(() {
      if (ink) {
        _customTextColorHex = chosen.toARGB32();
      } else {
        _customBgColorHex = chosen.toARGB32();
      }
    });
  }

  Future<Color?> _showEditorColor(
      RochyThemeData theme, Color initial, String title) {
    var color = initial;
    return showDialog<Color>(
        context: context,
        builder: (context) {
          return StatefulBuilder(
              builder: (context, refresh) => AlertDialog(
                    title: Text(title),
                    scrollable: true,
                    content: SizedBox(
                        width: 360,
                        child: RochyColorPickerBox(
                          color: color,
                          theme: theme,
                          squareHeight: 150,
                          onColorChanged: (next) => refresh(() => color = next),
                        )),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancelar')),
                      FilledButton(
                          onPressed: () => Navigator.pop(context, color),
                          child: const Text('Aplicar')),
                    ],
                  ));
        });
  }

  void _resetAppearance() {
    setState(() {
      _colorTheme = BentoColorTheme.ivory;
      _customBgColorHex = null;
      _customTextColorHex = null;
      _cardDesign = BentoCardDesign.editorial;
      _cardDetails = const BentoCardDetails();
      _fontStyle = BentoFontStyle.editorialSerif;
      _textAlign = BentoTextAlign.left;
      _isTitleBold = true;
      _useGradient = false;
      _gradientDirection = BentoGradientDirection.diagonal;
      _borderRadius = 24;
      _titleScale = 1;
    });
  }

  Widget _designTabs(RochyThemeData theme) => DecoratedBox(
        decoration: BoxDecoration(
          color: theme.sandSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, label, icon) in const [
                (0, 'Colores', Icons.palette_outlined),
                (1, 'Tipografía', Icons.text_fields_rounded),
                (2, 'Acabado', Icons.dashboard_customize_outlined),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _DesignOption(
                      theme: theme,
                      label: label,
                      icon: icon,
                      selected: _designPage == index,
                      tab: true,
                      onTap: () {
                        if (_designPage == index) return;
                        HapticFeedback.selectionClick();
                        if (widget.scrollController.hasClients) {
                          widget.scrollController.jumpTo(0);
                        }
                        setState(() => _designPage = index);
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _designOptions(List<Widget> options) => LayoutBuilder(
        builder: (context, constraints) {
          final labelSize = MediaQuery.textScalerOf(context).scale(13);
          final minimumWidth = 145 * math.max(1, labelSize / 13);
          final columns = ((constraints.maxWidth + 8) / (minimumWidth + 8))
              .floor()
              .clamp(1, 4);
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                SizedBox(width: width, child: option),
            ],
          );
        },
      );

  Widget _appearanceChoice<T>(
    String title,
    RochyThemeData theme,
    T selected,
    List<(T, String)> options,
    ValueChanged<T> onChanged,
  ) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionLabel(title, theme),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (value, label) in options)
                  ChoiceChip(
                    label: Text(label),
                    selected: selected == value,
                    onSelected: (_) => onChanged(value),
                  ),
              ],
            ),
          ],
        ),
      );

  List<Widget> _buildStep2DesignControls(RochyThemeData theme) {
    final node = _buildDraftNode();
    final background = theme.resolveNodeBackground(node);
    final foreground = _designInk(theme, node);
    final fullMedia = _hasMediaOverlay;
    final hasVisibleTitle =
        !fullMedia || (_showMediaLabels && _titleCtrl.text.trim().isNotEmpty);
    final hasVisibleLabels = !fullMedia ||
        (_showMediaLabels &&
            [_titleCtrl, _secondaryCtrl, _tertiaryCtrl]
                .any((field) => field.text.trim().isNotEmpty));
    return [
      const SizedBox(height: 12),
      if (_designPage == 0) ...[
        _sectionLabel(fullMedia ? 'Color del marco' : 'Color de fondo', theme),
        _designOptions([
          for (final tone in BentoColorTheme.values)
            _DesignOption(
              theme: theme,
              swatch: theme.cardSurface(tone),
              label: tone.label,
              selected: _customBgColorHex == null && _colorTheme == tone,
              onTap: () => setState(() {
                _colorTheme = tone;
                _customBgColorHex = null;
              }),
            ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          OutlinedButton.icon(
              onPressed: () => _chooseDesignColor(theme, ink: false),
              icon: Icon(Icons.circle, color: background),
              label: const Text('Color personalizado')),
          if (_customBgColorHex != null)
            TextButton(
                onPressed: () => setState(() => _customBgColorHex = null),
                child: const Text('Volver a la paleta')),
        ]),
        if (hasVisibleLabels) ...[
          const SizedBox(height: 12),
          _sectionLabel('Color del texto', theme),
          _designOptions([
            _DesignOption(
                theme: theme,
                icon: Icons.auto_awesome_outlined,
                label: 'Automático',
                selected: _customTextColorHex == null,
                onTap: () => setState(() => _customTextColorHex = null)),
            for (final (label, color) in const [
              ('Tinta café', Color(0xFF382923)),
              ('Tinta verde', Color(0xFF28483B)),
              ('Tinta crema', Color(0xFFFFF5E5)),
            ])
              _DesignOption(
                theme: theme,
                swatch: color,
                label: label,
                selected: _customTextColorHex == color.toARGB32(),
                onTap: () =>
                    setState(() => _customTextColorHex = color.toARGB32()),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton.icon(
                onPressed: () => _chooseDesignColor(theme, ink: true),
                icon: Icon(Icons.format_color_text, color: foreground),
                label: const Text('Elegir color personalizado')),
          ),
          if (!fullMedia &&
              _customTextColorHex != null &&
              RochyThemeData.contrastRatio(foreground, background) < 4.5)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                    'Este color puede ser difícil de leer sobre el fondo.',
                    style: TextStyle(color: theme.inkSecondary))),
        ],
        const SizedBox(height: 12),
        _sectionLabel(fullMedia ? 'Degradado del marco' : 'Degradado', theme),
        _designOptions([
          for (final (direction, label, icon) in const [
            (null, 'Uniforme', Icons.rectangle_outlined),
            (BentoGradientDirection.diagonal, 'Diagonal', Icons.north_west),
            (
              BentoGradientDirection.vertical,
              'Vertical',
              Icons.vertical_align_center
            ),
            (BentoGradientDirection.horizontal, 'Horizontal', Icons.swap_horiz),
          ])
            _DesignOption(
              theme: theme,
              label: label,
              icon: icon,
              selected: direction == null
                  ? !_useGradient
                  : _useGradient && _gradientDirection == direction,
              onTap: () => setState(() {
                _useGradient = direction != null;
                _gradientDirection =
                    direction ?? BentoGradientDirection.diagonal;
              }),
            ),
        ]),
      ],
      if (_designPage == 1 && !hasVisibleTitle)
        Text(
          _showMediaLabels
              ? 'Añade un título en Contenido para personalizarlo.'
              : 'Activa las etiquetas en Contenido para personalizar el título.',
          style: TextStyle(color: theme.inkSecondary),
        ),
      if (_designPage == 1 && hasVisibleTitle) ...[
        _sectionLabel('Fuente del título', theme),
        _designOptions([
          for (final font in BentoFontStyle.values)
            _DesignOption(
              theme: theme,
              label: font.label,
              sampleStyle: RochyTypography.resolveCardTitle(
                  font, theme.inkPrimary,
                  fontSize: 23,
                  fontWeight: _isTitleBold ? FontWeight.w700 : FontWeight.w400),
              selected: _fontStyle == font,
              onTap: () => setState(() => _fontStyle = font),
            ),
        ]),
        const SizedBox(height: 14),
        _sectionLabel('Alineación del título', theme),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final alignment in BentoTextAlign.values)
            ChoiceChip(
                avatar: Icon(
                    switch (alignment) {
                      BentoTextAlign.left => Icons.format_align_left,
                      BentoTextAlign.center => Icons.format_align_center,
                      BentoTextAlign.right => Icons.format_align_right,
                    },
                    size: 17),
                label: Text(alignment.label),
                selected: _textAlign == alignment,
                onSelected: (_) => setState(() => _textAlign = alignment)),
        ]),
        const SizedBox(height: 10),
        _editorialSwitchTile(
            title: 'Título en negrita',
            value: _isTitleBold,
            theme: theme,
            onChanged: (value) => setState(() => _isTitleBold = value)),
        _sectionLabel(
            'Tamaño del título ${(_titleScale * 100).round()} %', theme),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final (label, scale) in const [
            ('Pequeño', .85),
            ('Normal', 1.0),
            ('Grande', 1.25),
          ])
            ChoiceChip(
              label: Text(label),
              selected: (_titleScale - scale).abs() < .001,
              onSelected: (_) => setState(() => _titleScale = scale),
            ),
        ]),
        Slider(
            value: _titleScale,
            min: .85,
            max: 1.25,
            divisions: 8,
            label: '${(_titleScale * 100).round()} %',
            onChangeStart: (_) => _beginDraftGesture(),
            onChangeEnd: (_) => _endDraftGesture(),
            onChanged: (value) => setState(() => _titleScale = value)),
      ],
      if (_designPage == 2) ...[
        _sectionLabel('Acabado de la tarjeta', theme),
        _designOptions([
          for (final (finish, icon) in const [
            (BentoCardDesign.editorial, Icons.auto_stories_outlined),
            (BentoCardDesign.outlined, Icons.crop_square_rounded),
            (BentoCardDesign.softGlow, Icons.light_mode_outlined),
            (BentoCardDesign.notebookRuled, Icons.notes_rounded),
            (BentoCardDesign.glassTint, Icons.blur_on_rounded),
            (BentoCardDesign.matte, Icons.square_rounded),
            (BentoCardDesign.dottedPaper, Icons.grain_rounded),
            (BentoCardDesign.doubleFrame, Icons.filter_frames_outlined),
          ])
            _DesignOption(
              theme: theme,
              label: finish.label,
              icon: icon,
              selected: _cardDesign == finish,
              onTap: () => setState(() => _cardDesign = finish),
            ),
        ]),
        _appearanceChoice(
          'Borde',
          theme,
          _cardDetails.border,
          const [
            (BentoCardBorder.automatic, 'Según acabado'),
            (BentoCardBorder.hidden, 'Sin borde'),
            (BentoCardBorder.fine, 'Fino'),
            (BentoCardBorder.strong, 'Marcado'),
          ],
          (value) => setState(
              () => _cardDetails = _cardDetails.copyWith(border: value)),
        ),
        _appearanceChoice(
          'Sombra',
          theme,
          _cardDetails.shadow,
          const [
            (BentoCardShadow.automatic, 'Según acabado'),
            (BentoCardShadow.hidden, 'Sin sombra'),
            (BentoCardShadow.soft, 'Suave'),
            (BentoCardShadow.deep, 'Profunda'),
          ],
          (value) => setState(
              () => _cardDetails = _cardDetails.copyWith(shadow: value)),
        ),
        _appearanceChoice(
          fullMedia ? 'Grano del marco' : 'Grano del papel',
          theme,
          _cardDetails.paperGrain,
          const [
            (BentoPaperGrain.inherit, 'Según cuaderno'),
            (BentoPaperGrain.smooth, 'Liso'),
            (BentoPaperGrain.grain, 'Con grano'),
          ],
          (value) => setState(
              () => _cardDetails = _cardDetails.copyWith(paperGrain: value)),
        ),
        _appearanceChoice(
          'Detalle artesanal',
          theme,
          _cardDetails.sticker,
          const [
            (BentoCardSticker.none, 'Sin detalle'),
            (BentoCardSticker.washiTape, 'Cinta washi'),
            (BentoCardSticker.waxSeal, 'Sello lacre'),
            (BentoCardSticker.driedFlower, 'Flor seca'),
            (BentoCardSticker.postageStamp, 'Sello postal'),
          ],
          (value) => setState(
              () => _cardDetails = _cardDetails.copyWith(sticker: value)),
        ),
        if (const <BentoNodeType>{
          BentoNodeType.photoHero,
          BentoNodeType.videoMemory,
          BentoNodeType.photoStrip,
          BentoNodeType.locationPin,
          BentoNodeType.polaroidThread,
          BentoNodeType.remindsMeOfYou,
          BentoNodeType.dreamHome,
          BentoNodeType.herFlowers,
          BentoNodeType.proudMoments,
          BentoNodeType.cravingRecipe,
          BentoNodeType.bookMovie,
          BentoNodeType.wardrobeCloset,
          BentoNodeType.flipDetail,
        }.contains(widget.type)) ...<Widget>[
          _appearanceChoice(
            'Marco fotográfico',
            theme,
            _cardDetails.photoFrame,
            const [
              (BentoPhotoFrame.none, 'Sin marco'),
              (BentoPhotoFrame.galleryMatte, 'Paspartú'),
              (BentoPhotoFrame.film35mm, 'Película 35mm'),
              (BentoPhotoFrame.analogDate, 'Fecha analógica'),
            ],
            (value) => setState(
                () => _cardDetails = _cardDetails.copyWith(photoFrame: value)),
          ),
          _appearanceChoice(
            'Tono de película',
            theme,
            _cardDetails.photoFilter,
            const [
              (PhotoFilter.original, 'Original'),
              (PhotoFilter.kodakWarm, 'Kodak'),
              (PhotoFilter.atardecer, 'Atardecer'),
              (PhotoFilter.warm, 'Cálido'),
              (PhotoFilter.linoFrio, 'Lino frío'),
              (PhotoFilter.mono, 'B & N'),
              (PhotoFilter.sepia, 'Sepia'),
              (PhotoFilter.soft, 'Suave'),
            ],
            (value) => setState(
                () => _cardDetails = _cardDetails.copyWith(photoFilter: value)),
          ),
        ],
        const SizedBox(height: 16),
        _sectionLabel('Tamaño en el cuaderno', theme),
        BentoSizeControls(
          columns: _colSpan,
          rows: _rowSpan,
          onChanged: (columns, rows) => setState(() {
            _manualSize = true;
            _colSpan = columns;
            _rowSpan = rows;
          }),
        ),
        Slider(
          value: _rowSpan.toDouble(),
          min: 1,
          max: 20,
          divisions: 19,
          label: 'Altura $_rowSpan',
          onChangeStart: (_) => _beginDraftGesture(),
          onChangeEnd: (_) => _endDraftGesture(),
          onChanged: (value) => setState(() {
            _manualSize = true;
            _rowSpan = value.round();
          }),
        ),
        _sectionLabel('Forma de las esquinas', theme),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final (label, radius) in [
            ('Rectas', 0.0),
            ('Suaves', 12.0),
            ('Redondas', 24.0),
            ('Muy redondas', 36.0),
          ])
            ChoiceChip(
              avatar: Container(
                width: 19,
                height: 16,
                decoration: BoxDecoration(
                  border: Border.all(color: theme.inkSecondary),
                  borderRadius: BorderRadius.circular(radius / 4.5),
                ),
              ),
              label: Text(label),
              selected: _borderRadius == radius,
              onSelected: (_) => setState(() => _borderRadius = radius),
            ),
        ]),
        _sectionLabel('Radio de esquina · ${_borderRadius.round()} px', theme),
        Slider(
            value: _borderRadius,
            min: 0,
            max: 36,
            divisions: 36,
            label: '${_borderRadius.round()} px',
            onChangeStart: (_) => _beginDraftGesture(),
            onChangeEnd: (_) => _endDraftGesture(),
            onChanged: (value) => setState(() => _borderRadius = value)),
      ],
      const SizedBox(height: 12),
      TextButton.icon(
          onPressed: _resetAppearance,
          icon: const Icon(Icons.restart_alt),
          label: const Text('Restablecer apariencia')),
    ];
  }

  Widget _sourceToggle(
    RochyThemeData theme, {
    required String phoneLabel,
    required String linkLabel,
  }) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _WarmChoicePill(
            label: phoneLabel,
            icon: Icons.smartphone_rounded,
            selected: !_useLinkSource,
            theme: theme,
            onTap: () => setState(() => _useLinkSource = false),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _WarmChoicePill(
            label: linkLabel,
            icon: Icons.link_rounded,
            selected: _useLinkSource,
            theme: theme,
            onTap: () => setState(() => _useLinkSource = true),
          ),
        ),
      ],
    );
  }

  Widget _phonePickerCards({
    required RochyThemeData theme,
    required String galleryTitle,
    required String cameraTitle,
    required bool hasPicked,
    required VoidCallback onGallery,
    required VoidCallback onCamera,
    VoidCallback? onCropExisting,
    String cropLabel = 'Recortar / Ajustar',
  }) {
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _WarmActionTile(
                icon: Icons.photo_library_rounded,
                label: galleryTitle,
                theme: theme,
                onTap: onGallery,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _WarmActionTile(
                icon: Icons.photo_camera_rounded,
                label: cameraTitle,
                theme: theme,
                onTap: onCamera,
              ),
            ),
          ],
        ),
        if (hasPicked) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: theme.sage.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.check_circle_rounded, size: 15, color: theme.sage),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Archivo optimizado en tu teléfono',
                    style: RochyTypography.metadata(
                      theme.sage,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (onCropExisting != null)
                  GestureDetector(
                    onTap: onCropExisting,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.brandAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.crop_rounded,
                            size: 13,
                            color: theme.brandAccent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            cropLabel,
                            style: RochyTypography.metadata(
                              theme.brandAccent,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _openMapLocationPicker(
    RochyThemeData theme, {
    required bool isLocationPin,
  }) async {
    final currentPlace =
        isLocationPin ? _titleCtrl.text.trim() : _tertiaryCtrl.text.trim();
    final picked = await MapLocationPickerSheet.show(
      context,
      theme: theme,
      initialLatitude: _latitude,
      initialLongitude: _longitude,
      initialPlaceName: currentPlace,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _latitude = picked.latitude;
      _longitude = picked.longitude;
      if (isLocationPin) {
        if (picked.placeName.isNotEmpty) _titleCtrl.text = picked.placeName;
        _tertiaryCtrl.text = picked.coordinatesLabel;
      } else {
        _tertiaryCtrl.text = picked.placeName;
      }
    });
  }

  Future<void> _fillWithCurrentGps({required bool isLocationPin}) async {
    HapticFeedback.lightImpact();
    setState(() => _isLocatingGps = true);
    final res = await ref.read(locationServiceProvider).getCurrentLocation();
    if (!mounted) return;
    setState(() => _isLocatingGps = false);

    if (!res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.errorMessage ?? 'No se pudo obtener el GPS.'),
        ),
      );
      return;
    }

    final coords = LocationService.formatCoordinates(
      res.latitude!,
      res.longitude!,
    );
    setState(() {
      _latitude = res.latitude;
      _longitude = res.longitude;
      if (isLocationPin) {
        if ((res.placeName ?? '').isNotEmpty &&
            _titleCtrl.text.trim().isEmpty) {
          _titleCtrl.text = res.placeName!;
        } else if ((res.placeName ?? '').isNotEmpty) {
          _titleCtrl.text = res.placeName!;
        }
        _tertiaryCtrl.text = coords;
      } else if ((res.placeName ?? '').isNotEmpty) {
        _tertiaryCtrl.text = res.placeName!;
      }
    });
  }

  Widget _realLocationPickerTile(
    RochyThemeData theme, {
    required bool isLocationPin,
  }) {
    final hasCoords = _latitude != null && _longitude != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _WarmActionTile(
                  icon: Icons.map_rounded,
                  label: hasCoords ? 'Cambiar en mapa' : 'Elegir en mapa',
                  theme: theme,
                  onTap: () => _openMapLocationPicker(
                    theme,
                    isLocationPin: isLocationPin,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _WarmActionTile(
                  icon: Icons.my_location_rounded,
                  label: _isLocatingGps ? 'Buscando GPS…' : 'Usar mi GPS',
                  theme: theme,
                  onTap: _isLocatingGps
                      ? () {}
                      : () => _fillWithCurrentGps(
                            isLocationPin: isLocationPin,
                          ),
                ),
              ),
            ],
          ),
          if (hasCoords) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: theme.sage.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.location_on_rounded, size: 15, color: theme.sage),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      LocationService.formatCoordinates(
                        _latitude!,
                        _longitude!,
                      ),
                      style: RochyTypography.metadata(
                        theme.sage,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() {
                      _latitude = null;
                      _longitude = null;
                    }),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: theme.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _editorialSwitchTile({
    required String title,
    required bool value,
    required RochyThemeData theme,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: theme.ivorySurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.borderTint),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(title,
              style: RochyTypography.sansTitle(theme.inkPrimary, fontSize: 13)),
          value: value,
          activeTrackColor: theme.brandAccent,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Future<void> _importAudioFile() async {
    if (_audioBusy || _isRecordingAudio) return;
    HapticFeedback.selectionClick();
    setState(() => _audioBusy = true);
    try {
      final path = await _audioRecordingService.pickAndPersistAudio();
      if (mounted && path != null && path.isNotEmpty) {
        setState(() => _addAudio(path, recorded: false));
      }
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  Widget _voiceRecorderTile(RochyThemeData theme) {
    final tracks = _isAudioPlaylist
        ? List<RochyAudioTrack>.of(_audioTracks)
        : [
            if (_localAudioPath.isNotEmpty)
              RochyAudioTrack(
                id: 'voice_note',
                title: 'Nota de voz',
                source: _localAudioPath,
              ),
          ];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.ivorySurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _isRecordingAudio ? theme.terracotta : theme.borderTint,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                  _isRecordingAudio
                      ? (_recordingPaused
                          ? Icons.pause_circle_outline_rounded
                          : Icons.fiber_manual_record)
                      : Icons.multitrack_audio_rounded,
                  color:
                      _isRecordingAudio ? theme.terracotta : theme.brandAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isAudioPlaylist
                      ? 'Lista de audios · ${tracks.length}'
                      : 'Nota de voz',
                  style:
                      RochyTypography.sansTitle(theme.inkPrimary, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isRecordingAudio) ...[
            ValueListenableBuilder(
              valueListenable: _liveRecording,
              builder: (context, meter, _) => Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                decoration: BoxDecoration(
                  color: theme.terracotta.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          _recordingPaused ? 'En pausa' : 'Grabando',
                          style: RochyTypography.sansTitle(theme.inkPrimary),
                        ),
                      ),
                      Text(
                        formatAudioTime(meter.elapsed),
                        style: RochyTypography.metadata(theme.inkPrimary)
                            .copyWith(fontFeatures: [
                          const FontFeature.tabularFigures()
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      height: 42,
                      child: CustomPaint(
                        painter: WaveformPainter(
                          samples: [
                            ...List.filled(
                                _meterBars - meter.levels.length, 0.0),
                            ...meter.levels,
                          ],
                          progress: 1,
                          isPlaying: false,
                          phase: 0,
                          activeColor: _recordingPaused
                              ? theme.inkSecondary
                              : theme.terracotta,
                          inactiveColor: theme.borderTint,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.icon(
                style: _isRecordingAudio
                    ? FilledButton.styleFrom(
                        backgroundColor: theme.terracotta,
                        foregroundColor: const Color(0xFFFAF7F2),
                      )
                    : null,
                onPressed: _audioBusy ? null : _toggleVoiceRecord,
                icon: Icon(
                    _isRecordingAudio ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(_isRecordingAudio
                    ? 'Detener'
                    : tracks.isEmpty
                        ? 'Grabar'
                        : _isAudioPlaylist
                            ? 'Grabar otro audio'
                            : 'Regrabar'),
              ),
              if (!_isRecordingAudio)
                OutlinedButton.icon(
                  onPressed: _audioBusy ? null : _importAudioFile,
                  icon: const Icon(Icons.audio_file_outlined),
                  label: const Text('Importar archivo'),
                ),
              if (_isRecordingAudio)
                OutlinedButton.icon(
                  onPressed: _audioBusy ? null : _toggleRecordingPause,
                  icon: Icon(_recordingPaused ? Icons.play_arrow : Icons.pause),
                  label: Text(_recordingPaused
                      ? 'Reanudar grabación'
                      : 'Pausar grabación'),
                ),
            ],
          ),
          if (_audioBusy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          if (tracks.isNotEmpty) ...[
            const SizedBox(height: 8),
            AudioPlaylistPlayer(
              tracks: tracks,
              theme: theme,
              latestTakeId: _latestTakeId,
              enabled: !_isRecordingAudio && !_audioBusy,
              onRename: _isAudioPlaylist ? _renameTrack : null,
              onTrim: !_isAudioPlaylist
                  ? null
                  : (track) {
                      final index = _audioTracks
                          .indexWhere((item) => item.id == track.id);
                      if (index >= 0) {
                        setState(() => _audioTracks[index] = track);
                      }
                    },
              onMove: _isAudioPlaylist
                  ? (from, to) => setState(() =>
                      _audioTracks.insert(to, _audioTracks.removeAt(from)))
                  : null,
              onRemove: _isAudioPlaylist
                  ? (index) => setState(() => _audioTracks.removeAt(index))
                  : null,
            ),
            if (!_isRecordingAudio &&
                !_audioBusy &&
                _isAudioPlaylist &&
                tracks.length > 1)
              _editorialSwitchTile(
                title: 'Pasar al siguiente automáticamente',
                value: _autoAdvanceAudio,
                theme: theme,
                onChanged: (value) => setState(() => _autoAdvanceAudio = value),
              ),
            if (!_isAudioPlaylist && !_isRecordingAudio && !_audioBusy)
              TextButton(
                onPressed: () => setState(() => _localAudioPath = ''),
                child: const Text('Quitar audio'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _paletteSwatchEditor(RochyThemeData theme) {
    final int safeIdx = _activePaletteIndex
        .clamp(0, math.max(0, _paletteHexes.length - 1))
        .toInt();
    final activeColor = Color(_paletteHexes[safeIdx]);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sectionLabel(
              'Colores de su paleta (toca un cuadro para editar)', theme),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              for (var i = 0; i < _paletteHexes.length; i++)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _activePaletteIndex = i);
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Color(_paletteHexes[i]),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: safeIdx == i
                                ? theme.brandAccent
                                : Colors.black.withValues(alpha: 0.16),
                            width: safeIdx == i ? 2.6 : 1.0,
                          ),
                          boxShadow: safeIdx == i
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: theme.brandAccent
                                        .withValues(alpha: 0.30),
                                    blurRadius: 8,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      if (safeIdx == i && _paletteHexes.length > 2)
                        Positioned(
                          top: -6,
                          right: -6,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              setState(() {
                                _paletteHexes.removeAt(i);
                                _activePaletteIndex = _activePaletteIndex.clamp(
                                    0, _paletteHexes.length - 1);
                              });
                            },
                            child: Container(
                              width: 19,
                              height: 19,
                              decoration: BoxDecoration(
                                color: theme.charcoal,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.2,
                                ),
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (_paletteHexes.length < 5)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() {
                      _paletteHexes.add(_paletteHexes[safeIdx]);
                      _activePaletteIndex = _paletteHexes.length - 1;
                    });
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.ivorySurface,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: theme.brandAccent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      color: theme.brandAccent,
                      size: 20,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.ivorySurface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: theme.borderTint),
            ),
            child: Listener(
              onPointerDown: (_) => _beginDraftGesture(),
              onPointerUp: (_) => _endDraftGesture(),
              onPointerCancel: (_) => _endDraftGesture(),
              child: RochyColorPickerBox(
                color: activeColor,
                theme: theme,
                squareHeight: 190,
                onColorChanged: (c) {
                  setState(() {
                    _paletteHexes[safeIdx] = c.toARGB32();
                  });
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _starRatingField({
    required String label,
    required int value,
    required RochyThemeData theme,
    required ValueChanged<int> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sectionLabel(label, theme),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: theme.ivorySurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.borderTint),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List<Widget>.generate(5, (i) {
                final star = i + 1;
                final filled = star <= value;
                return IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onChanged(star);
                  },
                  icon: Icon(
                    filled ? Icons.star_rounded : Icons.star_border_rounded,
                    color: filled
                        ? theme.terracotta
                        : theme.inkSecondary.withValues(alpha: 0.45),
                    size: 26,
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text, RochyThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text,
        style: RochyTypography.metadata(
          theme.inkSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController ctrl,
    String hint,
    RochyThemeData theme, {
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _sectionLabel(label, theme),
          TextField(
            controller: ctrl,
            maxLines: maxLines,
            decoration: InputDecoration(
              hintText: hint,
              filled: true,
              fillColor: theme.ivorySurface,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: theme.borderTint),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: theme.borderTint),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: theme.brandAccent, width: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorCircleAction extends StatelessWidget {
  const _EditorCircleAction({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.background,
    required this.borderColor,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final Color background;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: CircleBorder(side: BorderSide(color: borderColor)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 18, color: color),
          ),
        ),
      ),
    );
  }
}

class _StepTabPill extends StatelessWidget {
  const _StepTabPill({
    required this.label,
    required this.selected,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final RochyThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? theme.ivorySurface : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: RochyTypography.metadata(
                selected ? theme.brandAccent : theme.inkSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesignOption extends StatelessWidget {
  const _DesignOption({
    required this.theme,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.swatch,
    this.sampleStyle,
    this.tab = false,
  });

  final RochyThemeData theme;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? swatch;
  final TextStyle? sampleStyle;
  final bool tab;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: selected
            ? theme.brandAccent.withValues(alpha: .66)
            : tab
                ? Colors.transparent
                : theme.inkSecondary.withValues(alpha: .20),
      ),
    );
    final text = Text(
      label,
      textAlign: tab ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        color: theme.inkPrimary,
        fontSize: tab ? 12 : 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
    final mark = IconTheme(
      data: IconThemeData(
          size: 19, color: selected ? theme.brandAccent : theme.inkSecondary),
      child: sampleStyle != null
          ? SizedBox(
              width: 37,
              height: 34,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Aa', style: sampleStyle),
              ),
            )
          : swatch != null
              ? Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: theme.inkSecondary.withValues(alpha: .32)),
                  ),
                )
              : Icon(icon),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? theme.ivorySurface : Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          splashColor: theme.brandAccent.withValues(alpha: .12),
          highlightColor: theme.brandAccent.withValues(alpha: .07),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: tab ? 54 : 50),
            padding: EdgeInsets.symmetric(horizontal: tab ? 4 : 9, vertical: 6),
            child: tab
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [mark, const SizedBox(height: 3), text],
                  )
                : Row(
                    children: [
                      mark,
                      const SizedBox(width: 7),
                      Expanded(child: text),
                      if (selected)
                        Icon(Icons.check_rounded,
                            size: 15, color: theme.brandAccent),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _WarmChoicePill extends StatelessWidget {
  const _WarmChoicePill({
    required this.label,
    required this.selected,
    required this.theme,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final RochyThemeData theme;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? theme.brandAccent : theme.ivorySurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? theme.brandAccent : theme.borderTint,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(
                icon,
                size: 15,
                color: selected ? const Color(0xFFFAF7F2) : theme.inkPrimary,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RochyTypography.metadata(
                  selected ? const Color(0xFFFAF7F2) : theme.inkPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WarmActionTile extends StatelessWidget {
  const _WarmActionTile({
    required this.icon,
    required this.label,
    required this.theme,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final RochyThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: theme.ivorySurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: theme.brandAccent.withValues(alpha: 0.30),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 18, color: theme.brandAccent),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RochyTypography.sansTitle(
                  theme.inkPrimary,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
