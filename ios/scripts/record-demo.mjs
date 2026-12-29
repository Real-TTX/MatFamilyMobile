// Writes Shared/Debug/DemoData.swift: the answers of a MatFamily with the sample family (MatFamily tests/e2e/seed.mjs), for the pictures and the unit tests.
//   node scripts/record-demo.mjs http://localhost:7140 <token>      (the token: MatFamily scripts/test-token.mjs)
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [base, token] = process.argv.slice(2);
const answers = {}, photos = {};
const ask = async path => {
  const response = await fetch(`${base}/api/apps/v1/${path}`, { headers: { Authorization: 'Bearer ' + token } });
  if (!response.ok) throw new Error(`${path}: ${response.status}`);
  return response;
};
const get = async path => (answers[path] = await (await ask(path)).json());
const day = n => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10);

const me = await get('me'), c = `circles/${me.current}`;
await get(c);
await get(`${c}/home`);
answers[`${c}/events`] = await (await ask(`${c}/events?from=${day(-45)}&to=${day(75)}`)).json();
for (const id of new Set(answers[`${c}/events`].map(e => e.eventId).filter(Boolean))) await get(`${c}/events/${id}`);
for (const list of await get(`${c}/lists`)) await get(`${c}/lists/${list.id}`);
answers[`${c}/tasks`] = await (await ask(`${c}/tasks?to=${day(75)}`)).json();
for (const recipe of await get(`${c}/recipes`)) await get(`${c}/recipes/${recipe.id}`);
answers[`${c}/meals`] = await (await ask(`${c}/meals?from=${day(-14)}&to=${day(21)}`)).json();
await get(`${c}/meals/needs`);
const { posts } = await get(`${c}/posts`);
for (const id of [...posts.flatMap(p => p.photos.map(x => x.id)), ...answers[`${c}/recipes`].map(r => r.photo).filter(Boolean)]) {
  photos[id] = Buffer.from(await (await ask(`photos/${id}`)).arrayBuffer()).toString('base64');
}
answers[`${c}/invites`] = [];
delete me.person.email;
me.person.email = 'anna@example.com';

const raw = value => `#"""\n${JSON.stringify(value, null, 1)}\n"""#`;
const file = join(dirname(fileURLToPath(import.meta.url)), '..', 'Shared', 'Debug', 'DemoData.swift');
writeFileSync(file, `#if DEBUG
/// The sample family as a server answered on ${day(0)} (scripts/record-demo.mjs writes this file); \`FakeFamily\` moves its days to today.
enum DemoData {
    static let recorded = "${day(0)}"

    static let answers = ${raw(answers)}

    /// The pictures, base64.
    static let photos: [String: String] = [
${Object.entries(photos).map(([id, data]) => `        "${id}": "${data}",`).join('\n')}
    ]
}
#endif
`);
console.log(Object.keys(answers).length + ' answers, ' + Object.keys(photos).length + ' photos');
