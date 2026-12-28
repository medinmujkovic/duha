# Provjera na emulatorima

Pokreće stvarni kod za podatke (`Repository`, `AppData`) protiv stvarnih sigurnosnih
pravila na Firebase emulatorima: prvi korisnik pravi lični prostor, projekat, zadatak,
naviku, cilj i grupu, a drugi korisnik se pridružuje grupi kodom. Test pada ako se
nešto od toga ne sačuva ili se ne pojavi u aplikaciji.

```bash
flutter build web -t tool/e2e/e2e_main.dart --debug --no-web-resources-cdn -o tool/e2e/web
cp firestore.rules tool/e2e/
cd tool/e2e && npm install && npm test
```

Potrebni su Node 20+, Java 21 i Google Chrome. Verzija paketa `firebase` u
`package.json` mora odgovarati verziji koju traži `firebase_core_web`
(`supportedFirebaseJsSdkVersion`).
