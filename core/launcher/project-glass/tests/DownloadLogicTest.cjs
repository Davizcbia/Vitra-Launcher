const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const logic = {qsTranslate: (_context, text) => text};
vm.createContext(logic);
vm.runInContext(fs.readFileSync(path.join(__dirname, '../DownloadLogic.js'), 'utf8').replace(/^\.pragma library\s*/, ''), logic);
const metadata = {versions: [
  {version: '47.3.0', requires: [{uid: 'net.minecraft', equals: '1.20.1'}]},
  {version: '49.0.0', requires: [{uid: 'net.minecraft', equals: '1.20.4'}]},
  {version: 'unspecified'}
]};
for (const loader of ['Forge', 'NeoForge']) {
  const rows = logic.loaderRows(metadata, loader, '1.20.1');
  assert.equal(rows.length, 1);
  assert.equal(rows[0].loaderVersion, '47.3.0');
  assert.equal(rows[0].id, `${loader}:47.3.0`);
}
for (const loader of ['Fabric', 'Quilt']) {
  const rows = logic.loaderRows({versions: [{version:'0.16.14'}]}, loader, '1.20.1');
  assert.equal(rows[0].loaderVersion, '0.16.14');
}
const releases = logic.projectRows([
  {id:'right', game_versions:['1.20.1'], loaders:['quilt'], files:[]},
  {id:'wrong-loader', game_versions:['1.20.1'], loaders:['forge'], files:[]},
  {id:'wrong-game', game_versions:['1.21.1'], loaders:['quilt'], files:[]}
], '1.20.1', 'Quilt', 'Mods');
assert.equal(releases[0].id, 'right');
assert.equal(releases.filter(r=>r.eligible).length, 1);
console.log('Loader selection identifiers and release compatibility checks passed');

const rawPack = {id:'pack-release', project_id:'pack', game_versions:['1.21.1'], loaders:['fabric'], files:[{filename:'pack.mrpack'}]};
const packs = logic.projectRows([rawPack], '', 'Vanilla', 'Modpacks');
assert.equal(packs.length, 1);
assert.equal(packs[0].eligible, true, 'modpacks create a new instance and do not require an existing target');
assert.equal(packs[0].raw, rawPack, 'installation retains the exact selected release metadata');
for (const category of ['Mods', 'Resource packs', 'Shaders']) {
  assert.equal(logic.projectRows([rawPack], '', 'Fabric', category)[0].eligible, false);
}
console.log('Modpack creation eligibility and exact release payload checks passed');
// Compatible only, one-tap downloads and names that wrap between words.
{
  const q = decodeURIComponent(logic.searchUrl('b', 'Mods', '', 'Featured', 0, 'Quilt', '', 0, '26.3'));
  assert(q.includes('["categories:quilt","categories:fabric"]') && q.includes('["versions:26.3"]') && q.includes('limit=40'));
  assert(!logic.searchUrl('b', 'Mods', '', 'Featured', 0, 'All loaders', '', 0, '').includes('versions'));
  assert(logic.curseForgeFilesUrl('b', '1', 'Mods', 'Fabric', '26.3').endsWith('gameVersion=26.3&modLoaderType=4'));
  assert(!logic.curseForgeFilesUrl('b', '1', 'Shaders', 'Fabric', '26.3').includes('modLoaderType'));
  const v = (id, type, day, loader) => ({ id, version_type: type, date_published: '2026-01-' + day, game_versions: ['26.3'], loaders: [loader] });
  const best = list => (logic.bestRelease(logic.projectRows(list, '26.3', 'Fabric', 'Mods')) || {}).id;
  assert.equal(best([v('a', 'release', '01', 'fabric'), v('b', 'beta', '09', 'fabric'), v('c', 'release', '05', 'fabric'), v('d', 'release', '20', 'forge')]), 'c');
  assert.equal(best([v('b', 'beta', '09', 'fabric')]), 'b');
  assert.equal(best([v('d', 'release', '20', 'forge')]), undefined);
  assert.equal(logic.softBreaks('FerriteCore'), 'Ferrite\u200BCore');
  assert.equal(logic.softBreaks('Minecraft 1.21.4'), 'Minecraft 1.21.4');
}
// Descriptions: code keeps its angle brackets, everything around it is still cleaned up.
{
  const d = logic.modrinthDescription;
  assert.equal(d('Use `/carpet <rule> <value>` <b>now</b>'), 'Use `/carpet <rule> <value>` **now**');
  // Ticks that nothing closes open no code, and many runs of them take no time.
  assert.equal(d('``a <b>b</b>` c'), '``a **b**` c');
  let runs = ''; for (let i = 1; i < 400; i++) runs += '`'.repeat(i) + ' x ';
  const began = Date.now(); d(runs); assert(Date.now() - began < 2000);
  assert.equal(d('a\n```\n/give <player> stone\n\n\n\n-\n```\n<p>b</p>'), 'a\n```\n/give <player> stone\n\n\n\n-\n```\n\nb');
  assert.equal(d('~~~java\nList<Item> x;\n~~~'), '~~~java\nList<Item> x;\n~~~');
  assert.equal(d('```\nnever <closed>'), '```\nnever <closed>');
  assert.equal(d('- ```\n  <a>\n  ```\nafter <i>x</i>'), '- ```\n  <a>\n  ```\nafter *x*');
  assert.equal(d('``a`<b>`` and ```<c>```'), '``a`<b>`` and ```<c>```');
  assert.equal(d('one ` tick\n\n<b>bold</b> ` two'), 'one ` tick\n\n**bold** ` two', 'a span ends with its paragraph');
  assert.equal(d('<!-- ` ``` --><b>x</b> \\` <i>y</i> `z`'), '**x** \\` *y* `z`');
  assert.equal(d('<code>/give &lt;player&gt;</code> &lt;player&gt; &amp; 1 &lt; 2'), '`/give <player>` \\<player> & 1 < 2');
  assert.equal(d('\\<name> stays'), '\\<name> stays');
  assert.equal(d('See <https://example.com/a>'), 'See https://example.com/a');
  assert.equal(d('- <img src="a.png">\n- text\n\n<details><summary>More</summary>x</details>'), '- text\n\n**More**\n\nx');
  const parts = logic.descriptionSegments('Text `![no](https://a/b.png) <x>`\n![yes](https://a/c.png)\n```\n<img src="https://a/d.png">\n```', false);
  assert.deepEqual(Array.from(parts, p => p.kind + ':' + (p.url || p.text)),
    ['text:Text `![no](https://a/b.png) <x>`', 'image:https://a/c.png', 'text:```\n<img src="https://a/d.png">\n```']);
  assert.equal(logic.descriptionSegments('<p>a &lt;b&gt;</p><img src="https://a/c.png">', true).length, 2);
  assert.equal(logic.translationSource('<p>Type &lt;name&gt;</p>', true).text, 'Type \\<name>');
  // Nothing is left that a text item would fetch.
  assert(!/<[a-z]|!\[/i.test(logic.inertMarkdown('![a][1] <img src="file://h/a.png">')));
  assert.equal(logic.curseForgeDescription("< img src='x'><table background='x'><tr><td>a</td></tr></table>"), "&lt; img src='x'><table><tr><td>a</td></tr></table>");
}
// Quilt also runs Fabric's mods; the list of all versions comes without the changelogs.
{
  const q = loader => decodeURIComponent(logic.curseForgeSearchUrl('b', 'Mods', '', 'Featured', 0, loader, 0, 0, '26.3'));
  assert(q('Quilt').includes('&modLoaderTypes=[5,4]&') && !q('Quilt').includes('modLoaderType='));
  assert(q('Fabric').includes('&modLoaderType=4&') && !q('All loaders').includes('modLoader'));
  assert(logic.modrinthVersionsUrl('b', 'p', 'Mods', 'Fabric', '26.3').startsWith('b/project/p/version?include_changelog=false&game_versions='));
}
// Releases that do not fit: by game version, then date, then name.
{
  const v = (id, games, day) => ({ id, name: id, date_published: day && '2026-01-' + day, game_versions: games, loaders: ['fabric'] });
  const rows = logic.projectRows([v('a', ['1.9', '1.10'], '01'), v('b', ['1.20.1'], '02'), v('c', ['1.9'], '03'), v('d', ['1.10', '1.8'], '04'),
    v('e', ['1.20.1'], '02'), v('fits', ['1.21', '1.20.1'], ''), v('g', ['1.10'])], '1.21', 'Fabric', 'Mods');
  assert.deepEqual(Array.from(rows, r => r.id), ['fits', 'e', 'b', 'd', 'a', 'g', 'c']);
  assert.equal(rows[4].gameVersion, '1.10');
}
// What is asked again, and when.
{
  assert.deepEqual([404, 400, 200].map(s => logic.retryPause(s, 0, '', 60)), [-1, -1, -1]);
  assert.deepEqual([0, 429, 502].map(s => logic.retryPause(s, 0, '', 60)), [1500, 1500, 1500]);
  assert.equal(logic.retryPause(0, 1, '', 60), 5000);
  assert.equal(logic.retryPause(429, 0, '12', 60), 12000);
  assert.equal(logic.retryPause(429, 0, '0', 60), 1500);
  assert.equal(logic.retryPause(429, 0, '90', 60), -1);
  assert.equal(logic.retryPause(503, 0, 'no date', 60), 1500);
  const wait = logic.retryPause(503, 0, new Date(Date.now() + 20000).toUTCString(), 60);
  assert(wait > 15000 && wait <= 20000);
}
console.log('Description, sorting and retry checks passed');
