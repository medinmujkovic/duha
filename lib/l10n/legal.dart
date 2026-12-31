/// Pravni tekstovi aplikacije: politika privatnosti i uslovi korištenja.
///
/// Tekst opisuje kako aplikacija stvarno radi (Firebase prijava i baza,
/// lokalni podsjetnici, bez reklama i analitike). Prije objave na Google
/// Play treba upisati kontakt i provjeriti tekst (vidi README).
class Legal {
  Legal._();

  /// Kontakt za pitanja o privatnosti. Upisati prije objave.
  static const contactEmail = 'POPUNITI_KONTAKT_EMAIL';

  /// Datum zadnje izmjene tekstova.
  static const updated = '31.12.2026.';

  static List<(String, String)> privacy(String lang) => lang == 'bs' ? _privacyBs : _privacyEn;
  static List<(String, String)> terms(String lang) => lang == 'bs' ? _termsBs : _termsEn;

  static const _privacyBs = [
    (
      'Ko smo',
      'Duha je besplatna aplikacija za zadatke, navike i zajedničke projekte. Za pitanja o privatnosti pišite na $contactEmail.',
    ),
    (
      'Koje podatke čuvamo',
      'Ime i e-mail adresu naloga (ili podatke Google naloga kojim se prijavite) i sadržaj koji sami unesete: zadatke, opise, komentare, poruke, navike, ciljeve, projekte i postavke.',
    ),
    (
      'Gdje se podaci čuvaju',
      'Prijava i podaci se čuvaju u servisu Google Firebase (Firebase Authentication i Cloud Firestore). Google obrađuje te podatke za nas kao pružalac usluge.',
    ),
    (
      'Ko vidi vaše podatke',
      'Zadatke iz Inboxa i ličnih projekata vidite samo vi. Sadržaj zajedničkog projekta vide svi njegovi članovi, uključujući vaše ime. Podatke ne prodajemo i ne dijelimo za reklame.',
    ),
    (
      'Bez reklama i praćenja',
      'Aplikacija nema reklame ni alate za praćenje ponašanja. Podsjetnici i widget rade na vašem uređaju; widget na početnom ekranu prikazuje nazive vaših zadataka.',
    ),
    (
      'Vaša prava',
      'U Postavkama možete preuzeti sve svoje podatke (izvoz) i trajno obrisati nalog sa svim podacima. Možete nas kontaktirati i za ispravku ili pristup podacima.',
    ),
    ('Izmjene', 'Ako se politika promijeni, nova verzija će biti u aplikaciji. Zadnja izmjena: $updated'),
  ];

  static const _privacyEn = [
    (
      'Who we are',
      'Duha is a free app for tasks, habits and shared projects. For privacy questions write to $contactEmail.',
    ),
    (
      'What we store',
      'Your account name and email address (or the details of the Google account you sign in with) and the content you add: tasks, descriptions, comments, messages, habits, goals, projects and settings.',
    ),
    (
      'Where it is stored',
      'Sign-in and data are stored in Google Firebase (Firebase Authentication and Cloud Firestore). Google processes this data on our behalf as a service provider.',
    ),
    (
      'Who can see your data',
      'Only you see your Inbox and personal projects. Everything in a shared project is visible to its members, including your name. We do not sell your data or share it for advertising.',
    ),
    (
      'No ads, no tracking',
      'The app has no ads and no behaviour tracking tools. Reminders and the widget run on your device; the home screen widget shows the titles of your tasks.',
    ),
    (
      'Your rights',
      'In Settings you can download all your data (export) and permanently delete your account with all its data. You can also contact us to access or correct your data.',
    ),
    ('Changes', 'If this policy changes, the new version will be in the app. Last updated: $updated'),
  ];

  static const _termsBs = [
    (
      'Upotreba',
      'Duhu možete koristiti besplatno za lične i timske zadatke. Za sadržaj koji unesete odgovorni ste vi.',
    ),
    (
      'Zajednički projekti',
      'Pozivajte samo ljude koje poznajete. Ne objavljujte tuđe lične podatke ni sadržaj koji krši zakon ili tuđa prava.',
    ),
    (
      'Dostupnost',
      'Trudimo se da aplikacija radi bez prekida, ali je dajemo takvu kakva jeste, bez garancije. Za važne rokove i podatke vodite i vlastitu evidenciju.',
    ),
    (
      'Buduće plaćene funkcije',
      'Sve funkcije su trenutno besplatne. Ako se uvedu plaćene funkcije, biće jasno označene i nikad se neće naplatiti bez vaše izričite saglasnosti.',
    ),
    ('Prestanak', 'Nalog možete obrisati u svakom trenutku u Postavkama. Zadnja izmjena: $updated'),
  ];

  static const _termsEn = [
    ('Use', 'You can use Duha for free for personal and team tasks. You are responsible for the content you add.'),
    (
      'Shared projects',
      'Only invite people you know. Do not post other people\'s personal data or content that breaks the law or other people\'s rights.',
    ),
    (
      'Availability',
      'We try to keep the app running without interruption, but it is provided as is, without warranty. Keep your own records of important deadlines and data.',
    ),
    (
      'Future paid features',
      'All features are currently free. If paid features are introduced, they will be clearly marked and never charged without your explicit consent.',
    ),
    ('Ending', 'You can delete your account at any time in Settings. Last updated: $updated'),
  ];
}
