# Duha

Besplatna aplikacija za zadatke, navike, projekte i timove. Jedan Flutter kod za Android, iPhone, web i računar.

## Šta aplikacija radi

**Svakodnevno**
* **Danas:** zaglavlje s pozdravom i suncem koje prelazi luk dana, bodovi i dnevni cilj, navike, plan dana, zakašnjeli zadaci, zadaci za danas, sutra i bez roka. Dugme s klizačima u zaglavlju bira koji dijelovi se vide i kojim redom.
* **Plan dana:** ujutro izaberete zadatke koje danas zaista radite; oni idu na vrh, ostalo ostaje ispod.
* **Brzi unos jednom rečenicom:** "sutra 9h sastanak #posao !visok" sam prepozna datum, vrijeme, oznaku i prioritet, na bosanskom i engleskom (danas, sutra, u petak, za 3 dana, 25.12., 14:30, svaki dan, svaki radni dan, svakih 3 dana, svake srijede i petka, @član...). Prepoznati dijelovi se oboje u polju, ispod piše tačan naslov, a svaka postavka je zaseban čip: X vraća tekst u naslov. Raspored, prioritet i oznaka mogu se dodati i dugmadima, bez pisanja.
* **Raspored u jednom prozoru:** datum (danas, sutra, vikend, sljedeća sedmica ili kalendar), vrijeme, trajanje ili kraj, ponavljanje i podsjetnici odjednom.
* **Prevlačenje zadatka:** udesno je urađen, ulijevo ide za sutra, a zakašnjeli za danas (uz "Poništi"). Svi zakašnjeli zadaci jednim dodirom idu na danas.
* **Fokus režim (Pomodoro):** 25 minuta rada i 5 minuta pauze, minute se bilježe na zadatak.
* **Pretraga svega:** zadaci, projekti, ciljevi, navike i poruke (Ctrl+K na računaru).
* **Kalendar:** sedmica ili cijeli mjesec, a ispod lista po danima ili **dan po satima** (termin stoji na svom satu, visina je trajanje, crvena linija je sada; dodir na prazan sat dodaje zadatak u to vrijeme). Višednevni zadaci se vide na svakom svom danu.
* **Izvoz u kalendar** (Google, Apple, Outlook): `.ics` fajl sa svim zadacima s rokom, ili jedan zadatak iz njegovog menija.
* **Statistika:** završeno po danima, sedmica prema prošloj, niz dana, vrijeme fokusa, uspješnost navika.
* **Podsjetnici** na telefonu za rokove i navike (bez servera), do pet po zadatku.
* **Widget na početnom ekranu Androida:** dodir na red otvara zadatak, kvačica ga završava bez otvaranja aplikacije (red nestaje odmah), dugme + brzo dodaje, a dugme s klizačima otvara postavke widgeta: šta prikazuje (Danas, plan, sutra ili jedan projekat), izgled (boja Duhe, svijetli, tamni) i broj zadataka. U izboru widgeta na Androidu 12+ vidi se pregled.
* **Uspjesi:** bodovi za završene zadatke, navike i fokus, nivoi, dnevni cilj s nizom dana, mapa zadnjih 12 sedmica i 12 dostignuća. Vraćen zadatak vraća i bodove.

**Navike**
* Kategorije (zdravlje, kondicija, um, učenje, posao, kuća, ljudi, novac), filter po kategoriji, raspored po danima u sedmici, niz uzastopnih dana, najduži niz, uspješnost u posljednjih 30 dana, mapa ispunjenosti i dnevni podsjetnik.

**Projekti**
* **Inbox** za zadatke bez projekta, i **projekti** koji su lični ili podijeljeni. Projekat postaje podijeljen kad nekoga pozovete kodom od 6 znakova (Viber, WhatsApp, e-mail). Uloge: vlasnik, administrator, član.
* Svaki projekat ima **emoji i boju**, koji se vide u zaglavlju, na zadacima i u putanji, pa se uvijek zna gdje ste.
* **Sekcije** grupišu zadatke (na ploči je svaka sekcija jedna kolona); lista se može grupisati i po roku, prioritetu, oznaci ili osobi.
* **Podzadaci na više nivoa**, s napretkom "2/5" na glavnom zadatku. Završen glavni zadatak završava i svoje podzadatke.
* **Opis sa stavkama za štikliranje:** red "[ ] tekst" postaje kvadratić koji se štiklira direktno; dug pritisak ga pretvara u podzadatak.
* **Kontakti:** svi s kojima dijelite neki projekat; jednim dodirom ih dodate u drugi projekat ili napravite projekat u dvoje.
* **Šabloni projekata** (gotovi i vlastiti, sa sekcijama).
* **Tri vrste zadataka:** jedna osoba; **svako mora uraditi** (svaki član označi svoj dio, a zadatak se **sam zatvara** kad zadnji završi); **dovoljno je jedan** (zatvara ga prvi koji uradi).
* Rok, trajanje (od do), podsjetnici, procjena vremena, prioritet, oznake u boji s emotikonom, zavisnost ("čeka na"), vlastita polja projekta, linkovi, komentari, ponavljanje (dnevno, radnim danima, sedmično, izabrani dani, svakih N dana, mjesečno).
* Zadatak se može premjestiti u drugi projekat, zajedno s podzadacima, ili duplicirati.
* Komentari se mogu ispraviti (uz oznaku "ispravljeno") i obrisati iz menija pored komentara.
* **Sprintovi:** početak i kraj, cilj sprinta, dodavanje iz backloga, grafikon napretka (burndown), zatvaranje sprinta s prebacivanjem nedovršenih zadataka.
* **Chat** podijeljenog projekta: **@spominjanje**, reakcije (i izbor svih emotikona), odgovor na poruku (i prevlačenjem), oznaka novih poruka.

**Ciljevi**
* Dugoročni ciljevi s ciljnim datumom, ključnim koracima i vezom na projekte i navike. Napredak se računa sam.

**Izgled i rad**
* Četiri teme boja (Tirkiz, Šljiva, Ponoć, Zora), svaka u svijetloj i tamnoj varijanti, i **boja za svaku karticu** (Kalendar plav, Navike crvene, Projekti ljubičasti, Ciljevi zeleni), uz znak kartice u naslovu.
* **Postavke:** kartica pri pokretanju, zadani projekat za nove zadatke, raspored ekrana Danas, boje kartica, slavlje, widget, izvoz u kalendar, preuzimanje svih podataka (JSON), brisanje naloga sa svim podacima, politika privatnosti i uslovi korištenja.
* Fontovi Bricolage Grotesque (naslovi) i Inter (tekst); animacije koje prate radnje (prelazi između ekrana, kvačica, vibracija).
* Prilagođen ekranu: plutajući donji meni na telefonu, bočni meni na tabletu i računaru.
* Prečice na računaru: Ctrl+N brzi unos, Ctrl+Shift+N novi zadatak, Ctrl+K pretraga, Alt+1 do 5 prelaz između ekrana.
* Rad bez interneta: promjene se sinhronizuju kad se veza vrati.
* Bosanski i engleski.

## Prije objave na Google Play

* U `lib/l10n/legal.dart` upišite kontakt e-mail umjesto `POPUNITI_KONTAKT_EMAIL` (isto u `web/privacy.html` i `web/terms.html`) i provjerite tekst politike privatnosti i uslova.
* Nakon objave web verzije politika je na `https://VAŠ-PROJEKAT.web.app/privacy.html`; tu adresu Google Play traži u obrascu aplikacije, kao i za brisanje naloga (brisanje je u aplikaciji: Postavke, Obriši nalog).
* **Premium (pripremljeno, nije uključeno):** `lib/services/premium.dart` sadrži plan korisnika i popis funkcija. Polje `plan` na profilu korisnik ne može sam mijenjati (pravila baze). Naplata preko Google Playa traži račun programera, profil prodavca i server za provjeru kupovine, pa za nju Spark plan nije dovoljan.

## Šta je besplatno

Firebase **Spark** plan, bez kartice: prijava (Authentication), baza (Cloud Firestore) i objava web verzije (Hosting). Besplatna kvota Firestorea je 1 GiB podataka, 50.000 čitanja i 20.000 upisa dnevno.

Na Spark planu **nema** fajlova kao priloga (dijele se kao linkovi, npr. Google Drive) ni serverskog koda, pa **push obavještenja dok je aplikacija zatvorena** nisu dio ove verzije. Obavještenja unutar otvorene aplikacije i podsjetnici na telefonu rade.

## Platforme

| Platforma | Kako |
|---|---|
| Android | APK za direktnu instalaciju i AAB paket za Google Play (pravi ih GitHub) |
| Web i računar (Windows, macOS, Linux) | web aplikacija; u Chromeu ili Edgeu: meni > "Instaliraj Duha", pa radi u svom prozoru kao program |
| iPhone | web verzija: Safari > Dijeli > "Dodaj na početni ekran", pa se otvara kao aplikacija. Prava iPhone aplikacija i widget traže Mac s Xcodeom i Apple Developer račun |
| macOS (prava aplikacija) | moguće, treba Mac |

Firebase za Windows i Linux kao prave (native) aplikacije zvanično nije namijenjen produkciji, zato je za računar predviđena web verzija.

---

## 1. Povezivanje s Firebaseom (jednom)

Sve se radi u pregledniku, na <https://console.firebase.google.com>.

1. **Novi projekat:** *Add project*, naziv npr. `duha`. Google Analytics nije potreban.
2. **Prijava:** *Build > Authentication > Get started > Sign-in method*. Uključite **Email/Password** i **Google**.
3. **Baza:** *Build > Firestore Database > Create database*, lokacija u Evropi (npr. `eur3`), **Production mode**.
4. **Sigurnosna pravila:** *Firestore Database > Rules*: zalijepite sadržaj fajla [`firestore.rules`](firestore.rules) i kliknite **Publish**. (Ili ih objavljuje GitHub, vidi poglavlje 3.)
5. **Android aplikacija:** *Project settings > General > Your apps > Add app > Android*, naziv paketa `com.medinmujkovic.duha_app`. Preuzmite `google-services.json` samo da iz njega prepišete vrijednosti.
6. **Web aplikacija:** *Add app > Web*, nadimak `duha-web`. Uključite i *Firebase Hosting*.
7. **Popunite [`lib/firebase_options.dart`](lib/firebase_options.dart)** (zamijenite sve `POPUNITI_...`):

   | Polje | Odakle |
   |---|---|
   | `_projectId` | `project_id` (ili `projectId` iz web konfiguracije) |
   | `_messagingSenderId` | `project_number` (ili `messagingSenderId`) |
   | `android.apiKey` | `client > api_key > current_key` |
   | `android.appId` | `client > client_info > mobilesdk_app_id` |
   | `web.apiKey`, `web.appId` | `apiKey`, `appId` iz web konfiguracije |

   S instaliranim FlutterFire CLI-jem isto radi komanda `flutterfire configure`.

Ove vrijednosti nisu lozinke. Podatke štite sigurnosna pravila, pa fajl smije biti na GitHubu.

## 2. Android instalacija preko GitHuba

1. Pošaljite projekat na GitHub (grana `main`).
2. **Actions > Build**: prvo se pokrenu analiza koda, testovi aplikacije i testovi sigurnosnih pravila, pa izrada.
3. Pod **Artifacts** preuzmite `duha-android`: `app-release.apk` za direktnu instalaciju, `app-release.aab` za Google Play.

### Stalni potpisni ključ (preporučeno prije dijeljenja)

Bez njega se nova verzija ne može instalirati preko stare. Ključ pravite jednom (treba Java):

```bash
keytool -genkey -v -keystore duha-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias duha
base64 -w0 duha-upload.jks > duha-upload.b64      # Windows: certutil -encode duha-upload.jks duha-upload.b64
```

Na GitHubu, *Settings > Secrets and variables > Actions*, dodajte `ANDROID_KEYSTORE_BASE64` (sadržaj `.b64` fajla), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` (`duha`) i `ANDROID_KEY_PASSWORD`. Fajl `duha-upload.jks` čuvajte na sigurnom (npr. USB stik) i **nikad** ga ne stavljajte u repozitorij.

**Google prijava na Androidu** traži SHA-1 otisak ključa: `keytool -list -v -keystore duha-upload.jks -alias duha`, pa ga unesite u *Project settings > Your apps > Android > Add fingerprint*.

## 3. Web verzija (automatska objava)

Svaka izrada pravi web verziju (`duha-web` u Artifacts). Za automatsku objavu na `https://VAŠ-PROJEKAT.web.app`:

1. *Project settings > Service accounts > Generate new private key* (preuzima se JSON fajl).
2. Na GitHubu dodajte secrets `FIREBASE_SERVICE_ACCOUNT` (cijeli sadržaj JSON fajla) i `FIREBASE_PROJECT_ID`.

Od tada svako slanje na `main` objavljuje web verziju i sigurnosna pravila. Domen `web.app` je unaprijed dozvoljen za Google prijavu; za vlastiti domen dodajte ga u *Authentication > Settings > Authorized domains*.

## 4. iPhone

Treba Mac s Xcodeom. U Firebaseu dodajte iOS aplikaciju (bundle ID `com.medinmujkovic.duhaApp`) i popunite `ios` dio u `firebase_options.dart`. GitHub pri svakoj izradi provjerava da se iOS verzija prevodi. Objava na App Storeu traži Apple Developer Program.

## 5. Rad na računaru

```bash
flutter pub get
dart format lib test tool screenshots_test   # formatiranje (CI ga provjerava)
flutter analyze               # bez ijedne napomene
flutter test                  # testovi logike, baze i ekrana
flutter run -d chrome         # web verzija u pregledniku
cd rules_test && npm install && npm test   # testovi sigurnosnih pravila (treba Java 21)
```

GitHub izrada koristi Flutter 3.50.4.

---

## Podaci iz ranije verzije

Grupe postaju podijeljeni projekti, a projekti unutar grupe postaju sekcije (to radi upravitelj projekta automatski, jednom). Kontrolna lista zadatka prelazi u opis kao stavke za štikliranje. Kolekcija u bazi se i dalje zove `spaces`, da postojeći podaci rade bez prebacivanja.

## Kako radi zajednički zadatak

1. Autor izabere vrstu **Zajednički s dijelovima** i članove.
2. Svaki član označava samo **svoj dio**; to provjeravaju i sigurnosna pravila na serveru.
3. Kad je posljednji dio označen, zadatak prelazi u **Završeno**, a ostali članovi dobiju obavještenje.
4. Ako neko poništi svoj dio, zadatak se ponovo otvara.
5. Ako dva člana istovremeno završe bez interneta, prva aplikacija koja to primijeti zatvara zadatak u transakciji, tačno jednom.

## Testovi

* `test/`: 68 testova: pravila zadataka, teme boja, luk dana, brzi unos, navike, sprintovi, ciljevi, baza (na lažnoj Firestore bazi), poruke grešaka pri prijavi i stvarni ekrani (dodavanje zadatka, zajednički zadatak, navika, chat, kalendar, svi ekrani na telefonu i računaru, svijetlo i tamno).
* `rules_test/`: 55 provjera sigurnosnih pravila na Firestore emulatoru (ko smije čitati i mijenjati šta).
* `tool/e2e/`: stvarni kod aplikacije za podatke na Firebase emulatorima, u pregledniku: prva prijava, Inbox, projekat sa sekcijom i vlastitim poljem, podzadaci, šablon, fokus, plan dana, pridruživanje drugog člana i njegov rad (sekcija, komentar, podzadatak), chat, stavka u opisu, premještanje zadatka. Pada ako se nešto ne sačuva ili ne pojavi (vidi `tool/e2e/README.md`).
* `screenshots_test/`: snimci ekrana za vizuelni pregled (`flutter test --update-goldens screenshots_test/screens_test.dart`), uključujući uski telefon, oba jezika i veći font.

## Struktura koda

```
lib/
  main.dart, app.dart           pokretanje, tema, jezici, prijava
  firebase_options.dart         podaci vašeg Firebase projekta
  l10n/strings.dart             prevodi
  models/                       projekat (i Inbox, sekcije, polja), zadatak, aktivnost, navika, sprint, cilj, poruka
  logic/                        pravila bez Firebasea (zadaci, stablo podzadataka, opis, brzi unos, navike, sprint, ciljevi)
  services/repository.dart      pristup bazi, podijeljen po oblastima u services/repository/
  services/                     prijava, podaci aplikacije, podsjetnici, widget, postavke
  screens/                      ekrani
  ui/                           tema i elementi (ikone, kartice, lista projekta, ploča, chat, emotikoni)
android/app/src/main/kotlin/   widget "Danas" (TodayWidgetProvider.kt)
firestore.rules                 sigurnosna pravila
firebase.json                   objava pravila i web verzije
.github/workflows/build.yml     formatiranje, analiza, testovi i izrada za Android, web i iOS
.github/dependabot.yml         sedmična provjera novih verzija paketa
```

## Licence

Fontovi **Inter** (Rasmus Andersson) i **Bricolage Grotesque** (The Bricolage Grotesque Project Authors) su pod licencom SIL Open Font License 1.1 ([`assets/fonts/Inter-LICENSE.txt`](assets/fonts/Inter-LICENSE.txt), [`assets/fonts/OFL-BricolageGrotesque.txt`](assets/fonts/OFL-BricolageGrotesque.txt)), koja dozvoljava ugradnju u aplikaciju. Iz promjenljivog fonta Bricolage Grotesque napravljene su tri fiksne debljine (600, 700, 800).

Ikona aplikacije je vlastiti dizajn (izlazeće sunce iznad kvačice); pravi je skripta [`tool/make_icon.py`](tool/make_icon.py).
