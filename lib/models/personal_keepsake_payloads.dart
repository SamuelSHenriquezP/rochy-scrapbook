part of 'bento_node.dart';

/// Entrada individual del Botiquín Emocional ("Cuando esté triste / estresada / feliz").
@immutable
class ComfortKitEntry {
  const ComfortKitEntry({
    required this.moodLabel,
    required this.whatHelps,
    this.emoji = '🤍',
  });

  final String moodLabel;
  final String whatHelps;
  final String emoji;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'moodLabel': moodLabel,
        'whatHelps': whatHelps,
        'emoji': emoji,
      };

  factory ComfortKitEntry.fromJson(Map<String, dynamic> json) =>
      ComfortKitEntry(
        moodLabel: json['moodLabel'] as String? ?? '',
        whatHelps: json['whatHelps'] as String? ?? '',
        emoji: json['emoji'] as String? ?? '🤍',
      );
}

@immutable
class ComfortKitPayload extends BentoPayload {
  const ComfortKitPayload({
    required this.title,
    this.entries = const <ComfortKitEntry>[],
  });

  final String title;
  final List<ComfortKitEntry> entries;

  ComfortKitPayload copyWith({
    String? title,
    List<ComfortKitEntry>? entries,
  }) =>
      ComfortKitPayload(
        title: title ?? this.title,
        entries: entries ?? this.entries,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory ComfortKitPayload.fromJson(Map<String, dynamic> json) =>
      ComfortKitPayload(
        title: json['title'] as String? ?? 'Botiquín emocional',
        entries: (json['entries'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => ComfortKitEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// Ficha de esencia ("Manual de ella / él": flor, café, perfume, película confort...).
@immutable
class HerManualEntry {
  const HerManualEntry({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'label': label,
        'value': value,
      };

  factory HerManualEntry.fromJson(Map<String, dynamic> json) => HerManualEntry(
        label: json['label'] as String? ?? '',
        value: json['value'] as String? ?? '',
      );
}

@immutable
class HerManualPayload extends BentoPayload {
  const HerManualPayload({
    required this.title,
    this.entries = const <HerManualEntry>[],
  });

  final String title;
  final List<HerManualEntry> entries;

  HerManualPayload copyWith({
    String? title,
    List<HerManualEntry>? entries,
  }) =>
      HerManualPayload(
        title: title ?? this.title,
        entries: entries ?? this.entries,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory HerManualPayload.fromJson(Map<String, dynamic> json) =>
      HerManualPayload(
        title: json['title'] as String? ?? 'Manual de esencia',
        entries: (json['entries'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => HerManualEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// Pequeño hallazgo diario que recordó a la pareja.
@immutable
class RemindsMeItem {
  const RemindsMeItem({
    required this.note,
    this.imageUrl = '',
    this.dateLabel = '',
  });

  final String note;
  final String imageUrl;
  final String dateLabel;

  RemindsMeItem copyWith({
    String? note,
    String? imageUrl,
    String? dateLabel,
  }) =>
      RemindsMeItem(
        note: note ?? this.note,
        imageUrl: imageUrl ?? this.imageUrl,
        dateLabel: dateLabel ?? this.dateLabel,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'note': note,
        if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
        if (dateLabel.isNotEmpty) 'dateLabel': dateLabel,
      };

  factory RemindsMeItem.fromJson(Map<String, dynamic> json) => RemindsMeItem(
        note: json['note'] as String? ?? '',
        imageUrl: json['imageUrl'] as String? ?? '',
        dateLabel: json['dateLabel'] as String? ?? '',
      );
}

@immutable
class RemindsMeOfYouPayload extends BentoPayload {
  const RemindsMeOfYouPayload({
    required this.title,
    this.items = const <RemindsMeItem>[],
  });

  final String title;
  final List<RemindsMeItem> items;

  RemindsMeOfYouPayload copyWith({
    String? title,
    List<RemindsMeItem>? items,
  }) =>
      RemindsMeOfYouPayload(
        title: title ?? this.title,
        items: items ?? this.items,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'items': items.map((e) => e.toJson()).toList(),
      };

  factory RemindsMeOfYouPayload.fromJson(Map<String, dynamic> json) =>
      RemindsMeOfYouPayload(
        title: json['title'] as String? ?? 'Me recordó a ti',
        items: (json['items'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => RemindsMeItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// Entrada del Diccionario Nuestro (apodo o chiste interno + significado + origen).
@immutable
class DictionaryEntry {
  const DictionaryEntry({
    required this.term,
    required this.meaning,
    this.origin = '',
  });

  final String term;
  final String meaning;
  final String origin;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'term': term,
        'meaning': meaning,
        if (origin.isNotEmpty) 'origin': origin,
      };

  factory DictionaryEntry.fromJson(Map<String, dynamic> json) =>
      DictionaryEntry(
        term: json['term'] as String? ?? '',
        meaning: json['meaning'] as String? ?? '',
        origin: json['origin'] as String? ?? '',
      );
}

@immutable
class OurDictionaryPayload extends BentoPayload {
  const OurDictionaryPayload({
    required this.title,
    this.entries = const <DictionaryEntry>[],
  });

  final String title;
  final List<DictionaryEntry> entries;

  OurDictionaryPayload copyWith({
    String? title,
    List<DictionaryEntry>? entries,
  }) =>
      OurDictionaryPayload(
        title: title ?? this.title,
        entries: entries ?? this.entries,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory OurDictionaryPayload.fromJson(Map<String, dynamic> json) =>
      OurDictionaryPayload(
        title: json['title'] as String? ?? 'Diccionario nuestro',
        entries: (json['entries'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((e) => DictionaryEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// Meta o sueño de la Bucket List juntos.
@immutable
class BucketGoalItem {
  const BucketGoalItem({
    required this.id,
    required this.text,
    this.stage = 'Pronto',
    this.isDone = false,
    this.photoUrl = '',
  });

  final String id;
  final String text;
  final String stage;
  final bool isDone;
  final String photoUrl;

  BucketGoalItem copyWith({
    String? id,
    String? text,
    String? stage,
    bool? isDone,
    String? photoUrl,
  }) =>
      BucketGoalItem(
        id: id ?? this.id,
        text: text ?? this.text,
        stage: stage ?? this.stage,
        isDone: isDone ?? this.isDone,
        photoUrl: photoUrl ?? this.photoUrl,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'text': text,
        'stage': stage,
        'isDone': isDone,
        if (photoUrl.isNotEmpty) 'photoUrl': photoUrl,
      };

  factory BucketGoalItem.fromJson(Map<String, dynamic> json) => BucketGoalItem(
        id: json['id'] as String? ?? '',
        text: json['text'] as String? ?? '',
        stage: json['stage'] as String? ?? 'Pronto',
        isDone: json['isDone'] as bool? ?? false,
        photoUrl: json['photoUrl'] as String? ?? '',
      );
}

@immutable
class BucketListPayload extends BentoPayload {
  const BucketListPayload({
    required this.title,
    this.goals = const <BucketGoalItem>[],
  });

  final String title;
  final List<BucketGoalItem> goals;

  BucketListPayload copyWith({
    String? title,
    List<BucketGoalItem>? goals,
  }) =>
      BucketListPayload(
        title: title ?? this.title,
        goals: goals ?? this.goals,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'goals': goals.map((g) => g.toJson()).toList(),
      };

  factory BucketListPayload.fromJson(Map<String, dynamic> json) =>
      BucketListPayload(
        title: json['title'] as String? ?? 'Sueños juntos',
        goals: (json['goals'] as List<dynamic>? ?? const <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((g) => BucketGoalItem.fromJson(Map<String, dynamic>.from(g)))
            .toList(),
      );
}

/// Tarro de razones ("1 razón aleatoria al tocar").
@immutable
class ReasonJarPayload extends BentoPayload {
  const ReasonJarPayload({
    required this.title,
    this.reasons = const <String>[],
  });

  final String title;
  final List<String> reasons;

  ReasonJarPayload copyWith({
    String? title,
    List<String>? reasons,
  }) =>
      ReasonJarPayload(
        title: title ?? this.title,
        reasons: reasons ?? this.reasons,
      );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'reasons': reasons,
      };

  factory ReasonJarPayload.fromJson(Map<String, dynamic> json) =>
      ReasonJarPayload(
        title: json['title'] as String? ?? 'Tarro de razones',
        reasons: (json['reasons'] as List<dynamic>? ?? const <dynamic>[])
            .map((e) => e.toString())
            .where((e) => e.trim().isNotEmpty)
            .toList(),
      );
}
