/// Priprema za Premium (model B): plan korisnika i popis funkcija.
///
/// Sve funkcije su trenutno besplatne ([Premium.isLocked] uvijek vraća
/// false). Kad se uvede pretplata preko Google Playa, plan postavlja server
/// (polje `plan` na profilu, koje korisnik ne može sam mijenjati prema
/// pravilima baze), a ovdje se samo odluči šta je zaključano.
enum Plan { free, premium }

enum Feature { themes, rewards, advancedStats, calendarExport, customFields, unlimitedSharedProjects }

class Premium {
  Premium._();

  static Plan planOf(Map<String, dynamic> profile) => profile['plan'] == 'premium' ? Plan.premium : Plan.free;

  /// Funkcije koje bi bile dio Premiuma kad se pretplata uključi.
  static const premiumFeatures = <Feature>{};

  static bool isLocked(Plan plan, Feature f) => plan == Plan.free && premiumFeatures.contains(f);
}
