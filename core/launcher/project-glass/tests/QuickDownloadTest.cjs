// One-tap downloads (Main.qml, quickJobs): the functions themselves, with a stand-in bridge and
// release lookup. Nothing is downloaded.
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const root = path.join(__dirname, '..');
const files = fs.readdirSync(root, { recursive: true }).map(String).filter(f => f.endsWith('.qml') && !/^(backup|tests)/.test(f));
const qml = files.map(f => fs.readFileSync(path.join(root, f), 'utf8').replace(/\r\n/g, '\n')).find(t => t.includes('function canQuickDownload(entry)')) || '';
const start = qml.indexOf('function canQuickDownload(entry)'), end = qml.indexOf('Connections {', start);
assert(start > 0 && end > start);
let later = [], log = [], find = null, accept = true;
const c = vm.createContext({
  quickJobs: [], quickRun: 0, quickStarting: false, quickReady: true, selectedId: 'prism:a', targetLoader: 'Fabric', targetMinecraftVersion: '26.3',
  activePage: 'Download', downloadSelection: null, installRequested: false, missingModBusy: false, projectIntroduction: false, sidebarQuickVersion: '',
  favoriteKey: e => e.provider + ':' + e.projectId, tr: t => t, Qt: { callLater: f => { if (!later.includes(f)) later.push(f) } },
  beginDownload: e => { log.push('page ' + e.name); c.downloadSelection = e; },
  downloadData: { findRelease: (e, l, g, done) => { find = { e, l, g, done } }, dropFind: () => { find = null } },
  prismBridge: { installing: false, status: '', cancelInstall: () => finish('Installation cancelled'),
    installModrinth: (key, cat, id) => { if (!accept) { c.prismBridge.status = 'Select a stopped, installed instance first.'; return false } c.prismBridge.installing = true; log.push('install ' + id + ' ' + key); return true } },
});
vm.runInContext(qml.slice(start, end), c);
const flush = () => { while (later.length) later.shift()() };
const finish = status => { c.prismBridge.installing = false; c.prismBridge.status = status; c.quickFinished(); flush() };
const mod = (id, category = 'Mods') => ({ provider: 'Modrinth', projectId: id, name: id, category });
const state = e => (c.quickJob(e) || {}).state;
const A = mod('A'), B = mod('B'), C = mod('C');

// Three taps: one at a time, in order, each with the instance chosen at the tap.
c.downloadPressed(A, false); c.downloadPressed(B, false); c.downloadPressed(C, false);
assert.deepEqual([A, B, C].map(state), ['finding', 'waiting', 'waiting']);
find.done('', { raw: {} }); assert.equal(state(A), 'installing');
c.downloadPressed(C, false); assert.equal(state(C), undefined, 'a second tap takes a waiting one back');
finish('Installation complete'); assert.equal(state(A), 'done'); assert.equal(state(B), 'finding');
c.selectedId = 'prism:b'; assert.equal(state(B), undefined, 'another instance does not show it');
find.done('', { raw: {} }); assert.equal(log.at(-1), 'install B prism:a'); c.selectedId = 'prism:a';
c.downloadPressed(B, false); assert.equal(state(B), undefined, 'a tap while installing cancels');
// Failed: says so on the button, a tap tries again.
c.quickJobs = []; c.downloadPressed(A, false); find.done('Network unavailable', null); flush();
assert.equal(state(A), 'failed'); assert.equal(c.quickJob(A).message, 'Network unavailable');
c.downloadPressed(A, false); assert.equal(state(A), 'finding'); find.done('', { raw: {} }); finish('Installation failed · disk full'); assert.equal(state(A), 'failed');
// Nothing fits, or the instance refuses: the versions, with the reason.
c.quickJobs = []; log = []; c.downloadPressed(A, false); find.done('', null); flush();
assert.deepEqual(log, ['page A']); assert.equal(c.quickJobs.length, 0); assert.equal(c.installRequested, false);
c.downloadSelection = null; accept = false; c.downloadPressed(A, false); find.done('', { raw: {} }); flush();
assert.equal(c.installRequested, true); assert.equal(c.quickStarting, false); accept = true;
// Installed, a modpack, a vanilla target: the page, never an install.
c.downloadSelection = null; log = []; c.downloadPressed(A, true); c.downloadPressed(mod('P', 'Modpacks'), false);
c.targetLoader = 'Vanilla'; c.downloadPressed(B, false); assert.deepEqual(log, ['page A', 'page P', 'page B']); assert.equal(c.quickJobs.length, 0);
c.downloadPressed(mod('R', 'Resource packs'), false); assert.equal(find.e.projectId, 'R');
// Another install already runs: waits for it.
c.quickJobs = []; c.targetLoader = 'Fabric'; c.prismBridge.installing = true; c.downloadPressed(A, false); assert.equal(state(A), 'waiting');
finish('Installation complete'); assert.equal(state(A), 'finding');
console.log('One-tap download checks passed');
