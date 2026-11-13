
// Runtime NUI localization. The server sends the selected locale from Config.Locale.
let qLocale = 'en';
let qTranslations = {};
const qOriginalText = new WeakMap();
const qOriginalAttrs = new WeakMap();

// Debounce helper to prevent heavy layout recalculations on rapid input keypresses
function qDebounce(fn, delay = 120) {
  let timer = null;
  return function (...args) {
    if (timer) clearTimeout(timer);
    timer = setTimeout(() => fn.apply(this, args), delay);
  };
}

function qTranslateString(value) {
  if (typeof value !== 'string' || !value) return value;
  const exact = qTranslations[value];
  if (exact !== undefined) return exact;
  const trimmed = value.trim();
  if (qTranslations[trimmed] !== undefined) return value.replace(trimmed, qTranslations[trimmed]);
  return value;
}

function qTranslateNode(root = document.body) {
  if (!root) return;
  // Performance optimization: skip tree traversal if no translations are loaded
  if (!qTranslations || Object.keys(qTranslations).length === 0) return;
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  const nodes = [];
  while (walker.nextNode()) nodes.push(walker.currentNode);
  nodes.forEach(node => {
    const parent = node.parentElement;
    if (!parent || ['SCRIPT','STYLE'].includes(parent.tagName)) return;
    if (!qOriginalText.has(node)) qOriginalText.set(node, node.nodeValue);
    const original = qOriginalText.get(node);
    node.nodeValue = qTranslateString(original);
  });
  const elements = root.querySelectorAll ? [root, ...root.querySelectorAll('*')] : [];
  elements.forEach(el => {
    if (!el || !el.getAttribute) return;
    let attrs = qOriginalAttrs.get(el);
    if (!attrs) { attrs = {}; qOriginalAttrs.set(el, attrs); }
    ['placeholder','title','aria-label','value'].forEach(name => {
      if (!el.hasAttribute(name)) return;
      if (!(name in attrs)) attrs[name] = el.getAttribute(name);
      el.setAttribute(name, qTranslateString(attrs[name]));
    });
  });
  document.documentElement.lang = qLocale;
}
function qSetLocale(locale, translations) {
  qLocale = locale || 'en';
  qTranslations = translations || {};
  if (Object.keys(qTranslations).length > 0) {
    qTranslateNode(document.body);
  }
}
const qLocaleObserver = new MutationObserver(mutations => {
  if (!qTranslations || Object.keys(qTranslations).length === 0) return;
  for (const mutation of mutations) {
    mutation.addedNodes.forEach(node => {
      if (node.nodeType === 1) qTranslateNode(node);
      else if (node.nodeType === 3 && node.parentElement) qTranslateNode(node.parentElement);
    });
  }
});
window.addEventListener('DOMContentLoaded', () => {
  qLocaleObserver.observe(document.body, { childList: true, subtree: true });
});

const app = document.getElementById('app');
const stageLogin = document.getElementById('stage-login');
const stagePanel = document.getElementById('stage-panel');
const toast = document.getElementById('toast');
const cardRoot = document.getElementById('cardRoot');

const username = document.getElementById('username');
const password = document.getElementById('password');
const btnEnter = document.getElementById('btnEnter');
const togglePass = document.getElementById('togglePass');

function qCanAnimate(el) {
  // Solo animar apertura del panel y modales. Las vistas del menú van instantáneas (evita lag en CEF).
  return !!(el && el.classList && (el.id === 'app' || el.classList.contains('modalOverlay') || el.classList.contains('overlayModal') || el.classList.contains('quickMenu')));
}
function qShow(el) {
  if (!el || !el.classList) return;
  el.classList.remove('hidden', 'qsClosing', 'qsOpening');
  if (qCanAnimate(el)) {
    // Animación ligera solo en overlay (sin forzar reflow en cada cambio de menú)
    el.classList.add('qsOpening');
    setTimeout(() => el.classList.remove('qsOpening'), 180);
  }
}
function qHide(el) {
  if (!el || !el.classList) return;
  if (el.classList.contains('hidden')) return;
  el.classList.remove('qsOpening', 'qsClosing');
  // Vistas/stages: hide inmediato. App/modales: hide inmediato también (más fluido en FiveM).
  el.classList.add('hidden');
}

function nui(url, data) {
  return fetch(`https://${GetParentResourceName()}/${url}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(data || {})
  }).then(r => r.json()).catch(() => ({}));
}

function setStage(stage) {
  if (stage === 'panel') {
    qHide(stageLogin);
    qShow(stagePanel);
    cardRoot?.classList.add('panelMode');
    syncSettingsUi();
    requestDashboard();
  } else {
    qHide(stagePanel);
    qShow(stageLogin);
    cardRoot?.classList.remove('panelMode');
  }
}

// Simple toast helper (prevents "toastMsg is not defined" and keeps UI consistent)
let __toastTimer = null;
function toastMsg(message, durationMs = 2200) {
  try {
    if (!toast) return;
    toast.textContent = message || '';
    qShow(toast);
    if (__toastTimer) clearTimeout(__toastTimer);
    __toastTimer = setTimeout(() => {
      qHide(toast);
    }, durationMs);
  } catch (e) {
    console.log('[toast]', message);
  }
}


// Sidebar navigation
const sideBtns = document.querySelectorAll('.sideBtn[data-view]');
function markActiveSideButton(name) {
  sideBtns.forEach(b => b.classList.toggle('isActive', (b.dataset.view || 'home') === name));
}
sideBtns.forEach((btn) => {
  btn.addEventListener('click', () => {
    if (btn.classList.contains('isBlocked')) {
      toastMsg('Botón bloqueado para tu grupo');
      return;
    }
    setView(btn.dataset.view || 'home');
  });
});
const elStatOnline = document.getElementById('statOnline');
const elStatOnlineCard = document.getElementById('statOnlineCard');
const elStaffOnlineCount = document.getElementById('staffOnlineCount');
const elStaffAvg = document.getElementById('staffAvg');
const elStaffList = document.getElementById('staffList');

const elChartLine = document.getElementById('staffChartLine');
const elChartArea = document.getElementById('staffChartArea');
const elChartDots = document.getElementById('staffChartDots');
const elChartGrid = document.getElementById('staffChartGrid');
const elChartBars = document.getElementById('staffChartBars');
const elChartTooltip = document.getElementById('staffChartTooltip');
const elChartX = document.getElementById('staffChartX');

// Staff modal elements
const staffModal = document.getElementById('staffModal');
const mName = document.getElementById('mName');
const mId = document.getElementById('mId');
const mConnected = document.getElementById('mConnected');
const mUsername = document.getElementById('mUsername');
const mPassword = document.getElementById('mPassword');
const mEditUser = document.getElementById('mEditUser');
const mEditPass = document.getElementById('mEditPass');
const mSave = document.getElementById('mSave');
const mClose = document.getElementById('mClose');

const smChartLine = document.getElementById('staffModalChartLine');
const smChartArea = document.getElementById('staffModalChartArea');
const smChartDots = document.getElementById('staffModalChartDots');
const smChartGrid = document.getElementById('staffModalChartGrid');
const smChartBars = document.getElementById('staffModalChartBars');
const smChartTooltip = document.getElementById('staffModalChartTooltip');
const smChartX = document.getElementById('staffModalChartX');

// Announcements modal elements
const btnAnnouncements = document.getElementById('btnAnnouncements');
const btnNoclip = document.getElementById('btnNoclip');
const btnTags = document.getElementById('btnTags');
const btnDeleteVehicle = document.getElementById('btnDeleteVehicle');
const btnFixVehicle = document.getElementById('btnFixVehicle');
const quickMenu = document.getElementById('quickMenu');
const qaNoclip = document.getElementById('qaNoclip');
const qaInvisibility = document.getElementById('qaInvisibility');
const qaDeleteCar = document.getElementById('qaDeleteCar');
const quickBindButtons = document.querySelectorAll('.quickBindBtn');
// Players view elements
const viewHome = document.getElementById('view-home');
const viewPlayers = document.getElementById('view-players');
const viewConsole = document.getElementById('view-console');
const viewBans = document.getElementById('view-bans');
const viewGroups = document.getElementById('view-groups');
const viewSettings = document.getElementById('view-settings');
const viewAntiCheat = document.getElementById('view-anticheat');
const viewLiveMap = document.getElementById('view-livemap');
const viewMultiStream = document.getElementById('view-multistream');
let liveMapTimer = null;
let multiStreamPlayersTimer = null;
let multiStreamFrameTimer = null;
let multiStreamPending = new Map();
const viewPlayerDetail = document.getElementById('view-playerdetail');
const topTitleText = document.getElementById('topTitleText');
const homeActions = document.getElementById('homeActions');
const homeStaff = document.getElementById('homeStaff');

const liveConsole = document.getElementById('liveConsole');
const consoleDownloadLog = document.getElementById('consoleDownloadLog');
const statResources = document.getElementById('statResources');
const statCpu = document.getElementById('statCpu');
const statStopped = document.getElementById('statStopped');
const statPlayers = document.getElementById('statPlayers');
const statMemory = document.getElementById('statMemory');
const statTick = document.getElementById('statTick');
const resourcesList = document.getElementById('resourcesList');
const resourceSearch = document.getElementById('resourceSearch');
const resourceRefresh = document.getElementById('resourceRefresh');
const consoleCommandInput = document.getElementById('consoleCommandInput');
const consoleCommandSend = document.getElementById('consoleCommandSend');

const settingsProfileName = document.getElementById('settingsProfileName');
const settingsAvatar = document.getElementById('settingsAvatar');
const settingsAdminTime = document.getElementById('settingsAdminTime');
const settingsAdminRank = document.getElementById('settingsAdminRank');
const settingsPasswordPreview = document.getElementById('settingsPasswordPreview');
const settingsTogglePassword = document.getElementById('settingsTogglePassword');
const settingsChangePassword = document.getElementById('settingsChangePassword');
const settingsSaveBtn = document.getElementById('settingsSaveBtn');
const themePalette = document.getElementById('themePalette');

const playersSearch = document.getElementById('playersSearch');
const playersList = document.getElementById('playersList');
const playersEmpty = document.getElementById('playersEmpty');
const fltAll = document.getElementById('fltAll');
const fltOnline = document.getElementById('fltOnline');
const fltOffline = document.getElementById('fltOffline');
const bansSearch = document.getElementById('bansSearch');
const bansList = document.getElementById('bansList');
const bansEmpty = document.getElementById('bansEmpty');
const banFltAll = document.getElementById('banFltAll');
const banFltPermanent = document.getElementById('banFltPermanent');
const banFltDate = document.getElementById('banFltDate');

// Player detail elements
const playerBack = document.getElementById('playerBack');
const pdName = document.getElementById('pdName');
const pdId = document.getElementById('pdId');
const pdFirst = document.getElementById('pdFirst');
const pdLast = document.getElementById('pdLast');
const pdJob = document.getElementById('pdJob');
const pdJobRank = document.getElementById('pdJobRank');
const pdOrg = document.getElementById('pdOrg');
const pdCash = document.getElementById('pdCash');
const pdBank = document.getElementById('pdBank');
const pdVehicles = document.getElementById('pdVehicles');
const pdPropsEmpty = document.getElementById('pdPropsEmpty');

let currentPlayerId = null;

let playersCache = [];
let playersFilter = 'all';
let playersRefreshTimer = null;
let consoleRefreshTimer = null;
let consoleLogsCache = [];
let resourcesCache = [];
let currentProfileName = 'Admin';
let currentProfilePassword = 'password';
let totalServerPlayedMs = 0;
let totalServerPlayedFetchedAt = Date.now();
let adminSessionStartedAt = Date.now();
let settingsClockTimer = null;
let isEditingOwnPassword = false;
let sessionPermissions = {};
let quickMenuListeningAction = null;
let groupsCache = [];
let groupsStaffCache = [];
let bansCache = [];
let bansFilter = 'all';
let multiStreamPlayers = [];
let multiStreamSelected = new Map();
const msGrid = document.getElementById('msGrid');
const msPlayerList = document.getElementById('msPlayerList');
const msSearch = document.getElementById('msSearch');
const msCount = document.getElementById('msCount');
const msClear = document.getElementById('msClear');
let editingGroupName = null;
const settingsState = {
  lines: true,
  boxes: false,
  names: true,
  info: false,
  theme: '#ffffff',
  compactUi: false,
  showSideLabels: false,
  uiSounds: true,
  reduceMotion: false,
  highContrast: false
};

function setFilter(btn) {
  [fltAll, fltOnline, fltOffline].forEach(b => b?.classList.remove('isActive'));
  btn?.classList.add('isActive');
}

function setView(name) {
  if (name === 'console' && !hasPerm('console')) { toastMsg('Console bloqueada para tu grupo'); name = 'home'; }
  if (name === 'groups' && !hasPerm('assign_admin')) { toastMsg('Groups bloqueado para tu grupo'); name = 'home'; }
  if (name === 'bans' && !hasPerm('ban_player')) { toastMsg('Bans bloqueado para tu grupo'); name = 'home'; }
  if (playersRefreshTimer) { clearInterval(playersRefreshTimer); playersRefreshTimer = null; }
  if (consoleRefreshTimer) { clearInterval(consoleRefreshTimer); consoleRefreshTimer = null; }
  if (settingsClockTimer) { clearInterval(settingsClockTimer); settingsClockTimer = null; }
  if (liveMapTimer) { clearInterval(liveMapTimer); liveMapTimer = null; }
  if (multiStreamPlayersTimer) { clearInterval(multiStreamPlayersTimer); multiStreamPlayersTimer = null; }
  if (multiStreamFrameTimer) { clearInterval(multiStreamFrameTimer); multiStreamFrameTimer = null; }
  multiStreamPending.clear();

  // Hide instantáneo de todas las vistas (sin animaciones ni timeouts)
  const allViews = [viewHome, viewPlayers, viewConsole, viewBans, viewGroups, viewSettings, viewAntiCheat, viewLiveMap, viewMultiStream, viewPlayerDetail, homeActions, homeStaff];
  for (let i = 0; i < allViews.length; i++) {
    const v = allViews[i];
    if (v) v.classList.add('hidden');
  }

  if (name === 'players') {
    viewPlayers?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Players';
    requestPlayers();
    playersRefreshTimer = setInterval(requestPlayers, 5000);
  } else if (name === 'console') {
    viewConsole?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Console';
    requestConsoleData();
    consoleRefreshTimer = setInterval(requestConsoleData, 4000);
  } else if (name === 'anticheat') {
    viewAntiCheat?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Anti-Cheat';
    requestAntiCheatData();
  } else if (name === 'livemap') {
    viewLiveMap?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Mapa en vivo';
    drawLiveMapBase();
    requestLiveMap();
    liveMapTimer = setInterval(requestLiveMap, 4000);
  } else if (name === 'multistream') {
    viewMultiStream?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Multi Stream';
    requestMultiStreamPlayers();
    renderMultiStream();
    multiStreamPlayersTimer = setInterval(requestMultiStreamPlayers, 5000);
    // ~2.5 FPS suficiente y mucho más ligero para CEF/resmon
    multiStreamFrameTimer = setInterval(requestMultiStreamFrames, 400);
  } else if (name === 'bans') {
    viewBans?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Bans';
    requestBansData();
  } else if (name === 'groups') {
    viewGroups?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Groups';
    requestGroupsData();
  } else if (name === 'settings') {
    viewSettings?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Settings';
    requestSettingsData();
    syncSettingsUi();
    updateSettingsTime();
    settingsClockTimer = setInterval(updateSettingsTime, 30000);
  } else if (name === 'playerdetail') {
    viewPlayerDetail?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Players';
  } else {
    viewHome?.classList.remove('hidden');
    homeActions?.classList.remove('hidden');
    homeStaff?.classList.remove('hidden');
    if (topTitleText) topTitleText.textContent = 'Home';
    name = 'home';
  }

  markActiveSideButton(name === 'playerdetail' ? 'players' : name);
}

function consoleLineClass(level) {
  const val = String(level || 'info').toLowerCase();
  if (val === 'error') return 'isError';
  if (val === 'warning') return 'isWarning';
  if (val === 'success') return 'isSuccess';
  return 'isInfo';
}

const PERM_LABELS = { console:'Acceso a la console', give_items:'Give Items', revive:'Revive', manage_money:'Manage Money', ck_player:'Ck Player', add_vehicle:'Add vehicle', assign_admin:'Assign admin', clear_inventory:'Clear Inventory', ban_player:'Ban from server', kick_player:'Kick from server', noclip:'No clip', announcements:'Announcements', tags:'Tags' };
const PLAYER_FN_PERMS = { items:'give_items', revive:'revive', money:'manage_money', ck:'ck_player', spawnveh:'add_vehicle', clearinv:'clear_inventory', kick:'kick_player', ban:'ban_player', admin:'assign_admin' };
function hasPerm(key){ return sessionPermissions && sessionPermissions[key] === true; }
function setBlockedState(el, blocked, label){
  if (!el) return;
  el.classList.toggle('isBlocked', !!blocked);
  if (blocked) {
    el.setAttribute('aria-disabled', 'true');
    el.setAttribute('title', `Bloqueado: ${label || 'sin permiso'}`);
  } else {
    el.removeAttribute('aria-disabled');
    el.removeAttribute('title');
  }
}
function applyPermissionVisibility(){
  setBlockedState(document.querySelector('[data-view="console"]'), !hasPerm('console'), 'Console');
  setBlockedState(document.querySelector('[data-view="groups"]'), !hasPerm('assign_admin'), 'Groups');
  setBlockedState(document.querySelector('[data-view="bans"]'), !hasPerm('ban_player'), 'Bans');
  setBlockedState(btnAnnouncements, !hasPerm('announcements'), 'Announcements');
  setBlockedState(btnNoclip, !hasPerm('noclip'), 'No clip');
  setBlockedState(btnTags, !hasPerm('tags'), 'Tags');
  setBlockedState(btnAddVehicle, !hasPerm('add_vehicle'), 'Add vehicle');
  document.querySelectorAll('#view-playerdetail .funcBtn').forEach(btn => {
    const p = PLAYER_FN_PERMS[btn.dataset.fn];
    if (p) setBlockedState(btn, !hasPerm(p), PERM_LABELS[p] || p);
  });
}
function setPermissions(perms){ sessionPermissions = Array.isArray(perms) ? {} : (perms || {}); applyPermissionVisibility(); }
function escapeHtml(value) {
  return String(value ?? '').replace(/[&<>"']/g, ch => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#039;' }[ch]));
}

function renderConsoleLogs(logs) {
  consoleLogsCache = Array.isArray(logs) ? logs : [];
  if (!liveConsole) return;
  if (!consoleLogsCache.length) {
    liveConsole.innerHTML = '<div class="consoleEmpty">No console lines yet.</div>';
    return;
  }
  liveConsole.innerHTML = consoleLogsCache.map((line, index) => `
    <div class="consoleLine ${consoleLineClass(line.level)}">
      <span class="consoleNum">${index + 1}-</span>
      <span class="consoleTime">[${escapeHtml(line.time || '--:--:--')}]</span>
      <span class="consoleLevel">${escapeHtml(String(line.level || 'info').toUpperCase())}</span>
      <span class="consoleMsg">${escapeHtml(line.message || '')}</span>
    </div>
  `).join('');
  liveConsole.scrollTop = liveConsole.scrollHeight;
}

function renderServerMetrics(metrics) {
  const m = metrics || {};
  if (statResources) statResources.textContent = String(m.totalResources ?? 0);
  if (statCpu) statCpu.textContent = `${m.cpuPercent ?? 0}%`;
  if (statPlayers) statPlayers.textContent = `${m.playersOnline ?? 0}/${m.maxPlayers ?? 0}`;
  if (statMemory) statMemory.textContent = `${m.ramMb ?? m.memoryMb ?? 0} MB`;
  if (statStopped) statStopped.textContent = String(m.stoppedResources ?? 0);
  if (statTick) statTick.textContent = m.status || 'OK';
}

function renderResources() {
  if (!resourcesList) return;
  const q = (resourceSearch?.value || '').trim().toLowerCase();
  const filtered = (resourcesCache || []).filter(r => !q || String(r.name || '').toLowerCase().includes(q));
  if (!filtered.length) {
    resourcesList.innerHTML = '<div class="resourcesEmpty">No se encontraron resources.</div>';
    return;
  }
  resourcesList.innerHTML = filtered.map(r => {
    const state = String(r.state || '').toLowerCase();
    const isStarted = state === 'started' || state === 'starting';
    const name = escapeHtml(r.name || '');
    const actions = `
      <button class="resourceBtn ensure" type="button" data-kind="ensure" data-resource="${name}" title="Ensure (iniciar/reiniciar)">Ensure</button>
      ${isStarted
        ? `<button class="resourceBtn restart" type="button" data-kind="restart" data-resource="${name}" title="Restart">↻</button>
           <button class="resourceBtn stop" type="button" data-kind="stop" data-resource="${name}" title="Stop">Stop</button>`
        : `<button class="resourceBtn start" type="button" data-kind="start" data-resource="${name}" title="Start">Start</button>`
      }`;

    return `
    <div class="resourceItem ${isStarted ? 'isStarted' : 'isStopped'}">
      <div class="resourceMain">
        <span class="resourceDot ${isStarted ? 'isStarted' : 'isStopped'}"></span>
        <div class="resourceTexts">
          <div class="resourceName">${name}</div>
          <div class="resourceState">${escapeHtml(r.state || 'unknown')}</div>
        </div>
      </div>
      <div class="resourceActions">${actions}</div>
    </div>
  `;
  }).join('');
}

function applyConsoleData(payload) {
  renderConsoleLogs(payload?.logs || []);
  renderServerMetrics(payload?.metrics || {});
  resourcesCache = Array.isArray(payload?.resources) ? payload.resources : [];
  renderResources();
}

function requestConsoleData() {
  if (!hasPerm('console')) {
    renderConsoleLogs([]);
    resourcesCache = [];
    renderResources();
    return;
  }
  nui('getConsoleData', {})
    .then(applyConsoleData)
    .catch(() => {});
}

function submitConsoleCommand() {
  if (!hasPerm('console')) { toastMsg('No tienes permiso'); return; }
  const command = (consoleCommandInput?.value || '').trim();
  if (!command) return;
  nui('panelAction', { action: 'executeConsoleCommand', command })
    .then((res) => {
      if (res?.message) toastMsg(res.message);
      if (res?.ok && consoleCommandInput) consoleCommandInput.value = '';
      setTimeout(requestConsoleData, 250);
      setTimeout(requestConsoleData, 900);
    })
    .catch(() => toastMsg('No se pudo ejecutar el comando'));
}

function downloadConsoleLog() {
  if (!hasPerm('console')) { toastMsg('No tienes permiso'); return; }
  nui('downloadConsoleLog', {})
    .then((res) => {
      if (res?.ok) toastMsg(`Log guardado: ${res.file || 'logs/*.txt'}`);
      else toastMsg(res?.message || 'No se pudo guardar el log');
      setTimeout(requestConsoleData, 350);
    })
    .catch(() => toastMsg('No se pudo guardar el log'));
}



function formatSettingsDuration(ms) {
  const totalMin = Math.max(0, Math.floor((ms || 0) / 60000));
  const hours = Math.floor(totalMin / 60);
  const mins = totalMin % 60;
  return `${hours} h ${mins} min`;
}

function updateSettingsTime() {
  const liveMs = totalServerPlayedMs + Math.max(0, Date.now() - totalServerPlayedFetchedAt);
  if (settingsAdminTime) settingsAdminTime.textContent = formatSettingsDuration(liveMs);
}


function hexToRgbParts(hex) {
  const raw = String(hex || '').trim().replace('#', '');
  const normalized = raw.length === 3 ? raw.split('').map(c => c + c).join('') : raw;
  if (!/^[0-9a-fA-F]{6}$/.test(normalized)) return { r: 139, g: 198, b: 234 };
  const num = parseInt(normalized, 16);
  return { r: (num >> 16) & 255, g: (num >> 8) & 255, b: num & 255 };
}

function applyThemeColor(hex) {
  if (!hex || typeof hex !== 'string') hex = '#FFFFFF';
  if (!hex.startsWith('#')) hex = '#' + hex;
  if (!/^#[0-9A-Fa-f]{6}$/.test(hex) && !/^#[0-9A-Fa-f]{3}$/.test(hex)) {
    hex = '#FFFFFF';
  }
  hex = hex.toUpperCase();

  const rgb = hexToRgb(hex);
  const root = document.documentElement;

  // Accent Theme Variables
  root.style.setProperty('--accent-theme', hex);
  root.style.setProperty('--accent-rgb', `${rgb.r}, ${rgb.g}, ${rgb.b}`);
  root.style.setProperty('--accent-soft', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.15)`);
  root.style.setProperty('--accent-soft-strong', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.28)`);
  root.style.setProperty('--accent-border', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.45)`);
  root.style.setProperty('--accent-border-strong', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.7)`);
  root.style.setProperty('--accent-glow', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.25)`);
  root.style.setProperty('--zyra-yellow', hex);
  root.style.setProperty('--zyra-yellow2', hex);
  root.style.setProperty('--zyra-blue', hex);
  root.style.setProperty('--primary', hex);

  // Dynamic Background Theme Colors (transforms the black #000000 background)
  if (hex === '#FFFFFF' || hex === '#000000' || hex === '#18181B' || hex === '#27272A') {
    // Pure Black & White Monochromatic Mode
    root.style.setProperty('--theme-bg-bezel', '#000000');
    root.style.setProperty('--theme-bg-card', '#000000');
    root.style.setProperty('--theme-bg-side', '#000000');
    root.style.setProperty('--theme-bg-panel', '#09090b');
    root.style.setProperty('--theme-bg-subpanel', '#050505');
    root.style.setProperty('--theme-border', 'rgba(255, 255, 255, 0.12)');
  } else {
    // Rich Dark Tinted Background Mode based on selected color
    const rCard = Math.round(rgb.r * 0.10);
    const gCard = Math.round(rgb.g * 0.10);
    const bCard = Math.round(rgb.b * 0.10);

    const rSide = Math.round(rgb.r * 0.07);
    const gSide = Math.round(rgb.g * 0.07);
    const bSide = Math.round(rgb.b * 0.07);

    const rPanel = Math.round(rgb.r * 0.05);
    const gPanel = Math.round(rgb.g * 0.05);
    const bPanel = Math.round(rgb.b * 0.05);

    const rSub = Math.round(rgb.r * 0.03);
    const gSub = Math.round(rgb.g * 0.03);
    const bSub = Math.round(rgb.b * 0.03);

    root.style.setProperty('--theme-bg-bezel', `rgb(${rSide}, ${gSide}, ${bSide})`);
    root.style.setProperty('--theme-bg-card', `rgb(${rCard}, ${gCard}, ${bCard})`);
    root.style.setProperty('--theme-bg-side', `rgb(${rSide}, ${gSide}, ${bSide})`);
    root.style.setProperty('--theme-bg-panel', `rgb(${rPanel}, ${gPanel}, ${bPanel})`);
    root.style.setProperty('--theme-bg-subpanel', `rgb(${rSub}, ${gSub}, ${bSub})`);
    root.style.setProperty('--theme-border', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.25)`);
  }

  // Update UI Elements
  const prevCircle = document.getElementById('colorPreviewCircle');
  if (prevCircle) prevCircle.style.background = hex;

  const prevHex = document.getElementById('colorPreviewHex');
  if (prevHex) prevHex.textContent = hex;

  const hexInput = document.getElementById('colorHexInput');
  if (hexInput && document.activeElement !== hexInput) {
    hexInput.value = hex;
  }

  // Active class on swatches
  document.querySelectorAll('.colorSwatch').forEach(sw => {
    const swColor = sw.dataset.color?.toUpperCase();
    sw.classList.toggle('isActive', swColor === hex);
  });

  // Save preference
  try {
    localStorage.setItem('zyra_ui_theme_color', hex);
  } catch (e) {}

  if (typeof nui === 'function') {
    nui('saveThemeColor', { color: hex }).catch(() => {});
  }
}

function applyUiPrefs() {
  const root = document.documentElement;
  root.classList.toggle('ui-compact', !!settingsState.compactUi);
  root.classList.toggle('ui-side-labels', !!settingsState.showSideLabels);
  root.classList.toggle('ui-reduce-motion', !!settingsState.reduceMotion);
  root.classList.toggle('ui-high-contrast', !!settingsState.highContrast);
  document.querySelectorAll('[data-switch]').forEach(btn => {
    const key = btn.dataset.switch;
    const on = !!settingsState[key];
    btn.classList.toggle('isOn', on);
    btn.setAttribute('aria-pressed', on ? 'true' : 'false');
  });
}

function requestSettingsData() {
  nui('getSettingsData', {})
    .then((res) => {
      if (!res?.ok) return;
      currentProfileName = res.profileName || currentProfileName || 'Admin';
      currentProfilePassword = res.password || currentProfilePassword || 'password';
      totalServerPlayedMs = Math.max(0, Number(res.totalPlayedSeconds || 0)) * 1000;
      totalServerPlayedFetchedAt = Date.now();
      if (settingsAdminRank) settingsAdminRank.textContent = res.rank || (dashboardIsOwner ? 'OWNER' : 'ADMIN');
      syncSettingsUi();
      updateSettingsTime();
    })
    .catch(() => {});
}

function syncSettingsUi() {
  if (settingsProfileName) settingsProfileName.textContent = currentProfileName || 'Admin';
  if (settingsAvatar) settingsAvatar.textContent = (currentProfileName || 'A').trim().slice(0, 1).toUpperCase() || 'A';
  if (settingsAdminRank) settingsAdminRank.textContent = dashboardIsOwner ? 'OWNER' : 'ADMIN';
  if (settingsPasswordPreview) {
    if (!isEditingOwnPassword) settingsPasswordPreview.value = currentProfilePassword || 'password';
    settingsPasswordPreview.disabled = !isEditingOwnPassword;
    settingsPasswordPreview.readOnly = !isEditingOwnPassword;
  }
  if (settingsChangePassword) {
    settingsChangePassword.textContent = isEditingOwnPassword ? 'Apply password' : 'Change password';
  }
  document.querySelectorAll('[data-switch]').forEach(btn => {
    const key = btn.dataset.switch;
    btn.classList.toggle('isOn', !!settingsState[key]);
    btn.setAttribute('aria-pressed', settingsState[key] ? 'true' : 'false');
  });
  applyThemeColor(settingsState.theme || '#ffffff');
  applyUiPrefs();
}

function loadSettingsState() {
  try {
    const raw = localStorage.getItem('zyra_adminpanel_settings_v1');
    if (!raw) return;
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object') return;
    Object.assign(settingsState, parsed);
    if (!settingsState.theme) settingsState.theme = '#ffffff';
  } catch (_) {}
}

function saveSettingsState() {
  try {
    localStorage.setItem('zyra_adminpanel_settings_v1', JSON.stringify(settingsState));
  } catch (_) {}
}

function moneyFmt(n){
  const num = Number(n || 0);
  return '$ ' + num.toLocaleString('en-US');
}

function renderPlayerDetail(payload){
  if (!payload?.ok) {
    toastMsg(payload?.message || 'No se pudo cargar el jugador');
    return;
  }
  const p = payload.player || {};
  currentPlayerId = p.id;

  if (pdName) pdName.textContent = p.name || '-';
  if (pdId) pdId.textContent = `#${p.id ?? '-'}`;
  if (pdFirst) pdFirst.textContent = p.firstname || '-';
  if (pdLast) pdLast.textContent = p.lastname || '-';
  if (pdJob) pdJob.textContent = p.job || '-';
  if (pdJobRank) pdJobRank.textContent = (p.jobGrade !== '' ? p.jobGrade : '-') || '-';
  if (pdOrg) pdOrg.textContent = p.organization || 'None';
  if (pdCash) pdCash.textContent = moneyFmt(p.cash);
  if (pdBank) pdBank.textContent = moneyFmt(p.bank);

  // Properties (placeholder)
  if (pdPropsEmpty) {
    pdPropsEmpty.innerHTML = `<div class="tableEmpty">This player has no properties</div>`;
  }

  // Vehicles
  if (pdVehicles) {
    const list = Array.isArray(payload.vehicles) ? payload.vehicles : [];
    pdVehicles.innerHTML = '';
    if (!list.length) {
      pdVehicles.innerHTML = `<div class="tableEmpty">No vehicles</div>`;
    } else {
      for (const v of list) {
        const row = document.createElement('div');
        row.className = 'tableRow';
        row.innerHTML = `
          <div>${escapeHtml(v.name || '-')}</div>
          <div>${escapeHtml(v.plate || '-')}</div>
          <div>${escapeHtml(v.parking || '-')}</div>
          <button class="xBtn" type="button" title="Remove">×</button>
        `;
        row.querySelector('.xBtn')?.addEventListener('click', (e) => {
          e.preventDefault();
          e.stopPropagation();
          openVehDelModal(v);
        });
        pdVehicles.appendChild(row);
      }
    }
  }

  setView('playerdetail');
}

function openPlayerDetail(id){
  nui('getPlayerDetails', { id }).then(renderPlayerDetail).catch(() => {
    toastMsg('No se pudo cargar el jugador');
  });
}

playerBack?.addEventListener('click', () => setView('players'));


// Kick modal elements
const kickModal = document.getElementById('kickModal');
const kickReason = document.getElementById('kickReason');
const kickCancel = document.getElementById('kickCancel');
const kickConfirm = document.getElementById('kickConfirm');
const banModal = document.getElementById('banModal');
const banReason = document.getElementById('banReason');
const banPermanent = document.getElementById('banPermanent');
const banDate = document.getElementById('banDate');
const banDateWrap = document.getElementById('banDateWrap');
const banCancel = document.getElementById('banCancel');
const banConfirm = document.getElementById('banConfirm');
// Spawn vehicle modal elements
const spawnVehModal = document.getElementById('spawnVehModal');
const spawnVehModel = document.getElementById('spawnVehModel');
const spawnVehCancel = document.getElementById('spawnVehCancel');
const spawnVehConfirm = document.getElementById('spawnVehConfirm');
// Clear inventory modal elements
const clearInvModal = document.getElementById('clearInvModal');
const clearInvCancel = document.getElementById('clearInvCancel');
const clearInvConfirm = document.getElementById('clearInvConfirm');
// Kill confirm modal elements
const killModal = document.getElementById('killModal');
const killCancel = document.getElementById('killCancel');
const killConfirm = document.getElementById('killConfirm');
// Revive confirm modal elements
const reviveModal = document.getElementById('reviveModal');
const reviveCancel = document.getElementById('reviveCancel');
const reviveConfirm = document.getElementById('reviveConfirm');
// Freeze confirm modal elements
const freezeModal = document.getElementById('freezeModal');
const freezeCancel = document.getElementById('freezeCancel');
const freezeConfirm = document.getElementById('freezeConfirm');

// Change skin confirm modal elements
const skinModal = document.getElementById('skinModal');
const skinCancel = document.getElementById('skinCancel');
const skinConfirm = document.getElementById('skinConfirm');

// Manage money modal elements
const manageMoneyModal = document.getElementById('manageMoneyModal');
const manageMoneyAmount = document.getElementById('manageMoneyAmount');
const manageMoneyType = document.getElementById('manageMoneyType');

// CK modal elements
const ckModal = document.getElementById('ckModal');
const ckCharsList = document.getElementById('ckCharsList');
const ckClose = document.getElementById('ckClose');
const ckCancel = document.getElementById('ckCancel');
const ckConfirm = document.getElementById('ckConfirm');
let ckSelectedCitizenId = null;

// Vehicle delete modal elements
const vehDelModal = document.getElementById('vehDelModal');
const vehDelName = document.getElementById('vehDelName');
const vehDelPlate = document.getElementById('vehDelPlate');
const vehDelClose = document.getElementById('vehDelClose');
const vehDelCancel = document.getElementById('vehDelCancel');
const vehDelConfirm = document.getElementById('vehDelConfirm');
let vehDelSelected = null;

const manageMoneyCancel = document.getElementById('manageMoneyCancel');
const manageMoneyConfirm = document.getElementById('manageMoneyConfirm');


// Assign job modal elements
const assignJobModal = document.getElementById('assignJobModal');
const assignJobSelect = document.getElementById('assignJobSelect');
const assignGradeSelect = document.getElementById('assignGradeSelect');
const assignJobCancel = document.getElementById('assignJobCancel');
const assignJobApply = document.getElementById('assignJobApply');
let __qbJobsCache = [];

// Give items modal elements
const giveItemsModal = document.getElementById('giveItemsModal');
const giveItemsSearch = document.getElementById('giveItemsSearch');
const giveItemsList = document.getElementById('giveItemsList');
const giveItemsEmpty = document.getElementById('giveItemsEmpty');
const giveSelectedList = document.getElementById('giveSelectedList');
const giveSelectedEmpty = document.getElementById('giveSelectedEmpty');
const giveItemsCancel = document.getElementById('giveItemsCancel');
const giveItemsConfirm = document.getElementById('giveItemsConfirm');

let __qbItemsCache = [];          // [{name,label,image}]
let __giveSelected = new Map();  // name -> {name,label,amount}

// Give vehicles modal elements
const btnAddVehicle = document.getElementById('btnAddVehicle');
const giveVehiclesModal = document.getElementById('giveVehiclesModal');
const giveVehiclesSearch = document.getElementById('giveVehiclesSearch');
const giveVehiclesList = document.getElementById('giveVehiclesList');
const giveVehiclesEmpty = document.getElementById('giveVehiclesEmpty');
const giveVehiclesSelectedList = document.getElementById('giveVehiclesSelectedList');
const giveVehiclesSelectedEmpty = document.getElementById('giveVehiclesSelectedEmpty');
const giveVehiclesCancel = document.getElementById('giveVehiclesCancel');
const giveVehiclesConfirm = document.getElementById('giveVehiclesConfirm');

let __qbVehiclesCache = [];       // [{model,label}]
let __vehSelected = new Map();    // model -> {model,label}


function openAssignJobModal(){
  if (!assignJobModal) return;

  // Reset selects
  if (assignJobSelect) assignJobSelect.innerHTML = '<option value="" selected disabled>Cargando...</option>';
  if (assignGradeSelect) assignGradeSelect.innerHTML = '<option value="" selected disabled>Selecciona un trabajo</option>';

  qShow(assignJobModal);

  // Fetch jobs from client (QBCore.Shared.Jobs)
  nui('getQbJobs', {})
    .then(res => {
      __qbJobsCache = Array.isArray(res?.jobs) ? res.jobs : [];
      renderJobsSelect();
    })
    .catch(() => {
      __qbJobsCache = [];
      renderJobsSelect();
      toastMsg('No se pudieron cargar los jobs.');
    });

  setTimeout(() => assignJobSelect?.focus(), 0);
}

function openManageMoneyModal(){
  if (!manageMoneyModal) return;
  if (manageMoneyAmount) manageMoneyAmount.value = '';
  if (manageMoneyType) manageMoneyType.value = 'bank';
  qShow(manageMoneyModal);
  setTimeout(() => manageMoneyAmount?.focus(), 0);
}

function closeCkModal(){
  ckSelectedCitizenId = null;
  if (ckConfirm) { ckConfirm.disabled = true; ckConfirm.setAttribute('disabled','disabled'); }
  if (ckModal) qHide(ckModal);
}

function renderCkCharacters(list){
  if (!ckCharsList) return;
  ckCharsList.innerHTML = '';
  if (!Array.isArray(list) || list.length === 0){
    ckCharsList.innerHTML = '<div class="muted">No se encontraron personajes para este usuario.</div>';
    return;
  }

  list.forEach((c, i) => {
    const citizenid = c.citizenid || '';
    const name = escapeHtml(c.name || citizenid || 'Unknown');
    const meta = escapeHtml(c.meta || citizenid || '');
    const row = document.createElement('label');
    row.className = 'ckRow';
    row.innerHTML = `
      <div class="ckLeft">
        <input class="ckRadio" type="radio" name="ckChar" value="${escapeHtml(citizenid)}" />
        <div style="min-width:0">
          <div class="ckName">${name}</div>
          <div class="ckMeta">${meta}</div>
        </div>
      </div>
    `;
    row.querySelector('input')?.addEventListener('change', (e) => {
      ckSelectedCitizenId = e.target.value;
      if (ckConfirm) {
        ckConfirm.disabled = !ckSelectedCitizenId;
        if (!ckConfirm.disabled) ckConfirm.removeAttribute('disabled');
      }
    });
    ckCharsList.appendChild(row);
  });
}

function openCkModal(){
  if (!ckModal || !ckCharsList) return;
  ckSelectedCitizenId = null;
  if (ckConfirm) { ckConfirm.disabled = true; ckConfirm.setAttribute('disabled','disabled'); }

  ckCharsList.innerHTML = '<div class="muted">Cargando personajes...</div>';
  qShow(ckModal);

  nui('getPlayerCharacters', { id: currentPlayerId })
    .then(res => {
      if (res && res.ok === false){
        ckCharsList.innerHTML = `<div class="muted">${escapeHtml(res.message || 'No se pudieron cargar los personajes.')}</div>`;
        return;
      }
      renderCkCharacters(res?.characters || []);
    })
    .catch(() => {
      ckCharsList.innerHTML = '<div class="muted">No se pudieron cargar los personajes.</div>';
    });
}


function closeManageMoneyModal(){
  qHide(manageMoneyModal);
}

function closeAssignJobModal(){
  qHide(assignJobModal);
}

function renderJobsSelect(){
  if (!assignJobSelect) return;

  const jobs = Array.isArray(__qbJobsCache) ? __qbJobsCache.slice() : [];
  if (!jobs.length) {
    assignJobSelect.innerHTML = '<option value="" selected disabled>No hay jobs</option>';
    if (assignGradeSelect) assignGradeSelect.innerHTML = '<option value="" selected disabled>Sin rangos</option>';
    return;
  }

  assignJobSelect.innerHTML = '<option value="" selected disabled>Selecciona un trabajo</option>' +
    jobs.map(j => `<option value="${escapeHtml(j.name)}">${escapeHtml(j.label || j.name)}</option>`).join('');

  // Auto-select first job to show ranks quickly
  assignJobSelect.value = jobs[0].name;
  renderGradesForJob(jobs[0].name);
}

function renderGradesForJob(jobName){
  if (!assignGradeSelect) return;
  const job = (Array.isArray(__qbJobsCache) ? __qbJobsCache : []).find(j => j.name === jobName);
  const grades = Array.isArray(job?.grades) ? job.grades.slice() : [];
  if (!grades.length) {
    assignGradeSelect.innerHTML = '<option value="" selected disabled>Sin rangos</option>';
    return;
  }

  assignGradeSelect.innerHTML = grades
    .map(g => `<option value="${g.grade}">${escapeHtml(g.label || ('Grade ' + g.grade))}</option>`)
    .join('');

  // Default to lowest grade
  assignGradeSelect.value = String(grades[0].grade);
}


function openGiveItemsModal(){
  if (!giveItemsModal) return;
  __giveSelected = new Map();
  if (giveSelectedList) giveSelectedList.innerHTML = '';
  if (giveSelectedEmpty) qShow(giveSelectedEmpty);
  if (giveItemsSearch) giveItemsSearch.value = '';
  if (giveItemsList) giveItemsList.innerHTML = '';
  if (giveItemsEmpty) qHide(giveItemsEmpty);

  qShow(giveItemsModal);

  // Fetch items from client (QBCore.Shared.Items)
  nui('getQbItems', {})
    .then(res => {
      __qbItemsCache = Array.isArray(res?.items) ? res.items : [];
      renderGiveItemsList();
    })
    .catch(() => {
      __qbItemsCache = [];
      renderGiveItemsList();
      toastMsg('No se pudieron cargar los ítems.');
    });

  setTimeout(() => giveItemsSearch?.focus(), 0);
}

function closeGiveItemsModal(){
  qHide(giveItemsModal);
}

function renderGiveItemsList(){
  if (!giveItemsList) return;
  const term = normalize(giveItemsSearch?.value);
  let list = Array.isArray(__qbItemsCache) ? __qbItemsCache.slice() : [];
  if (term) {
    list = list.filter(it => normalize(it.name).includes(term) || normalize(it.label).includes(term));
  }

  if (!list.length) {
    giveItemsList.innerHTML = '';
    qShow(giveItemsEmpty);
    return;
  }
  qHide(giveItemsEmpty);

  giveItemsList.innerHTML = list.map(it => `
    <div class="giveItemRow" data-name="${escapeHtml(it.name)}">
      <div class="giveItemName">${escapeHtml(it.name)}</div>
      <div class="giveItemLabel">${escapeHtml(it.label || it.name)}</div>
    </div>
  `).join('');
}

function renderGiveSelected(){
  if (!giveSelectedList) return;
  const selectedArr = Array.from(__giveSelected.values());
  if (!selectedArr.length) {
    giveSelectedList.innerHTML = '';
    qShow(giveSelectedEmpty);
    return;
  }
  qHide(giveSelectedEmpty);

  giveSelectedList.innerHTML = selectedArr.map(it => `
    <div class="giveSelRow" data-name="${escapeHtml(it.name)}">
      <div class="giveSelLeft">
        <div class="giveSelLabel">${escapeHtml(it.label || it.name)}</div>
        <div class="giveSelName">${escapeHtml(it.name)}</div>
      </div>
      <div class="giveSelRight">
        <input class="giveQty" type="number" min="1" max="100000" step="1" value="${escapeHtml(String(it.amount || 1))}" />
        <button class="giveRemove" type="button" title="Quitar">×</button>
      </div>
    </div>
  `).join('');
}

// =====================
// Give vehicles modal
// =====================
function openGiveVehiclesModal(){
  if (!giveVehiclesModal) return;
  __vehSelected = new Map();
  __qbVehiclesCache = [];
  if (giveVehiclesSelectedList) giveVehiclesSelectedList.innerHTML = '';
  if (giveVehiclesSelectedEmpty) qShow(giveVehiclesSelectedEmpty);
  if (giveVehiclesSearch) giveVehiclesSearch.value = '';
  if (giveVehiclesList) giveVehiclesList.innerHTML = '';
  if (giveVehiclesEmpty) {
    giveVehiclesEmpty.textContent = 'Cargando vehículos…';
    qShow(giveVehiclesEmpty);
  }

  qShow(giveVehiclesModal);

  let settled = false;
  const failTimer = setTimeout(() => {
    if (settled) return;
    settled = true;
    __qbVehiclesCache = [];
    if (giveVehiclesEmpty) {
      giveVehiclesEmpty.textContent = 'Tiempo agotado al cargar. Cierra y vuelve a abrir.';
      qShow(giveVehiclesEmpty);
    }
    toastMsg('No se pudieron cargar los vehículos (timeout).');
  }, 12000);

  nui('getQbVehicles', {})
    .then(res => {
      if (settled) return;
      settled = true;
      clearTimeout(failTimer);
      __qbVehiclesCache = Array.isArray(res?.vehicles) ? res.vehicles : [];
      if (!__qbVehiclesCache.length) {
        if (giveVehiclesEmpty) {
          giveVehiclesEmpty.textContent = res?.message || 'No hay vehículos en el catálogo del servidor.';
        }
      }
      renderGiveVehiclesList();
      if (!res?.ok && res?.message) toastMsg(res.message);
    })
    .catch(() => {
      if (settled) return;
      settled = true;
      clearTimeout(failTimer);
      __qbVehiclesCache = [];
      if (giveVehiclesEmpty) {
        giveVehiclesEmpty.textContent = 'Error al cargar vehículos.';
        qShow(giveVehiclesEmpty);
      }
      renderGiveVehiclesList();
      toastMsg('No se pudieron cargar los vehículos.');
    });

  setTimeout(() => giveVehiclesSearch?.focus(), 0);
}

function closeGiveVehiclesModal(){
  qHide(giveVehiclesModal);
}

function renderGiveVehiclesList(){
  if (!giveVehiclesList) return;
  const term = normalize(giveVehiclesSearch?.value);
  let list = Array.isArray(__qbVehiclesCache) ? __qbVehiclesCache.slice() : [];
  if (term) {
    list = list.filter(v => normalize(v.model).includes(term) || normalize(v.label).includes(term));
  }

  if (!list.length) {
    giveVehiclesList.innerHTML = '';
    if (giveVehiclesEmpty) {
      if (!term && !(Array.isArray(__qbVehiclesCache) && __qbVehiclesCache.length)) {
        // keep loading / error text set by openGiveVehiclesModal
        if (!giveVehiclesEmpty.textContent || giveVehiclesEmpty.textContent === 'No hay vehículos.') {
          giveVehiclesEmpty.textContent = 'No hay vehículos.';
        }
      } else {
        giveVehiclesEmpty.textContent = term ? 'Sin resultados para esa búsqueda.' : 'No hay vehículos.';
      }
      qShow(giveVehiclesEmpty);
    }
    return;
  }
  qHide(giveVehiclesEmpty);

  // Render capped list to avoid freezing CEF with huge catalogs
  const fragParts = [];
  const maxRender = Math.min(list.length, 800);
  for (let i = 0; i < maxRender; i++) {
    const v = list[i];
    fragParts.push(`<div class="giveItemRow" data-model="${escapeHtml(v.model)}"><div class="giveItemName">${escapeHtml(v.model)}</div><div class="giveItemLabel">${escapeHtml(v.label || v.model)}</div></div>`);
  }
  if (list.length > maxRender) {
    fragParts.push(`<div class="giveItemRow giveItemHint">Mostrando ${maxRender} de ${list.length}. Usa el buscador para filtrar.</div>`);
  }
  giveVehiclesList.innerHTML = fragParts.join('');
}

function renderGiveVehiclesSelected(){
  if (!giveVehiclesSelectedList) return;
  const arr = Array.from(__vehSelected.values());
  giveVehiclesSelectedList.innerHTML = '';
  if (!arr.length) {
    qShow(giveVehiclesSelectedEmpty);
    return;
  }
  qHide(giveVehiclesSelectedEmpty);

  for (const v of arr) {
    const row = document.createElement('div');
    row.className = 'giveSelRow';
    row.setAttribute('data-model', v.model);
    row.innerHTML = `
      <div class="giveSelLeft">
        <div class="giveSelLabel">${escapeHtml(v.label || v.model)}</div>
        <div class="giveSelName">${escapeHtml(v.model)}</div>
      </div>
      <div class="giveSelRight">
        <button class="giveRemove" type="button" title="Quitar">×</button>
      </div>
    `;
    giveVehiclesSelectedList.appendChild(row);
  }
}

// Teleport confirm modal elements
const tpModal = document.getElementById('tpModal');
const tpCancel = document.getElementById('tpCancel');
const tpConfirm = document.getElementById('tpConfirm');

// Bring here confirm modal elements
const bringModal = document.getElementById('bringModal');
const bringCancel = document.getElementById('bringCancel');
const bringConfirm = document.getElementById('bringConfirm');



function openKickModal() {
  if (!kickModal) return;
  if (!currentPlayerId) return;
  if (kickReason) kickReason.value = '';
  qShow(kickModal);
  setTimeout(() => kickReason?.focus(), 50);
}

function closeKickModal() {
  qHide(kickModal);
}

function refreshBanModalUi() {
  if (!banDateWrap || !banDate) return;
  const permanent = !!banPermanent?.checked;
  banDateWrap.style.display = permanent ? 'none' : '';
  banDate.disabled = permanent;
}

function openBanModal() {
  if (!banModal || !currentPlayerId) return;
  if (banReason) banReason.value = '';
  if (banPermanent) banPermanent.checked = false;
  if (banDate) {
    const later = new Date(Date.now() + 24 * 60 * 60 * 1000);
    banDate.value = later.toISOString().slice(0,16);
  }
  refreshBanModalUi();
  qShow(banModal);
  setTimeout(() => banReason?.focus(), 50);
}

function closeBanModal() {
  qHide(banModal);
}

// kick modal actions
kickCancel?.addEventListener('click', () => closeKickModal());
kickConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeKickModal();
  const reason = (kickReason?.value || '').trim();
  if (!reason) {
    toastMsg('Escribe una razón para el kick.');
    kickReason?.focus();
    return;
  }
  closeKickModal();
  nui('panelAction', { action: 'kickConfirm', id: currentPlayerId, reason }).catch(() => {});
});

banPermanent?.addEventListener('change', refreshBanModalUi);
banCancel?.addEventListener('click', () => closeBanModal());
banConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeBanModal();
  const reason = (banReason?.value || '').trim();
  const permanent = !!banPermanent?.checked;
  const expiresAt = (banDate?.value || '').trim();
  if (!reason) {
    toastMsg('Escribe una razón para el baneo.');
    banReason?.focus();
    return;
  }
  if (!permanent && !expiresAt) {
    toastMsg('Selecciona una fecha de fin del baneo.');
    banDate?.focus();
    return;
  }
  if (banConfirm) {
    banConfirm.disabled = true;
    banConfirm.classList.add('isLoading');
  }
  nui('createBan', { id: currentPlayerId, reason, permanent, expiresAt })
    .then(res => {
      if (banConfirm) {
        banConfirm.disabled = false;
        banConfirm.classList.remove('isLoading');
      }
      if (res?.message) toastMsg(res.message);
      if (res?.ok) {
        closeBanModal();
        requestBansData();
        setTimeout(() => {
          if (currentPlayerId != null) openPlayerDetail(currentPlayerId);
        }, 150);
      }
    })
    .catch(() => {
      toastMsg('No se pudo crear el baneo');
      if (banConfirm) {
        banConfirm.disabled = false;
        banConfirm.classList.remove('isLoading');
      }
    });
});

// vehicle delete modal actions
function refreshPlayerAfterVehicleModal() {
  // "volver atrás" = cerrar modal y refrescar detalle
  if (currentPlayerId != null) {
    setTimeout(() => openPlayerDetail(currentPlayerId), 150);
  }
}

vehDelClose?.addEventListener('click', () => {
  closeVehDelModal();
  refreshPlayerAfterVehicleModal();
});
vehDelCancel?.addEventListener('click', () => {
  closeVehDelModal();
  refreshPlayerAfterVehicleModal();
});
vehDelConfirm?.addEventListener('click', () => {
  if (!vehDelSelected || !vehDelSelected.plate) {
    toastMsg('Selecciona un vehículo');
    return;
  }
  // enviar al client/server para borrar en BD
  nui('panelAction', { action: 'vehicleDelConfirm', id: currentPlayerId, plate: vehDelSelected.plate }).catch(() => {});
  closeVehDelModal();
  refreshPlayerAfterVehicleModal();
});

// ck modal actions
ckClose?.addEventListener('click', () => closeCkModal());
ckCancel?.addEventListener('click', () => closeCkModal());
ckConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeCkModal();
  if (!ckSelectedCitizenId) {
    toastMsg('Selecciona un personaje.');
    return;
  }
  // do not close until request is sent
  nui('panelAction', { action: 'ckConfirm', id: currentPlayerId, citizenid: ckSelectedCitizenId });
  closeCkModal();
});



// Vehicle delete modal helpers
function openVehDelModal(vehicle) {
  if (!vehDelModal) return;
  if (!currentPlayerId) return;
  if (!vehicle) return;

  vehDelSelected = {
    name: vehicle.name || vehicle.vehicle || '-',
    plate: vehicle.plate || ''
  };

  if (vehDelName) vehDelName.textContent = vehDelSelected.name;
  if (vehDelPlate) vehDelPlate.textContent = vehDelSelected.plate || '-';

  qShow(vehDelModal);
}

function closeVehDelModal() {
  qHide(vehDelModal);
  vehDelSelected = null;
}

// Spawn vehicle modal helpers
function openSpawnVehModal() {
  if (!spawnVehModal) return;
  if (spawnVehModel) spawnVehModel.value = '';
  qShow(spawnVehModal);
  setTimeout(() => spawnVehModel?.focus(), 50);
}

function closeSpawnVehModal() {
  qHide(spawnVehModal);
  // Si se abrió desde el Quick Menu (panel principal cerrado), liberar foco
  if (quickMenu?.classList.contains('hidden') && app?.classList.contains('hidden')) {
    nui('closeQuickMenu', {});
  }
}

// Clear inventory modal helpers
function openClearInvModal() {
  if (!clearInvModal) return;
  if (!currentPlayerId) return;
  qShow(clearInvModal);
}

function closeClearInvModal() {
  qHide(clearInvModal);
}

// Kill modal helpers
function openKillModal() {
  if (!killModal) return;
  if (!currentPlayerId) return;
  qShow(killModal);
}

function closeKillModal() {
  qHide(killModal);
}

// Revive modal helpers
function openReviveModal() {
  if (!reviveModal) return;
  if (!currentPlayerId) return;
  qShow(reviveModal);
}

function closeReviveModal() {
  qHide(reviveModal);
}


// Freeze modal helpers
function openFreezeModal() {
  if (!freezeModal) return;
  if (!currentPlayerId) return;
  qShow(freezeModal);
}

function closeFreezeModal() {
  qHide(freezeModal);
}

// Change skin modal helpers
function openSkinModal() {
  if (!skinModal) return;
  if (!currentPlayerId) return;
  qShow(skinModal);
}

function closeSkinModal() {
  qHide(skinModal);
}

// Teleport modal helpers
function openTpModal() {
  if (!tpModal) return;
  if (!currentPlayerId) return;
  qShow(tpModal);
}

function closeTpModal() {
  qHide(tpModal);
}

// bring here modal helpers
function openBringModal() {
  if (!bringModal) return;
  if (!currentPlayerId) return;
  qShow(bringModal);
}

function closeBringModal() {
  qHide(bringModal);
}

// clear inventory modal actions
clearInvCancel?.addEventListener('click', () => closeClearInvModal());
clearInvConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeClearInvModal();
  closeClearInvModal();
  nui('panelAction', { action: 'clearInvConfirm', id: currentPlayerId });
});

// kill modal actions
killCancel?.addEventListener('click', () => closeKillModal());
killConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeKillModal();
  closeKillModal();
  nui('panelAction', { action: 'killConfirm', id: currentPlayerId });
});

// revive modal actions
reviveCancel?.addEventListener('click', () => closeReviveModal());
reviveConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeReviveModal();
  closeReviveModal();
  nui('panelAction', { action: 'reviveConfirm', id: currentPlayerId });
});

// change skin modal actions
skinCancel?.addEventListener('click', () => closeSkinModal());
skinConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeSkinModal();
  closeSkinModal();
  nui('panelAction', { action: 'skinConfirm', id: currentPlayerId });
});

// manage money modal actions
manageMoneyCancel?.addEventListener('click', () => closeManageMoneyModal());
manageMoneyConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeManageMoneyModal();

  const amount = Math.floor(Number(manageMoneyAmount?.value || 0));
  const type = (manageMoneyType?.value || 'bank').toString();

  if (!amount || amount <= 0) {
    toastMsg('Pon una cantidad válida.');
    manageMoneyAmount?.focus();
    return;
  }

  closeManageMoneyModal();
  nui('panelAction', { action: 'manageMoneyConfirm', id: currentPlayerId, amount, type });
});


// freeze modal actions
freezeCancel?.addEventListener('click', () => closeFreezeModal());
freezeConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeFreezeModal();
  closeFreezeModal();
  nui('panelAction', { action: 'freezeConfirm', id: currentPlayerId });
});

// teleport modal actions
tpCancel?.addEventListener('click', () => closeTpModal());
tpConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeTpModal();
  closeTpModal();
  nui('panelAction', { action: 'tpConfirm', id: currentPlayerId });

});

// bring here modal actions
bringCancel?.addEventListener('click', () => closeBringModal());
bringConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeBringModal();
  closeBringModal();
  nui('panelAction', { action: 'bringConfirm', id: currentPlayerId });
});

// spawn vehicle modal actions
spawnVehCancel?.addEventListener('click', () => closeSpawnVehModal());
spawnVehConfirm?.addEventListener('click', () => {
  const model = (spawnVehModel?.value || '').trim();
  if (!model) {
    toastMsg('Escribe el modelo del vehículo (ej: adder).');
    spawnVehModel?.focus();
    return;
  }
  closeSpawnVehModal();
  nui('panelAction', { action: 'spawnVehConfirm', model });
});



// assign job modal actions
assignJobCancel?.addEventListener('click', () => closeAssignJobModal());
assignJobModal?.addEventListener('click', (e) => {
  if (e.target === assignJobModal) closeAssignJobModal();
});
assignJobSelect?.addEventListener('change', () => {
  const job = assignJobSelect.value;
  renderGradesForJob(job);
});
assignJobApply?.addEventListener('click', () => {
  const job = assignJobSelect?.value;
  const grade = assignGradeSelect?.value;
  if (!job || grade === undefined || grade === null || grade === '') {
    toastMsg('Selecciona trabajo y rango.');
    return;
  }
  closeAssignJobModal();
  nui('panelAction', { action: 'assignJobConfirm', id: currentPlayerId, job, grade: Number(grade) });
});


// give items modal actions
giveItemsCancel?.addEventListener('click', () => closeGiveItemsModal());
giveItemsModal?.addEventListener('click', (e) => {
  if (e.target === giveItemsModal) closeGiveItemsModal();
});

giveItemsSearch?.addEventListener('input', qDebounce(() => renderGiveItemsList(), 100));

giveItemsList?.addEventListener('click', (e) => {
  const row = e.target.closest('.giveItemRow');
  if (!row) return;
  const name = row.getAttribute('data-name');
  if (!name) return;
  const found = (__qbItemsCache || []).find(i => i.name === name);
  if (!found) return;

  if (__giveSelected.has(name)) {
    // If already selected, just focus qty
    renderGiveSelected();
    const esc = (window.CSS && CSS.escape) ? CSS.escape(name) : name;
    const selRow = giveSelectedList?.querySelector(`.giveSelRow[data-name="${esc}"]`);
    selRow?.querySelector('.giveQty')?.focus();
    return;
  }

  __giveSelected.set(name, { name, label: found.label || name, amount: 1 });
  renderGiveSelected();
});

giveSelectedList?.addEventListener('click', (e) => {
  const btn = e.target.closest('.giveRemove');
  if (!btn) return;
  const row = e.target.closest('.giveSelRow');
  const name = row?.getAttribute('data-name');
  if (!name) return;
  __giveSelected.delete(name);
  renderGiveSelected();
});

giveSelectedList?.addEventListener('input', (e) => {
  const input = e.target.closest('.giveQty');
  if (!input) return;
  const row = e.target.closest('.giveSelRow');
  const name = row?.getAttribute('data-name');
  if (!name) return;
  const v = Math.max(1, Math.floor(Number(input.value || 1)));
  input.value = String(v);
  const entry = __giveSelected.get(name);
  if (entry) entry.amount = v;
});

giveItemsConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeGiveItemsModal();
  const payload = Array.from(__giveSelected.values())
    .map(it => ({ name: it.name, amount: Math.max(1, Math.floor(Number(it.amount || 1))) }))
    .filter(it => !!it.name && it.amount > 0);

  if (!payload.length) {
    toastMsg('Selecciona al menos un ítem.');
    return;
  }

  closeGiveItemsModal();
  nui('panelAction', { action: 'giveItemsConfirm', id: currentPlayerId, items: payload });
});


// give vehicles modal actions
btnAddVehicle?.addEventListener('click', () => { if (!hasPerm('add_vehicle')) return toastMsg('No tienes permiso');
  if (!currentPlayerId) return;
  openGiveVehiclesModal();
});

giveVehiclesCancel?.addEventListener('click', () => closeGiveVehiclesModal());
giveVehiclesModal?.addEventListener('click', (e) => {
  if (e.target === giveVehiclesModal) closeGiveVehiclesModal();
});

giveVehiclesSearch?.addEventListener('input', () => renderGiveVehiclesList());

giveVehiclesList?.addEventListener('click', (e) => {
  const row = e.target.closest('.giveItemRow');
  if (!row) return;
  const model = row.getAttribute('data-model');
  if (!model) return;
  const found = (__qbVehiclesCache || []).find(v => v.model === model);
  if (!found) return;

  if (__vehSelected.has(model)) {
    renderGiveVehiclesSelected();
    return;
  }

  __vehSelected.set(model, { model, label: found.label || model });
  renderGiveVehiclesSelected();
});

giveVehiclesSelectedList?.addEventListener('click', (e) => {
  const btn = e.target.closest('.giveRemove');
  if (!btn) return;
  const row = e.target.closest('.giveSelRow');
  const model = row?.getAttribute('data-model');
  if (!model) return;
  __vehSelected.delete(model);
  renderGiveVehiclesSelected();
});

giveVehiclesConfirm?.addEventListener('click', () => {
  if (!currentPlayerId) return closeGiveVehiclesModal();
  const payload = Array.from(__vehSelected.values())
    .map(v => ({ model: v.model }))
    .filter(v => !!v.model);

  if (!payload.length) {
    toastMsg('Selecciona al menos un vehículo.');
    return;
  }

  closeGiveVehiclesModal();
  nui('panelAction', { action: 'giveVehiclesConfirm', id: currentPlayerId, vehicles: payload });
  // refresh detail shortly
  setTimeout(() => { if (currentPlayerId) openPlayerDetail(currentPlayerId); }, 700);
});


// Bind function buttons
document.querySelectorAll('#view-playerdetail .funcBtn').forEach(btn => {
  btn.addEventListener('click', () => {
    const fn = btn.getAttribute('data-fn');
    if (!currentPlayerId) return;
    const neededPerm = PLAYER_FN_PERMS[fn];
    if (neededPerm && !hasPerm(neededPerm)) { toastMsg('No tienes permiso'); return; }
    if (fn === 'spawnveh') {
      openSpawnVehModal();
      return;
    }
    if (fn === 'job') {
      openAssignJobModal();
      return;
    }
    if (fn === 'job') {
      openAssignJobModal();
      return;
    }
    if (fn === 'items') {
      openGiveItemsModal();
      return;
    }
    if (fn === 'money') {
      openManageMoneyModal();
      return;
    }
    if (fn === 'kick') {
      openKickModal();
      return;
    }
    if (fn === 'ban') {
      openBanModal();
      return;
    }
    if (fn === 'clearinv') {
      openClearInvModal();
      return;
    }
    if (fn === 'kill') {
      openKillModal();
      return;
    }
    if (fn === 'revive') {
      openReviveModal();
      return;
    }
    if (fn === 'freeze') {
      openFreezeModal();
      return;
    }
    if (fn === 'tp') {
      openTpModal();
      return;
    }
    if (fn === 'bring') {
      openBringModal();
      return;
    }
    if (fn === 'skin') {
      openSkinModal();
      return;
    }
if (fn === 'ck') {
      openCkModal();
      return;
    }
    toastMsg(`Action: ${fn} (#${currentPlayerId})`);
    nui('panelAction', { action: 'playerFn', fn, id: currentPlayerId });
  });
});


function requestMultiStreamPlayers() {
  nui('getPlayers', {}).then(data => {
    multiStreamPlayers = (Array.isArray(data?.players) ? data.players : []).filter(p => p.online);
    renderMultiStreamPlayers();
  }).catch(() => {});
}

function requestMultiStreamFrames() {
  if (!multiStreamSelected.size) return;
  const ids = Array.from(multiStreamSelected.keys());
  const count = ids.length;
  const now = Date.now();
  // Perfil HTTP-stream estable: el servidor pide la captura a screenshot-basic por HTTP interno.
  // Más frecuencia en 1 live; baja automáticamente al añadir lives para evitar saturar red/CPU.
  const stagger = count <= 1 ? 0 : (count <= 2 ? 24 : 60);
  const staleMs = count <= 1 ? 36 : (count <= 2 ? 195 : 650);
  ids.forEach((id, i) => {
    setTimeout(() => {
      id = String(id);
      if (!multiStreamSelected.has(id)) return;
      const pendingAt = multiStreamPending.get(id) || 0;
      if (pendingAt && (Date.now() - pendingAt) < staleMs) return;
      multiStreamPending.set(id, Date.now());
      nui('multiStreamFrame', {
        id,
        streams: count,
        profile: count <= 1 ? 'supreme_http' : (count <= 2 ? 'balanced_http' : 'stable_http')
      }).catch(() => { multiStreamPending.delete(id); });
    }, i * stagger);
  });
}

const MULTISTREAM_MAX = 6;   // máximo de pantallas simultáneas (rendimiento)

function toggleMultiStreamPlayer(p) {
  const id = String(p.id);
  if (multiStreamSelected.has(id)) {
    multiStreamSelected.delete(id);
    multiStreamPending.delete(id);
    nui('multiStreamStop', { id }).catch(() => {});
  } else {
    if (multiStreamSelected.size >= MULTISTREAM_MAX) {
      showToast('info', `Máximo ${MULTISTREAM_MAX} pantallas a la vez. Quita una para añadir otra.`);
      return;
    }
    multiStreamSelected.set(id, { id, name: p.name || ('Player ' + id), ping: p.ping || 0, frame: null, updated: 0 });
    nui('multiStreamStart', { id }).catch(() => {});
  }
  renderMultiStreamPlayers();
  renderMultiStream();
  requestMultiStreamFrames();
}

function renderMultiStreamPlayers() {
  if (!msPlayerList) return;
  const term = normalize(msSearch?.value);
  const list = multiStreamPlayers.filter(p => !term || normalize(p.name).includes(term) || String(p.id).includes(term));
  msPlayerList.innerHTML = '';
  if (!list.length) {
    msPlayerList.innerHTML = '<div class="msNoPlayers">No hay jugadores online.</div>';
    return;
  }
  for (const p of list) {
    const id = String(p.id);
    const row = document.createElement('button');
    row.type = 'button';
    row.className = 'msPlayerRow' + (multiStreamSelected.has(id) ? ' isSelected' : '');
    row.innerHTML = `<span class="msPLeft"><b>#${escapeHtml(id)}</b> ${escapeHtml(p.name || 'Player')}</span><span class="msPStatus">${p.ping ?? '-'} ms</span>`;
    row.addEventListener('click', () => toggleMultiStreamPlayer(p));
    msPlayerList.appendChild(row);
  }
}

function renderMultiStream() {
  if (!msGrid) return;
  const list = Array.from(multiStreamSelected.values());
  if (msCount) msCount.textContent = `${list.length} stream${list.length === 1 ? '' : 's'}`;
  msGrid.className = 'msGrid' + (list.length ? '' : ' msEmptyGrid') + (list.length === 1 ? ' one' : '') + (list.length === 2 ? ' two' : '');
  msGrid.innerHTML = '';
  if (!list.length) {
    msGrid.innerHTML = `<div class="msEmpty"><div class="msEmptyIcon">▣</div><div>Selecciona jugadores de la lista derecha para ver su pantalla.</div></div>`;
    return;
  }
  for (const s of list) {
    const tile = document.createElement('div');
    tile.className = 'msTile';
    tile.dataset.streamId = String(s.id);
    const hasFrame = !!s.frame;
    tile.innerHTML = `
      <div class="msTileTop">
        <div class="msTileName">#${escapeHtml(String(s.id))} ${escapeHtml(s.name || 'Player')}</div>
        <div class="msTileActions"><span>LIVE</span><button class="msInfo" type="button" title="Información">i</button><button class="msClose" type="button" title="Quitar">×</button></div>
      </div>
      <div class="msScreen">${hasFrame ? `<img src="${s.frame}" alt="stream">` : `<div class="msWaiting"><div class="msPulse"></div><div>Esperando captura en vivo...</div><small>Requiere screenshot-basic iniciado en el servidor</small></div>`}</div>`;
    tile.querySelector('.msClose')?.addEventListener('click', (e) => { e.stopPropagation(); multiStreamSelected.delete(String(s.id)); nui('multiStreamStop', { id: s.id }).catch(()=>{}); renderMultiStreamPlayers(); renderMultiStream(); });
    tile.querySelector('.msInfo')?.addEventListener('click', (e) => { e.stopPropagation(); openPlayerDetail(s.id); });
    msGrid.appendChild(tile);
  }
}

msSearch?.addEventListener('input', qDebounce(() => renderMultiStreamPlayers(), 100));
msClear?.addEventListener('click', () => {
  for (const id of multiStreamSelected.keys()) nui('multiStreamStop', { id }).catch(()=>{});
  multiStreamSelected.clear();
  multiStreamPending.clear();
  renderMultiStreamPlayers();
  renderMultiStream();
});

window.addEventListener('message', (event) => {
  if (event.data && (event.data.locale || event.data.translations)) qSetLocale(event.data.locale, event.data.translations);
  const data = event.data || {};
  if (data.action !== 'multiStreamFrame') return;
  const id = String(data.id || '');
  multiStreamPending.delete(id);
  if (!multiStreamSelected.has(id)) return;
  if (!data.image) return; // si el servidor descarta un frame pesado, mantenemos el último frame visible
  const item = multiStreamSelected.get(id);
  item.frame = data.image;
  item.updated = Date.now();
  multiStreamSelected.set(id, item);

  // No reconstruir todo el grid en cada frame: eso bajaba mucho los FPS del NUI.
  // Si ya existe la imagen, solo cambiamos el src. Si no existe, renderizamos una vez.
  const tile = msGrid?.querySelector(`.msTile[data-stream-id="${CSS.escape(id)}"]`);
  const img = tile?.querySelector('.msScreen img');
  if (img && item.frame) {
    img.src = item.frame;
  } else {
    renderMultiStream();
  }
});

function normalize(s){ return (s || '').toString().toLowerCase().trim(); }

function escapeHtml(str) {
  return (str || '').replace(/[&<>"']/g, m => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#039;'}[m]));
}

function renderPlayers() {
  if (!playersList) return;
  const term = normalize(playersSearch?.value);
  let list = playersCache.slice();

  if (playersFilter === 'online') list = list.filter(p => p.online);
  if (playersFilter === 'offline') list = list.filter(p => !p.online);

  if (term) {
    list = list.filter(p => normalize(p.name).includes(term) || String(p.id).includes(term));
  }

  const countBadge = document.getElementById('playersCountBadge');
  if (countBadge) {
    const onlineN = playersCache.filter(p => p.online).length;
    countBadge.innerHTML = `<b>${list.length}</b><small>${onlineN} online</small>`;
  }

  playersList.innerHTML = '';
  if (!list.length) {
    qShow(playersEmpty);
    return;
  }
  qHide(playersEmpty);

  const frag = document.createDocumentFragment();
  for (const p of list) {
    const row = document.createElement('div');
    row.className = `playerCard playerCardPro ${p.online ? 'isOnline' : 'isOffline'}`;
    row.dataset.id = String(p.id);
    const ping = (p.ping === 0 || p.ping) ? String(p.ping) : '—';
    const pingClass = Number(p.ping || 0) > 100 ? 'isBad' : (Number(p.ping || 0) > 65 ? 'isMid' : 'isGood');
    const userIconSvg = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" class="zyIconSvg zyIconUser" style="width:18px;height:18px;display:inline-block;vertical-align:middle;"><path stroke="none" d="M0 0h24v24H0z" fill="none"/><g class="user-avatar" style="transform-origin:50% 50%;"><path d="M8 7a4 4 0 1 0 8 0a4 4 0 0 0 -8 0"/><path d="M6 21v-2a4 4 0 0 1 4 -4h4a4 4 0 0 1 4 4v2"/></g></svg>`;
    row.innerHTML = `
      <div class="playerLeft playerLeftPro">
        <div class="playerAvatarMini" aria-hidden="true">${userIconSvg}</div>
        <div class="playerMainMeta">
          <div class="playerName">${escapeHtml(p.name || 'Unknown')}</div>
          <div class="playerIdLine">ID <span>#${escapeHtml(String(p.id))}</span></div>
        </div>
      </div>
      <div class="playerStatusCell">
        <span class="statusBadge ${p.online ? 'online' : 'offline'}">
          <i class="statusDot ${p.online ? 'online' : 'offline'}"></i>
          ${p.online ? 'ONLINE' : 'OFFLINE'}
        </span>
      </div>
      <div class="pingPill ${pingClass}" title="Latencia">${ping}<span>ms</span></div>
      <div class="playerRight playerRightPro">
        <button class="iconBtn btnGear" type="button" title="Gestionar" aria-label="Gestionar" data-id="${escapeHtml(String(p.id))}">
          <svg class="gear-icon-svg" viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2.67" stroke-linecap="square" stroke-miterlimit="10" aria-hidden="true" style="overflow: visible;">
            <g class="gear-rotator" style="transform-origin: 50% 50%; transform-box: fill-box;">
              <circle class="gear-center" cx="16" cy="16" r="5" />
              <path class="gear-body" d="m30,17.5v-3l-3.388-1.355c-.25-.933-.617-1.815-1.089-2.633l1.436-3.351-2.121-2.121-3.351,1.436c-.817-.472-1.7-.838-2.633-1.089l-1.355-3.388h-3l-1.355,3.388c-.933.25-1.815.617-2.633,1.089l-3.351-1.436-2.121,2.121 1.436,3.351c-.472.817-.838,1.7-1.089,2.633l-3.388,1.355v3l3.388,1.355c.25.933.617,1.815,1.089,2.633l-1.436,3.351 2.121,2.121 3.351-1.436c.817.472 1.7.838 2.633,1.089l1.355,3.388h3l1.355-3.388c.933-.25 1.815-.617 2.633-1.089l3.351,1.436 2.121-2.121-1.436-3.351c.472-.817.838-1.7 1.089-2.633l3.388-1.355Z" />
            </g>
          </svg>
        </button>
        <button class="iconBtn btnBan" type="button" title="Sancionar" aria-label="Sancionar" data-id="${escapeHtml(String(p.id))}">
          <svg class="triangle-alert-icon-svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" style="overflow: visible;">
            <path class="triangle" d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3" />
            <g>
              <path class="exclamation-line" d="M12 9v4" style="transform-origin: 12px 11px; transform-box: fill-box;" />
              <path class="exclamation-dot" d="M12 17h.01" style="transform-origin: 12px 17px; transform-box: fill-box;" />
            </g>
          </svg>
        </button>
      </div>
    `;
    frag.appendChild(row);
  }
  playersList.appendChild(frag);
}

let currentBanTargetId = null;

function getBanModalElements() {
  return {
    modal: document.getElementById('playerBanModal'),
    targetInfo: document.getElementById('banModalTargetInfo'),
    reasonInput: document.getElementById('banModalReason'),
    cancelBtn: document.getElementById('banModalCancelBtn'),
    confirmBtn: document.getElementById('banModalConfirmBtn')
  };
}

function openPlayerBanConfirmation(id) {
  if (!id) return;
  currentBanTargetId = id;
  const { modal, targetInfo, reasonInput } = getBanModalElements();
  const p = (playersCache || []).find(x => String(x.id) === String(id));
  const pName = p ? (p.name || 'Desconocido') : 'Jugador';
  if (targetInfo) targetInfo.textContent = `${pName} (#${id})`;
  if (reasonInput) reasonInput.value = '';
  if (modal) {
    modal.classList.remove('hidden');
    qShow(modal);
  }
  setTimeout(() => reasonInput?.focus(), 50);
}

function closePlayerBanConfirmation() {
  currentBanTargetId = null;
  const { modal } = getBanModalElements();
  if (modal) {
    modal.classList.add('hidden');
    qHide(modal);
  }
}

document.addEventListener('click', (e) => {
  if (e.target.closest('#banModalCancelBtn')) {
    closePlayerBanConfirmation();
  } else if (e.target.closest('#banModalConfirmBtn')) {
    if (!currentBanTargetId) return closePlayerBanConfirmation();
    const { reasonInput } = getBanModalElements();
    const reason = (reasonInput?.value || '').trim() || 'Sin razón especificada';
    const targetId = currentBanTargetId;
    const p = (playersCache || []).find(x => String(x.id) === String(targetId));
    closePlayerBanConfirmation();
    nui('panelAction', { action: 'banConfirm', id: targetId, reason, duration: 'permanent', name: p?.name || 'Jugador' });
    nui('createBan', { id: targetId, reason, permanent: true, name: p?.name || 'Jugador' }).then(() => {
      requestBansData();
      requestPlayers();
    }).catch(() => {});
    showToast('success', `Jugador ${p?.name || ('#' + targetId)} baneado`);
    setTimeout(() => { requestBansData(); requestPlayers(); }, 300);
    setTimeout(() => { requestBansData(); requestPlayers(); }, 1000);
  } else if (e.target.id === 'playerBanModal') {
    closePlayerBanConfirmation();
  }
});

if (playersList && !playersList.dataset.bound) {
  playersList.dataset.bound = '1';
  playersList.addEventListener('click', (e) => {
    const gear = e.target.closest('.btnGear');
    if (gear) {
      openPlayerDetail(gear.dataset.id);
      return;
    }
    const ban = e.target.closest('.btnBan');
    if (ban) {
      const id = ban.dataset.id;
      openPlayerBanConfirmation(id);
    }
  });
}

function requestPlayers() {
  nui('getPlayers', {}).then(data => {
    playersCache = Array.isArray(data?.players) ? data.players : [];
    renderPlayers();
  }).catch(() => {});
}

const announceModal = document.getElementById('announceModal');
const aTitle = document.getElementById('aTitle');
const aDesc = document.getElementById('aDesc');
const aCancel = document.getElementById('aCancel');
const aSend = document.getElementById('aSend');

// Global announcement popup
const globalAnnounce = document.getElementById('globalAnnounce');
const gaTitle = document.getElementById('gaTitle');
const gaDesc = document.getElementById('gaDesc');

// Announcement sound (plays for everyone when a global announcement arrives)
let announceAudio = null;
try {
  announceAudio = new Audio('sounds/announce.mp3');
  announceAudio.volume = 0.6;
} catch (e) {
  announceAudio = null;
}

let dashboardIsOwner = false;
let staffIndex = new Map(); // license -> staff
let selectedStaff = null;
let announceTimer = null;

function openAnnounceModal() {
  if (!announceModal) return;
  aTitle.value = '';
  aDesc.value = '';
  qShow(announceModal);
  setTimeout(() => aTitle?.focus(), 50);
}

function closeAnnounceModal() {
  qHide(announceModal);
}

function showGlobalAnnouncement(title, description) {
  if (!globalAnnounce) return;
  gaTitle.textContent = title || 'Announcement';
  gaDesc.textContent = description || '';
  qShow(globalAnnounce);

  // play sound
  if (announceAudio) {
    try {
      announceAudio.pause();
      announceAudio.currentTime = 0;
      announceAudio.play().catch(() => {});
    } catch (e) {}
  }
  if (announceTimer) clearTimeout(announceTimer);
  announceTimer = setTimeout(() => qHide(globalAnnounce), 8000);
}

function fmtAdmins(avg) {
  const n = Number(avg) || 0;
  // keep it readable: 0, 1, 1.5, 2.3 ...
  const s = (Math.round(n * 10) / 10).toFixed(1);
  return s.endsWith('.0') ? s.slice(0, -2) : s;
}

function buildXLabels() {
  if (!elChartX) return;
  if (elChartX.childElementCount === 31) return;
  elChartX.innerHTML = '';
  for (let i = 1; i <= 31; i++) {
    const s = document.createElement('span');
    s.textContent = String(i);
    elChartX.appendChild(s);
  }
}

function buildXLabelsInto(container) {
  if (!container) return;
  if (container.childElementCount === 31) return;
  container.innerHTML = '';
  for (let i = 1; i <= 31; i++) {
    const s = document.createElement('span');
    s.textContent = String(i);
    container.appendChild(s);
  }
}

function fmtDuration(sec) {
  const s = Math.max(0, Number(sec) || 0);
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const ss = Math.floor(s % 60);
  if (h > 0) return `${h} h ${m} min`;
  if (m > 0) return `${m} min ${ss} s`;
  return `${ss} s`;
}

function svgLinePath(points, tension = 0.35) {
  // Catmull-Rom to Bezier (smooth curve like in your screenshot)
  if (!points.length) return '';
  if (points.length === 1) return `M ${points[0].x} ${points[0].y}`;

  const d = [`M ${points[0].x} ${points[0].y}`];
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[i - 1] || points[i];
    const p1 = points[i];
    const p2 = points[i + 1];
    const p3 = points[i + 2] || p2;

    const cp1x = p1.x + (p2.x - p0.x) * tension / 6;
    const cp1y = p1.y + (p2.y - p0.y) * tension / 6;
    const cp2x = p2.x - (p3.x - p1.x) * tension / 6;
    const cp2y = p2.y - (p3.y - p1.y) * tension / 6;
    d.push(`C ${cp1x} ${cp1y}, ${cp2x} ${cp2y}, ${p2.x} ${p2.y}`);
  }
  return d.join(' ');
}


function formatChartTooltip(day, value) {
  const hours = Number(value) || 0;
  const h = Math.floor(hours);
  const m = Math.round((hours - h) * 60);
  const timeText = h > 0 ? `${h} h ${m} min` : `${m} min`;
  return `<div class="ttTitle">Día ${day}</div><div class="ttRow"><span>Tiempo staff</span><b>${timeText}</b></div><div class="ttRow"><span>Promedio</span><b>${hours.toFixed(2)}</b></div>`;
}

function bindChartTooltips(svgId, tooltipEl) {
  const svg = document.getElementById(svgId);
  if (!svg || !tooltipEl) return;
  svg.querySelectorAll('[data-chart-point="1"]').forEach((node) => {
    node.addEventListener('mousemove', (ev) => {
      const day = node.getAttribute('data-day') || '-';
      const val = Number(node.getAttribute('data-value') || 0);
      tooltipEl.innerHTML = formatChartTooltip(day, val);
      tooltipEl.classList.remove('hidden');
      const wrap = tooltipEl.parentElement?.getBoundingClientRect?.();
      if (!wrap) return;
      const x = ev.clientX - wrap.left + 14;
      const y = ev.clientY - wrap.top - 18;
      tooltipEl.style.left = `${Math.min(Math.max(10, x), wrap.width - 170)}px`;
      tooltipEl.style.top = `${Math.min(Math.max(10, y), wrap.height - 78)}px`;
    });
    node.addEventListener('mouseleave', () => tooltipEl.classList.add('hidden'));
  });
}

function renderChart(valuesAdmins) {
  buildXLabels();
  if (!elChartLine || !elChartArea || !elChartDots || !elChartGrid) return;

  const values = Array.isArray(valuesAdmins) ? valuesAdmins.slice(0, 31) : [];
  while (values.length < 31) values.push(0);

  const W = 1000;
  const H = 260;
  const PAD_L = 20;
  const PAD_R = 20;
  const PAD_T = 18;
  const PAD_B = 14;
  const maxY = Math.max(3, ...values.map(v => Number(v) || 0));

  const innerW = W - PAD_L - PAD_R;
  const innerH = H - PAD_T - PAD_B;
  const baseY = PAD_T + innerH;

  const pts = values.map((v, i) => {
    const x = PAD_L + (innerW * (i / 30));
    const raw = Math.max(0, Number(v) || 0);
    const y = PAD_T + innerH - (innerH * (Math.min(raw, maxY) / maxY));
    return { x, y, v: raw, day: i + 1 };
  });

  const gridYs = [0, .25, .5, .75, 1].map(t => PAD_T + innerH - (innerH * t));
  elChartGrid.innerHTML = gridYs.map(y => `<line x1="${PAD_L}" y1="${y}" x2="${W - PAD_R}" y2="${y}" />`).join('');

  if (elChartBars) {
    const barW = Math.max(8, innerW / 31 * 0.42);
    elChartBars.innerHTML = pts.map(p => {
      const h = Math.max(2, baseY - p.y);
      return `<rect x="${p.x - barW / 2}" y="${baseY - h}" width="${barW}" height="${h}" rx="7" data-chart-point="1" data-day="${p.day}" data-value="${p.v.toFixed(2)}" />`;
    }).join('');
  }

  const lineD = svgLinePath(pts, 1.05);
  elChartLine.setAttribute('d', lineD);
  elChartArea.setAttribute('d', `${lineD} L ${W - PAD_R} ${baseY} L ${PAD_L} ${baseY} Z`);

  const svg = document.getElementById('staffChart');
  const rect = svg?.getBoundingClientRect?.();
  const sx = rect ? rect.width / W : 1;
  const sy = rect ? rect.height / H : 1;
  const rScreen = 5;
  const rx = sx > 0 ? (rScreen / sx) : rScreen;
  const ry = sy > 0 ? (rScreen / sy) : rScreen;

  elChartDots.innerHTML = pts.map(p => `<ellipse cx="${p.x}" cy="${p.y}" rx="${rx}" ry="${ry}" data-chart-point="1" data-day="${p.day}" data-value="${p.v.toFixed(2)}" />`).join('');
  bindChartTooltips('staffChart', elChartTooltip);
}

function renderMiniChart(valuesAdmins) {
  buildXLabelsInto(smChartX);
  if (!smChartLine || !smChartArea || !smChartDots || !smChartGrid) return;

  const values = Array.isArray(valuesAdmins) ? valuesAdmins.slice(0, 31) : [];
  while (values.length < 31) values.push(0);

  const W = 1000;
  const H = 260;
  const PAD_L = 20;
  const PAD_R = 20;
  const PAD_T = 18;
  const PAD_B = 14;
  const maxY = Math.max(3, ...values.map(v => Number(v) || 0));

  const innerW = W - PAD_L - PAD_R;
  const innerH = H - PAD_T - PAD_B;
  const baseY = PAD_T + innerH;

  const pts = values.map((v, i) => {
    const x = PAD_L + (innerW * (i / 30));
    const raw = Math.max(0, Number(v) || 0);
    const y = PAD_T + innerH - (innerH * (Math.min(raw, maxY) / maxY));
    return { x, y, v: raw, day: i + 1 };
  });

  const gridYs = [0, .25, .5, .75, 1].map(t => PAD_T + innerH - (innerH * t));
  smChartGrid.innerHTML = gridYs.map(y => `<line x1="${PAD_L}" y1="${y}" x2="${W - PAD_R}" y2="${y}" />`).join('');

  if (smChartBars) {
    const barW = Math.max(8, innerW / 31 * 0.42);
    smChartBars.innerHTML = pts.map(p => {
      const h = Math.max(2, baseY - p.y);
      return `<rect x="${p.x - barW / 2}" y="${baseY - h}" width="${barW}" height="${h}" rx="7" data-chart-point="1" data-day="${p.day}" data-value="${p.v.toFixed(2)}" />`;
    }).join('');
  }

  const lineD = svgLinePath(pts, 1.05);
  smChartLine.setAttribute('d', lineD);
  smChartArea.setAttribute('d', `${lineD} L ${W - PAD_R} ${baseY} L ${PAD_L} ${baseY} Z`);

  const svg = document.getElementById('staffModalChart');
  const rect = svg?.getBoundingClientRect?.();
  const sx = rect ? rect.width / W : 1;
  const sy = rect ? rect.height / H : 1;
  const rScreen = 5;
  const rx = sx > 0 ? (rScreen / sx) : rScreen;
  const ry = sy > 0 ? (rScreen / sy) : rScreen;

  smChartDots.innerHTML = pts.map(p => `<ellipse cx="${p.x}" cy="${p.y}" rx="${rx}" ry="${ry}" data-chart-point="1" data-day="${p.day}" data-value="${p.v.toFixed(2)}" />`).join('');
  bindChartTooltips('staffModalChart', smChartTooltip);
}

function renderStaffList(staff) {
  if (!elStaffList) return;
  const list = Array.isArray(staff) ? staff : [];
  if (list.length === 0) {
    elStaffList.innerHTML = `<div class="staffItem"><div class="staffAvatar">!</div><div class="staffName">No admins online</div><span class="staffTag">OFFLINE</span></div>`;
    return;
  }
  elStaffList.innerHTML = list.map(s => {
    const name = (s?.name || 'Admin').toString();
    const tag = (s?.role || 'ADMIN').toString().toUpperCase();
    const userIconSvg = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" class="zyIconSvg zyIconUser" style="width:18px;height:18px;display:inline-block;vertical-align:middle;"><path stroke="none" d="M0 0h24v24H0z" fill="none"/><g class="user-avatar" style="transform-origin:50% 50%;"><path d="M8 7a4 4 0 1 0 8 0a4 4 0 0 0 -8 0"/><path d="M6 21v-2a4 4 0 0 1 4 -4h4a4 4 0 0 1 4 4v2"/></g></svg>`;
    const lic = (s?.license || '').toString();
    return `
      <div class="staffItem" data-license="${lic}">
        <div class="staffAvatar">${userIconSvg}</div>
        <div class="staffName">${name}</div>
        <span class="staffTag">${tag}</span>
      </div>
    `;
  }).join('');
}

function openStaffModal(staff) {
  selectedStaff = staff || null;
  if (!staffModal || !selectedStaff) return;

  mName.textContent = selectedStaff.name || '-';
  mId.textContent = selectedStaff.id != null ? `#${selectedStaff.id}` : '-';
  mConnected.textContent = fmtDuration(selectedStaff.connectedSeconds || 0);

  // creds: owner can edit; others can only view (disabled + blank)
  dashboardIsOwner = !!dashboardIsOwner;
  const canEdit = dashboardIsOwner;

  mUsername.value = selectedStaff.username || '';
  mPassword.value = selectedStaff.password || '';
  mUsername.disabled = !canEdit;
  mPassword.disabled = !canEdit;
  mEditUser.disabled = !canEdit;
  mEditPass.disabled = !canEdit;
  mSave.disabled = !canEdit;

  // mini chart (use same series shape for now)
  renderMiniChart(window.__lastSeriesAdmins || []);

  qShow(staffModal);
}

function closeStaffModal() {
  qHide(staffModal);
  selectedStaff = null;
}

function applyDashboard(payload) {
  dashboardIsOwner = !!payload?.isOwner;
  const ownerFallbackPerms = dashboardIsOwner ? Object.fromEntries(Object.keys(PERM_LABELS).map(k => [k, true])) : {};
  setPermissions(payload?.permissions || ownerFallbackPerms);

  const online = Number(payload?.online) || 0;
  if (elStatOnline) elStatOnline.textContent = String(online);
  if (elStatOnlineCard) elStatOnlineCard.textContent = String(online);

  const staffOnline = Number(payload?.staff?.onlineCount) || 0;
  const avgAdmins = Number(payload?.staff?.avgAdmins) || 0;
  if (elStaffOnlineCount) elStaffOnlineCount.textContent = String(staffOnline);
  if (elStaffAvg) elStaffAvg.textContent = fmtAdmins(avgAdmins);

  const series = payload?.staff?.seriesAdmins;
  window.__lastSeriesAdmins = Array.isArray(series) ? series : [];
  renderChart(series);

  const list = Array.isArray(payload?.staff?.onlineStaff) ? payload.staff.onlineStaff : [];
  staffIndex = new Map(list.map(s => [String(s.license || ''), s]));
  renderStaffList(list);
  syncSettingsUi();
}

function requestDashboard() {
  // pull from LUA (client->server) whenever we enter the panel
  nui('getDashboard', {})
    .then(applyDashboard)
    .catch(() => {});
}

let toastTimer = null;
function showTrackerWarning(title, desc) {
  let box = document.getElementById('trackerWarningToast');
  if (!box) {
    box = document.createElement('div');
    box.id = 'trackerWarningToast';
    box.className = 'trackerWarningToast hidden';
    box.innerHTML = '<div class="twIcon">!</div><div><b id="twTitle"></b><p id="twText"></p></div>';
    document.body.appendChild(box);
  }
  const t = box.querySelector('#twTitle');
  const d = box.querySelector('#twText');
  if (t) t.textContent = title || 'Aviso administrativo';
  if (d) d.textContent = desc || '';
  qShow(box);
  clearTimeout(window.__trackerWarnTimer);
  window.__trackerWarnTimer = setTimeout(() => qHide(box), 8000);
}


function showToast(kind, message) {
  qShow(toast);
  toast.textContent = message || '';
  toast.style.borderColor = kind === 'error' ? 'rgba(220,80,80,0.55)' :
                           kind === 'success' ? 'rgba(80,210,140,0.55)' :
                           'rgba(160,180,210,0.22)';
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(() => qHide(toast), 2200);
}

togglePass?.addEventListener('click', () => {
  const t = password.getAttribute('type') === 'password' ? 'text' : 'password';
  password.setAttribute('type', t);
});

btnEnter?.addEventListener('click', () => {
  currentProfileName = (username.value || '').trim() || currentProfileName || 'Admin';
  currentProfilePassword = (password.value || '').trim() || currentProfilePassword || 'password';
  adminSessionStartedAt = Date.now();
  syncSettingsUi();
  nui('login', {
    username: (username.value || '').trim(),
    password: (password.value || '').trim(),
    remember: !!document.getElementById('remember')?.checked
  });
});

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') {
    if (announceModal && !announceModal.classList.contains('hidden')) {
      closeAnnounceModal();
    } else if (giveItemsModal && !giveItemsModal.classList.contains('hidden')) {
      closeGiveItemsModal();
    } else if (staffModal && !staffModal.classList.contains('hidden')) {
      closeStaffModal();
    } else if (kickModal && !kickModal.classList.contains('hidden')) {
      closeKickModal();
    } else if (banModal && !banModal.classList.contains('hidden')) {
      closeBanModal();
    } else if (spawnVehModal && !spawnVehModal.classList.contains('hidden')) {
      closeSpawnVehModal();
    } else if (clearInvModal && !clearInvModal.classList.contains('hidden')) {
      closeClearInvModal();
    } else if (killModal && !killModal.classList.contains('hidden')) {
      closeKillModal();
    } else if (skinModal && !skinModal.classList.contains('hidden')) {
      closeSkinModal();
    } else {
      nui('close', {});
    }
  }
  if (!quickMenu?.classList.contains('hidden')) {
    if (quickMenuListeningAction) {
      e.preventDefault();
      const bindKey = normalizeQuickBindKey(e);
      if (!bindKey) return;
      nui('saveQuickBind', { actionName: quickMenuListeningAction, key: bindKey })
        .then((res) => {
          if (res?.ok) {
            updateQuickBindButtons(res.binds || {});
            toastMsg('Bind actualizado');
          } else {
            toastMsg(res?.message || 'No se pudo guardar el bind');
          }
        })
        .catch(() => toastMsg('No se pudo guardar el bind'));
      quickMenuListeningAction = null;
      return;
    }

    if (e.key === 'Escape') {
      e.preventDefault();
      nui('closeQuickMenu', {});
      return;
    }
  }

  if (e.key === 'Enter' && !stageLogin.classList.contains('hidden')) {
    btnEnter?.click();
  }
});

stagePanel?.addEventListener('click', (e) => {
  const btn = e.target.closest('button[data-action]');
  if (!btn) return;
  nui('panelAction', { action: btn.dataset.action });
});

// Announcements modal open
btnAnnouncements?.addEventListener('click', () => { if (!hasPerm('announcements')) return toastMsg('No tienes permiso'); openAnnounceModal(); });

// Noclip toggle (handled in client.lua). When enabled, the panel will be hidden automatically.
btnNoclip?.addEventListener('click', () => { if (!hasPerm('noclip')) return toastMsg('No tienes permiso');
  nui('toggleNoclip', {});
});

// Tags toggle (handled in client.lua)
btnTags?.addEventListener('click', () => { if (!hasPerm('tags')) return toastMsg('No tienes permiso');
  nui('toggleTags', {});
});

// Vehicle actions
btnDeleteVehicle?.addEventListener('click', () => {
  nui('deleteNearestVehicle', {});
});

btnFixVehicle?.addEventListener('click', () => {
  nui('fixCurrentVehicle', {});
});

function updateQuickBindButtons(binds = {}) {
  quickBindButtons.forEach((btn) => {
    const actionName = btn.dataset.bindAction;
    const value = binds[actionName] || btn.textContent || '';
    btn.textContent = String(value).toUpperCase();
    btn.classList.remove('isListening');
  });
}

function normalizeQuickBindKey(evt) {
  const raw = String(evt.key || '').trim();
  if (!raw) return null;
  if (raw === ' ') return 'SPACE';
  if (/^f\d{1,2}$/i.test(raw)) return raw.toUpperCase();
  if (/^[a-z0-9]$/i.test(raw)) return raw.toUpperCase();
  const map = {
    Escape: 'ESCAPE',
    Tab: 'TAB',
    Shift: 'LSHIFT',
    Control: 'LCONTROL',
    Alt: 'LMENU',
    Enter: 'RETURN',
    Backspace: 'BACK',
    ArrowUp: 'UP',
    ArrowDown: 'DOWN',
    ArrowLeft: 'LEFT',
    ArrowRight: 'RIGHT'
  };
  return map[raw] || null;
}

function openQuickMenuUi(payload = {}) {
  const binds = payload.binds || {};
  const inVeh = !!payload.inVeh;
  const toggles = payload.toggles || {};
  const tuning = payload.tuning || null;

  updateQuickBindButtons(binds);
  quickMenuListeningAction = null;

  // Toggle Tuning tab vehicle state
  const noVeh = document.getElementById('qmTuningNoVeh');
  const vehCtrls = document.getElementById('qmTuningControls');
  if (noVeh) noVeh.classList.toggle('hidden', inVeh);
  if (vehCtrls) vehCtrls.classList.toggle('hidden', !inVeh);

  if (inVeh && tuning) {
    updateQmTuningUI(tuning);
  }

  // Sync toggle dots
  Object.keys(toggles).forEach(k => {
    qmToggleStates[k] = !!toggles[k];
    const dot = document.getElementById('qmdot-' + k);
    if (dot) dot.classList.toggle('isOn', qmToggleStates[k]);
    const row = document.querySelector(`[data-qmtoggle="${k}"]`);
    if (row) row.classList.toggle('isActiveRow', qmToggleStates[k]);
  });

  // Reset scroll to top
  document.querySelectorAll('.qmTabPane').forEach(p => p.scrollTop = 0);

  // Restore custom saved position
  const savedPos = loadQmCardPosition();
  applyQmCardPosition(savedPos);

  qShow(quickMenu);
}

function closeQuickMenuUi() {
  quickMenuListeningAction = null;
  quickBindButtons.forEach((btn) => btn.classList.remove('isListening'));
  qHide(quickMenu);
}

const QM_LOCATIONS = [
  { label: 'Police Station', coords: { x: 428.2, y: -984.1, z: 29.7 } },
  { label: 'Legion Square', coords: { x: 215.8, y: -810.1, z: 30.7 } },
  { label: 'Pillbox Hospital', coords: { x: 298.6, y: -584.5, z: 43.3 } },
  { label: 'Aeropuerto LS', coords: { x: -1037.6, y: -2737.8, z: 20.2 } },
  { label: 'Mecánico Bennys', coords: { x: -211.5, y: -1324.6, z: 30.9 } },
  { label: 'Banco Central', coords: { x: 147.2, y: -1045.0, z: 29.3 } }
];
let qmLocIdx = 0;

const QM_TIMES = ['12:00', '18:00', '00:00', '06:00'];
let qmTimeIdx = 0;

const QM_WEATHERS = ['Limpiar', 'Soleado', 'Lluvia', 'Niebla', 'Nieve'];
let qmWeatherIdx = 0;

const QM_COORDS_TYPES = ['Vector3', 'Vector4'];
let qmCoordsTypeIdx = 0;

let qmToggleStates = {};

// Event delegation for Quick Access Menu (Tabs, Actions, and Toggles)
const quickMenuEl = document.getElementById('quickMenu');
if (quickMenuEl) {
  quickMenuEl.addEventListener('click', (e) => {
    // 1. Tab switching
    const tabBtn = e.target.closest('.qmTab');
    if (tabBtn) {
      const targetTab = tabBtn.dataset.qmtab;
      document.querySelectorAll('.qmTab').forEach(b => b.classList.remove('isActive'));
      tabBtn.classList.add('isActive');
      document.querySelectorAll('.qmTabPane').forEach(p => p.classList.add('hidden'));
      document.getElementById('qmtab-' + targetTab)?.classList.remove('hidden');
      return;
    }

    // 2. Action row click
    const actionRow = e.target.closest('[data-qmaction]');
    if (actionRow) {
      const act = actionRow.dataset.qmaction;
      const isNavBtn = e.target.closest('.qmNavBtn');

      if (isNavBtn) {
        const isPrev = e.target.classList.contains('qmNavPrev');
        cycleQmTarget(actionRow, isPrev ? -1 : 1);
        return;
      }

      const selectedTarget = getQmTarget(act);
      const rowLabel = actionRow.querySelector('.qmRowLabel')?.textContent?.replace(':', '') || act;

      if (selectedTarget.includes('ID') || selectedTarget.includes('Jugador (ID)')) {
        openQmIdPromptModal(act, selectedTarget, rowLabel);
        return;
      }

      if (act === 'spawnveh') {
        openSpawnVehModal();
        qHide(quickMenu);
      } else if (act === 'multistream') {
        closeQuickMenuUi();
        nui('openAdminMenu', {}).then(() => {
          qShow(app);
          setView('multistream');
        });
      } else {
        nui('quickAction', { action: act, target: selectedTarget });
      }
      return;
    }

    // 3. Toggle row click
    const toggleRow = e.target.closest('[data-qmtoggle]');
    if (toggleRow) {
      const key = toggleRow.dataset.qmtoggle;
      qmToggleStates[key] = !qmToggleStates[key];
      const dot = document.getElementById('qmdot-' + key);
      if (dot) dot.classList.toggle('isOn', qmToggleStates[key]);
      toggleRow.classList.toggle('isActiveRow', qmToggleStates[key]);
      nui('quickToggle', { toggle: key, enabled: qmToggleStates[key] });
      return;
    }

    // 4. Tuning Mods click
    const tuneModRow = e.target.closest('[data-qmtunemod]');
    if (tuneModRow) {
      const modType = tuneModRow.dataset.qmtunemod;
      const direction = e.clientX > (tuneModRow.getBoundingClientRect().left + tuneModRow.getBoundingClientRect().width / 2) ? 1 : -1;
      nui('quickTuningMod', { modType: modType, direction: direction })
        .then(res => { if (res?.ok && res.tuning) updateQmTuningUI(res.tuning); });
      return;
    }

    // 5. Tuning Colors click
    const tuneColorRow = e.target.closest('[data-qmtunecolor]');
    if (tuneColorRow) {
      const targetColor = tuneColorRow.dataset.qmtunecolor;
      const direction = e.clientX > (tuneColorRow.getBoundingClientRect().left + tuneColorRow.getBoundingClientRect().width / 2) ? 1 : -1;
      nui('quickTuningColor', { target: targetColor, direction: direction })
        .then(res => { if (res?.ok && res.tuning) updateQmTuningUI(res.tuning); });
      return;
    }

    // 6. Tuning Toggle click (Turbo)
    const tuneToggleRow = e.target.closest('[data-qmtunetoggle]');
    if (tuneToggleRow) {
      const toggle = tuneToggleRow.dataset.qmtunetoggle;
      nui('quickTuningToggle', { toggle: toggle })
        .then(res => { if (res?.ok && res.tuning) updateQmTuningUI(res.tuning); });
      return;
    }

    // 7. Tuning Window Tint click
    const tuneWindowRow = e.target.closest('[data-qmtunewindow]');
    if (tuneWindowRow) {
      const direction = e.clientX > (tuneWindowRow.getBoundingClientRect().left + tuneWindowRow.getBoundingClientRect().width / 2) ? 1 : -1;
      nui('quickTuningWindow', { direction: direction })
        .then(res => { if (res?.ok && res.tuning) updateQmTuningUI(res.tuning); });
      return;
    }

    // 8. Tuning Action click (Repair)
    const tuneActionRow = e.target.closest('[data-qmtuneaction]');
    if (tuneActionRow) {
      const action = tuneActionRow.dataset.qmtuneaction;
      nui('quickTuningAction', { action: action })
        .then(res => { if (res?.ok && res.tuning) updateQmTuningUI(res.tuning); });
      return;
    }
  });
}

// Keyboard Arrow & Enter Navigation for Quick Access Menu
document.addEventListener('keydown', (e) => {
  if (quickMenu?.classList.contains('hidden')) return;

  const activePane = document.querySelector('.qmTabPane:not(.hidden)');
  if (!activePane) return;
  const rows = Array.from(activePane.querySelectorAll('.qmRow'));
  if (rows.length === 0) return;

  let currentIdx = rows.findIndex(r => r.classList.contains('qmSelected'));

  if (e.key === 'ArrowDown') {
    e.preventDefault();
    if (currentIdx >= 0) rows[currentIdx].classList.remove('qmSelected');
    currentIdx = (currentIdx + 1) % rows.length;
    rows[currentIdx].classList.add('qmSelected');
    rows[currentIdx].scrollIntoView({ block: 'nearest', behavior: 'smooth' });
  } else if (e.key === 'ArrowUp') {
    e.preventDefault();
    if (currentIdx >= 0) rows[currentIdx].classList.remove('qmSelected');
    currentIdx = currentIdx <= 0 ? rows.length - 1 : currentIdx - 1;
    rows[currentIdx].classList.add('qmSelected');
    rows[currentIdx].scrollIntoView({ block: 'nearest', behavior: 'smooth' });
  } else if (e.key === 'ArrowRight' || e.key === 'ArrowLeft' || e.key === 'Enter') {
    if (currentIdx >= 0) {
      e.preventDefault();
      const selRow = rows[currentIdx];
      selRow.click();
    }
  }
});

const TUNING_COLOR_NAMES = {
  0: 'Negro', 111: 'Blanco', 27: 'Rojo', 64: 'Azul', 50: 'Verde',
  88: 'Amarillo', 38: 'Naranja', 145: 'Púrpura', 158: 'Dorado', 12: 'Mate Negro', 120: 'Cromo'
};

const TINT_NAMES = {
  0: 'Stock', 1: 'Pure Black', 2: 'Dark Smoke', 3: 'Light Smoke', 4: 'Stock', 5: 'Limo'
};

function formatModVal(modData) {
  if (!modData) return '0/0: 0';
  const count = modData.count || 0;
  const current = modData.current != null ? modData.current : -1;
  const currLabel = current >= 0 ? (current + 1) : 0;
  return `${current >= 0 ? (current + 1) : 0}/${count}: ${currLabel}`;
}

function formatPartVal(modData) {
  if (!modData) return '0/0: Stock';
  const count = modData.count || 0;
  const current = modData.current != null ? modData.current : -1;
  const currLabel = current >= 0 ? `Nivel ${current + 1}` : 'Stock';
  return `${current >= 0 ? (current + 1) : 0}/${count}: ${currLabel}`;
}

function updateQmTuningUI(tuning) {
  if (!tuning) return;

  const elMotor = document.getElementById('qmValMotor');
  if (elMotor) elMotor.textContent = formatModVal(tuning.motor);

  const elFrenos = document.getElementById('qmValFrenos');
  if (elFrenos) elFrenos.textContent = formatModVal(tuning.frenos);

  const elSusp = document.getElementById('qmValSuspension');
  if (elSusp) elSusp.textContent = formatModVal(tuning.suspension);

  const elArmor = document.getElementById('qmValArmadura');
  if (elArmor) elArmor.textContent = formatModVal(tuning.armadura);

  const elTrans = document.getElementById('qmValTransmision');
  if (elTrans) elTrans.textContent = formatModVal(tuning.transmision);

  const dotTurbo = document.getElementById('qmdot-turbo');
  if (dotTurbo) dotTurbo.classList.toggle('isOn', !!tuning.turbo);

  const elSpoiler = document.getElementById('qmValSpoiler');
  if (elSpoiler) elSpoiler.textContent = formatPartVal(tuning.spoiler);

  const elBumperF = document.getElementById('qmValBumperF');
  if (elBumperF) elBumperF.textContent = formatPartVal(tuning.bumperF);

  const elHood = document.getElementById('qmValHood');
  if (elHood) elHood.textContent = formatPartVal(tuning.hood);

  const elColorP = document.getElementById('qmValColorP');
  if (elColorP) elColorP.textContent = TUNING_COLOR_NAMES[tuning.primaryColor] || `ID ${tuning.primaryColor}`;

  const elColorS = document.getElementById('qmValColorS');
  if (elColorS) elColorS.textContent = TUNING_COLOR_NAMES[tuning.secondaryColor] || `ID ${tuning.secondaryColor}`;

  const elTint = document.getElementById('qmValWindowTint');
  if (elTint) elTint.textContent = TINT_NAMES[tuning.windowTint] || `Tinte ${tuning.windowTint}`;
}

// Tuning Action (Repair)
document.querySelectorAll('[data-qmtuneaction]').forEach(row => {
  row.addEventListener('click', (e) => {
    const act = row.dataset.qmtuneaction;
    if (act === 'repair') {
      nui('quickTuningAction', { action: 'repair' }).then(res => {
        if (res && res.tuning) updateQmTuningUI(res.tuning);
      });
    } else if (act === 'windowtint') {
      const isLeft = e.clientX < (row.getBoundingClientRect().left + row.offsetWidth / 2);
      nui('quickTuningTint', { direction: isLeft ? -1 : 1 }).then(res => {
        if (res && res.tuning) updateQmTuningUI(res.tuning);
      });
    } else if (act === 'extras') {
      const isLeft = e.clientX < (row.getBoundingClientRect().left + row.offsetWidth / 2);
      nui('quickTuningExtra', { direction: isLeft ? -1 : 1 }).then(res => {
        if (res && res.tuning) updateQmTuningUI(res.tuning);
      });
    }
  });
});

// Tuning Mod Upgrades
document.querySelectorAll('[data-qmtunemod]').forEach(row => {
  row.addEventListener('click', (e) => {
    const modType = parseInt(row.dataset.qmtunemod, 10);
    const rect = row.getBoundingClientRect();
    const isLeft = e.clientX < (rect.left + rect.width / 2);
    nui('quickTuningMod', { modType, direction: isLeft ? -1 : 1 }).then(res => {
      if (res && res.tuning) updateQmTuningUI(res.tuning);
    });
  });
});

// Tuning Toggle (Turbo)
document.querySelectorAll('[data-qmtunetoggle]').forEach(row => {
  row.addEventListener('click', () => {
    const toggle = row.dataset.qmtunetoggle;
    nui('quickTuningToggle', { toggle }).then(res => {
      if (res && res.tuning) updateQmTuningUI(res.tuning);
    });
  });
});

// Tuning Colors
// Coordinates History & On-screen HUD
let qmCoordsHistory = [];

function loadQmCoordsHistory() {
  try {
    const raw = localStorage.getItem('zyra_qm_coords_history');
    if (raw) qmCoordsHistory = JSON.parse(raw);
  } catch (e) {
    qmCoordsHistory = [];
  }
  renderQmCoordsHistory();
}

function saveQmCoordsHistory() {
  try {
    localStorage.setItem('zyra_qm_coords_history', JSON.stringify(qmCoordsHistory.slice(0, 30)));
  } catch (e) {}
}

function addQmCoordsHistory(v3, v4, rawCoords) {
  if (!v3 && !v4) return;
  const item = {
    id: Date.now(),
    v3: v3 || 'vector3(0, 0, 0)',
    v4: v4 || 'vector4(0, 0, 0, 0)',
    raw: rawCoords || { x: 0, y: 0, z: 0 },
    time: new Date().toLocaleTimeString()
  };
  qmCoordsHistory.unshift(item);
  if (qmCoordsHistory.length > 30) qmCoordsHistory.pop();
  saveQmCoordsHistory();
  renderQmCoordsHistory();
}

function renderQmCoordsHistory() {
  const container = document.getElementById('qmCoordsList');
  if (!container) return;
  if (qmCoordsHistory.length === 0) {
    container.innerHTML = '<div class="qmEmptyCoords">No hay coordenadas guardadas aún.</div>';
    return;
  }

  container.innerHTML = qmCoordsHistory.map((item, idx) => `
    <div class="qmCoordsCard">
      <div class="qmCoordsCardHeader">
        <span>📍 Posición #${qmCoordsHistory.length - idx}</span>
        <span class="qmCoordsCardTime">${item.time}</span>
      </div>
      <div class="qmCoordsCardVal">${item.v3}</div>
      <div class="qmCoordsCardVal">${item.v4}</div>
      <div class="qmCoordsCardBtns">
        <button class="qmCoordsMiniBtn" type="button" data-qmcopy="${escapeHtml(item.v3)}">📋 Copiar V3</button>
        <button class="qmCoordsMiniBtn" type="button" data-qmcopy="${escapeHtml(item.v4)}">📋 Copiar V4</button>
        <button class="qmCoordsMiniBtn" type="button" data-qmtp-x="${item.raw.x}" data-qmtp-y="${item.raw.y}" data-qmtp-z="${item.raw.z}">🔮 Ir Aquí</button>
      </div>
    </div>
  `).join('');
}

document.getElementById('qmCoordsList')?.addEventListener('click', (e) => {
  const copyBtn = e.target.closest('[data-qmcopy]');
  if (copyBtn) {
    const text = copyBtn.dataset.qmcopy;
    nui('quickCopyCoords', { text });
    showToast('success', 'Coordenada copiada');
    return;
  }
  const tpBtn = e.target.closest('[data-qmtp-x]');
  if (tpBtn) {
    const x = parseFloat(tpBtn.dataset.qmtpX);
    const y = parseFloat(tpBtn.dataset.qmtpY);
    const z = parseFloat(tpBtn.dataset.qmtpZ);
    nui('quickTeleport', { coords: { x, y, z }, label: 'Coordenada del historial' });
  }
});

document.getElementById('qmSaveCurrentCoordsBtn')?.addEventListener('click', () => {
  nui('quickCopyCoords', { type: 'Vector3' }).then(res => {
    if (res && res.v3) {
      addQmCoordsHistory(res.v3, res.v4, res.raw);
      showToast('success', 'Posición guardada en el historial');
    }
  });
});

document.getElementById('qmClearCoordsHistBtn')?.addEventListener('click', () => {
  qmCoordsHistory = [];
  try { localStorage.removeItem('zyra_qm_coords_history'); } catch (e) {}
  renderQmCoordsHistory();
  showToast('info', 'Historial de coordenadas limpiado');
});

// Click HUD rows to copy
document.getElementById('hudV3Row')?.addEventListener('click', () => {
  const val = document.getElementById('hudV3Val')?.textContent;
  if (val) { nui('quickCopyCoords', { text: val }); showToast('success', 'Vector3 copiado'); }
});

document.getElementById('hudV4Row')?.addEventListener('click', () => {
  const val = document.getElementById('hudV4Val')?.textContent;
  if (val) { nui('quickCopyCoords', { text: val }); showToast('success', 'Vector4 copiado'); }
});

loadQmCoordsHistory();

// Drag and Drop for F6 Quick Access Menu (.qmCard)
let qmIsDragging = false;
let qmDragOffset = { x: 0, y: 0 };

function applyQmCardPosition(pos) {
  const qmCard = document.querySelector('.qmCard');
  if (!qmCard) return;
  if (!pos || pos.left == null || pos.top == null) {
    qmCard.style.position = '';
    qmCard.style.left = '';
    qmCard.style.top = '';
    qmCard.style.transform = '';
    qmCard.style.margin = '';
    return;
  }
  qmCard.style.position = 'fixed';
  qmCard.style.left = `${pos.left}px`;
  qmCard.style.top = `${pos.top}px`;
  qmCard.style.transform = 'none';
  qmCard.style.margin = '0';
}

function loadQmCardPosition() {
  try {
    const raw = localStorage.getItem('zyra_qm_card_position');
    if (!raw) return null;
    return JSON.parse(raw);
  } catch (e) {
    return null;
  }
}

function saveQmCardPosition(left, top) {
  try {
    localStorage.setItem('zyra_qm_card_position', JSON.stringify({ left, top }));
  } catch (e) {}
}

function initQmDragAndDrop() {
  const qmHeader = document.querySelector('.qmHeader');
  const qmCard = document.querySelector('.qmCard');
  const resetBtn = document.getElementById('qmResetPosBtn');
  if (!qmHeader || !qmCard) return;

  qmHeader.addEventListener('mousedown', (e) => {
    if (e.target.closest('#qmResetPosBtn')) return;
    qmIsDragging = true;
    qmCard.classList.add('isDragging');
    const rect = qmCard.getBoundingClientRect();
    qmDragOffset.x = e.clientX - rect.left;
    qmDragOffset.y = e.clientY - rect.top;
  });

  window.addEventListener('mousemove', (e) => {
    if (!qmIsDragging) return;
    e.preventDefault();
    const maxX = window.innerWidth - qmCard.offsetWidth;
    const maxY = window.innerHeight - qmCard.offsetHeight;
    let newLeft = Math.max(10, Math.min(maxX - 10, e.clientX - qmDragOffset.x));
    let newTop = Math.max(10, Math.min(maxY - 10, e.clientY - qmDragOffset.y));
    applyQmCardPosition({ left: newLeft, top: newTop });
  });

  window.addEventListener('mouseup', () => {
    if (!qmIsDragging) return;
    qmIsDragging = false;
    qmCard.classList.remove('isDragging');
    const rect = qmCard.getBoundingClientRect();
    saveQmCardPosition(rect.left, rect.top);
  });

  resetBtn?.addEventListener('click', (e) => {
    e.stopPropagation();
    try { localStorage.removeItem('zyra_qm_card_position'); } catch (err) {}
    applyQmCardPosition(null);
    toastMsg('Posición del menú restablecida al centro');
  });
}

initQmDragAndDrop();

quickBindButtons.forEach((btn) => {
  btn.addEventListener('click', () => {
    quickMenuListeningAction = btn.dataset.bindAction;
    quickBindButtons.forEach((other) => other.classList.toggle('isListening', other === btn));
    btn.textContent = '...';
  });
});

quickMenu?.addEventListener('click', (e) => {
  if (e.target === quickMenu) {
    nui('closeQuickMenu', {});
  }
});

document.getElementById('btnOpenQuickMenu')?.addEventListener('click', () => {
  nui('openQuickMenu', {});
});

// Announcements modal controls
aCancel?.addEventListener('click', () => closeAnnounceModal());
announceModal?.addEventListener('click', (e) => {
  if (e.target === announceModal) closeAnnounceModal();
});

aSend?.addEventListener('click', () => {
  const title = (aTitle.value || '').trim();
  const desc = (aDesc.value || '').trim();
  if (!title || !desc) {
    showToast('error', 'Rellena Title y Description');
    return;
  }
  nui('sendAnnouncement', { title, description: desc })
    .then(res => {
      if (res?.ok) {
        showToast('success', res?.message || 'Anuncio enviado');
        closeAnnounceModal();
      } else {
        showToast('error', res?.message || 'No se pudo enviar');
      }
    })
    .catch(() => showToast('error', 'Error enviando anuncio'));
});

// Open staff modal on card click
elStaffList?.addEventListener('click', (e) => {
  const item = e.target.closest('.staffItem');
  if (!item) return;
  const lic = item.getAttribute('data-license') || '';
  const staff = staffIndex.get(String(lic));
  if (staff) openStaffModal(staff);
});

// Modal controls
mClose?.addEventListener('click', () => closeStaffModal());
staffModal?.addEventListener('click', (e) => {
  if (e.target === staffModal) closeStaffModal();
});

mEditUser?.addEventListener('click', () => {
  if (mUsername.disabled) return;
  mUsername.focus();
  mUsername.select?.();
});
mEditPass?.addEventListener('click', () => {
  if (mPassword.disabled) return;
  mPassword.focus();
  mPassword.select?.();
});

mSave?.addEventListener('click', () => {
  if (!selectedStaff) return;
  if (!dashboardIsOwner) {
    showToast('error', 'Solo el Owner puede guardar cambios');
    return;
  }
  const payload = {
    license: selectedStaff.license,
    username: (mUsername.value || '').trim(),
    password: (mPassword.value || '').trim(),
  };
  nui('saveStaffCreds', payload)
    .then(res => {
      if (res?.ok) {
        showToast('success', res?.message || 'Cambios guardados');
        // update local cache
        selectedStaff.username = payload.username;
        selectedStaff.password = payload.password;
        staffIndex.set(String(selectedStaff.license || ''), selectedStaff);
      } else {
        showToast('error', res?.message || 'No se pudo guardar');
      }
    })
    .catch(() => showToast('error', 'Error guardando cambios'));
});

window.addEventListener('message', (event) => {
  const data = event.data || {};
  if (data.action === 'setVisible') {
    if (data.visible) {
      qShow(app);
      loadSettingsState();
      requestSettingsData();
      syncSettingsUi();
      setStage(data.stage || 'login');
      setTimeout(() => username?.focus(), 50);
    } else {
      qHide(app);
      showToast('info', '');
    }
  }
  if (data.action === 'setStage') {
    setStage(data.stage || 'login');
  }
  if (data.action === 'zyraFarewell') { showZyraFarewell(); }
  if (data.action === 'trackerWarning') {
    showTrackerWarning(data.title || '', data.description || '');
  }
  if (data.action === 'permissions') { setPermissions(data.permissions || {}); }
  if (data.action === 'toast') {
    showToast(data.kind || 'info', data.message || '');
  }
  if (data.action === 'dashboard') {
    applyDashboard(data.payload || {});
  }
  if (data.action === 'announcement') {
    showGlobalAnnouncement(data.title || '', data.description || '');
  }
  if (data.action === 'openQuickMenu') {
    openQuickMenuUi(data || {});
  }
  if (data.action === 'closeQuickMenu') {
    closeQuickMenuUi();
  }
  if (data.action === 'updateLiveCoordsHUD') {
    const hud = document.getElementById('liveCoordsHud');
    if (hud) {
      if (data.enabled) {
        qShow(hud);
        const elV3 = document.getElementById('hudV3Val');
        const elV4 = document.getElementById('hudV4Val');
        const elHead = document.getElementById('hudHeadingVal');
        if (elV3) elV3.textContent = data.v3 || 'vector3(0, 0, 0)';
        if (elV4) elV4.textContent = data.v4 || 'vector4(0, 0, 0, 0)';
        if (elHead) elHead.textContent = data.heading || '0.0°';
      } else {
        qHide(hud);
      }
    }
  }
  if (data.action === 'addCoordsHistory') {
    addQmCoordsHistory(data.v3, data.v4, data.raw);
    const toCopy = data.copyText || data.v3;
    if (toCopy) {
      if (navigator.clipboard?.writeText) {
        navigator.clipboard.writeText(toCopy).catch(() => {});
      } else {
        const ta = document.createElement('textarea');
        ta.value = toCopy;
        document.body.appendChild(ta);
        ta.select();
        try { document.execCommand('copy'); } catch (_) {}
        ta.remove();
      }
    }
  }
  if (data.action === 'banResult') {
    if (banConfirm) {
      banConfirm.disabled = false;
      banConfirm.classList.remove('isLoading');
    }
    showToast(data.ok ? 'success' : 'error', data.message || (data.ok ? 'Jugador baneado' : 'No se pudo banear'));
    if (data.ok) {
      closeBanModal();
      requestBansData();
      setTimeout(() => setView('bans'), 100);
    }
  }
});

// live refresh (only when panel is open)
setInterval(() => {
  if (!app.classList.contains('hidden') && !stagePanel.classList.contains('hidden')) {
    requestDashboard();
  }
}, 12000);

// Players UI listeners
playersSearch?.addEventListener('input', qDebounce(() => renderPlayers(), 100));
fltAll?.addEventListener('click', () => { playersFilter = 'all'; setFilter(fltAll); renderPlayers(); });
fltOnline?.addEventListener('click', () => { playersFilter = 'online'; setFilter(fltOnline); renderPlayers(); });
fltOffline?.addEventListener('click', () => { playersFilter = 'offline'; setFilter(fltOffline); renderPlayers(); });

resourceSearch?.addEventListener('input', qDebounce(() => renderResources(), 100));
bansSearch?.addEventListener('input', qDebounce(() => renderBans(), 100));
resourceRefresh?.addEventListener('click', () => requestConsoleData());
resourcesList?.addEventListener('click', (e) => {
  const btn = e.target.closest('.resourceBtn');
  if (!btn) return;
  const resource = btn.getAttribute('data-resource');
  const kind = btn.getAttribute('data-kind');
  if (!resource || !kind) return;
  if (!hasPerm('console')) { toastMsg('No tienes permiso'); return; }
  nui('panelAction', { action: 'resourceAction', resource, kind })
    .then((res) => { if (res?.message) toastMsg(res.message); })
    .catch(() => toastMsg('No se pudo ejecutar la acción'));
  setTimeout(requestConsoleData, 350);
  setTimeout(requestConsoleData, 1000);
});
consoleCommandSend?.addEventListener('click', submitConsoleCommand);
consoleDownloadLog?.addEventListener('click', downloadConsoleLog);
consoleCommandInput?.addEventListener('keydown', (e) => {
  if (e.key === 'Enter') {
    e.preventDefault();
    submitConsoleCommand();
  }
});


settingsTogglePassword?.addEventListener('click', () => {
  const nextType = settingsPasswordPreview?.type === 'password' ? 'text' : 'password';
  if (settingsPasswordPreview) settingsPasswordPreview.type = nextType;
});

settingsChangePassword?.addEventListener('click', () => {
  if (!isEditingOwnPassword) {
    isEditingOwnPassword = true;
    syncSettingsUi();
    if (settingsPasswordPreview) {
      settingsPasswordPreview.type = 'text';
      settingsPasswordPreview.focus();
      settingsPasswordPreview.select();
    }
    toastMsg('Escribe la nueva contraseña y pulsa otra vez Change password para aplicarla');
    return;
  }

  const cleanPassword = String(settingsPasswordPreview?.value || '').trim();
  if (!cleanPassword) {
    toastMsg('La contraseña no puede estar vacía');
    if (settingsPasswordPreview) settingsPasswordPreview.focus();
    return;
  }

  nui('changeOwnPassword', { password: cleanPassword })
    .then((res) => {
      if (res?.ok) {
        currentProfilePassword = cleanPassword;
        isEditingOwnPassword = false;
        if (settingsPasswordPreview) settingsPasswordPreview.type = 'password';
        syncSettingsUi();
        toastMsg(res?.message || 'Contraseña actualizada');
      } else {
        toastMsg(res?.message || 'No se pudo cambiar la contraseña');
      }
    })
    .catch(() => toastMsg('No se pudo cambiar la contraseña'));
});

settingsPasswordPreview?.addEventListener('keydown', (e) => {
  if (e.key === 'Enter' && isEditingOwnPassword) {
    e.preventDefault();
    settingsChangePassword?.click();
  }
});

settingsSaveBtn?.addEventListener('click', () => {
  saveSettingsState();
  showToast('success', 'Configuración guardada');
});

document.querySelectorAll('[data-switch]').forEach((btn) => {
  btn.addEventListener('click', () => {
    const key = btn.dataset.switch;
    settingsState[key] = !settingsState[key];
    btn.classList.toggle('isOn', !!settingsState[key]);
    btn.setAttribute('aria-pressed', settingsState[key] ? 'true' : 'false');
    applyUiPrefs();
    saveSettingsState();
  });
});

themePalette?.addEventListener('click', (e) => {
  const btn = e.target.closest('.themeSwatch');
  if (!btn) return;
  applyThemeColor(btn.dataset.theme || '#ffffff');
  saveSettingsState();
});

document.getElementById('themeCustomPicker')?.addEventListener('input', (e) => {
  applyThemeColor(e.target.value || '#ffffff');
  saveSettingsState();
});

document.getElementById('themeResetBw')?.addEventListener('click', () => {
  applyThemeColor('#ffffff');
  saveSettingsState();
  toastMsg('Tema restaurado a blanco y negro');
});

loadSettingsState();
syncSettingsUi();


const groupsGrid = document.getElementById('groupsGrid');
const groupsEmpty = document.getElementById('groupsEmpty');
const groupsCreateBtn = document.getElementById('groupsCreateBtn');
const groupEditorModal = document.getElementById('groupEditorModal');
const groupEditorTitle = document.getElementById('groupEditorTitle');
const groupEditorClose = document.getElementById('groupEditorClose');
const groupNameInput = document.getElementById('groupNameInput');
const groupPermsList = document.getElementById('groupPermsList');
const groupStaffAssignList = document.getElementById('groupStaffAssignList');
const groupDeleteBtn = document.getElementById('groupDeleteBtn');
const groupCancelBtn = document.getElementById('groupCancelBtn');
const groupSaveBtn = document.getElementById('groupSaveBtn');

function setBanFilter(btn) {
  [banFltAll, banFltPermanent, banFltDate].forEach(b => b?.classList.remove('isActive'));
  btn?.classList.add('isActive');
}

function requestBansData(){
  nui('getBansData', {}).then(payload => {
    if (!payload?.ok) {
      bansCache = [];
      const el1 = document.getElementById('statBans');
      const el2 = document.getElementById('statBansCard');
      if (el1) el1.textContent = '0';
      if (el2) el2.textContent = '0';
      renderBans();
      return toastMsg(payload?.message || 'No se pudieron cargar los baneos');
    }
    bansCache = Array.isArray(payload.bans) ? payload.bans : [];
    const countVal = String(payload.count ?? bansCache.length ?? 0);
    const bansCount = document.getElementById('statBans');
    const bansCountCard = document.getElementById('statBansCard');
    if (bansCount) bansCount.textContent = countVal;
    if (bansCountCard) bansCountCard.textContent = countVal;
    renderBans();
  }).catch(() => {
    bansCache = [];
    renderBans();
    toastMsg('No se pudieron cargar los baneos');
  });
}

function formatBanDate(value) {
  if (!value || value === 'permanent') return 'Permanente';
  return String(value);
}

function renderBans(){
  if (!bansList) return;
  const query = (bansSearch?.value || '').trim().toLowerCase();
  let list = Array.isArray(bansCache) ? [...bansCache] : [];
  if (bansFilter === 'permanent') list = list.filter(b => !!b.permanent);
  if (query) {
    list = list.filter(b => [b.name, b.license, b.identifier, b.reason, b.bannedBy].some(v => String(v || '').toLowerCase().includes(query)));
  }
  if (bansFilter === 'date') {
    list.sort((a,b) => String(b.expiresAt || '').localeCompare(String(a.expiresAt || '')));
  }
  bansList.innerHTML = '';
  if (!list.length) {
    qShow(bansEmpty);
    return;
  }
  qHide(bansEmpty);
  list.forEach(ban => {
    const card = document.createElement('div');
    card.className = 'banCard';
    card.innerHTML = `
      <div class="banCardTop">
        <div class="banName">${escapeHtml(ban.name || 'Desconocido')}</div>
        <div class="banDate">${escapeHtml(formatBanDate(ban.permanent ? 'permanent' : ban.expiresAt))}</div>
      </div>
      <div class="banReason">${escapeHtml(ban.reason || 'Sin razón')}</div>
      <div class="banActionsRow">
        <button class="miniBtn" type="button" title="Detalles">✎</button>
        <button class="miniBtn" type="button" title="Desbanear">🔓</button>
        <div class="banMeta">Baneado por ${escapeHtml(ban.bannedBy || 'Sistema')}</div>
      </div>`;
    const [detailsBtn, unbanBtn] = card.querySelectorAll('.miniBtn');
    detailsBtn?.addEventListener('click', () => {
      toastMsg(`${ban.name || 'Usuario'} · ${ban.identifier || ban.license || 'sin id'} · ${ban.reason || 'Sin razón'}`, 3200);
    });
    unbanBtn?.addEventListener('click', () => {
      if (!hasPerm('ban_player')) return toastMsg('No tienes permiso');
      nui('removeBan', { id: ban.id }).then(res => {
        toastMsg(res?.message || (res?.ok ? 'Ban eliminado' : 'No se pudo eliminar'));
        if (res?.ok) requestBansData();
      }).catch(() => toastMsg('No se pudo eliminar el ban'));
    });
    bansList.appendChild(card);
  });
}

banFltAll?.addEventListener('click', () => { bansFilter = 'all'; setBanFilter(banFltAll); renderBans(); });
banFltPermanent?.addEventListener('click', () => { bansFilter = 'permanent'; setBanFilter(banFltPermanent); renderBans(); });
banFltDate?.addEventListener('click', () => { bansFilter = 'date'; setBanFilter(banFltDate); renderBans(); });
bansSearch?.addEventListener('input', renderBans);

function requestGroupsData(){ nui('getGroupsData', {}).then(payload => { if (!payload?.ok) return toastMsg(payload?.message || 'No se pudieron cargar los grupos'); groupsCache = Array.isArray(payload.groups) ? payload.groups : []; groupsStaffCache = Array.isArray(payload.staff) ? payload.staff : []; renderGroups(); }).catch(() => toastMsg('No se pudieron cargar los grupos')); }
function renderGroups(){
  if (!groupsGrid) return;
  groupsGrid.innerHTML='';
  if (!groupsCache.length) { qShow(groupsEmpty); return; }
  qHide(groupsEmpty);
  groupsCache.forEach(group => {
    const entries = Object.entries(PERM_LABELS);
    const enabled = entries.filter(([key]) => group.permissions?.[key]).length;
    const total = entries.length || 1;
    const percent = Math.round((enabled / total) * 100);
    const rows = entries.map(([key,label]) => `<div class="groupPermRow"><span>${label}</span><strong class="${group.permissions?.[key] ? 'yes' : 'no'}">${group.permissions?.[key] ? 'Sí' : 'No'}</strong></div>`).join('');
    const card=document.createElement('div');
    card.className='groupCard groupCardPro';
    card.innerHTML=`
      <div class="groupCardTop groupCardTopPro">
        <div class="groupRoleIcon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="zyIconSvg zyIconUser" style="width:16px;height:16px;"><path stroke="none" d="M0 0h24v24H0z" fill="none"/><g class="user-avatar" style="transform-origin:50% 50%;"><path d="M8 7a4 4 0 1 0 8 0a4 4 0 0 0 -8 0"/><path d="M6 21v-2a4 4 0 0 1 4 -4h4a4 4 0 0 1 4 4v2"/></g></svg></div>
        <div class="groupHeaderText">
          <div class="groupName">${escapeHtml(group.label || group.name)}</div>
          <div class="groupBadge">${group.default ? 'Predeterminado' : 'Personalizado'} · ${enabled}/${total} permisos</div>
        </div>
        <button class="groupEditBtn" type="button" title="Editar grupo"><svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2.67" stroke-linecap="square" stroke-miterlimit="10" class="zyIconSvg zyIconPen" style="width:16px;height:16px;overflow:visible;"><g class="pen-group" style="transform-origin:50% 50%;transform-box:fill-box;"><path class="pen-slash" d="M20 6 L26 12" style="opacity:0;"/><path class="pen-body" d="m10.5,27.5l-8,2 2-8L22.257,3.743c1.657-1.657,4.343-1.657,6,0s1.657,4.343,0,6L10.5,27.5Z"/></g></svg></button>
      </div>
      <div class="groupProgress"><span style="width:${percent}%"></span></div>
      <div class="groupPermsCompact">${rows}</div>`;
    card.querySelector('.groupEditBtn').addEventListener('click',()=>openGroupEditor(group.name));
    groupsGrid.appendChild(card);
  });
}
function openGroupEditor(groupName){ editingGroupName = groupName || null; const current = groupsCache.find(g => g.name === groupName) || { name:'', label:'', default:false, permissions:{} }; if (groupEditorTitle) groupEditorTitle.textContent = current.name ? 'Editar grupo' : 'Crear grupo'; if (groupNameInput) groupNameInput.value = current.label || current.name || ''; if (groupDeleteBtn) groupDeleteBtn.classList.toggle('hidden', !current.name || current.default); renderGroupPerms(current); renderGroupAssignments(); qShow(groupEditorModal); }
function closeGroupEditor(){ qHide(groupEditorModal); editingGroupName = null; }
function renderGroupPerms(group){ if (!groupPermsList) return; groupPermsList.innerHTML=''; Object.entries(PERM_LABELS).forEach(([key,label]) => { const fixedOwner = group.name === 'owner'; const on = fixedOwner ? true : !!group.permissions?.[key]; const row=document.createElement('div'); row.className='permToggleRow'; row.innerHTML=`<div>${label}</div><button class="switchToggle ${on ? 'isOn' : ''}" data-perm="${key}" type="button"></button>`; const btn=row.querySelector('button'); if (fixedOwner) btn.disabled=true; btn.addEventListener('click',()=>btn.classList.toggle('isOn')); groupPermsList.appendChild(row); }); }
function renderGroupAssignments(){ if (!groupStaffAssignList) return; groupStaffAssignList.innerHTML=''; groupsStaffCache.forEach(staff => { const row=document.createElement('div'); row.className='staffAssignRow'; const options=groupsCache.map(g=>`<option value="${escapeHtml(g.name)}" ${g.name===String(staff.group || 'user')?'selected':''}>${escapeHtml(g.label || g.name)}</option>`).join(''); row.innerHTML=`<div class="staffAssignMeta"><strong>${escapeHtml(staff.name)}</strong><small>${escapeHtml(staff.username || staff.license)} ${staff.online ? '· Online' : '· Offline'}</small></div><select class="groupSelect" data-license="${escapeHtml(staff.license)}">${options}</select>`; groupStaffAssignList.appendChild(row); }); }
function collectGroupsPayload(){ const draft = JSON.parse(JSON.stringify(groupsCache)); let current = draft.find(g => g.name === editingGroupName); const rawLabel=(groupNameInput?.value || '').trim(); const safeName=(editingGroupName || rawLabel.toLowerCase().replace(/[^a-z0-9_-]+/g,'' ) || 'grupo'); if (!current) { current = { name:safeName, label:rawLabel || safeName, default:false, permissions:{} }; draft.push(current); } current.name = safeName; current.label = rawLabel || safeName; current.permissions = {}; groupPermsList?.querySelectorAll('.switchToggle').forEach(btn => current.permissions[btn.dataset.perm] = btn.classList.contains('isOn')); const assignments={}; groupStaffAssignList?.querySelectorAll('select[data-license]').forEach(sel => assignments[sel.dataset.license]=sel.value); return { groups:draft, assignments }; }
groupsCreateBtn?.addEventListener('click',()=>openGroupEditor(null)); groupEditorClose?.addEventListener('click',closeGroupEditor); groupCancelBtn?.addEventListener('click',closeGroupEditor); groupDeleteBtn?.addEventListener('click',()=>{ if (!editingGroupName) return; groupsCache = groupsCache.filter(g => g.name !== editingGroupName); groupsStaffCache = groupsStaffCache.map(s => ({ ...s, group: s.group === editingGroupName ? 'user' : s.group })); closeGroupEditor(); renderGroups(); }); groupSaveBtn?.addEventListener('click',()=>{ const payload=collectGroupsPayload(); nui('saveGroupsData', payload).then(res=>{ toastMsg(res?.message || (res?.ok ? 'Grupos guardados' : 'Error al guardar')); if (res?.ok) { closeGroupEditor(); requestGroupsData(); requestDashboard(); requestSettingsData(); } }).catch(()=>toastMsg('Error al guardar grupos')); });

banModal?.addEventListener('click', (e) => { if (e.target === banModal) closeBanModal(); });

// ═══════════════════════════════════════════════════════════════
//  ANTI-CHEAT — vista de detecciones en vivo
// ═══════════════════════════════════════════════════════════════
let AC_LIVE = [];   // detecciones recibidas en vivo (con ficha completa)

function acEsc(s) {
  return String(s == null ? '' : s).replace(/[&<>"']/g, c =>
    ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function acPlaySound() {
  try {
    const ctx = new (window.AudioContext || window.webkitAudioContext)();
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.connect(g); g.connect(ctx.destination);
    o.type = 'square'; o.frequency.value = 880;
    g.gain.setValueAtTime(0.15, ctx.currentTime);
    o.start();
    o.frequency.setValueAtTime(660, ctx.currentTime + 0.12);
    g.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.35);
    o.stop(ctx.currentTime + 0.35);
  } catch (e) {}
}

function requestAntiCheatData() {
  nui('getAntiCheatData', {})
    .then(applyAntiCheatData)
    .catch(() => {});
}

function applyAntiCheatData(data) {
  const dot = document.getElementById('acStatusDot');
  const txt = document.getElementById('acStatusText');
  const on = data && data.ok && data.enabled;
  if (dot) dot.className = 'acDot ' + (on ? 'on' : 'off');
  if (txt) txt.textContent = on ? 'Activo y vigilando' : 'Desactivado (gestionado por otro anti-cheat)';

  // Combinar detecciones del server (recientes) con las live que ya tengamos
  const server = (data && data.recent) || [];
  const combined = [...AC_LIVE];
  server.forEach(s => {
    if (!combined.find(c => c.name === s.name && c.reason === s.reason && c.time === s.time)) {
      combined.push(s);
    }
  });
  renderAcFeed(combined);
}

function renderAcFeed(list) {
  const feed = document.getElementById('acFeed');
  if (!feed) return;
  let totalPurged = 0, bans = 0;
  list.forEach(d => { totalPurged += (d.purged || 0); if ((d.strikes || 0) >= 2) bans++; });
  const st = id => document.getElementById(id);
  if (st('acStatTotal')) st('acStatTotal').textContent = list.length;
  if (st('acStatPurged')) st('acStatPurged').textContent = totalPurged;
  if (st('acStatBans')) st('acStatBans').textContent = bans;

  if (!list.length) {
    const dot = document.getElementById('acStatusDot');
    const off = dot && dot.classList.contains('off');
    feed.innerHTML = off
      ? '<div class="acEmpty"><div class="acEmptyIcon">⬡</div><div class="acEmptyTitle">Escudo desactivado</div><div class="acEmptySub">La detección la gestiona tu anti-cheat externo.<br>El panel Zyra sigue operativo.</div></div>'
      : '<div class="acEmpty"><div class="acEmptyIcon">⬡</div><div class="acEmptyTitle">Sin detecciones recientes</div><div class="acEmptySub">El escudo Zyra está vigilando el servidor.</div></div>';
    return;
  }
  // Se conservan todas hasta el reinicio del servidor; en pantalla se pintan
  // las 400 más recientes para no saturar el panel (el total sale arriba y
  // en Discord, vía webhook, quedan para siempre).
  // Se conservan todas en memoria; en pantalla se pintan las 50 más recientes para máxima fluidez.
  const shown = list.slice(0, 50);
  const moreNote = list.length > shown.length
    ? `<div class="acEmpty">… y ${list.length - shown.length} detecciones más de esta sesión (todas registradas en Discord).</div>` : '';
  feed.innerHTML = shown.map(a => {
    const c = a.card || {};
    const ids = c.license ? `
      <div class="acId"><b>License</b><span>${acEsc(c.license || 'n/d')}</span></div>
      <div class="acId"><b>Discord</b><span>${c.discord && c.discord !== 'n/d' ? `<a href="https://discord.com/users/${acEsc(c.discord)}" target="_blank">${acEsc(c.discord)}</a>` : 'n/d'}</span></div>
      <div class="acId"><b>Steam</b><span>${acEsc(c.steam || 'n/d')}</span></div>
      <div class="acId"><b>IP</b><span>${acEsc(c.ip || 'n/d')}</span></div>` : '';
    return `<div class="acCard">
      <div class="acCardHead">
        <span class="acCardName">🚨 ${acEsc(a.name || '???')}</span>
        <span class="acCardTime">${acEsc(a.time || '')}</span>
      </div>
      <div class="acCardReason">${acEsc(a.reason || '')}</div>
      <div class="acCardMeta">
        <span class="acTag">Marcas: ${a.strikes || 1}</span>
        <span class="acTag purge">Purgadas: ${a.purged || 0}</span>
        ${a.family ? `<span class="acTag fam">Familia: ${acEsc(a.family)}</span>` : ''}
      </div>
      ${ids ? `<div class="acIds">${ids}</div>` : ''}
    </div>`;
  }).join('') + moreNote;
}

// Botón refrescar
document.getElementById('acRefresh')?.addEventListener('click', requestAntiCheatData);

// Recibir alertas en vivo (empujadas desde el cliente Lua)
window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.action === 'acAlert') {
    const i = d.info || {};
    AC_LIVE.unshift({
      name: i.name, reason: i.reason, strikes: i.strikes,
      purged: i.purged, family: i.family, card: i.card,
      time: new Date().toLocaleTimeString(),
    });
    if (AC_LIVE.length > 30) AC_LIVE.pop();
    if (i.sound) acPlaySound();
    // Si la vista está abierta, refrescar
    if (!viewAntiCheat?.classList.contains('hidden')) {
      applyAntiCheatData({ ok: true, enabled: true, recent: [] });
    }
  }
});

// ═══════════════════════════════════════════════════════════════
//  ANTI-CHEAT — CENTRO DE CONFIGURACIÓN (pestañas internas)
// ═══════════════════════════════════════════════════════════════
let AC_CONFIG = null;
let acActiveTab = 'live';

function renderAcSubTab(tab) {
  if (!AC_CONFIG) return;
  const target = tab || acActiveTab || 'detections';
  if (target === 'detections') renderAcDetections();
  else if (target === 'thresholds') renderAcThresholds();
  else if (target === 'actions') renderAcActions();
  else if (target === 'events') renderAcEvents();
  else if (target === 'spawns') renderAcSpawns();
  else if (target === 'weapons') renderAcWeapons();
  else if (target === 'logging') renderAcLogging();
  else if (target === 'general') renderAcGeneral();
}

// Sub-pestañas con lazy loading (renderiza solo la pestaña activa al hacer clic)
document.querySelectorAll('.acSubBtn').forEach(btn => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('.acSubBtn').forEach(b => b.classList.remove('active'));
    btn.classList.add('active');
    const tab = btn.dataset.actab;
    acActiveTab = tab;
    document.querySelectorAll('.acTab').forEach(t => t.classList.add('hidden'));
    document.getElementById('actab-' + tab)?.classList.remove('hidden');
    if (tab !== 'live') {
      if (!AC_CONFIG) loadAcConfig(tab);
      else renderAcSubTab(tab);
    }
  });
});

// Interruptor maestro
document.getElementById('acMasterToggle')?.addEventListener('change', (e) => {
  nui('acSetMaster', { value: e.target.checked }).catch(() => {});
  const txt = document.getElementById('acStatusText');
  if (txt) txt.textContent = e.target.checked ? 'Activo y vigilando' : 'Desactivado';
});

function loadAcConfig(targetTab) {
  nui('acGetConfig', {}).then(cfg => {
    if (!cfg || !cfg.ok) return;
    AC_CONFIG = cfg;
    const mt = document.getElementById('acMasterToggle');
    if (mt) mt.checked = cfg.master;
    const txt = document.getElementById('acStatusText');
    if (txt) txt.textContent = cfg.master ? 'Activo y vigilando' : 'Desactivado';
    if (!AC_CONFIG.state.settings) AC_CONFIG.state.settings = {};
    renderAcSubTab(targetTab || acActiveTab || 'detections');
  }).catch(() => {});
}

function acBadge(status) {
  const labels = AC_CONFIG.statusLabels || {};
  return `<span class="acBadge ${status}">${acEsc(labels[status] || status)}</span>`;
}

function renderAcDetections() {
  const box = document.getElementById('acDetections');
  if (!box || !AC_CONFIG) return;
  const actionOpts = (AC_CONFIG.actions || ['log','alert','kick','ban']).map(a =>
    `<option value="${a}">${acEsc((AC_CONFIG.actionLabels && AC_CONFIG.actionLabels[a]) || a)}</option>`
  ).join('');
  let html = '';
  (AC_CONFIG.categories || []).forEach(cat => {
    const dets = (AC_CONFIG.detections || []).filter(d => d.cat === cat.id);
    if (!dets.length) return;
    const onCount = dets.filter(d => AC_CONFIG.state.detections[d.key] === true).length;
    html += `<div class="acCatHead">
      <div class="acCatTitle">${acEsc(cat.label)} <span class="acCatCount">${onCount}/${dets.length}</span></div>
      <div class="acCatBulk">
        <button type="button" class="acCatBtn" data-caton="${acEsc(cat.id)}">ON</button>
        <button type="button" class="acCatBtn" data-catoff="${acEsc(cat.id)}">OFF</button>
      </div>
    </div><div class="acDetGroup">`;
    dets.forEach(d => {
      const on = AC_CONFIG.state.detections[d.key] === true;
      const curAct = AC_CONFIG.state.actions[d.key] || d.action || 'log';
      html += `<div class="acDetRow ${on ? 'isOn' : 'isOff'}">
        <div class="acDetInfo">
          <div class="acDetName">${acEsc(d.label)} ${acBadge(d.status)}</div>
          <div class="acDetDesc">${acEsc(d.desc)}</div>
        </div>
        <div class="acDetControls">
          <select class="acActionSel acDetAction" data-actkey="${acEsc(d.key)}" title="Acción al detectar">${actionOpts}</select>
          <label class="acSwitch" title="Activar / desactivar"><input type="checkbox" data-detkey="${acEsc(d.key)}" ${on ? 'checked' : ''}><span class="acSlider"></span></label>
        </div>
      </div>`;
    });
    html += `</div>`;
  });
  box.innerHTML = html;

  box.querySelectorAll('select[data-actkey]').forEach(sel => {
    const key = sel.dataset.actkey;
    sel.value = AC_CONFIG.state.actions[key] || (AC_CONFIG.detections.find(d => d.key === key) || {}).action || 'log';
    sel.addEventListener('change', () => {
      AC_CONFIG.state.actions[key] = sel.value;
      nui('acAction', { key, action: sel.value }).catch(() => {});
      toastMsg(`${key}: ${(AC_CONFIG.actionLabels && AC_CONFIG.actionLabels[sel.value]) || sel.value}`);
    });
  });

  box.querySelectorAll('input[data-detkey]').forEach(chk => {
    chk.addEventListener('change', () => {
      const key = chk.dataset.detkey;
      AC_CONFIG.state.detections[key] = chk.checked;
      nui('acToggle', { key, value: chk.checked }).catch(() => {});
      const row = chk.closest('.acDetRow');
      if (row) row.classList.toggle('isOn', chk.checked), row.classList.toggle('isOff', !chk.checked);
    });
  });

  box.querySelectorAll('[data-caton], [data-catoff]').forEach(btn => {
    btn.addEventListener('click', () => {
      const catId = btn.dataset.caton || btn.dataset.catoff;
      const turnOn = !!btn.dataset.caton;
      (AC_CONFIG.detections || []).filter(d => d.cat === catId).forEach(d => {
        AC_CONFIG.state.detections[d.key] = turnOn;
        nui('acToggle', { key: d.key, value: turnOn }).catch(() => {});
      });
      renderAcDetections();
      toastMsg(turnOn ? `Categoría ON` : `Categoría OFF`);
    });
  });
}

function acApplyBulkToggle(value) {
  if (!AC_CONFIG) return;
  (AC_CONFIG.detections || []).forEach(d => { AC_CONFIG.state.detections[d.key] = value; });
  nui('acBulkToggle', { value }).then(() => {
    renderAcDetections();
    renderAcActions();
    toastMsg(value ? 'Todas las detecciones ACTIVADAS' : 'Todas las detecciones DESACTIVADAS');
  }).catch(() => toastMsg('No se pudo aplicar el cambio'));
}

function acApplyBulkAction(action) {
  if (!AC_CONFIG || !action) return;
  (AC_CONFIG.detections || []).forEach(d => { AC_CONFIG.state.actions[d.key] = action; });
  nui('acBulkAction', { action }).then(() => {
    renderAcDetections();
    renderAcActions();
    const label = (AC_CONFIG.actionLabels && AC_CONFIG.actionLabels[action]) || action;
    toastMsg(`Todas las acciones → ${label}`);
  }).catch(() => toastMsg('No se pudo aplicar la acción'));
}

document.getElementById('acEnableAll')?.addEventListener('click', () => acApplyBulkToggle(true));
document.getElementById('acDisableAll')?.addEventListener('click', () => acApplyBulkToggle(false));
document.querySelectorAll('[data-bulkaction]').forEach(btn => {
  btn.addEventListener('click', () => acApplyBulkAction(btn.dataset.bulkaction));
});

function renderAcThresholds() {
  const box = document.getElementById('acThresholds');
  if (!box || !AC_CONFIG) return;
  box.innerHTML = AC_CONFIG.thresholdsDef.map(t => {
    const val = AC_CONFIG.state.thresholds[t.key] ?? t.default;
    return `<div class="acThreshCard">
      <div class="acThreshHead"><span>${acEsc(t.label)}</span><span class="acThreshUnit">${acEsc(t.unit)}</span></div>
      <input type="number" class="acThreshInput" data-thkey="${acEsc(t.key)}" value="${val}">
    </div>`;
  }).join('');
  box.querySelectorAll('input[data-thkey]').forEach(inp => {
    inp.addEventListener('change', () => {
      const key = inp.dataset.thkey;
      const value = parseFloat(inp.value);
      AC_CONFIG.state.thresholds[key] = value;
      nui('acThreshold', { key, value }).catch(() => {});
    });
  });
}

function renderAcActions() {
  const box = document.getElementById('acActions');
  if (!box || !AC_CONFIG) return;
  const opts = AC_CONFIG.actions.map(a =>
    `<option value="${a}">${acEsc(AC_CONFIG.actionLabels[a] || a)}</option>`).join('');
  box.innerHTML = AC_CONFIG.detections.map(d => {
    const cur = AC_CONFIG.state.actions[d.key] || d.action;
    return `<div class="acActionRow">
      <span class="acActionName">${acEsc(d.label)}</span>
      <select class="acActionSel" data-actkey="${acEsc(d.key)}">${opts}</select>
    </div>`;
  }).join('');
  box.querySelectorAll('select[data-actkey]').forEach(sel => {
    const key = sel.dataset.actkey;
    sel.value = AC_CONFIG.state.actions[key] || AC_CONFIG.detections.find(d => d.key === key).action;
    sel.addEventListener('change', () => {
      AC_CONFIG.state.actions[key] = sel.value;
      nui('acAction', { key, action: sel.value }).catch(() => {});
    });
  });
}

function renderAcEvents() {
  const box = document.getElementById('acEventsLists');
  if (!box || !AC_CONFIG) return;
  const lists = [
    { key: 'protectedEvents', label: 'Eventos protegidos', hint: 'Solo el recurso permitido puede dispararlos.', ph: 'ej. ZyraStore:SetConfig' },
    { key: 'banEvents', label: 'Eventos de ban', hint: 'Dispararlos resulta en una sanción.', ph: 'ej. adminmenu:giveCash' },
    { key: 'whitelistEvents', label: 'Eventos en lista blanca', hint: 'Nunca activan un ban (ej. revivir).', ph: 'ej. esx_ambulancejob:revive' },
    { key: 'protectedResources', label: 'Recursos protegidos', hint: 'Alerta al pararse (anti resource-kill).', ph: 'ej. mi_recurso' },
  ];
  box.innerHTML = lists.map(l => {
    const items = AC_CONFIG.state.lists[l.key] || [];
    return `<div class="acListCard">
      <div class="acListTitle">${acEsc(l.label)}</div>
      <div class="acListHint">${acEsc(l.hint)}</div>
      <div class="acListAdd">
        <input type="text" class="acListInput" data-listkey="${l.key}" placeholder="${acEsc(l.ph)}">
        <button class="acListAddBtn" data-addkey="${l.key}">+ Añadir</button>
      </div>
      <div class="acListItems" data-itemskey="${l.key}">
        ${items.map(it => `<div class="acListItem"><span>${acEsc(it)}</span><button class="acListDel" data-del="${l.key}" data-val="${acEsc(it)}">×</button></div>`).join('') || '<div class="acEmpty">Vacío</div>'}
      </div>
    </div>`;
  }).join('');

  box.querySelectorAll('.acListAddBtn').forEach(btn => {
    btn.addEventListener('click', () => {
      const key = btn.dataset.addkey;
      const inp = box.querySelector(`input[data-listkey="${key}"]`);
      const val = (inp.value || '').trim();
      if (!val) return;
      AC_CONFIG.state.lists[key] = AC_CONFIG.state.lists[key] || [];
      if (!AC_CONFIG.state.lists[key].includes(val)) AC_CONFIG.state.lists[key].push(val);
      nui('acSaveList', { key, items: AC_CONFIG.state.lists[key] }).catch(() => {});
      inp.value = '';
      renderAcEvents();
    });
  });
  box.querySelectorAll('.acListDel').forEach(btn => {
    btn.addEventListener('click', () => {
      const key = btn.dataset.del, val = btn.dataset.val;
      AC_CONFIG.state.lists[key] = (AC_CONFIG.state.lists[key] || []).filter(x => x !== val);
      nui('acSaveList', { key, items: AC_CONFIG.state.lists[key] }).catch(() => {});
      renderAcEvents();
    });
  });
}

/* ═══════════════════════════════════════════════════════════════
   EXTENSIÓN UI DEL ANTI-CHEAT — Spawns · Armas · Registrar · General
   Reutiliza los estilos del panel (dorado #ffb347 / azul de acento).
   Escalares → ACState.settings vía nui('acSetting'); listas → nui('acSaveList').
   ═══════════════════════════════════════════════════════════════ */
function acSetSetting(key, value) {
  AC_CONFIG.state.settings = AC_CONFIG.state.settings || {};
  AC_CONFIG.state.settings[key] = value;
  nui('acSetting', { key, value }).catch(() => {});
}

function acBindSettings(scope) {
  scope.querySelectorAll('[data-setkey]').forEach(el => {
    if (el.tagName === 'SELECT') {
      const k = el.dataset.setkey;
      if (AC_CONFIG.state.settings[k] != null) el.value = AC_CONFIG.state.settings[k];
    }
    el.addEventListener('change', () => {
      let v = el.value;
      if (el.type === 'number') v = parseFloat(v);
      acSetSetting(el.dataset.setkey, v);
    });
  });
  scope.querySelectorAll('[data-setbool]').forEach(el => {
    el.addEventListener('change', () => acSetSetting(el.dataset.setbool, el.checked));
  });
  scope.querySelectorAll('[data-settext]').forEach(el => {
    el.addEventListener('change', () => acSetSetting(el.dataset.settext, el.value));
  });
}

/* ── Spawns y entidades ─────────────────────────────────────── */
function acModelListCard(title, key, hint, items, isBlocked) {
  const tools = isBlocked
    ? `<button class="acBtnGhost" data-loaddefault="${key}">⭳ Cargar por defecto</button><button class="acBtnDanger" data-clearlist="${key}">🗑 Limpiar todo</button>`
    : `<button class="acBtnDanger" data-clearlist="${key}">🗑 Limpiar todo</button>`;
  const rows = items.map(m =>
    `<div class="acListItem"><span class="acModelName">${acEsc(m)}</span><span class="acItemRight">${isBlocked ? '<span class="acTagBan">ban</span>' : ''}<button class="acListDel" data-dellist="${key}" data-val="${acEsc(m)}">×</button></span></div>`
  ).join('') || '<div class="acEmpty">Sin modelos en esta lista</div>';
  return `<div class="acListCard">
    <div class="acCardTop"><div class="acListTitle">${acEsc(title)}</div><span class="acCount">${items.length} modelo(s)</span></div>
    <div class="acListHint">${acEsc(hint)}</div>
    <div class="acListAdd"><input type="text" class="acListInput" data-addmodel="${key}" placeholder="Añadir nombre de modelo (ej. adder, police, prop_name)"><button class="acListAddBtn" data-addmodelbtn="${key}">+ Añadir</button></div>
    <div class="acToolbar">${tools}</div>
    <input type="text" class="acSearch" data-searchlist="${key}" placeholder="Buscar modelos…">
    <div class="acListItems" data-modelitems="${key}">${rows}</div>
  </div>`;
}

function acBindModelList(box, key) {
  const save = () => nui('acSaveList', { key, items: AC_CONFIG.state.lists[key] }).catch(() => {});
  const add = () => {
    const inp = box.querySelector(`[data-addmodel="${key}"]`);
    const v = (inp.value || '').trim().toLowerCase();
    if (!v) return;
    AC_CONFIG.state.lists[key] = AC_CONFIG.state.lists[key] || [];
    if (!AC_CONFIG.state.lists[key].includes(v)) AC_CONFIG.state.lists[key].push(v);
    inp.value = ''; save(); renderAcSpawns();
  };
  box.querySelector(`[data-addmodelbtn="${key}"]`)?.addEventListener('click', add);
  box.querySelector(`[data-addmodel="${key}"]`)?.addEventListener('keydown', e => { if (e.key === 'Enter') add(); });
  box.querySelectorAll(`[data-dellist="${key}"]`).forEach(b => b.addEventListener('click', () => {
    AC_CONFIG.state.lists[key] = (AC_CONFIG.state.lists[key] || []).filter(x => x !== b.dataset.val);
    save(); renderAcSpawns();
  }));
  box.querySelector(`[data-clearlist="${key}"]`)?.addEventListener('click', () => {
    AC_CONFIG.state.lists[key] = []; save(); renderAcSpawns();
  });
  const ld = box.querySelector(`[data-loaddefault="${key}"]`);
  if (ld) ld.addEventListener('click', () => {
    const def = ['rhino','khanjali','hydra','lazer','savage','insurgent','technical','barrage','halftrack',
      'submersible','submersible2','kosatka','avisa','patrolboat','dinghy5','tug','cerberus',
      'stt_prop_stunt_bowling_ball','stt_prop_stunt_soccer_ball','stt_prop_stunt_tube_l'];
    AC_CONFIG.state.lists[key] = Array.from(new Set([...(AC_CONFIG.state.lists[key] || []), ...def]));
    save(); renderAcSpawns();
  });
  const se = box.querySelector(`[data-searchlist="${key}"]`);
  if (se) se.addEventListener('input', () => {
    const q = se.value.toLowerCase();
    box.querySelectorAll(`[data-modelitems="${key}"] .acListItem`).forEach(it => {
      const n = (it.querySelector('.acModelName')?.textContent || '').toLowerCase();
      it.style.display = n.includes(q) ? '' : 'none';
    });
  });
}

function renderAcSpawns() {
  const box = document.getElementById('acSpawns');
  if (!box || !AC_CONFIG || !AC_CONFIG.spawnDefs) return;
  const s = AC_CONFIG.spawnDefs, st = AC_CONFIG.state.settings;
  const actOpts = (AC_CONFIG.actions || ['ban','kick','log','alert'])
    .map(a => `<option value="${a}">${acEsc((AC_CONFIG.actionLabels || {})[a] || a)}</option>`).join('');
  const limitCards = s.limits.map(l => `
    <div class="acThreshCard">
      <div class="acThreshHead"><span>${acEsc(l.label)}</span></div>
      <div class="acMiniGrid">
        <label class="acMiniField"><span>Máx</span><input type="number" class="acThreshInput" data-setkey="${l.maxKey}" value="${st[l.maxKey] ?? l.maxDef}"></label>
        <label class="acMiniField"><span>Ventana (s)</span><input type="number" class="acThreshInput" data-setkey="${l.winKey}" value="${st[l.winKey] ?? l.winDef}"></label>
      </div>
    </div>`).join('');
  const wl = AC_CONFIG.state.lists.whitelistModels || [];
  const bl = AC_CONFIG.state.lists.blockedModels || [];
  box.innerHTML = `
    <div class="acListCard">
      <div class="acListTitle">Límites de entidades</div>
      <div class="acListHint">Spawns máximos por ventana de tiempo para cada tipo de entidad.</div>
      <div class="acThreshGrid" style="margin-top:10px">${limitCards}</div>
      <div class="acMiniGrid2">
        <label class="acMiniField"><span>Tiempo de recuerdo (s)</span><input type="number" class="acThreshInput" data-setkey="${s.recallKey}" value="${st[s.recallKey] ?? s.recallDef}"></label>
        <label class="acMiniField"><span>Acción ante violación</span><select class="acActionSel" data-setkey="${s.actionKey}">${actOpts}</select></label>
      </div>
    </div>
    <div class="acListCard">
      <div class="acListTitle">Lista blanca estricta de entidades</div>
      <div class="acListHint">Con el modo estricto, los spawns de vehículos, peds y objetos requieren estar en la lista blanca (o una llamada TriggerServerEvent('ZyraAC:WhitelistSpawn', modelHash)).</div>
      <div class="acDetGroup" style="margin-top:10px">
        <div class="acDetRow">
          <div class="acDetInfo"><div class="acDetName">Modo estricto</div><div class="acDetDesc">Bloquea todo lo que no esté explícitamente permitido.</div></div>
          <label class="acSwitch"><input type="checkbox" data-setbool="${s.strictKey}" ${st[s.strictKey] ? 'checked' : ''}><span class="acSlider"></span></label>
        </div>
      </div>
      <div class="acMiniGrid2">
        <label class="acMiniField"><span>Ventana de aviso (ms)</span><input type="number" class="acThreshInput" data-setkey="${s.warnKey}" value="${st[s.warnKey] ?? s.warnDef}"></label>
      </div>
    </div>
    ${acModelListCard('Modelos en lista blanca', 'whitelistModels', 'Modelos siempre permitidos cuando la lista blanca estricta está activa. Añade por nombre (ej. adder, police, stt_prop_stunt_tube_l).', wl, false)}
    ${acModelListCard('Modelos bloqueados', 'blockedModels', 'Spawns de peds, vehículos, objetos y otros bloqueados. Añade manualmente o carga la lista por defecto.', bl, true)}
  `;
  acBindSettings(box);
  acBindModelList(box, 'whitelistModels');
  acBindModelList(box, 'blockedModels');
}

/* ── Armas ──────────────────────────────────────────────────── */
function renderAcWeapons() {
  const box = document.getElementById('acWeapons');
  if (!box || !AC_CONFIG) return;
  const st = AC_CONFIG.state.settings, defs = AC_CONFIG.weaponDefs || [];
  const rows = defs.map(d => {
    const k = 'weap_' + d.key, on = st[k] === true;
    const lock = '';
    return `<div class="acDetRow">
      <div class="acDetInfo"><div class="acDetName">${acEsc(d.label)} ${lock}</div><div class="acDetDesc">${acEsc(d.desc)}</div></div>
      <label class="acSwitch"><input type="checkbox" data-setbool="${k}" ${on ? 'checked' : ''}><span class="acSlider"></span></label>
    </div>`;
  }).join('');
  const types = AC_CONFIG.explosionTypes || [];
  const blocked = AC_CONFIG.state.lists.explBlocked || [];
  const allowed = AC_CONFIG.state.lists.explAllowed || [];
  const typeLabel = id => { const t = types.find(x => x.id === id); return t ? t.label : ('Tipo ' + id); };
  const chip = (id, listkey) => `<div class="acChip"><span>${acEsc(typeLabel(id))} <b>#${id}</b></span><button class="acListDel" data-delexpl="${listkey}" data-id="${id}">×</button></div>`;
  const optionsFor = used => types.filter(t => !used.includes(t.id)).map(t => `<option value="${t.id}">${acEsc(t.label)} (#${t.id})</option>`).join('');
  const wb = AC_CONFIG.state.lists.weaponBlacklist || [];
  box.innerHTML = `
    <div class="acListCard">
      <div class="acListTitle">Detecciones de armas y explosiones</div>
      <div class="acListHint">Activa o desactiva cada comprobación de armas, munición, proyectiles y explosiones.</div>
      <div class="acDetGroup" style="margin-top:10px">${rows}</div>
    </div>
    <div class="acListCard">
      <div class="acListTitle">Tipos de explosión y proyectil</div>
      <div class="acListHint">Los tipos bloqueados siempre se deniegan. Cuando el filtro de explosiones está activado, solo se permiten los tipos permitidos.</div>
      <div class="acSeg">
        <div class="acSegCol">
          <div class="acSegHead">Tipos bloqueados <span class="acCount">${blocked.length}</span></div>
          <div class="acListAdd"><select class="acActionSel" data-explselect="explBlocked" style="flex:1">${optionsFor(blocked)}</select><button class="acListAddBtn" data-expladd="explBlocked">+ Añadir</button></div>
          <div class="acChips">${blocked.map(id => chip(id, 'explBlocked')).join('') || '<div class="acEmpty">Sin tipos bloqueados</div>'}</div>
        </div>
        <div class="acSegCol">
          <div class="acSegHead">Tipos permitidos <span class="acCount">${allowed.length}</span></div>
          <div class="acListAdd"><select class="acActionSel" data-explselect="explAllowed" style="flex:1">${optionsFor(allowed)}</select><button class="acListAddBtn" data-expladd="explAllowed">+ Añadir</button></div>
          <div class="acChips">${allowed.map(id => chip(id, 'explAllowed')).join('') || '<div class="acEmpty">Sin tipos permitidos</div>'}</div>
        </div>
      </div>
    </div>
    <div class="acListCard">
      <div class="acListTitle">Armas en lista negra</div>
      <div class="acListHint">Nombres o hashes de armas a bloquear. Se usa con la detección Anti Illegal Weapons.</div>
      <div class="acListAdd"><input type="text" class="acListInput" data-addweap placeholder="ej. WEAPON_PISTOL o 0x12345678"><button class="acListAddBtn" data-addweapbtn>+ Añadir</button></div>
      <div class="acListItems">${wb.map(w => `<div class="acListItem"><span class="acModelName">${acEsc(w)}</span><span class="acItemRight"><button class="acListDel" data-delweap data-val="${acEsc(w)}">×</button></span></div>`).join('') || '<div class="acEmpty">Aún no se han añadido elementos.</div>'}</div>
    </div>
  `;
  acBindSettings(box);
  box.querySelectorAll('[data-expladd]').forEach(btn => btn.addEventListener('click', () => {
    const key = btn.dataset.expladd, sel = box.querySelector(`[data-explselect="${key}"]`);
    if (!sel || sel.value === '') return;
    const id = parseInt(sel.value, 10);
    AC_CONFIG.state.lists[key] = AC_CONFIG.state.lists[key] || [];
    if (!AC_CONFIG.state.lists[key].includes(id)) AC_CONFIG.state.lists[key].push(id);
    nui('acSaveList', { key, items: AC_CONFIG.state.lists[key] }).catch(() => {});
    renderAcWeapons();
  }));
  box.querySelectorAll('[data-delexpl]').forEach(btn => btn.addEventListener('click', () => {
    const key = btn.dataset.delexpl, id = parseInt(btn.dataset.id, 10);
    AC_CONFIG.state.lists[key] = (AC_CONFIG.state.lists[key] || []).filter(x => x !== id);
    nui('acSaveList', { key, items: AC_CONFIG.state.lists[key] }).catch(() => {});
    renderAcWeapons();
  }));
  const addW = () => {
    const inp = box.querySelector('[data-addweap]');
    const v = (inp.value || '').trim();
    if (!v) return;
    AC_CONFIG.state.lists.weaponBlacklist = AC_CONFIG.state.lists.weaponBlacklist || [];
    if (!AC_CONFIG.state.lists.weaponBlacklist.includes(v)) AC_CONFIG.state.lists.weaponBlacklist.push(v);
    nui('acSaveList', { key: 'weaponBlacklist', items: AC_CONFIG.state.lists.weaponBlacklist }).catch(() => {});
    renderAcWeapons();
  };
  box.querySelector('[data-addweapbtn]')?.addEventListener('click', addW);
  box.querySelector('[data-addweap]')?.addEventListener('keydown', e => { if (e.key === 'Enter') addW(); });
  box.querySelectorAll('[data-delweap]').forEach(b => b.addEventListener('click', () => {
    AC_CONFIG.state.lists.weaponBlacklist = (AC_CONFIG.state.lists.weaponBlacklist || []).filter(x => x !== b.dataset.val);
    nui('acSaveList', { key: 'weaponBlacklist', items: AC_CONFIG.state.lists.weaponBlacklist }).catch(() => {});
    renderAcWeapons();
  }));
}

/* ── Registrar en consola ───────────────────────────────────── */
function renderAcLogging() {
  const box = document.getElementById('acLogging');
  if (!box || !AC_CONFIG) return;
  const st = AC_CONFIG.state.settings, defs = AC_CONFIG.logDefs || [];
  const rows = defs.map(d => {
    const k = 'log_' + d.key, on = st[k] !== false;
    return `<div class="acDetRow"><div class="acDetInfo"><div class="acDetName">${acEsc(d.label)}</div></div>
      <label class="acSwitch"><input type="checkbox" data-setbool="${k}" ${on ? 'checked' : ''}><span class="acSlider"></span></label></div>`;
  }).join('');
  box.innerHTML = `<div class="acListCard">
    <div class="acListTitle">Registrar en consola</div>
    <div class="acListHint">Activa cada categoría. Guarda la config para aplicar los cambios.</div>
    <div class="acLogGrid">${rows}</div>
  </div>`;
  acBindSettings(box);
}

/* ── Ajustes → General / Sistema de bans / Gestión de conexión ─ */
function renderAcGeneral() {
  const box = document.getElementById('acGeneral');
  if (!box || !AC_CONFIG) return;
  const st = AC_CONFIG.state.settings, defs = AC_CONFIG.generalDefs || [], groups = AC_CONFIG.generalGroups || [];
  const fieldRow = d => {
    if (d.type === 'bool') {
      const on = st[d.key] === true, lock = '';
      return `<div class="acDetRow"><div class="acDetInfo"><div class="acDetName">${acEsc(d.label)} ${lock}</div>${d.desc ? `<div class="acDetDesc">${acEsc(d.desc)}</div>` : ''}</div>
        <label class="acSwitch"><input type="checkbox" data-setbool="${d.key}" ${on ? 'checked' : ''}><span class="acSlider"></span></label></div>`;
    }
    const val = st[d.key] ?? d.default ?? '';
    if (d.type === 'number') {
      return `<div class="acFieldRow"><div class="acFieldLabel">${acEsc(d.label)}${d.desc ? `<span class="acFieldDesc">${acEsc(d.desc)}</span>` : ''}</div><input type="number" class="acThreshInput" data-setkey="${d.key}" value="${val}"></div>`;
    }
    return `<div class="acFieldRow"><div class="acFieldLabel">${acEsc(d.label)}${d.desc ? `<span class="acFieldDesc">${acEsc(d.desc)}</span>` : ''}</div><input type="text" class="acThreshInput" data-settext="${d.key}" value="${acEsc(String(val))}"></div>`;
  };
  box.innerHTML = groups.map(g => {
    const items = defs.filter(d => d.group === g.id).map(fieldRow).join('');
    return `<div class="acListCard"><div class="acListTitle">${acEsc(g.label)}</div><div class="acListHint">${acEsc(g.desc)}</div><div class="acDetGroup" style="margin-top:10px">${items}</div></div>`;
  }).join('');
  acBindSettings(box);
}

/* ═══════════════════════════════════════════════════════════════
   MAPA EN VIVO — ubicación real de jugadores + color por strikes
   Coordenadas server-side (OneSync). El color del punto refleja las
   marcas del anti-cheat: limpio → 1-2 → 3-4 → 5+ ; staff aparte.
   ═══════════════════════════════════════════════════════════════ */
const LM = { MINX: -4000, MAXX: 4500, MINY: -4000, MAXY: 8000, W: 1000, H: 1200 };
function lmProject(x, y) {
  let px = (x - LM.MINX) / (LM.MAXX - LM.MINX) * LM.W;
  let py = (LM.MAXY - y) / (LM.MAXY - LM.MINY) * LM.H;
  px = Math.max(0, Math.min(LM.W, px));
  py = Math.max(0, Math.min(LM.H, py));
  return [px, py];
}
function lmNS(tag) { return document.createElementNS('http://www.w3.org/2000/svg', tag); }

let lmBaseDrawn = false;
function drawLiveMapBase() {
  const base = document.getElementById('lmBase');
  if (!base || lmBaseDrawn) return;
  lmBaseDrawn = true;
  const water = lmNS('rect');
  water.setAttribute('x', 0); water.setAttribute('y', 0);
  water.setAttribute('width', LM.W); water.setAttribute('height', LM.H);
  water.setAttribute('class', 'lmWater'); base.appendChild(water);

  const land = lmNS('path');
  land.setAttribute('d', 'M300,110 C440,80 560,150 630,290 C770,350 830,510 780,690 C870,810 840,1000 690,1080 C560,1150 360,1140 250,1040 C150,975 130,815 190,700 C120,560 150,380 235,300 C245,225 260,160 300,110 Z');
  land.setAttribute('class', 'lmLand'); base.appendChild(land);

  for (let gx = LM.MINX; gx <= LM.MAXX; gx += 1000) {
    const [px] = lmProject(gx, 0);
    const l = lmNS('line'); l.setAttribute('x1', px); l.setAttribute('y1', 0); l.setAttribute('x2', px); l.setAttribute('y2', LM.H); l.setAttribute('class', 'lmGrid'); base.appendChild(l);
  }
  for (let gy = LM.MINY; gy <= LM.MAXY; gy += 1000) {
    const [, py] = lmProject(0, gy);
    const l = lmNS('line'); l.setAttribute('x1', 0); l.setAttribute('y1', py); l.setAttribute('x2', LM.W); l.setAttribute('y2', py); l.setAttribute('class', 'lmGrid'); base.appendChild(l);
  }
  const spots = [
    ['Los Santos', 190, -1000], ['Vinewood', 300, 350], ['Del Perro', -1500, -600],
    ['Aeropuerto LS', -1050, -2600], ['Sandy Shores', 1900, 3700], ['Grapeseed', 2450, 4900],
    ['Paleto Bay', -180, 6300], ['Monte Chiliad', -450, 5300], ['Puerto Sur', 900, -2900],
  ];
  spots.forEach(([label, wx, wy]) => {
    const [px, py] = lmProject(wx, wy);
    const t = lmNS('text'); t.setAttribute('x', px); t.setAttribute('y', py); t.setAttribute('class', 'lmPlace'); t.textContent = label;
    base.appendChild(t);
  });
  document.getElementById('lmSearch')?.addEventListener('input', renderLiveMap);
  document.getElementById('lmRefresh')?.addEventListener('click', requestLiveMap);
}

function lmStrikeClass(p) {
  if (p.staff) return 'lgStaff';
  const s = p.strikes || 0;
  if (s >= 5) return 'lg3';
  if (s >= 3) return 'lg2';
  if (s >= 1) return 'lg1';
  return 'lg0';
}

let lmData = [];
let lmSelected = null;
let lmMenuOpen = null;
function requestLiveMap() {
  nui('getLiveMap', {}).then(res => {
    if (!res || !res.ok) return;
    lmData = res.players || [];
    if (lmMenuOpen && !(lmData||[]).some(p => Number(p.id) === Number(lmMenuOpen))) { lmMenuOpen = null; lmSelected = null; }
    renderLiveMap();
  }).catch(() => {});
}

function renderLiveMap() {
  const dots = document.getElementById('lmDots');
  const list = document.getElementById('lmList');
  const countEl = document.getElementById('lmCount');
  if (!dots) return;
  if (countEl) countEl.textContent = lmData.length + (lmData.length === 1 ? ' jugador' : ' jugadores');

  dots.innerHTML = '';
  lmData.forEach(p => {
    const [px, py] = lmProject(p.x || 0, p.y || 0);
    const cls = lmStrikeClass(p);
    const g = lmNS('g');
    g.setAttribute('class', 'lmMarker ' + cls + (lmSelected === p.id ? ' isSel' : ''));
    g.setAttribute('transform', 'translate(' + px.toFixed(1) + ',' + py.toFixed(1) + ')');
    const ring = lmNS('circle'); ring.setAttribute('r', 9); ring.setAttribute('class', 'lmRing'); g.appendChild(ring);
    const dot = lmNS('circle'); dot.setAttribute('r', 5.5); dot.setAttribute('class', 'lmDotC'); g.appendChild(dot);
    const h = p.h || 0;
    const hx = -Math.sin(h * Math.PI / 180) * 11;
    const hy = -Math.cos(h * Math.PI / 180) * 11;
    const tick = lmNS('line'); tick.setAttribute('x1', 0); tick.setAttribute('y1', 0);
    tick.setAttribute('x2', hx.toFixed(1)); tick.setAttribute('y2', hy.toFixed(1)); tick.setAttribute('class', 'lmHead'); g.appendChild(tick);
    const title = lmNS('title'); title.textContent = p.name + ' (ID ' + p.id + ') · ' + (p.strikes || 0) + ' marcas'; g.appendChild(title);
    if ((p.strikes || 0) >= 3 || p.staff || lmSelected === p.id) {
      const lbl = lmNS('text'); lbl.setAttribute('x', 12); lbl.setAttribute('y', 4); lbl.setAttribute('class', 'lmName'); lbl.textContent = p.name; g.appendChild(lbl);
    }
    g.addEventListener('click', () => { lmSelected = (lmSelected === p.id ? null : p.id); renderLiveMap(); });
    dots.appendChild(g);
  });

  if (list) {
    const q = (document.getElementById('lmSearch')?.value || '').toLowerCase();
    const rows = lmData
      .filter(p => !q || (p.name || '').toLowerCase().includes(q) || String(p.id).includes(q))
      .sort((a, b) => (b.strikes || 0) - (a.strikes || 0))
      .map(p => {
        const cls = lmStrikeClass(p);
        return '<div class="lmRow ' + (lmSelected === p.id ? 'isSel' : '') + '" data-lmid="' + p.id + '">' +
          '<span class="lmSw ' + cls + '"></span>' +
          '<div class="lmRowMain"><div class="lmRowName">' + acEsc(p.name) + (p.staff ? ' <span class="lmStaffTag">STAFF</span>' : '') + '</div>' +
          '<div class="lmRowMeta">ID ' + p.id + ' · ' + (p.strikes || 0) + ' marcas · ' + (p.inVeh ? '🚗' : '🚶') + ' ' + Math.round(p.health || 0) + ' HP</div></div>' +
          '<span class="lmRowCoord">' + Math.round(p.x || 0) + ', ' + Math.round(p.y || 0) + '</span></div>';
      }).join('') || '<div class="acEmpty">Sin jugadores conectados</div>';
    list.innerHTML = rows;
    list.querySelectorAll('[data-lmid]').forEach(row => row.addEventListener('click', () => {
      lmSelected = parseInt(row.dataset.lmid, 10);
      renderLiveMap();
    }));
  }
}


/* ═══════════════════════════════════════════════════════════════
   FIX REAL: FiveX Metro map system without Leaflet CDN dependency
   - Uses the same FiveX/Loaf GTA tile server as fivex_metro_job
   - No PNG overlay, no unpkg, no external library required
   - Tracks connected players with real GTA coords from getLiveMap
   ═══════════════════════════════════════════════════════════════ */
(function(){
  const CFG = {
    image:[16384,24576],
    topLeft:[-4140,8400],
    bottomRight:[4860,-5100],
    tileServer:'https://assets.loaf-scripts.com/map-tiles/gtav/main/{layer}/{z}/{x}/{y}.jpg',
    layers:['render','game','print'],
    zoom:4,
    minZoom:3,
    maxZoom:5,
    center:[1650,450]
  };
  const TILE = 256;
  const NATIVE_Z = Math.ceil(Math.log(Math.max(CFG.image[0], CFG.image[1]) / TILE) / Math.log(2));
  const worldW = CFG.bottomRight[0] - CFG.topLeft[0];
  const worldH = CFG.bottomRight[1] - CFG.topLeft[1];
  const sx = CFG.image[0] / (worldW * Math.pow(2, NATIVE_Z));
  const sy = CFG.image[1] / (worldH * Math.pow(2, NATIVE_Z));
  const bx = -sx * CFG.topLeft[0];
  const by = -sy * CFG.topLeft[1];

  let state = {
    ready:false, layer:0, zoom:CFG.zoom,
    centerPx:null, dragging:false, dragStart:null, centerStart:null
  };

  function el(id){ return document.getElementById(id); }
  function totalSize(z){ return { w: CFG.image[0] * Math.pow(2, z - NATIVE_Z), h: CFG.image[1] * Math.pow(2, z - NATIVE_Z) }; }
  function worldToPixel(x,y,z=state.zoom){ return { x:(sx*x+bx)*Math.pow(2,z), y:(sy*y+by)*Math.pow(2,z) }; }
  function pixelToWorld(px,py,z=state.zoom){ return { x:((px/Math.pow(2,z))-bx)/sx, y:((py/Math.pow(2,z))-by)/sy }; }
  function clampCenter(){
    const map=el('lmFiveXMap'); if(!map || !state.centerPx) return;
    const s=totalSize(state.zoom), w=map.clientWidth||800, h=map.clientHeight||500;
    state.centerPx.x=Math.max(w/2, Math.min(s.w-w/2, state.centerPx.x));
    state.centerPx.y=Math.max(h/2, Math.min(s.h-h/2, state.centerPx.y));
  }
  function tileUrl(x,y,z){ return CFG.tileServer.replace('{layer}', CFG.layers[state.layer]).replace('{z}', z).replace('{x}', x).replace('{y}', y); }
  function initFiveXLiveMap(){
    const mapBox = el('lmMap');
    if(!mapBox) return;
    if(!mapBox.querySelector('#lmFiveXMap')){
      mapBox.innerHTML = `
        <div id="lmFiveXMap" class="lmFiveXMap">
          <div id="lmTilePane" class="lmTilePane"></div>
          <div id="lmPlayerPane" class="lmPlayerPane"></div>
          <div class="lmMapHud"><b>Zyra Tracker</b><span>arrastra · rueda zoom · jugadores conectados</span></div>
          <div class="lmMapBtns"><button id="lmZoomIn" type="button">+</button><button id="lmZoomOut" type="button">−</button><button id="lmLayerBtn" class="lmLayerBtn" type="button" title="Cambiar estilo de mapa">Estilo</button></div>
        </div>`;
    }
    const map=el('lmFiveXMap');
    if(!state.centerPx) state.centerPx=worldToPixel(CFG.center[0], CFG.center[1], state.zoom);
    if(!state.ready){
      state.ready=true;
      map.addEventListener('mousedown', e=>{ state.dragging=true; state.dragStart={x:e.clientX,y:e.clientY}; state.centerStart={...state.centerPx}; map.classList.add('dragging'); });
      window.addEventListener('mouseup', ()=>{ state.dragging=false; map.classList.remove('dragging'); });
      window.addEventListener('mousemove', e=>{ if(!state.dragging) return; state.centerPx={x:state.centerStart.x-(e.clientX-state.dragStart.x), y:state.centerStart.y-(e.clientY-state.dragStart.y)}; renderFiveXMap(); });
      map.addEventListener('wheel', e=>{ e.preventDefault(); setZoom(state.zoom + (e.deltaY<0?1:-1)); }, {passive:false});
      el('lmZoomIn')?.addEventListener('click', ()=>setZoom(state.zoom+1));
      el('lmZoomOut')?.addEventListener('click', ()=>setZoom(state.zoom-1));
      el('lmLayerBtn')?.addEventListener('click', (e)=>{ e.stopPropagation(); state.layer=(state.layer+1)%CFG.layers.length; renderFiveXMap(true); });
      map.addEventListener('click', e=>{
        if (e.target.closest('.lmPlayerMarker') || e.target.closest('.lmPlayerCard')) return;
        if (lmMenuOpen || lmSelected) { lmMenuOpen = null; lmSelected = null; renderLiveMap(); }
      });
      window.addEventListener('resize', ()=>renderFiveXMap());
    }
    renderFiveXMap(true);
  }
  function setZoom(z){
    const oldZ=state.zoom, newZ=Math.max(CFG.minZoom, Math.min(CFG.maxZoom, z));
    if(newZ===oldZ) return;
    const w = pixelToWorld(state.centerPx.x, state.centerPx.y, oldZ);
    state.zoom = newZ;
    state.centerPx = worldToPixel(w.x, w.y, newZ);
    renderFiveXMap(true);
  }
  function renderFiveXMap(forceTiles){
    const map=el('lmFiveXMap'), tilePane=el('lmTilePane'), playerPane=el('lmPlayerPane');
    if(!map||!tilePane||!playerPane||!state.centerPx) return;
    clampCenter();
    const z=state.zoom, s=totalSize(z), w=map.clientWidth||800, h=map.clientHeight||500;
    const left=state.centerPx.x-w/2, top=state.centerPx.y-h/2;
    if(forceTiles || tilePane.dataset.z != String(z) || tilePane.dataset.layer != String(state.layer)) tilePane.innerHTML='';
    tilePane.dataset.z=String(z); tilePane.dataset.layer=String(state.layer);
    const minX=Math.max(0, Math.floor(left/TILE)-1), maxX=Math.min(Math.ceil(s.w/TILE)-1, Math.floor((left+w)/TILE)+1);
    const minY=Math.max(0, Math.floor(top/TILE)-1), maxY=Math.min(Math.ceil(s.h/TILE)-1, Math.floor((top+h)/TILE)+1);
    const needed = new Set();
    for(let tx=minX; tx<=maxX; tx++) for(let ty=minY; ty<=maxY; ty++){
      const key=`${z}_${state.layer}_${tx}_${ty}`; needed.add(key);
      let img=tilePane.querySelector(`[data-key="${key}"]`);
      if(!img){
        img=document.createElement('img'); img.className='lmTile'; img.draggable=false; img.dataset.key=key; img.src=tileUrl(tx,ty,z); tilePane.appendChild(img);
      }
      img.style.left=(tx*TILE-left)+'px'; img.style.top=(ty*TILE-top)+'px';
    }
    tilePane.querySelectorAll('.lmTile').forEach(img=>{ if(!needed.has(img.dataset.key)) img.remove(); });
    renderLiveMapMarkers();
  }
  function liveClass(p){
    if(p.staff) return 'lgStaff'; const s=Number(p.strikes||0); if(s>=5) return 'lg3'; if(s>=3) return 'lg2'; if(s>=1) return 'lg1'; return 'lg0';
  }
  function lmPingClass(p){
    const ping = Number(p.ping || 0);
    if (ping >= 180) return 'pingHighRed';
    if (ping >= 100) return 'pingHighOrange';
    return 'pingGood';
  }
  function lmPingHtml(p){
    const ping = Number(p.ping || 0);
    const cls = lmPingClass(p);
    const label = ping > 0 ? ping : '-';
    return `<span class="lmPing ${cls}" title="Ping ${label} ms"><b>${label}</b><span class="lmPingBars"><i></i><i></i><i></i></span></span>`;
  }
  function vehicleInfoHtml(p){
    if(!p || !p.inVeh || !p.vehicle) return '';
    const v = p.vehicle || {};
    const owner = acEsc(v.owner || 'Desconocido');
    const model = acEsc(v.label || v.modelName || 'Vehículo');
    const plate = acEsc(v.plate || 'SIN PLACA');
    const engine = Number(v.engine || 0);
    const body = Number(v.body || 0);
    const speed = Number(v.speed || 0);
    const seat = Number(v.seat || -2);
    const seatLabel = seat === -1 ? 'Conductor' : (seat >= 0 ? ('Pasajero ' + (seat + 1)) : 'Dentro');
    return `<div class="lmVehicleInfo">
      <div class="lmVehTitle"><span>🚗</span><b>Vehículo</b></div>
      <div class="lmVehLine"><em>Propietario</em><strong>${owner}</strong></div>
      <div class="lmVehLine"><em>Modelo</em><strong>${model}</strong></div>
      <div class="lmVehLine"><em>Matrícula</em><strong>${plate}</strong></div>
      <div class="lmVehGrid"><span>Motor <b>${engine}</b></span><span>Carrocería <b>${body}</b></span></div>
      <div class="lmVehGrid"><span>Velocidad <b>${speed} km/h</b></span><span>Asiento <b>${seatLabel}</b></span></div>
    </div>`;
  }
  function markerHtml(p,left,top){
    const cls=liveClass(p), h=Number(p.h||0), selected=(Number(lmSelected)===Number(p.id));
    const open = (Number(lmMenuOpen)===Number(p.id));
    const dead = !!(p.dead || p.isDead || Number(p.health||p.hp||200) <= 100);
    const inVeh = !!p.inVeh;
    const name = acEsc(p.name||'Jugador');
    const deathIcon = dead ? `<span class="lmDeathIcon" title="Jugador muerto">☠</span>` : '';
    const vehIcon = inVeh ? `<span class="lmVehMarker" title="Jugador en vehículo">🚗</span>` : '';
    const vehMini = inVeh ? `<span class="lmVehMini" title="En vehículo">🚗</span>` : '';
    const popup = selected ? `<div class="lmPlayerCard ${open?'open':''} ${inVeh?'hasVeh':''}" data-lm-menu="${p.id}">
        <button class="lmPlayerMini ${dead?'isDead':''}" type="button" data-lm-toggle="${p.id}">
          <span class="lmMiniDot ${cls}"></span>${deathIcon}${vehMini}<b>${name}</b><em>ID ${p.id}</em><i>${open?'▴':'▾'}</i>
        </button>
        <div class="lmDropActions">
          <button type="button" data-lm-act="tp" data-lmid="${p.id}">TP</button>
          <button type="button" data-lm-act="revive" data-lmid="${p.id}">Revivir</button>
          <button type="button" data-lm-act="freeze" data-lmid="${p.id}">Congelar</button>
          <button type="button" data-lm-act="warn" data-lmid="${p.id}">Aviso</button>
          <button type="button" data-lm-act="func" data-lmid="${p.id}">Funciones</button>
          <button type="button" data-lm-act="photo" data-lmid="${p.id}">Hacer foto</button>
        </div>
        ${open ? vehicleInfoHtml(p) : ''}
      </div>` : '';
    return `<div class="lmPlayerMarker ${cls} ${selected?'isSel':''} ${dead?'isDead':''} ${inVeh?'inVehicle':''}" data-lmid="${p.id}" style="left:${left}px;top:${top}px" title="${name} ID ${p.id}">
      <span class="lmPlayerRing"></span><span class="lmPlayerDot"></span><span class="lmPlayerHead" style="transform:rotate(${h}deg)"></span>${dead?'<span class="lmDeathMarker">☠</span>':''}${vehIcon}${popup}
    </div>`;
  }

  function renderLiveMapMarkers(){
    const pane=el('lmPlayerPane'), map=el('lmFiveXMap'); if(!pane||!map||!state.centerPx) return;
    const w=map.clientWidth||800, h=map.clientHeight||500;
    const left0=state.centerPx.x-w/2, top0=state.centerPx.y-h/2;
    const activeIds = new Set();

    (lmData||[]).forEach(p=>{
      const id = Number(p.id);
      activeIds.add(String(id));
      const pos=worldToPixel(Number(p.x||0), Number(p.y||0), state.zoom);
      const left=(pos.x-left0).toFixed(1), top=(pos.y-top0).toFixed(1);
      const selected=(Number(lmSelected)===id);
      const open=(Number(lmMenuOpen)===id);
      const cls=liveClass(p);
      const dead = !!(p.dead || p.isDead || Number(p.health||p.hp||200) <= 100);
      const inVeh = !!p.inVeh;

      let node = pane.querySelector(`.lmPlayerMarker[data-lmid="${id}"]`);
      const needsRebuild = !node ||
        node.dataset.selected !== String(selected) ||
        node.dataset.open !== String(open) ||
        node.dataset.inveh !== String(inVeh) ||
        node.dataset.dead !== String(dead) ||
        node.dataset.name !== String(p.name||'');

      if(needsRebuild){
        const tmp=document.createElement('div');
        tmp.innerHTML=markerHtml(p,left,top).trim();
        const fresh=tmp.firstElementChild;
        if(node) node.replaceWith(fresh); else pane.appendChild(fresh);
        node=fresh;
      } else {
        node.style.left=left+'px';
        node.style.top=top+'px';
        node.className = `lmPlayerMarker ${cls} ${selected?'isSel':''} ${dead?'isDead':''} ${inVeh?'inVehicle':''}`;
        node.title = `${p.name||'Jugador'} ID ${p.id}`;
        const head=node.querySelector('.lmPlayerHead');
        if(head) head.style.transform=`rotate(${Number(p.h||0)}deg)`;

        // No reconstruir todo el menú en cada actualización: evita el parpadeo del panel de vehículo.
        if(open){
          const card=node.querySelector('.lmPlayerCard');
          if(card){
            card.classList.toggle('hasVeh', inVeh);
            const vehOld=card.querySelector('.lmVehicleInfo');
            const vehNew=vehicleInfoHtml(p);
            if(vehNew){
              if(vehOld) vehOld.outerHTML=vehNew;
              else card.insertAdjacentHTML('beforeend', vehNew);
            } else if(vehOld) vehOld.remove();
          }
        }
      }

      node.dataset.selected=String(selected);
      node.dataset.open=String(open);
      node.dataset.inveh=String(inVeh);
      node.dataset.dead=String(dead);
      node.dataset.name=String(p.name||'');
    });

    pane.querySelectorAll('.lmPlayerMarker[data-lmid]').forEach(node=>{
      if(!activeIds.has(String(node.dataset.lmid))) node.remove();
    });

    pane.querySelectorAll('.lmPlayerMarker[data-lmid]').forEach(btn=>{
      btn.onclick = e=>{
        e.stopPropagation();
        if (e.target.closest('[data-lm-act]') || e.target.closest('[data-lm-toggle]')) return;
        const id = parseInt(btn.dataset.lmid,10);
        if (Number(lmSelected) === id && Number(lmMenuOpen) === id) { lmSelected = null; lmMenuOpen = null; }
        else { lmSelected = id; lmMenuOpen = id; }
        renderLiveMap();
      };
    });
    pane.querySelectorAll('[data-lm-toggle]').forEach(btn=>{
      btn.onclick = e=>{
        e.preventDefault(); e.stopPropagation();
        const id = parseInt(btn.dataset.lmToggle,10);
        if (Number(lmMenuOpen) === id) { lmMenuOpen = null; lmSelected = null; } else { lmSelected = id; lmMenuOpen = id; }
        renderLiveMap();
      };
    });
    pane.querySelectorAll('[data-lm-act]').forEach(btn=>{
      btn.onclick = e=>{
        e.preventDefault(); e.stopPropagation();
        runTrackerAction(btn.dataset.lmAct, parseInt(btn.dataset.lmid,10));
      };
    });
  }


  function getLmPlayer(id){ return (lmData||[]).find(p=>Number(p.id)===Number(id)); }
  function runTrackerAction(act, id){
    if(!id) return;
    lmSelected = id;
    currentPlayerId = id;
    if(act === 'tp') { nui('panelAction', { action:'tpConfirm', id }); toastMsg('TP enviado'); return; }
    if(act === 'revive') { nui('panelAction', { action:'reviveConfirm', id }); toastMsg('Revivir enviado'); return; }
    if(act === 'freeze') { nui('panelAction', { action:'freezeConfirm', id }); toastMsg('Freeze cambiado'); return; }
    if(act === 'warn') { openLmWarnModal(id); return; }
    if(act === 'func') { openPlayerDetail(id); return; }
    if(act === 'photo') { toastMsg('Hacer foto todavía no tiene función.'); return; }
  }
  function ensureLmWarnModal(){
    let m = document.getElementById('lmWarnModal');
    if(m) return m;
    m = document.createElement('div');
    m.id = 'lmWarnModal';
    m.className = 'modalOverlay hidden';
    m.innerHTML = `<div class="lmWarnBox">
      <div class="lmWarnTop"><div><b>Aviso al jugador</b><span id="lmWarnTarget">-</span></div><button id="lmWarnClose" type="button">×</button></div>
      <label>Título<input id="lmWarnTitle" maxlength="48" placeholder="Título del aviso"></label>
      <label>Texto<textarea id="lmWarnText" maxlength="240" placeholder="Mensaje para el jugador"></textarea></label>
      <div class="lmWarnBtns"><button id="lmWarnCancel" type="button">Cancelar</button><button id="lmWarnSend" type="button">Enviar</button></div>
    </div>`;
    document.body.appendChild(m);
    const close=()=>qHide(m);
    m.querySelector('#lmWarnClose')?.addEventListener('click', close);
    m.querySelector('#lmWarnCancel')?.addEventListener('click', close);
    m.addEventListener('click', e=>{ if(e.target===m) close(); });
    m.querySelector('#lmWarnSend')?.addEventListener('click', ()=>{
      const id = Number(m.dataset.target||0);
      const title = (m.querySelector('#lmWarnTitle')?.value||'Aviso').trim();
      const text = (m.querySelector('#lmWarnText')?.value||'').trim();
      if(!id || !text) return toastMsg('Pon un texto para el aviso');
      nui('panelAction', { action:'trackerWarn', id, title, text });
      close(); toastMsg('Aviso enviado');
    });
    return m;
  }
  function openLmWarnModal(id){
    const m=ensureLmWarnModal(); const p=getLmPlayer(id);
    m.dataset.target=String(id);
    const t=m.querySelector('#lmWarnTarget'); if(t) t.textContent = `${p?.name||'Jugador'} · ID ${id}`;
    const title=m.querySelector('#lmWarnTitle'); if(title) title.value='Aviso administrativo';
    const text=m.querySelector('#lmWarnText'); if(text) text.value='';
    qShow(m); setTimeout(()=>text?.focus(),50);
  }

  window.drawLiveMapBase = function(){
    initFiveXLiveMap();
    el('lmSearch')?.addEventListener('input', renderLiveMap);
    el('lmRefresh')?.addEventListener('click', requestLiveMap);
  };

  window.renderLiveMap = function(){
    const list = el('lmList');
    const countEl = el('lmCount');
    if (countEl) countEl.textContent = (lmData||[]).length + ((lmData||[]).length === 1 ? ' jugador' : ' jugadores');
    initFiveXLiveMap();
    renderLiveMapMarkers();
    if(list){
      const q=(el('lmSearch')?.value||'').toLowerCase();
      const rows=(lmData||[]).filter(p=>!q||(p.name||'').toLowerCase().includes(q)||String(p.id).includes(q))
        .sort((a,b)=>(Number(b.strikes||0)-Number(a.strikes||0)))
        .map(p=>`<div class="lmRow ${lmSelected===p.id?'isSel':''}" data-lmid="${p.id}"><span class="lmSw ${liveClass(p)}"></span><div class="lmRowMain"><div class="lmRowName">${(p.dead||p.isDead)?'☠ ':''}${acEsc(p.name)}${p.staff?' <span class="lmStaffTag">STAFF</span>':''}</div><div class="lmRowMeta">ID ${p.id} · ${p.strikes||0} marcas · ${p.inVeh?'🚗':'🚶'} ${Math.round(p.health||0)} HP</div></div>${lmPingHtml(p)}</div>`).join('') || '<div class="acEmpty">Sin jugadores conectados</div>';
      list.innerHTML=rows;
      list.querySelectorAll('[data-lmid]').forEach(row=>row.addEventListener('click',()=>{
        const id=parseInt(row.dataset.lmid,10); lmSelected=id;
        const p=(lmData||[]).find(v=>Number(v.id)===id);
        if(p){ state.centerPx=worldToPixel(Number(p.x||0), Number(p.y||0), state.zoom); }
        renderFiveXMap(); renderLiveMap();
      }));
    }
  };
})();

/* ═══════════════════════════════════════════════════════════════
   ZYRA FAREWELL — "Fuiste expulsado por Zyra Store"
   Overlay a pantalla completa antes de kick/ban.
   ═══════════════════════════════════════════════════════════════ */
function playZyraSound() {
  try {
    const ctx = new (window.AudioContext || window.webkitAudioContext)();
    const beepAt = (t0, freq) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'square';
      osc.frequency.setValueAtTime(freq, t0);
      osc.frequency.exponentialRampToValueAtTime(freq * 0.55, t0 + 0.18);
      gain.gain.setValueAtTime(0.0001, t0);
      gain.gain.exponentialRampToValueAtTime(0.35, t0 + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.0001, t0 + 0.22);
      osc.connect(gain); gain.connect(ctx.destination);
      osc.start(t0); osc.stop(t0 + 0.25);
    };
    const now = ctx.currentTime + 0.02;
    beepAt(now, 520);
    beepAt(now + 0.28, 280);
    setTimeout(() => { try { ctx.close(); } catch (e) {} }, 1200);
  } catch (e) { /* sin audio disponible */ }
}

function showZyraFarewell() {
  let ov = document.getElementById('zyraFarewellOverlay');
  if (!ov) {
    ov = document.createElement('div');
    ov.id = 'zyraFarewellOverlay';
    ov.innerHTML = `
      <div class="qfCard">
        <img src="img/zyra_logo.png" alt="" class="qfDuck" />
        <div class="qfTitle">Fuiste expulsado por <span>Zyra Store</span></div>
        <div class="qfSub">Sesión terminada · Anti-Cheat Shield</div>
      </div>`;
    document.body.appendChild(ov);
  }
  ov.classList.add('isOn');
  playZyraSound();
  try {
    const u = new SpeechSynthesisUtterance('Fuiste expulsado por Zyra Store');
    u.lang = 'es-ES'; u.rate = 1.05;
    window.speechSynthesis && window.speechSynthesis.speak(u);
  } catch (e) {}
  setTimeout(() => ov.classList.remove('isOn'), 4000);
}


// ==========================================================================
// COLOR PALETTE CONTROLLER (IMAGE 2 MATRIZ DE COLORES REAL Y PERSISTENTE)
// ==========================================================================

const COLOR_PALETTE_MATRIX = [
  // Row 1: Grayscale & Primaries
  '#FFFFFF', '#F3F3F3', '#E6E6E6', '#D9D9D9', '#CCCCCC', '#B3B3B3', '#999999', '#808080', '#666666', '#4D4D4D', '#333333', '#1A1A1A', '#000000', '#FF0000', '#00FF00', '#0000FF',
  // Row 2: Soft Pastels
  '#FFE4E1', '#FFF0F5', '#FAFAD2', '#E0FFF4', '#E0F7FA', '#E1F5FE', '#E8EAF6', '#F3E5F5', '#FCE4EC', '#FFEBEE', '#FFF3E0', '#F1F8E9', '#E8F5E9', '#E0F2F1', '#E0F7FA', '#E1F5FE',
  // Row 3: Bright Pastels
  '#FFB3BA', '#FFDFBA', '#FFFFBA', '#BAFFC9', '#BAE1FF', '#D5AAFF', '#FFC6FF', '#FF6767', '#FFAD60', '#FFE600', '#86E3CE', '#99B898', '#FECEAB', '#FF847C', '#E84A5F', '#2A363B',
  // Row 4: Vivid Spectrum
  '#FF3333', '#FF6633', '#FF9933', '#FFCC33', '#FFFF33', '#CCFF33', '#99FF33', '#33FF33', '#33FF99', '#33FFCC', '#33FFFF', '#33CCFF', '#3399FF', '#3333FF', '#9933FF', '#FF33FF',
  // Row 5: Standard Vibrant Colors
  '#E50914', '#FF5722', '#FF9800', '#FFC107', '#FFEB3B', '#8BC34A', '#4CAF50', '#009688', '#00BCD4', '#03A9F4', '#2196F3', '#3F51B5', '#673AB7', '#9C27B0', '#E91E63', '#F44336',
  // Row 6: Deep High-Contrast Tones
  '#D32F2F', '#F57C00', '#FFA000', '#FBC02D', '#AFB42B', '#689F38', '#388E3C', '#00796B', '#0097A7', '#0288D1', '#1976D2', '#303F9F', '#512DA8', '#7B1FA2', '#C2185B', '#C62828',
  // Row 7: Dark Rich Tones
  '#9A0007', '#C41C00', '#C66900', '#C79100', '#9E9D24', '#33691E', '#1B5E20', '#004D40', '#006064', '#01579B', '#0D47A1', '#1A237E', '#311B92', '#4A148C', '#880E4F', '#B71C1C'
];

function hexToRgb(hex) {
  let c = hex.replace('#', '');
  if (c.length === 3) {
    c = c.split('').map(x => x + x).join('');
  }
  const num = parseInt(c, 16);
  if (isNaN(num)) return { r: 255, g: 255, b: 255 };
  return {
    r: (num >> 16) & 255,
    g: (num >> 8) & 255,
    b: num & 255
  };
}

function applyThemeColor(hex) {
  if (!hex || typeof hex !== 'string') hex = '#FFFFFF';
  if (!hex.startsWith('#')) hex = '#' + hex;
  if (!/^#[0-9A-Fa-f]{6}$/.test(hex) && !/^#[0-9A-Fa-f]{3}$/.test(hex)) {
    hex = '#FFFFFF';
  }
  hex = hex.toUpperCase();

  const rgb = hexToRgb(hex);
  const root = document.documentElement;

  // Accent Theme Variables
  root.style.setProperty('--accent-theme', hex);
  root.style.setProperty('--accent-rgb', `${rgb.r}, ${rgb.g}, ${rgb.b}`);
  root.style.setProperty('--accent-soft', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.15)`);
  root.style.setProperty('--accent-soft-strong', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.28)`);
  root.style.setProperty('--accent-border', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.45)`);
  root.style.setProperty('--accent-border-strong', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.7)`);
  root.style.setProperty('--accent-glow', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.25)`);
  root.style.setProperty('--zyra-yellow', hex);
  root.style.setProperty('--zyra-yellow2', hex);
  root.style.setProperty('--zyra-blue', hex);
  root.style.setProperty('--primary', hex);

  // Dynamic Background Theme Colors (transforms the black #000000 background)
  if (hex === '#FFFFFF' || hex === '#000000' || hex === '#18181B' || hex === '#27272A') {
    // Pure Black & White Monochromatic Mode
    root.style.setProperty('--theme-bg-bezel', '#000000');
    root.style.setProperty('--theme-bg-card', '#000000');
    root.style.setProperty('--theme-bg-side', '#000000');
    root.style.setProperty('--theme-bg-panel', '#09090b');
    root.style.setProperty('--theme-bg-subpanel', '#050505');
    root.style.setProperty('--theme-border', 'rgba(255, 255, 255, 0.12)');
  } else {
    // Rich Dark Tinted Background Mode based on selected color
    const rCard = Math.round(rgb.r * 0.10);
    const gCard = Math.round(rgb.g * 0.10);
    const bCard = Math.round(rgb.b * 0.10);

    const rSide = Math.round(rgb.r * 0.07);
    const gSide = Math.round(rgb.g * 0.07);
    const bSide = Math.round(rgb.b * 0.07);

    const rPanel = Math.round(rgb.r * 0.05);
    const gPanel = Math.round(rgb.g * 0.05);
    const bPanel = Math.round(rgb.b * 0.05);

    const rSub = Math.round(rgb.r * 0.03);
    const gSub = Math.round(rgb.g * 0.03);
    const bSub = Math.round(rgb.b * 0.03);

    root.style.setProperty('--theme-bg-bezel', `rgb(${rSide}, ${gSide}, ${bSide})`);
    root.style.setProperty('--theme-bg-card', `rgb(${rCard}, ${gCard}, ${bCard})`);
    root.style.setProperty('--theme-bg-side', `rgb(${rSide}, ${gSide}, ${bSide})`);
    root.style.setProperty('--theme-bg-panel', `rgb(${rPanel}, ${gPanel}, ${bPanel})`);
    root.style.setProperty('--theme-bg-subpanel', `rgb(${rSub}, ${gSub}, ${bSub})`);
    root.style.setProperty('--theme-border', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.25)`);
  }

  // Update UI Elements
  const prevCircle = document.getElementById('colorPreviewCircle');
  if (prevCircle) prevCircle.style.background = hex;

  const prevHex = document.getElementById('colorPreviewHex');
  if (prevHex) prevHex.textContent = hex;

  const hexInput = document.getElementById('colorHexInput');
  if (hexInput && document.activeElement !== hexInput) {
    hexInput.value = hex;
  }

  // Active class on swatches
  document.querySelectorAll('.colorSwatch').forEach(sw => {
    const swColor = sw.dataset.color?.toUpperCase();
    sw.classList.toggle('isActive', swColor === hex);
  });

  // Save preference
  try {
    localStorage.setItem('zyra_ui_theme_color', hex);
  } catch (e) {}

  if (typeof nui === 'function') {
    nui('saveThemeColor', { color: hex }).catch(() => {});
  }
}


function toggleColorPaletteCollapse(e) {
  if (e) e.stopPropagation();
  const colorsCard = document.querySelector('.colorsCard');
  const arrow = document.getElementById('colorPreviewArrow');
  if (colorsCard) {
    colorsCard.classList.toggle('isCollapsed');
    const isCollapsed = colorsCard.classList.contains('isCollapsed');
    if (arrow) {
      arrow.textContent = isCollapsed ? '▼' : '▲';
    }
    try {
      localStorage.setItem('zyra_color_palette_collapsed', isCollapsed ? '1' : '0');
    } catch (err) {}
  }
}

function initColorPalette() {
  const grid = document.getElementById('colorMatrixGrid');
  if (grid) {
    grid.innerHTML = '';
    COLOR_PALETTE_MATRIX.forEach(color => {
      const sw = document.createElement('button');
      sw.className = 'colorSwatch';
      sw.type = 'button';
      sw.dataset.color = color;
      sw.style.backgroundColor = color;
      sw.title = color;
      sw.addEventListener('click', () => applyThemeColor(color));
      grid.appendChild(sw);
    });
  }

  const hexInput = document.getElementById('colorHexInput');
  if (hexInput) {
    hexInput.addEventListener('input', (e) => {
      let val = e.target.value.trim();
      if (!val.startsWith('#')) val = '#' + val;
      if (/^#[0-9A-Fa-f]{6}$/.test(val)) {
        applyThemeColor(val);
      }
    });
  }

  const resetBtn = document.getElementById('themeResetBw');
  if (resetBtn) {
    resetBtn.addEventListener('click', () => applyThemeColor('#FFFFFF'));
  }

  const pill = document.getElementById('colorPalettePreviewPill');
  const header = document.getElementById('colorPaletteHeader');
  if (pill) pill.addEventListener('click', toggleColorPaletteCollapse);
  if (header) header.addEventListener('click', toggleColorPaletteCollapse);

  if (localStorage.getItem('zyra_color_palette_collapsed') === '1') {
    const colorsCard = document.querySelector('.colorsCard');
    const arrow = document.getElementById('colorPreviewArrow');
    if (colorsCard) colorsCard.classList.add('isCollapsed');
    if (arrow) arrow.textContent = '▼';
  }

  // Load saved theme color or default
  const savedColor = localStorage.getItem('zyra_ui_theme_color') || '#FFFFFF';
  applyThemeColor(savedColor);
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', initColorPalette);
} else {
  initColorPalette();
}

// Enable Horizontal Drag & Wheel Scroll for F7 Quick Menu Tabs (.qmTabs)
(function initQmTabsDragScroll() {
  const qmTabsContainer = document.querySelector('.qmTabs');
  if (!qmTabsContainer) return;

  let isDown = false;
  let startX = 0;
  let scrollLeft = 0;
  let hasDragged = false;

  qmTabsContainer.addEventListener('mousedown', (e) => {
    isDown = true;
    hasDragged = false;
    qmTabsContainer.classList.add('isDraggingTabs');
    startX = e.pageX - qmTabsContainer.offsetLeft;
    scrollLeft = qmTabsContainer.scrollLeft;
  });

  window.addEventListener('mouseleave', () => {
    isDown = false;
    qmTabsContainer?.classList.remove('isDraggingTabs');
  });

  window.addEventListener('mouseup', () => {
    isDown = false;
    qmTabsContainer?.classList.remove('isDraggingTabs');
  });

  qmTabsContainer.addEventListener('mousemove', (e) => {
    if (!isDown) return;
    const x = e.pageX - qmTabsContainer.offsetLeft;
    const walk = (x - startX) * 1.5;
    if (Math.abs(x - startX) > 4) {
      hasDragged = true;
    }
    qmTabsContainer.scrollLeft = scrollLeft - walk;
  });

  qmTabsContainer.addEventListener('wheel', (e) => {
    if (e.deltaY !== 0) {
      e.preventDefault();
      qmTabsContainer.scrollLeft += e.deltaY;
    }
  }, { passive: false });

  qmTabsContainer.addEventListener('click', (e) => {
    if (hasDragged) {
      e.stopImmediatePropagation();
      e.preventDefault();
      hasDragged = false;
    }
  }, true);
})();

// ==========================================================================
// F7 QUICK MENU MULTI-TARGET & ID PROMPT MODAL LOGIC (PICTURE 2 STYLED)
// ==========================================================================

const QM_ACTION_TARGETS = {
  kill: ['Propio', 'ID Jugador'],
  revive: ['Propio', 'ID Jugador'],
  spawnveh: ['Vehículo', 'Ped', 'Prop'],
  multistream: ['Pantalla', 'ID Jugador'],
  givekeys: ['Más Cercano', 'ID Jugador'],
  unlockveh: ['Más Cercano', 'ID Jugador'],
  fixveh: ['Propio', 'Más Cercano'],
  flipveh: ['Propio', 'Más Cercano'],
  delveh: ['Todo el Servidor', 'Radio 30m'],
  tpback: ['Back', 'TPM', 'A Jugador (ID)', 'Traer Jugador (ID)'],
  clothing: ['Propio', 'ID Jugador'],
  copycoords: ['Vector3', 'Vector4', 'JSON', 'Table'],
  inventory: ['Propio', 'ID Jugador'],
  tpm: ['Al Marcador (TPM)'],
  cleanveh: ['Más Cercano', 'ID Jugador'],
  armor: ['Propio', 'ID Jugador'],
  clearinv: ['Propio', 'ID Jugador'],
  refillammo: ['Arma Actual', 'Todas las Armas'],
  heal: ['Propio', 'ID Jugador'],
  revivezone: ['Área 50m', 'ID Jugador'],
  healzone: ['Área 50m', 'ID Jugador']
};

const qmActionTargetIndices = {};
let pendingQmActionData = null;

function getQmTarget(act) {
  const targets = QM_ACTION_TARGETS[act] || ['Propio'];
  const idx = qmActionTargetIndices[act] || 0;
  return targets[idx % targets.length];
}

function cycleQmTarget(actionRow, dir) {
  const act = actionRow.dataset.qmaction;
  const targets = QM_ACTION_TARGETS[act];
  if (!targets || targets.length <= 1) return;

  const currentIdx = qmActionTargetIndices[act] || 0;
  const newIdx = (currentIdx + dir + targets.length) % targets.length;
  qmActionTargetIndices[act] = newIdx;

  const targetSpan = actionRow.querySelector('.qmRowTarget');
  if (targetSpan) {
    targetSpan.textContent = targets[newIdx];
  }
}

function openQmIdPromptModal(act, targetName, actionLabel) {
  const modal = document.getElementById('qmIdPromptModal');
  const titlePill = document.getElementById('qmIdModalPillTitle');
  const subtitle = document.getElementById('qmIdModalSubtitle');
  const input = document.getElementById('qmIdInput');

  if (!modal || !input) return;

  pendingQmActionData = { action: act, target: targetName };
  
  if (titlePill) titlePill.textContent = (actionLabel || act).toUpperCase();
  if (subtitle) subtitle.textContent = `Introduce el ID del jugador para ejecutar ${actionLabel || act}:`;
  
  input.value = '';
  qShow(modal);
  setTimeout(() => input.focus(), 50);
}

function closeQmIdPromptModal() {
  const modal = document.getElementById('qmIdPromptModal');
  if (modal) qHide(modal);
  pendingQmActionData = null;
}

function confirmQmIdPromptAction() {
  const input = document.getElementById('qmIdInput');
  const playerVal = input ? input.value.trim() : '';

  if (!playerVal || isNaN(playerVal)) {
    return;
  }

  if (pendingQmActionData) {
    const { action, target } = pendingQmActionData;
    nui('quickAction', { action: action, target: target, targetId: parseInt(playerVal, 10) });
  }

  closeQmIdPromptModal();
}

// Init Event Listeners for qmIdPromptModal
document.addEventListener('DOMContentLoaded', () => {
  const confirmBtn = document.getElementById('qmIdConfirmBtn');
  const cancelBtn = document.getElementById('qmIdCancelBtn');
  const input = document.getElementById('qmIdInput');

  if (confirmBtn) confirmBtn.addEventListener('click', confirmQmIdPromptAction);
  if (cancelBtn) cancelBtn.addEventListener('click', closeQmIdPromptModal);
  if (input) {
    input.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') confirmQmIdPromptAction();
      if (e.key === 'Escape') closeQmIdPromptModal();
    });
  }
});
