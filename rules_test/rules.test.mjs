import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import fs from 'node:fs';

const FV = firebase.firestore.FieldValue;
const env = await initializeTestEnvironment({
  projectId: 'demo-duha',
  firestore: { rules: fs.readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'), host: '127.0.0.1', port: 8085 },
});
const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = env.unauthenticatedContext().firestore();
let passed = 0, failed = 0;
async function check(name, fn) {
  try { await fn(); passed++; console.log('  ✓', name); }
  catch (e) { failed++; console.log('  ✗', name, '\n     ', e.message.split('\n')[0]); }
}

const A = as('a'), B = as('b'), C = as('c'), X = as('x');
const ts = FV.serverTimestamp();

await check('lični prostor i profil se prave zajedno', async () => {
  const b = A.batch();
  b.set(A.doc('spaces/p_a'), { name: 'Moj', type: 'personal', ownerId: 'a', memberIds: ['a'], roles: { a: 'owner' }, memberNames: { a: 'Amra' }, inviteCode: null, createdAt: ts });
  b.set(A.doc('users/a'), { displayName: 'Amra', personalSpaceId: 'p_a' });
  await assertSucceeds(b.commit());
});
await check('niko drugi ne vidi lični prostor', () => assertFails(B.doc('spaces/p_a').get()));
await check('lični prostor se ne može napraviti pod tuđim imenom', () =>
  assertFails(B.doc('spaces/p_a2').set({ name: 'X', type: 'personal', ownerId: 'b', memberIds: ['b'], roles: { b: 'owner' }, memberNames: {} })));
await check('neprijavljen korisnik ne može ništa', () => assertFails(anon.doc('spaces/p_a').get()));

await check('grupa i kod se prave u jednom paketu', async () => {
  const b = A.batch();
  b.set(A.doc('spaces/g1'), { name: 'Lab', type: 'group', ownerId: 'a', memberIds: ['a'], roles: { a: 'owner' }, memberNames: { a: 'Amra' }, inviteCode: 'ABC234', createdAt: ts });
  b.set(A.doc('inviteCodes/ABC234'), { spaceId: 'g1', createdBy: 'a' });
  await assertSucceeds(b.commit());
});
await check('kod se može pročitati ako se zna', () => assertSucceeds(B.doc('inviteCodes/ABC234').get()));
await check('lista kodova nije dostupna', () => assertFails(B.collection('inviteCodes').get()));
await check('ne-član ne vidi grupu', () => assertFails(B.doc('spaces/g1').get()));
await check('pridruživanje s pogrešnim kodom ne prolazi', () =>
  assertFails(B.doc('spaces/g1').update({ memberIds: FV.arrayUnion('b'), 'roles.b': 'member', 'memberNames.b': 'Belma', lastJoinCode: 'WRONG1' })));
await check('pridruživanje kao administrator ne prolazi', () =>
  assertFails(B.doc('spaces/g1').update({ memberIds: FV.arrayUnion('b'), 'roles.b': 'admin', 'memberNames.b': 'Belma', lastJoinCode: 'ABC234' })));
await check('pridruživanje s tačnim kodom', () =>
  assertSucceeds(B.doc('spaces/g1').update({ memberIds: FV.arrayUnion('b'), 'roles.b': 'member', 'memberNames.b': 'Belma', lastJoinCode: 'ABC234' })));
await check('drugi član se pridružuje', () =>
  assertSucceeds(C.doc('spaces/g1').update({ memberIds: FV.arrayUnion('c'), 'roles.c': 'member', 'memberNames.c': 'Emir', lastJoinCode: 'ABC234' })));
await check('član ne može sebi dati ulogu administratora', () => assertFails(B.doc('spaces/g1').update({ 'roles.b': 'admin' })));
await check('član mijenja svoje ime', () => assertSucceeds(B.doc('spaces/g1').update({ 'memberNames.b': 'Belma K.' })));
await check('član ne mijenja tuđe ime', () => assertFails(B.doc('spaces/g1').update({ 'memberNames.c': 'X' })));

await check('član dodaje sekciju', () =>
  assertSucceeds(B.doc('spaces/g1').update({ sections: [{ id: 's1', name: 'Priprema' }] })));
await check('član ne mijenja vlastita polja ni naziv projekta', async () => {
  await assertFails(B.doc('spaces/g1').update({ fields: [{ id: 'f', name: 'X', type: 'text' }] }));
  await assertFails(B.doc('spaces/g1').update({ name: 'Drugo' }));
});
await check('upravitelj podešava vlastita polja i emoji', () =>
  assertSucceeds(A.doc('spaces/g1').update({ fields: [{ id: 'f', name: 'Faza', type: 'text' }], emoji: '🧪' })));
await check('projekat iz šablona: projekat, kod i zadaci u jednom paketu', async () => {
  const b = A.batch();
  b.set(A.doc('spaces/tpl'), { name: 'Audit', type: 'group', ownerId: 'a', memberIds: ['a'], roles: { a: 'owner' }, memberNames: { a: 'Amra' }, inviteCode: 'TPL234', sections: [], taskCount: 1, doneCount: 0, createdAt: ts });
  b.set(A.doc('inviteCodes/TPL234'), { spaceId: 'tpl', createdBy: 'a' });
  b.set(A.doc('spaces/tpl/tasks/x'), { title: 'Prvi', createdBy: 'a', status: 'todo', completedAt: null, createdAt: ts });
  await assertSucceeds(b.commit());
});
await check('zadatak u tuđem projektu se ne može ubaciti uz lažno članstvo', async () => {
  const b = X.batch();
  b.set(X.doc('spaces/tpl/tasks/y'), { title: 'Upad', createdBy: 'x', status: 'todo', completedAt: null });
  await assertFails(b.commit());
});
await check('novi projekti unutar grupe se više ne prave', () =>
  assertFails(B.doc('spaces/g1/projects/p1').set({ name: 'GMO', createdBy: 'b' })));
await check('zadatak + brojač projekta + aktivnost u paketu', async () => {
  const b = C.batch();
  b.set(C.doc('spaces/g1/tasks/t1'), { title: 'Izvještaj', type: 'shared', status: 'todo', assigneeIds: ['b', 'c'], parts: { b: { done: false }, c: { done: false } }, createdBy: 'a', sectionId: 's1', description: 'Opis\n[ ] stavka', completedAt: null, createdAt: ts });
  b.update(C.doc('spaces/g1'), { taskCount: FV.increment(1) });
  b.set(C.doc('spaces/g1/activity/x1'), { actorId: 'c', action: 'task_created', targetIds: ['b'], createdAt: ts });
  await assertSucceeds(b.commit());
});
await check('podzadatak tuđeg zadatka i brojač na roditelju', async () => {
  const b = C.batch();
  b.set(C.doc('spaces/g1/tasks/t2'), { title: 'Dio', parentId: 't1', type: 'single', status: 'todo', assigneeIds: ['c'], createdBy: 'c', completedAt: null, createdAt: ts });
  b.update(C.doc('spaces/g1/tasks/t1'), { subCount: FV.increment(1) });
  b.update(C.doc('spaces/g1'), { taskCount: FV.increment(1) });
  await assertSucceeds(b.commit());
});
await check('ne-član ne mijenja brojače', async () => {
  await assertFails(X.doc('spaces/g1/tasks/t1').update({ subCount: FV.increment(1) }));
  await assertFails(X.doc('spaces/g1').update({ taskCount: FV.increment(1) }));
});
await check('brojači projekta ne idu uz druge promjene', () =>
  assertFails(B.doc('spaces/g1').update({ taskCount: FV.increment(1), name: 'X' })));
await check('učesnik štiklira stavku u opisu i upisuje vlastito polje', () =>
  assertSucceeds(C.doc('spaces/g1/tasks/t1').update({ description: 'Opis\n[x] stavka', 'custom.f': 'Rad', updatedAt: ts })));
await check('član premješta zadatak u sekciju (ploča)', () =>
  assertSucceeds(B.doc('spaces/g1/tasks/t2').update({ sectionId: 's1', projectId: FV.delete(), updatedAt: ts })));
await check('polje projectId se ne može ponovo postaviti', () =>
  assertFails(B.doc('spaces/g1/tasks/t2').update({ sectionId: 's1', projectId: 'x', updatedAt: ts })));
await check('ne-član ne vidi zadatke', () => assertFails(X.collection('spaces/g1/tasks').get()));
await check('član čita otvorene zadatke', () => assertSucceeds(B.collection('spaces/g1/tasks').where('completedAt', '==', null).get()));
await check('član označava svoj dio', () =>
  assertSucceeds(C.doc('spaces/g1/tasks/t1').update({ 'parts.c': { done: true }, status: 'inProgress', updatedAt: ts })));
await check('član ne može označiti tuđi dio', () =>
  assertFails(C.doc('spaces/g1/tasks/t1').update({ 'parts.b': { done: true }, updatedAt: ts })));
await check('učesnik ne mijenja naslov tuđeg zadatka', () => assertFails(C.doc('spaces/g1/tasks/t1').update({ title: 'X' })));
await check('zadnji dio zatvara zadatak, brojač raste', async () => {
  const b = B.batch();
  b.update(B.doc('spaces/g1/tasks/t1'), { 'parts.b': { done: true }, status: 'done', completedAt: ts, completedBy: 'b', updatedAt: ts });
  b.update(B.doc('spaces/g1'), { doneCount: FV.increment(1) });
  await assertSucceeds(b.commit());
});
await check('planiranje sprinta (bilo koji član)', async () => {
  await assertSucceeds(B.doc('spaces/g1/sprints/s1').set({ name: 'S1', status: 'planned', createdBy: 'b' }));
  await assertSucceeds(C.doc('spaces/g1/tasks/t1').update({ sprintId: 's1', updatedAt: ts }));
  await assertSucceeds(C.doc('spaces/g1/sprints/s1').update({ status: 'active' }));
});
await check('ne-član ne briše sprint', () => assertFails(X.doc('spaces/g1/sprints/s1').delete()));
await check('chat: poruka u svoje ime', () =>
  assertSucceeds(B.collection('spaces/g1/messages').add({ authorId: 'b', authorName: 'Belma', text: 'Zdravo', mentions: ['c'], createdAt: ts })));
await check('chat: poruka u tuđe ime ne prolazi', () =>
  assertFails(B.collection('spaces/g1/messages').add({ authorId: 'c', text: 'Lažno', createdAt: ts })));
await check('stari projekat unutar grupe: član čita, ne mijenja', async () => {
  await env.withSecurityRulesDisabled((ctx) => ctx.firestore().doc('spaces/g1/projects/old').set({ name: 'Audit' }));
  await assertSucceeds(B.doc('spaces/g1/projects/old').get());
  await assertFails(B.doc('spaces/g1/projects/old').update({ name: 'X' }));
});
await check('ne-član ne čita chat', () => assertFails(X.collection('spaces/g1/messages').get()));
await check('cilj i ključni koraci', async () => {
  await assertSucceeds(B.doc('spaces/g1/goals/g').set({ title: 'Cilj', createdBy: 'b', milestones: [] }));
  await assertSucceeds(C.doc('spaces/g1/goals/g').update({ milestones: [{ text: 'a', done: true }] }));
  await assertFails(C.doc('spaces/g1/goals/g').delete());
});
await check('navike samo u svom prostoru', async () => {
  await assertSucceeds(A.collection('spaces/p_a/habits').add({ name: 'Čitanje', log: {} }));
  await assertFails(B.collection('spaces/p_a/habits').add({ name: 'X' }));
});
await check('učesnik bilježi minute fokusa', () =>
  assertSucceeds(C.doc('spaces/g1/tasks/t1').update({ focusMinutes: FV.increment(25), updatedAt: ts })));
await check('ne-član ne bilježi fokus', () =>
  assertFails(X.doc('spaces/g1/tasks/t1').update({ focusMinutes: FV.increment(25) })));
await check('reakcije na poruku, ali ne i izmjena teksta', async () => {
  const m = await B.collection('spaces/g1/messages').add({ authorId: 'b', authorName: 'Belma', text: 'Zdravo', createdAt: ts });
  await assertSucceeds(C.doc(`spaces/g1/messages/${m.id}`).update({ 'reactions.👍': FV.arrayUnion('c') }));
  await assertFails(C.doc(`spaces/g1/messages/${m.id}`).update({ text: 'Promijenjeno' }));
  await assertFails(X.doc(`spaces/g1/messages/${m.id}`).update({ 'reactions.👍': FV.arrayUnion('x') }));
});
await check('odgovor na poruku', () =>
  assertSucceeds(C.collection('spaces/g1/messages').add({ authorId: 'c', authorName: 'Emir', text: 'Može', createdAt: ts, replyTo: { id: 'm', author: 'Belma', text: 'Zdravo' } })));
await check('upravitelj direktno dodaje kontakt u projekat', async () => {
  await assertSucceeds(A.doc('spaces/g1').update({ memberIds: FV.arrayUnion('d'), 'roles.d': 'member', 'memberNames.d': 'Dino' }));
  await assertFails(C.doc('spaces/g1').update({ memberIds: FV.arrayUnion('e'), 'roles.e': 'member', 'memberNames.e': 'Edin' }));
});
await check('član kojem zadatak nije dodijeljen ne mijenja opis', () =>
  assertFails(as('d').doc('spaces/g1/tasks/t1').update({ description: 'Tuđe', updatedAt: ts })));
await check('stil oznaka samo u svom profilu', async () => {
  await assertSucceeds(A.doc('users/a').set({ tagStyles: { posao: { color: 1, emoji: '💼' } } }, { merge: true }));
  await assertFails(B.doc('users/a').set({ tagStyles: { x: { color: 1 } } }, { merge: true }));
});
await check('plan dana i šabloni samo za sebe', async () => {
  await assertSucceeds(A.doc('users/a').set({ myDay: { date: '20261228', tasks: ['g1/t1'] } }, { merge: true }));
  await assertSucceeds(A.collection('users/a/templates').add({ name: 'Audit', tasks: [] }));
  await assertFails(B.collection('users/a/templates').get());
  await assertFails(B.collection('users/a/templates').add({ name: 'X', tasks: [] }));
});
await check('autor ispravlja svoj komentar, drugi ne mogu', async () => {
  const c = A.doc('spaces/g1/tasks/t1/comments/k1');
  await assertSucceeds(c.set({ authorId: 'a', authorName: 'Amra', text: 'Prvi', createdAt: ts }));
  await assertSucceeds(c.update({ text: 'Ispravljen', editedAt: ts }));
  await assertFails(B.doc('spaces/g1/tasks/t1/comments/k1').update({ text: 'Tuđe', editedAt: ts }));
  await assertFails(c.update({ authorId: 'b' }));
  await assertFails(c.update({ text: '' }));
});
await check('bodovi u profilu, ali ne i plan (Premium postavlja server)', async () => {
  await assertSucceeds(A.doc('users/a').set({ score: { points: FV.increment(10), days: { '20261231': FV.increment(1) } } }, { merge: true }));
  await assertFails(A.doc('users/a').set({ plan: 'premium' }, { merge: true }));
  await assertFails(as('n').doc('users/n').set({ name: 'Novi', plan: 'premium' }));
  await assertSucceeds(as('n').doc('users/n').set({ name: 'Novi' }));
});
await check('vlasnik ne može napustiti grupu', () =>
  assertFails(A.doc('spaces/g1').update({ memberIds: FV.arrayRemove('a'), 'roles.a': FV.delete(), 'memberNames.a': FV.delete() })));
await check('član napušta grupu', () =>
  assertSucceeds(C.doc('spaces/g1').update({ memberIds: FV.arrayRemove('c'), 'roles.c': FV.delete(), 'memberNames.c': FV.delete() })));
await check('bivši član više ne vidi zadatke', () => assertFails(C.collection('spaces/g1/tasks').get()));
await check('administrator ne može ukloniti vlasnika', async () => {
  await assertSucceeds(A.doc('spaces/g1').update({ 'roles.b': 'admin' }));
  await assertFails(B.doc('spaces/g1').update({ memberIds: FV.arrayRemove('a'), 'roles.a': FV.delete() }));
});
await check('samo vlasnik briše grupu', async () => {
  await assertFails(B.doc('spaces/g1').delete());
  await assertSucceeds(A.doc('spaces/g1').delete());
});

await check('Inbox briše samo njegov vlasnik (brisanje naloga)', async () => {
  await assertFails(B.doc('spaces/p_a').delete());
  await assertSucceeds(A.doc('spaces/p_a').delete());
  await assertSucceeds(A.doc('users/a').delete());
});

await env.cleanup();
console.log(`\n${passed} prošlo, ${failed} palo`);
process.exit(failed ? 1 : 0);
