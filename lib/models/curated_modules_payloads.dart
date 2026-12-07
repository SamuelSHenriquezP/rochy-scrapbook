part of 'bento_node.dart';

/// 1. Proyecto o actividad que quieren aprender o hacer juntos.
@immutable
class TogetherProjectItem {
  const TogetherProjectItem({
    required this.id,
    required this.title,
    this.eagerness = 4,
    this.isDone = false,
    this.photoUrl = '',
  });

  final String id;
  final String title;
  final int eagerness; // 1..5
  final bool isDone;
  final String photoUrl;

  TogetherProjectItem copyWith({
    String? id,
    String? title,
    int? eagerness,
    bool? isDone,
    String? photoUrl,
  }) =>
      TogetherProjectItem(
        id: id ?? this.id,
        title: title ?? this.title,
        eagerness: eagerness ?? this.eagerness,
        isDone: isDone ?? this.isDone,
        photoUrl: photoUrl ?? this.photoUrl,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'eagerness': eagerness,
        'isDone': isDone,
        if (photoUrl.isNotEmpty) 'photoUrl': photoUrl,
      };

  factory TogetherProjectItem.fromJson(Map<String, dynamic> json) =>
      TogetherProjectItem(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        eagerness: ((json['eagerness'] as num?)?.toInt() ?? 4).clamp(1, 5),
        isDone: json['isDone'] as bool? ?? false,
        photoUrl: json['photoUrl'] as String? ?? '',
      );
}

@immutable
class TogetherProjectsPayload extends BentoPayload {
  const TogetherProjectsPayload({
    required this.title,
    this.items = const <TogetherProjectItem>[],
  });

  final String title;
  final List<TogetherProjectItem> items;

  TogetherProjectsPayload copyWith({
    String? title,
    List<TogetherProjectItem>? items,
  }) =>
      TogetherProjectsPayload(
        title: title ?? this.title,
        items: items ?? this.items,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory TogetherProjectsPayload.fromJson(Map<String, dynamic> json) =>
      TogetherProjectsPayload(
        title: json['title'] as String? ?? 'Aprender & Hacer juntos',
        items: (json['items'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (e) => TogetherProjectItem.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList(),
      );
}

/// 2. Lista compartida de libros / películas / series con estado (todo, watching, done).
@immutable
class WatchReadEntry {
  const WatchReadEntry({
    required this.id,
    required this.title,
    this.kind = 'movie', // 'movie' | 'book' | 'series'
    this.status = 'todo', // 'todo' | 'watching' | 'done'
    this.note = '',
  });

  final String id;
  final String title;
  final String kind;
  final String status;
  final String note;

  WatchReadEntry copyWith({
    String? id,
    String? title,
    String? kind,
    String? status,
    String? note,
  }) =>
      WatchReadEntry(
        id: id ?? this.id,
        title: title ?? this.title,
        kind: kind ?? this.kind,
        status: status ?? this.status,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'kind': kind,
        'status': status,
        if (note.isNotEmpty) 'note': note,
      };

  factory WatchReadEntry.fromJson(Map<String, dynamic> json) => WatchReadEntry(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        kind: json['kind'] as String? ?? 'movie',
        status: json['status'] as String? ?? 'todo',
        note: json['note'] as String? ?? '',
      );
}

@immutable
class WatchReadListPayload extends BentoPayload {
  const WatchReadListPayload({
    required this.title,
    this.entries = const <WatchReadEntry>[],
  });

  final String title;
  final List<WatchReadEntry> entries;

  WatchReadListPayload copyWith({
    String? title,
    List<WatchReadEntry>? entries,
  }) =>
      WatchReadListPayload(
        title: title ?? this.title,
        entries: entries ?? this.entries,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory WatchReadListPayload.fromJson(Map<String, dynamic> json) =>
      WatchReadListPayload(
        title: json['title'] as String? ?? 'Por ver & Leer juntos',
        entries: (json['entries'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => WatchReadEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// 3. Moodboard de nuestra futura casa por ambiente.
@immutable
class DreamHomeIdea {
  const DreamHomeIdea({
    required this.room,
    required this.idea,
    this.imageUrl = '',
  });

  final String room;
  final String idea;
  final String imageUrl;

  DreamHomeIdea copyWith({
    String? room,
    String? idea,
    String? imageUrl,
  }) =>
      DreamHomeIdea(
        room: room ?? this.room,
        idea: idea ?? this.idea,
        imageUrl: imageUrl ?? this.imageUrl,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'room': room,
        'idea': idea,
        if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
      };

  factory DreamHomeIdea.fromJson(Map<String, dynamic> json) => DreamHomeIdea(
        room: json['room'] as String? ?? 'Sala',
        idea: json['idea'] as String? ?? '',
        imageUrl: json['imageUrl'] as String? ?? '',
      );
}

@immutable
class DreamHomePayload extends BentoPayload {
  const DreamHomePayload({
    required this.title,
    this.ideas = const <DreamHomeIdea>[],
  });

  final String title;
  final List<DreamHomeIdea> ideas;

  DreamHomePayload copyWith({
    String? title,
    List<DreamHomeIdea>? ideas,
  }) =>
      DreamHomePayload(
        title: title ?? this.title,
        ideas: ideas ?? this.ideas,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'ideas': ideas.map((e) => e.toJson()).toList(),
      };

  factory DreamHomePayload.fromJson(Map<String, dynamic> json) =>
      DreamHomePayload(
        title: json['title'] as String? ?? 'Nuestra futura casa',
        ideas: (json['ideas'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => DreamHomeIdea.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// 4. No olvidar / Alergias / Cosas que no le gustan.
@immutable
class CareNoteItem {
  const CareNoteItem({
    required this.category, // 'dislike' | 'allergy' | 'remember'
    required this.text,
  });

  final String category;
  final String text;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'category': category,
        'text': text,
      };

  factory CareNoteItem.fromJson(Map<String, dynamic> json) => CareNoteItem(
        category: json['category'] as String? ?? 'remember',
        text: json['text'] as String? ?? '',
      );
}

@immutable
class CareNotesPayload extends BentoPayload {
  const CareNotesPayload({
    required this.title,
    this.items = const <CareNoteItem>[],
  });

  final String title;
  final List<CareNoteItem> items;

  CareNotesPayload copyWith({
    String? title,
    List<CareNoteItem>? items,
  }) =>
      CareNotesPayload(
        title: title ?? this.title,
        items: items ?? this.items,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory CareNotesPayload.fromJson(Map<String, dynamic> json) =>
      CareNotesPayload(
        title: json['title'] as String? ?? 'No olvidar & Cuidados',
        items: (json['items'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => CareNoteItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// 5. Guía de sus flores y plantas favoritas.
@immutable
class HerFlowersPayload extends BentoPayload {
  const HerFlowersPayload({
    required this.title,
    this.favoriteFlowers = const <String>[],
    this.preferredColors = '',
    this.floristNote = '',
    this.imageUrl = '',
  });

  final String title;
  final List<String> favoriteFlowers;
  final String preferredColors;
  final String floristNote;
  final String imageUrl;

  HerFlowersPayload copyWith({
    String? title,
    List<String>? favoriteFlowers,
    String? preferredColors,
    String? floristNote,
    String? imageUrl,
  }) =>
      HerFlowersPayload(
        title: title ?? this.title,
        favoriteFlowers: favoriteFlowers ?? this.favoriteFlowers,
        preferredColors: preferredColors ?? this.preferredColors,
        floristNote: floristNote ?? this.floristNote,
        imageUrl: imageUrl ?? this.imageUrl,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'favoriteFlowers': favoriteFlowers,
        'preferredColors': preferredColors,
        'floristNote': floristNote,
        if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
      };

  factory HerFlowersPayload.fromJson(Map<String, dynamic> json) =>
      HerFlowersPayload(
        title: json['title'] as String? ?? 'Sus flores favoritas',
        favoriteFlowers:
            (json['favoriteFlowers'] as List<dynamic>? ?? const <dynamic>[])
                .map((e) => e.toString())
                .where((e) => e.trim().isNotEmpty)
                .toList(),
        preferredColors: json['preferredColors'] as String? ?? '',
        floristNote: json['floristNote'] as String? ?? '',
        imageUrl: json['imageUrl'] as String? ?? '',
      );
}

/// 6. Calendario de ciclos / cuidado y mimos.
@immutable
class CareCyclePayload extends BentoPayload {
  const CareCyclePayload({
    required this.title,
    required this.lastStartDate,
    this.cycleLengthDays = 28,
    this.periodDays = 5,
    this.comfortCravings = const <String>[],
    this.careNote = '',
  });

  final String title;
  final DateTime lastStartDate;
  final int cycleLengthDays;
  final int periodDays;
  final List<String> comfortCravings;
  final String careNote;

  CareCyclePayload copyWith({
    String? title,
    DateTime? lastStartDate,
    int? cycleLengthDays,
    int? periodDays,
    List<String>? comfortCravings,
    String? careNote,
  }) =>
      CareCyclePayload(
        title: title ?? this.title,
        lastStartDate: lastStartDate ?? this.lastStartDate,
        cycleLengthDays: cycleLengthDays ?? this.cycleLengthDays,
        periodDays: periodDays ?? this.periodDays,
        comfortCravings: comfortCravings ?? this.comfortCravings,
        careNote: careNote ?? this.careNote,
      );

  int get currentCycleDay {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(
      lastStartDate.year,
      lastStartDate.month,
      lastStartDate.day,
    );
    final diff = today.difference(start).inDays;
    final len = cycleLengthDays.clamp(20, 45);
    if (diff < 0) return 1;
    return (diff % len) + 1;
  }

  int get daysUntilNext {
    final len = cycleLengthDays.clamp(20, 45);
    return (len - currentCycleDay + 1).clamp(0, len);
  }

  String get gentlePhaseLabel {
    final day = currentCycleDay;
    if (day <= periodDays) return 'Días de mimos y calorcito';
    if (daysUntilNext <= 4) return 'Se acerca · paciencia y antojos';
    if (day >= 12 && day <= 17) return 'Energía alta y luminosa';
    return 'Días tranquilos';
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'lastStartDate': lastStartDate.toIso8601String(),
        'cycleLengthDays': cycleLengthDays,
        'periodDays': periodDays,
        'comfortCravings': comfortCravings,
        'careNote': careNote,
      };

  factory CareCyclePayload.fromJson(Map<String, dynamic> json) =>
      CareCyclePayload(
        title: json['title'] as String? ?? 'Cuidado & Mimos',
        lastStartDate:
            DateTime.tryParse(json['lastStartDate'] as String? ?? '') ??
                DateTime.now(),
        cycleLengthDays:
            ((json['cycleLengthDays'] as num?)?.toInt() ?? 28).clamp(20, 45),
        periodDays: ((json['periodDays'] as num?)?.toInt() ?? 5).clamp(2, 10),
        comfortCravings:
            (json['comfortCravings'] as List<dynamic>? ?? const <dynamic>[])
                .map((e) => e.toString())
                .where((e) => e.trim().isNotEmpty)
                .toList(),
        careNote: json['careNote'] as String? ?? '',
      );
}

/// 7. Sueños y metas personales de ella (para apoyarla).
@immutable
class PersonalDreamItem {
  const PersonalDreamItem({
    required this.id,
    required this.dream,
    this.howToSupport = '',
    this.isAchieved = false,
  });

  final String id;
  final String dream;
  final String howToSupport;
  final bool isAchieved;

  PersonalDreamItem copyWith({
    String? id,
    String? dream,
    String? howToSupport,
    bool? isAchieved,
  }) =>
      PersonalDreamItem(
        id: id ?? this.id,
        dream: dream ?? this.dream,
        howToSupport: howToSupport ?? this.howToSupport,
        isAchieved: isAchieved ?? this.isAchieved,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'dream': dream,
        if (howToSupport.isNotEmpty) 'howToSupport': howToSupport,
        'isAchieved': isAchieved,
      };

  factory PersonalDreamItem.fromJson(Map<String, dynamic> json) =>
      PersonalDreamItem(
        id: json['id'] as String? ?? '',
        dream: json['dream'] as String? ?? '',
        howToSupport: json['howToSupport'] as String? ?? '',
        isAchieved: json['isAchieved'] as bool? ?? false,
      );
}

@immutable
class HerDreamsPayload extends BentoPayload {
  const HerDreamsPayload({
    required this.title,
    this.dreams = const <PersonalDreamItem>[],
  });

  final String title;
  final List<PersonalDreamItem> dreams;

  HerDreamsPayload copyWith({
    String? title,
    List<PersonalDreamItem>? dreams,
  }) =>
      HerDreamsPayload(
        title: title ?? this.title,
        dreams: dreams ?? this.dreams,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'dreams': dreams.map((e) => e.toJson()).toList(),
      };

  factory HerDreamsPayload.fromJson(Map<String, dynamic> json) =>
      HerDreamsPayload(
        title: json['title'] as String? ?? 'Sus sueños personales',
        dreams: (json['dreams'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (e) => PersonalDreamItem.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList(),
      );
}

/// 8. Muro de logros y orgullo.
@immutable
class ProudMomentEntry {
  const ProudMomentEntry({
    required this.title,
    this.dateLabel = '',
    this.note = '',
    this.imageUrl = '',
  });

  final String title;
  final String dateLabel;
  final String note;
  final String imageUrl;

  ProudMomentEntry copyWith({
    String? title,
    String? dateLabel,
    String? note,
    String? imageUrl,
  }) =>
      ProudMomentEntry(
        title: title ?? this.title,
        dateLabel: dateLabel ?? this.dateLabel,
        note: note ?? this.note,
        imageUrl: imageUrl ?? this.imageUrl,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        if (dateLabel.isNotEmpty) 'dateLabel': dateLabel,
        if (note.isNotEmpty) 'note': note,
        if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
      };

  factory ProudMomentEntry.fromJson(Map<String, dynamic> json) =>
      ProudMomentEntry(
        title: json['title'] as String? ?? '',
        dateLabel: json['dateLabel'] as String? ?? '',
        note: json['note'] as String? ?? '',
        imageUrl: json['imageUrl'] as String? ?? '',
      );
}

@immutable
class ProudMomentsPayload extends BentoPayload {
  const ProudMomentsPayload({
    required this.title,
    this.entries = const <ProudMomentEntry>[],
  });

  final String title;
  final List<ProudMomentEntry> entries;

  ProudMomentsPayload copyWith({
    String? title,
    List<ProudMomentEntry>? entries,
  }) =>
      ProudMomentsPayload(
        title: title ?? this.title,
        entries: entries ?? this.entries,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory ProudMomentsPayload.fromJson(Map<String, dynamic> json) =>
      ProudMomentsPayload(
        title: json['title'] as String? ?? 'Muro de orgullo',
        entries: (json['entries'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (e) => ProudMomentEntry.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList(),
      );
}

/// 9. Subrayados de libros (citas literarias con libro, autor y página).
@immutable
class BookHighlightEntry {
  const BookHighlightEntry({
    required this.quote,
    required this.bookTitle,
    this.author = '',
    this.page = '',
  });

  final String quote;
  final String bookTitle;
  final String author;
  final String page;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'quote': quote,
        'bookTitle': bookTitle,
        if (author.isNotEmpty) 'author': author,
        if (page.isNotEmpty) 'page': page,
      };

  factory BookHighlightEntry.fromJson(Map<String, dynamic> json) =>
      BookHighlightEntry(
        quote: json['quote'] as String? ?? '',
        bookTitle: json['bookTitle'] as String? ?? '',
        author: json['author'] as String? ?? '',
        page: json['page'] as String? ?? '',
      );
}

@immutable
class BookHighlightsPayload extends BentoPayload {
  const BookHighlightsPayload({
    required this.title,
    this.entries = const <BookHighlightEntry>[],
  });

  final String title;
  final List<BookHighlightEntry> entries;

  BookHighlightsPayload copyWith({
    String? title,
    List<BookHighlightEntry>? entries,
  }) =>
      BookHighlightsPayload(
        title: title ?? this.title,
        entries: entries ?? this.entries,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory BookHighlightsPayload.fromJson(Map<String, dynamic> json) =>
      BookHighlightsPayload(
        title: json['title'] as String? ?? 'Subrayados de libros',
        entries: (json['entries'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (e) => BookHighlightEntry.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList(),
      );
}
