/// Ugrađeni šabloni projekata. Zadatak: naslov, rok u danima od početka
/// projekta (ili null) i prioritet (0 nizak do 3 hitno).
class ProjectTemplate {
  const ProjectTemplate({
    required this.id,
    required this.name,
    required this.tasks,
    this.color = 0xFF5C6BC0,
    this.emoji = '📋',
  });

  final String id;
  final String emoji;
  final Map<String, String> name;
  final List<TemplateTask> tasks;
  final int color;

  String nameIn(String lang) => name[lang] ?? name['en']!;
}

class TemplateTask {
  const TemplateTask(this.bs, this.en, {this.day, this.priority = 1});

  final String bs;
  final String en;
  final int? day;
  final int priority;

  Map<String, dynamic> toMap(String lang) => {'title': lang == 'bs' ? bs : en, 'offsetDays': day, 'priority': priority};
}

const builtInTemplates = [
  ProjectTemplate(
    id: 'audit',
    emoji: '📋',
    name: {'bs': 'Priprema audita', 'en': 'Audit preparation'},
    color: 0xFF3949AB,
    tasks: [
      TemplateTask('Pregledati nalaze s prethodnog audita', 'Review findings from the last audit', day: 0, priority: 2),
      TemplateTask('Ažurirati procedure i obrasce', 'Update procedures and forms', day: 5, priority: 2),
      TemplateTask('Provjeriti zapise o obuci osoblja', 'Check staff training records', day: 7),
      TemplateTask('Provjeriti umjeravanje opreme', 'Check equipment calibration', day: 7),
      TemplateTask('Interna provjera', 'Internal audit', day: 10, priority: 2),
      TemplateTask('Zatvoriti korektivne akcije', 'Close corrective actions', day: 14, priority: 3),
      TemplateTask('Pripremiti dokaze za ocjenitelje', 'Prepare evidence for assessors', day: 18, priority: 2),
    ],
  ),
  ProjectTemplate(
    id: 'meeting',
    emoji: '🗓️',
    name: {'bs': 'Sedmični sastanak', 'en': 'Weekly meeting'},
    color: 0xFF0E7C66,
    tasks: [
      TemplateTask('Poslati dnevni red', 'Send the agenda', day: 0),
      TemplateTask('Prikupiti izvještaje članova', 'Collect updates from members', day: 1),
      TemplateTask('Održati sastanak', 'Hold the meeting', day: 2, priority: 2),
      TemplateTask('Poslati zapisnik i zaduženja', 'Send minutes and action items', day: 3),
    ],
  ),
  ProjectTemplate(
    id: 'event',
    emoji: '🎉',
    name: {'bs': 'Organizacija događaja', 'en': 'Event planning'},
    color: 0xFFF4511E,
    tasks: [
      TemplateTask('Odrediti datum i budžet', 'Set the date and budget', day: 0, priority: 2),
      TemplateTask('Rezervisati prostor', 'Book the venue', day: 3, priority: 2),
      TemplateTask('Napraviti listu gostiju', 'Make the guest list', day: 5),
      TemplateTask('Poslati pozivnice', 'Send invitations', day: 10),
      TemplateTask('Dogovoriti hranu i piće', 'Arrange food and drinks', day: 14),
      TemplateTask('Završne pripreme', 'Final preparations', day: 20, priority: 2),
    ],
  ),
  ProjectTemplate(
    id: 'move',
    emoji: '📦',
    name: {'bs': 'Selidba', 'en': 'Moving house'},
    color: 0xFF8E24AA,
    tasks: [
      TemplateTask('Napraviti plan i budžet selidbe', 'Plan and budget the move', day: 0),
      TemplateTask('Nabaviti kutije', 'Get boxes', day: 3),
      TemplateTask('Prijaviti promjenu adrese', 'Register the change of address', day: 7, priority: 2),
      TemplateTask('Prebaciti struju, vodu i internet', 'Transfer utilities and internet', day: 10, priority: 2),
      TemplateTask('Spakovati stvari po sobama', 'Pack room by room', day: 14),
      TemplateTask('Dan selidbe', 'Moving day', day: 21, priority: 3),
    ],
  ),
  ProjectTemplate(
    id: 'study',
    emoji: '📚',
    name: {'bs': 'Priprema ispita', 'en': 'Exam preparation'},
    color: 0xFF00838F,
    tasks: [
      TemplateTask('Skupiti literaturu i bilješke', 'Gather books and notes', day: 0),
      TemplateTask('Napraviti plan učenja', 'Make a study plan', day: 1, priority: 2),
      TemplateTask('Proći prvu polovinu gradiva', 'Cover the first half of the material', day: 7),
      TemplateTask('Proći drugu polovinu gradiva', 'Cover the second half', day: 14),
      TemplateTask('Riješiti stare ispite', 'Solve past exams', day: 18, priority: 2),
      TemplateTask('Ponavljanje', 'Final review', day: 20, priority: 2),
    ],
  ),
];
