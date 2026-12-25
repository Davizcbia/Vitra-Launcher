// One-tap downloads (Main.qml, quickJobs): the functions themselves, with a stand-in bridge and
// release lookup. Nothing is downloaded.
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const root = path.join(__dirname, '..');
const files = fs.readdirSync(root, { recursive: true }).map(String).filter(f => f.endsWith('.qml') && !/^(backup|tests)/.test(f));
const qml = files.map(f => fs.readFileSync(path.join(root, f), 'utf8').replace(/\r\n/g, '\n')).find(t => t.includes('function canQuickDownload(entry)')) || '';
const start = qml.indexOf('function canQuickDownload(entry)'), end = qml.indexOf('Connections {', start);
assert(start > 0 && end > start);
let later = [], log = [], accept = true;
const c = vm.createContext({
  quickJobs: [], quickRun: 0, quickStarting: false, quickReady: true, selectedId: 'prism:a', targetLoader: 'Fabric', targetMinecraftVersion: '26.3', fitDownloads: true, addRequiredMods: false,
  activePage: 'Download', downloadSelection: null, installRequested: false, missingModBusy: false, projectIntroduction: false, sidebarQuickVersion: '',
  favoriteKey: e => e.provider + ':' + e.projectId, tr: t => t, Qt: { callLater: f => { if (!later.includes(f)) later.push(f) } },
  beginDownload: e => { log.push('page ' + e.name); c.downloadSelection = e; },
  basket: { target: '', running: false, open: false, states: {} }, batchSheet: { shown: false, open: () => log.push('sheet') },
  prismBridge: { installing: false, status: '', installProgress: 0.5, batchRows: [], batchWaits: false, cancelInstall: () => finish('Installation cancelled'),
    installBatch: (key, items, fit, needed) => { if (!accept) { c.prismBridge.status = 'Select a stopped, installed instance first.'; return false }
      c.prismBridge.installing = true; c.prismBridge.batchRows = [{ version: '1' }]; log.push('install ' + items.map(i => i.projectId) + ' ' + key + ' ' + fit + ' ' + needed); return true } }
});
vm.runInContext(qml.slice(start, end), c);
const flush = () => { while (later.length) later.shift()() };
const finish = status => { c.prismBridge.installing = false; c.prismBridge.status = status; c.quickFinished(); flush() };
const mod = (id, category = 'Mods') => ({ provider: 'Modrinth', projectId: id, name: id, category });
const state = e => (c.quickJob(e) || {}).state;
const A = mod('A'), B = mod('B'), C = mod('C');

// Three taps: one at a time, in order, each with the instance chosen at the tap.
c.downloadPressed(A, false); c.downloadPressed(B, false); c.downloadPressed(C, false);
assert.deepEqual([A, B, C].map(state), ['installing', 'waiting', 'waiting']); assert.equal(c.quickJob(A).progress, 0.5);
c.downloadPressed(C, false); assert.equal(state(C), undefined, 'a second tap takes a waiting one back');
c.selectedId = 'prism:b'; assert.equal(state(B), undefined, 'another instance does not show it');
finish('Installation complete'); assert.equal(log.at(-1), 'install B prism:a true false'); c.selectedId = 'prism:a';
assert.equal(state(A), 'done'); assert.equal(state(B), 'installing');
c.downloadPressed(B, false); assert.equal(state(B), undefined, 'a tap while installing cancels');
// Failed: says so on the button, a tap tries again.
c.quickJobs = []; c.downloadPressed(A, false); finish('Installation failed · disk full');
assert.equal(state(A), 'failed'); assert.equal(c.quickJob(A).message, 'Installation failed · disk full');
c.downloadPressed(A, false); assert.equal(state(A), 'installing'); finish('Installation complete'); assert.equal(state(A), 'done');
// Nothing fits, or the instance refuses: the versions, with the reason.
c.quickJobs = []; log = []; c.downloadPressed(A, false); c.prismBridge.batchRows = [{ version: '', note: 'No version' }]; finish('Installation failed · A: No version');
assert.deepEqual(log, ['install A prism:a true false', 'page A']); assert.equal(c.quickJobs.length, 0); assert.equal(c.installRequested, false);
c.downloadSelection = null; accept = false; c.downloadPressed(A, false); flush();
assert.equal(c.installRequested, true); assert.equal(c.quickStarting, false); accept = true;
// The network failed: the card says so, the page of versions does not open.
c.downloadSelection = null; c.quickJobs = []; log = []; c.downloadPressed(A, false); c.prismBridge.batchRows = [{ version: '', offline: true, note: 'Network' }]; finish('Installation failed · Network');
assert.deepEqual(log, ['install A prism:a true false']); assert.equal(state(A), 'failed');
// It waits for the user: a tap shows the sheet again.
c.quickJobs = []; log = []; c.downloadPressed(A, false); c.prismBridge.batchWaits = true; c.downloadPressed(A, false); assert.equal(log.at(-1), 'sheet'); assert.equal(state(A), 'installing'); c.prismBridge.batchWaits = false; finish('Installation complete');
// One of several that are downloaded together: its own progress; a tap shows all of them.
c.downloadSelection = null; c.quickJobs = []; log = []; c.basket = { target: 'prism:a', running: true, states: { 'Modrinth:A': { phase: 'downloading', progress: 0.25, note: '' }, 'Modrinth:B': { phase: 'done', progress: 1, note: '' } } };
assert.equal(state(A), 'installing'); assert.equal(c.quickJob(A).progress, 0.25); assert.equal(state(B), 'done'); c.downloadPressed(A, false); assert.deepEqual(log, ['sheet']);
c.basket = { target: '', running: false, states: {} };
// Installed, a modpack, a vanilla target: the page, never an install.
c.downloadSelection = null; log = []; c.downloadPressed(A, true); c.downloadPressed(mod('P', 'Modpacks'), false);
c.targetLoader = 'Vanilla'; c.downloadPressed(B, false); assert.deepEqual(log, ['page A', 'page P', 'page B']); assert.equal(c.quickJobs.length, 0);
c.downloadPressed(mod('R', 'Resource packs'), false); assert.equal(log.at(-1), 'install R prism:a true false'); c.prismBridge.installing = false;
// Another install already runs: waits for it.
c.quickJobs = []; c.targetLoader = 'Fabric'; c.prismBridge.installing = true; c.downloadPressed(A, false); assert.equal(state(A), 'waiting');
finish('Installation complete'); assert.equal(state(A), 'installing');
console.log('One-tap download checks passed');
