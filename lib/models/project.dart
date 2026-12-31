import 'package:cloud_firestore/cloud_firestore.dart';

enum MemberRole { owner, admin, member }

/// Vrsta vlastitog polja projekta.
enum FieldType { text, number, select }

/// Sekcija grupiše zadatke unutar projekta (na ploči je to jedna kolona).
class Section {
  const Section({required this.id, required this.name});

  final String id;
  final String name;

  factory Section.fromMap(Map<String, dynamic> m) =>
      Section(id: (m['id'] ?? '').toString(), name: (m['name'] ?? '').toString());

  Map<String, dynamic> toMap() => {'id': id, 'name': name};
}

/// Polje koje korisnik sam doda projektu (npr. "Budžet", "Klijent").
class CustomField {
  const CustomField({required this.id, required this.name, this.type = FieldType.text, this.options = const []});

  final String id;
  final String name;
  final FieldType type;

  /// Ponuđene vrijednosti za [FieldType.select].
  final List<String> options;

  factory CustomField.fromMap(Map<String, dynamic> m) => CustomField(
    id: (m['id'] ?? '').toString(),
    name: (m['name'] ?? '').toString(),
    type: FieldType.values.firstWhere((t) => t.name == m['type'], orElse: () => FieldType.text),
    options: List<String>.from(m['options'] ?? const []),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'type': type.name,
    if (type == FieldType.select) 'options': options,
  };
}

/// Projekat: lista zadataka koja je lična ili podijeljena s pozvanim članovima.
///
/// Svaki korisnik ima i jedan poseban projekat, Inbox, za zadatke bez projekta.
///
/// Spremanje: kolekcija `spaces`. Naziv kolekcije i vrijednosti polja `type`
/// ('personal' za Inbox, 'group' za projekat) ostali su iz ranije verzije,
/// da postojeći podaci i sigurnosna pravila rade bez prebacivanja.
class Project {
  const Project({
    required this.id,
    required this.name,
    required this.isInbox,
    required this.ownerId,
    required this.memberIds,
    required this.roles,
    required this.memberNames,
    this.emoji = '',
    this.inviteCode,
    this.colorValue = defaultColor,
    this.sections = const [],
    this.fields = const [],
    this.hasSections = false,
    this.taskCount,
    this.doneCount = 0,
    this.createdAt,
    this.synced = true,
  });

  static const defaultColor = 0xFF0E7C66;

  final String id;
  final String name;
  final bool isInbox;
  final String emoji;
  final String ownerId;
  final List<String> memberIds;
  final Map<String, MemberRole> roles;
  final Map<String, String> memberNames;
  final String? inviteCode;
  final int colorValue;
  final List<Section> sections;
  final List<CustomField> fields;

  /// Dokument već ima polje `sections` (nije iz ranije verzije).
  final bool hasSections;

  /// Brojači zadataka; null kod projekata iz ranije verzije koji ih nemaju.
  final int? taskCount;
  final int doneCount;
  final DateTime? createdAt;

  /// Server je potvrdio projekat. Novi projekat je prvo samo lokalno, pa se
  /// njegovi zadaci prate tek kad postoji i na serveru.
  final bool synced;

  bool get isShared => memberIds.length > 1;

  double get progress {
    final total = taskCount ?? 0;
    if (total <= 0) return 0;
    return (doneCount / total).clamp(0.0, 1.0).toDouble();
  }

  MemberRole roleOf(String uid) => roles[uid] ?? MemberRole.member;

  bool canManage(String uid) {
    final r = roleOf(uid);
    return memberIds.contains(uid) && (r == MemberRole.owner || r == MemberRole.admin);
  }

  String nameOf(String uid) => memberNames[uid] ?? '?';

  Section? sectionById(String? id) {
    if (id == null) return null;
    for (final s in sections) {
      if (s.id == id) return s;
    }
    return null;
  }

  factory Project.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawRoles = (d['roles'] as Map?)?.cast<String, dynamic>() ?? const {};
    final createdAt = d['createdAt'];
    List<Map<String, dynamic>> maps(Object? v) => [
      for (final m in (v as List?) ?? const [])
        if (m is Map) m.cast<String, dynamic>(),
    ];
    return Project(
      id: doc.id,
      name: (d['name'] ?? '').toString(),
      isInbox: d['type'] == 'personal',
      // Inbox ima svoju ikonu, bez emojija.
      emoji: d['type'] == 'personal' ? '' : (d['emoji'] ?? '').toString(),
      ownerId: (d['ownerId'] ?? '').toString(),
      memberIds: List<String>.from(d['memberIds'] ?? const []),
      roles: rawRoles.map(
        (k, v) => MapEntry(k, MemberRole.values.firstWhere((r) => r.name == v, orElse: () => MemberRole.member)),
      ),
      memberNames: ((d['memberNames'] as Map?) ?? const {}).map((k, v) => MapEntry(k.toString(), v.toString())),
      inviteCode: d['inviteCode'] as String?,
      colorValue: (d['color'] as num?)?.toInt() ?? defaultColor,
      sections: maps(d['sections']).map(Section.fromMap).toList(),
      fields: maps(d['fields']).map(CustomField.fromMap).toList(),
      hasSections: d.containsKey('sections'),
      taskCount: (d['taskCount'] as num?)?.toInt(),
      doneCount: (d['doneCount'] as num?)?.toInt() ?? 0,
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
      synced: !doc.metadata.hasPendingWrites,
    );
  }
}
