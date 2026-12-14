const isFiveM = typeof GetParentResourceName === 'function';
const resourceName = isFiveM ? GetParentResourceName() : 'karox-ac';

const logoEl = document.getElementById('ac-logo-img');
if (logoEl && isFiveM) {
    logoEl.src = `https://cfx-nui-${resourceName}/html/logo.png`;
}

let state = null;
let currentReplay = [];

const DEMO_STATE = {
    brand: { Name: 'KAROX AC', Subtitle: 'Made by nikco • Live Protection & TX Whitelist' },
    players: [
        { id: 1, name: 'NikoAdmin', ping: 24, txWhitelisted: true, txReason: 'ACE: txadmin.operator', identifiers: ['license:demo111', 'discord:1001'], replayCount: 15 },
        { id: 2, name: 'PlayerOne', ping: 48, txWhitelisted: false, txReason: 'Not Whitelisted', identifiers: ['license:demo222', 'discord:2002'], replayCount: 18 }
    ],
    detections: {
        godmode: { label: 'God Mode', category: 'player_health', enabled: true, mode: 'warn', description: 'Detects full player invincibility flags.' },
        semi_godmode: { label: 'Semi-God Mode', category: 'player_health', enabled: true, mode: 'warn', description: 'Detects abnormal health regeneration or proof flags.' },
        health_armor_limit: { label: 'Health / Armor Limit', category: 'player_health', enabled: true, mode: 'kick', description: 'Flags health or armor above configured maximums.' },
        invisibility: { label: 'Invisibility', category: 'player_health', enabled: true, mode: 'warn', description: 'Detects invisible ped state or zero alpha.' },
        disabled_ragdoll: { label: 'Disabled Ragdoll', category: 'player_health', enabled: true, mode: 'warn', description: 'Flags anti-ragdoll bypasses.' },
        vehicle_throwing_anim: { label: 'Vehicle-Throwing Animations', category: 'player_health', enabled: true, mode: 'kick', description: 'Detects malicious animations used to fling vehicles.' },
        speed_hack: { label: 'Speed Hack', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Detects on-foot or vehicle speed multiplier hacks.' },
        noclip: { label: 'Noclip / Freecam', category: 'movement_combat', enabled: true, mode: 'kick', description: 'Detects disabled collision, flying, or freecam.' },
        teleport: { label: 'Teleporting', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Flags sudden coordinate jumps.' },
        aimbot: { label: 'Aimbot / Silent Aim', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Detects abnormal camera snap & damage modifiers.' },
        wallhack: { label: 'Wallhack / ESP', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Detects thermal/nightvision & ESP native abuse.' },
        entity_spawn: { label: 'Unauthorized Entity/Vehicle Spawn', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Blocks blacklisted or rate-limited spawns.' },
        weapon_injection: { label: 'Weapon Injection', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Catches unauthorized weapon spawning.' },
        blocked_trigger: { label: 'Blocked Server Trigger Calls', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Catches honeypot & blacklisted server events.' },
        anti_stop: { label: 'Anti-Stop / Resource Tamper', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Bans players attempting to stop or block KaroX AC.' }
    },
    logs: [
        { id: 'DET-1', timestamp: Math.floor(Date.now() / 1000) - 45, playerId: 2, playerName: 'PlayerOne', detection: 'speed_hack', detectionLabel: 'Speed Hack', category: 'movement_combat', mode: 'warn', details: 'On-foot speed 19.4 m/s', identifiers: { license: 'license:demo222' }, replay: Array.from({ length: 14 }, (_, i) => ({ x: 100 + i * 8, y: -200 + Math.sin(i) * 20, z: 30, hp: 200, ar: 50, spd: i > 9 ? 19.4 : 6.2, veh: false })) }
    ],
    bans: [],
    txWhitelist: { enabled: true, identifiers: ['license:demo111'] },
    limits: { MaxHealth: 200, MaxArmor: 100, MaxFootSpeed: 12.5, MaxVehicleSpeed: 115, MaxTeleportDist: 65, EntitySpawnRateLimit: 6 },
    discordWebhook: ''
};

function postNui(endpoint, data = {}) {
    if (!isFiveM) return Promise.resolve({ ok: true });
    return fetch(`https://${resourceName}/${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data)
    }).then(r => r.json()).catch(() => ({ ok: false }));
}

function showToast(kind, title, msg) {
    const box = document.getElementById('ac-toast-container');
    const el = document.createElement('div');
    el.className = `ac-toast ${kind || 'warn'}`;
    el.innerHTML = `<div class="ac-toast-title">${title}</div><div class="ac-toast-msg">${msg}</div>`;
    box.appendChild(el);
    setTimeout(() => el.remove(), 4500);
}

function setVisible(open) {
    document.getElementById('shop-panel').style.display = open ? 'flex' : 'none';
}

function renderAll() {
    if (!state) return;
    document.getElementById('ac-brand-name').textContent = state.brand?.Name || 'KAROX AC';
    document.getElementById('ac-brand-sub').textContent = state.brand?.Subtitle || 'Made by nikco';
    document.getElementById('pill-players').textContent = `${(state.players || []).length} Online`;
    document.getElementById('pill-logs').textContent = `${(state.logs || []).length} Flags`;
    document.getElementById('pill-tx').textContent = state.txWhitelist?.enabled ? 'Bypass: ON' : 'Test Mód: DETEKUJE';

    renderLive();
    renderDetections();
    renderWhitelistAndBans();
    renderSettings();
}

function renderLive() {
    const logsEl = document.getElementById('live-logs-list');
    const logs = state.logs || [];
    logsEl.innerHTML = logs.length === 0
        ? '<div class="ac-item-sub">No detections recorded yet.</div>'
        : logs.slice(0, 20).map((l, idx) => `
            <div class="ac-item-row">
                <div class="ac-item-main">
                    <div class="ac-item-title">
                        <span class="ac-badge ac-badge-${l.mode}">${l.mode}</span>
                        <span>${l.detectionLabel || l.detection}</span>
                    </div>
                    <div class="ac-item-sub">${l.playerName} (ID ${l.playerId}) • ${l.details || ''}</div>
                </div>
                <div class="ac-actions">
                    <button class="adm-btn adm-btn-sm adm-btn-accent" onclick="viewLogReplay(${idx})"><i class="fas fa-film"></i></button>
                </div>
            </div>
        `).join('');

    const playersEl = document.getElementById('live-players-list');
    const players = state.players || [];
    playersEl.innerHTML = players.length === 0
        ? '<div class="ac-item-sub">No players online.</div>'
        : players.map(p => `
            <div class="ac-item-row" style="cursor:pointer;" onclick="openPlayerProfile(${p.id})">
                <div class="ac-item-main">
                    <div class="ac-item-title">
                        <span>[${p.id}] ${p.name}</span>
                        ${p.txWhitelisted ? '<span class="ac-badge ac-badge-tx">OWNER / WL</span>' : ''}
                    </div>
                    <div class="ac-item-sub">Ping: ${p.ping}ms • Klikni pro detail & ID</div>
                </div>
                <div class="ac-actions" onclick="event.stopPropagation()">
                    <button class="adm-btn adm-btn-sm adm-btn-accent" title="10s Replay" onclick="loadPlayerReplay(${p.id}, '${p.name.replace(/'/g, '')}')"><i class="fas fa-film"></i></button>
                    <button class="adm-btn adm-btn-sm" title="Warn" onclick="openActionModal('warn', ${p.id}, '${p.name.replace(/'/g, '')}')"><i class="fas fa-exclamation"></i></button>
                    <button class="adm-btn adm-btn-sm" title="Kick" onclick="openActionModal('kick', ${p.id}, '${p.name.replace(/'/g, '')}')"><i class="fas fa-right-from-bracket"></i></button>
                    <button class="adm-btn adm-btn-sm adm-btn-danger" title="Ban" onclick="openActionModal('ban', ${p.id}, '${p.name.replace(/'/g, '')}')"><i class="fas fa-gavel"></i></button>
                </div>
            </div>
        `).join('');
}

function renderDetections() {
    const container = document.getElementById('detections-container');
    const dets = state.detections || {};
    const groups = [
        { key: 'player_health', title: '<i class="fas fa-heart-pulse"></i> Player & Health Checks' },
        { key: 'movement_combat', title: '<i class="fas fa-person-running"></i> Movement & Combat Exploits' },
        { key: 'spawning_events', title: '<i class="fas fa-shield-virus"></i> Spawning, Events & Anti-Stop' }
    ];

    container.innerHTML = groups.map(g => {
        const items = Object.entries(dets).filter(([, d]) => d.category === g.key);
        if (!items.length) return '';
        return `
            <div class="ac-section-title">${g.title}</div>
            ${items.map(([key, d]) => `
                <div class="ac-item-row">
                    <div class="ac-item-main">
                        <div class="ac-item-title">${d.label}</div>
                        <div class="ac-item-sub">${d.description}</div>
                    </div>
                    <div class="ac-actions" style="align-items:center; gap:10px;">
                        <div class="adm-interact-btns">
                            ${['warn', 'kick', 'ban'].map(m => `
                                <button class="adm-interact-btn mode-${m} ${d.mode === m ? 'active' : ''}" onclick="setDetMode('${key}', '${m}')">${m}</button>
                            `).join('')}
                        </div>
                        <label class="adm-switch">
                            <input type="checkbox" ${d.enabled ? 'checked' : ''} onchange="toggleDet('${key}', this.checked)">
                            <span class="adm-slider"></span>
                        </label>
                    </div>
                </div>
            `).join('')}
        `;
    }).join('');
}

function renderWhitelistAndBans() {
    document.getElementById('tx-wl-toggle').checked = !!state.txWhitelist?.enabled;

    const txList = document.getElementById('tx-ids-list');
    const ids = state.txWhitelist?.identifiers || [];
    txList.innerHTML = ids.length === 0
        ? '<div class="ac-item-sub">No manual identifiers added (txAdmin & ACE perms still active).</div>'
        : ids.map(id => `
            <div class="ac-item-row">
                <div class="ac-item-main"><div class="ac-item-title">${id}</div></div>
                <button class="adm-btn adm-btn-sm adm-btn-danger" onclick="removeTxId('${id}')"><i class="fas fa-trash"></i></button>
            </div>
        `).join('');

    const bansEl = document.getElementById('bans-list');
    const bans = state.bans || [];
    bansEl.innerHTML = bans.length === 0
        ? '<div class="ac-item-sub">No active bans.</div>'
        : bans.map(b => `
            <div class="ac-item-row">
                <div class="ac-item-main">
                    <div class="ac-item-title">${b.name} <span class="ac-badge ac-badge-ban">${b.id}</span></div>
                    <div class="ac-item-sub">${b.reason} • By ${b.by}</div>
                </div>
                <button class="adm-btn adm-btn-sm adm-btn-accent" onclick="unbanPlayer('${b.id}')">Unban</button>
            </div>
        `).join('');
}

function renderSettings() {
    const l = state.limits || {};
    document.getElementById('lim-health').value = l.MaxHealth ?? 200;
    document.getElementById('lim-armor').value = l.MaxArmor ?? 100;
    document.getElementById('lim-foot').value = l.MaxFootSpeed ?? 12.5;
    document.getElementById('lim-veh').value = l.MaxVehicleSpeed ?? 115;
    document.getElementById('lim-tp').value = l.MaxTeleportDist ?? 65;
    document.getElementById('lim-spawn').value = l.EntitySpawnRateLimit ?? 6;
    document.getElementById('set-webhook').value = state.discordWebhook || '';
}

window.toggleDet = (key, val) => { state.detections[key].enabled = val; };
window.setDetMode = (key, mode) => { state.detections[key].mode = mode; renderDetections(); };

window.copyText = (text) => {
    const ta = document.createElement('textarea');
    ta.value = text;
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand('copy'); } catch (_) {}
    document.body.removeChild(ta);
    if (navigator.clipboard) navigator.clipboard.writeText(text).catch(() => {});
    showToast('warn', 'Zkopírováno', text);
};

window.openPlayerProfile = (playerId) => {
    const p = (state.players || []).find(x => x.id === playerId);
    if (!p) return;
    const safeName = p.name.replace(/'/g, '');
    document.getElementById('pm-title').innerHTML = `<i class="fas fa-user"></i> [${p.id}] ${p.name}`;
    document.getElementById('pm-meta').textContent = `Ping: ${p.ping}ms • IP: ${p.ip || 'N/A'} • ${p.txWhitelisted ? 'TX Whitelist (Nedetekuje se)' : 'Normální hráč (Detekuje se)'}`;
    document.getElementById('pm-actions').innerHTML = `
        <button class="adm-btn adm-btn-sm adm-btn-accent" onclick="document.getElementById('player-modal').classList.remove('open'); loadPlayerReplay(${p.id}, '${safeName}')"><i class="fas fa-film"></i> 10s Replay</button>
        <button class="adm-btn adm-btn-sm" onclick="openActionModal('warn', ${p.id}, '${safeName}')"><i class="fas fa-exclamation"></i> Warn</button>
        <button class="adm-btn adm-btn-sm" onclick="openActionModal('kick', ${p.id}, '${safeName}')"><i class="fas fa-right-from-bracket"></i> Kick</button>
        <button class="adm-btn adm-btn-sm adm-btn-danger" onclick="openActionModal('ban', ${p.id}, '${safeName}')"><i class="fas fa-gavel"></i> Ban</button>
    `;

    const allIds = [...(p.identifiers || [])];
    if (p.ip && p.ip !== 'N/A') allIds.push(`ip:${p.ip}`);
    (p.tokens || []).forEach((t, i) => allIds.push(`hwid_${i + 1}:${t}`));

    document.getElementById('pm-ids').innerHTML = allIds.map(id => `
        <div class="ac-item-row" style="padding:6px 10px;">
            <div class="ac-item-main"><div class="ac-item-sub" style="color:#e2dbd8;font-family:monospace;">${id}</div></div>
            <button class="adm-btn adm-btn-sm adm-btn-accent" onclick="copyText('${id.replace(/'/g, '')}')"><i class="fas fa-copy"></i> Copy</button>
        </div>
    `).join('') || '<div class="ac-item-sub">Žádné identifikátory.</div>';

    const pLogs = (state.logs || []).filter(l => l.playerId === p.id || l.playerName === p.name);
    document.getElementById('pm-logs').innerHTML = pLogs.map(l => `
        <div class="ac-item-row" style="padding:6px 10px;">
            <div class="ac-item-main">
                <div class="ac-item-title"><span class="ac-badge ac-badge-${l.mode}">${l.mode}</span> ${l.detectionLabel || l.detection}</div>
                <div class="ac-item-sub">${l.details || ''}</div>
            </div>
        </div>
    `).join('') || '<div class="ac-item-sub">Žádné záznamy detekcí.</div>';

    document.getElementById('player-modal').classList.add('open');
};

document.getElementById('pm-close').addEventListener('click', () => {
    document.getElementById('player-modal').classList.remove('open');
});

document.getElementById('tx-wl-toggle').addEventListener('change', (e) => {
    state.txWhitelist.enabled = e.target.checked;
    postNui('saveSettings', { txWhitelist: { enabled: e.target.checked, identifiers: state.txWhitelist.identifiers } });
    document.getElementById('pill-tx').textContent = e.target.checked ? 'Bypass: ON' : 'Test Mód: DETEKUJE';
    showToast('warn', 'Bypass změněn', e.target.checked ? 'Admini se nyní NEDETEKUJÍ.' : 'TEST MÓD: Nyní detekuje i tebe!');
});

let pendingAction = null;

window.openActionModal = (action, playerId, playerName) => {
    pendingAction = { action, playerId, playerName };
    const labels = { warn: 'Varovat hráče', kick: 'Vyhodit hráče (Kick)', ban: 'Zabanovat hráče (Ban)' };
    document.getElementById('reason-modal-title').textContent = labels[action] || 'Akce';
    document.getElementById('reason-modal-sub').textContent = `Hráč: ${playerName} (ID ${playerId}) — Zadej důvod:`;
    document.getElementById('reason-modal-input').value = '';
    document.getElementById('reason-modal').classList.add('open');
    setTimeout(() => document.getElementById('reason-modal-input').focus(), 50);
};

document.getElementById('reason-modal-cancel').addEventListener('click', () => {
    document.getElementById('reason-modal').classList.remove('open');
    pendingAction = null;
});

document.getElementById('reason-modal-confirm').addEventListener('click', () => {
    if (!pendingAction) return;
    const reason = document.getElementById('reason-modal-input').value.trim() || `Manual ${pendingAction.action} from KaroX AC`;
    postNui('adminAction', { action: pendingAction.action, playerId: pendingAction.playerId, reason });
    showToast(pendingAction.action === 'ban' ? 'ban' : 'warn', 'Akce odeslána', `${pendingAction.action.toUpperCase()} -> ${pendingAction.playerName}: ${reason}`);
    document.getElementById('reason-modal').classList.remove('open');
    pendingAction = null;
});

window.unbanPlayer = (banId) => {
    postNui('adminAction', { action: 'unban', banId });
};

window.removeTxId = (identifier) => {
    postNui('adminAction', { action: 'tx_remove', identifier });
    if (!isFiveM) {
        state.txWhitelist.identifiers = state.txWhitelist.identifiers.filter(x => x !== identifier);
        renderWhitelistAndBans();
    }
};

function drawReplay(frames, selectedIdx) {
    const canvas = document.getElementById('replay-canvas');
    const ctx = canvas.getContext('2d');
    ctx.clearRect(0, 0, canvas.width, canvas.height);

    if (!frames || frames.length === 0) {
        ctx.fillStyle = '#9bb0b1';
        ctx.font = '13px Lexend';
        ctx.fillText('No replay frames recorded for this player.', 20, 90);
        return;
    }

    const xs = frames.map(f => f.x);
    const ys = frames.map(f => f.y);
    const minX = Math.min(...xs) - 10, maxX = Math.max(...xs) + 10;
    const minY = Math.min(...ys) - 10, maxY = Math.max(...ys) + 10;
    const mapX = x => 30 + ((x - minX) / Math.max(1, maxX - minX)) * (canvas.width - 60);
    const mapY = y => 25 + ((y - minY) / Math.max(1, maxY - minY)) * (canvas.height - 50);

    ctx.strokeStyle = '#128f8b';
    ctx.lineWidth = 2;
    ctx.beginPath();
    frames.forEach((f, i) => {
        const px = mapX(f.x), py = mapY(f.y);
        if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
    });
    ctx.stroke();

    const cur = frames[selectedIdx] || frames[frames.length - 1];
    const cx = mapX(cur.x), cy = mapY(cur.y);
    ctx.fillStyle = '#2EE8DD';
    ctx.beginPath();
    ctx.arc(cx, cy, 6, 0, Math.PI * 2);
    ctx.fill();

    document.getElementById('replay-frame-info').textContent =
        `Frame ${selectedIdx + 1}/${frames.length} • HP:${cur.hp} AR:${cur.ar} SPD:${cur.spd}m/s`;
}

let replayTimer = null;

function openReplayViewer(name, frames, screenshotUrl) {
    if (replayTimer) { clearInterval(replayTimer); replayTimer = null; }
    currentReplay = frames || [];
    document.querySelector('[data-tab="lookup"]').click();
    document.getElementById('replay-box').style.display = 'block';
    document.getElementById('replay-player-name').textContent = name;

    const ssWrap = document.getElementById('replay-screenshot-wrap');
    const ssImg = document.getElementById('replay-screenshot-img');
    if (screenshotUrl) {
        ssImg.src = screenshotUrl;
        ssWrap.style.display = 'block';
    } else {
        ssWrap.style.display = 'none';
    }

    const slider = document.getElementById('replay-slider');
    slider.max = Math.max(0, currentReplay.length - 1);
    slider.value = Math.max(0, currentReplay.length - 1);
    drawReplay(currentReplay, Number(slider.value));
}

window.viewLogReplay = (idx) => {
    const log = state.logs[idx];
    if (log) openReplayViewer(log.playerName, log.replay || [], log.screenshotUrl);
};

document.getElementById('btn-replay-play').addEventListener('click', () => {
    if (replayTimer) {
        clearInterval(replayTimer);
        replayTimer = null;
        document.getElementById('btn-replay-play').innerHTML = '<i class="fas fa-play"></i> Play 10s';
        return;
    }
    if (!currentReplay.length) return;
    const slider = document.getElementById('replay-slider');
    let idx = 0;
    document.getElementById('btn-replay-play').innerHTML = '<i class="fas fa-pause"></i> Pause';
    replayTimer = setInterval(() => {
        slider.value = idx;
        drawReplay(currentReplay, idx);
        idx++;
        if (idx >= currentReplay.length) {
            clearInterval(replayTimer);
            replayTimer = null;
            document.getElementById('btn-replay-play').innerHTML = '<i class="fas fa-play"></i> Play 10s';
        }
    }, 500);
});

window.loadPlayerReplay = (playerId, name) => {
    if (!isFiveM) {
        const log = state.logs.find(l => l.playerId === playerId);
        openReplayViewer(name, log ? log.replay : []);
        return;
    }
    postNui('requestReplay', { playerId });
};

document.getElementById('replay-slider').addEventListener('input', (e) => {
    drawReplay(currentReplay, Number(e.target.value));
});

// Tabs
document.querySelectorAll('.adm-tab').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.adm-tab').forEach(b => b.classList.remove('active'));
        document.querySelectorAll('.adm-tab-pane').forEach(p => p.classList.remove('active'));
        btn.classList.add('active');
        document.getElementById(`tab-${btn.dataset.tab}`).classList.add('active');
    });
});

document.getElementById('btn-close').addEventListener('click', () => {
    setVisible(false);
    postNui('close');
});

document.getElementById('btn-refresh').addEventListener('click', () => {
    postNui('refresh');
    showToast('warn', 'Refreshed', 'Synced latest state from server.');
});

document.getElementById('adm-btn-save').addEventListener('click', () => {
    const payload = {
        detections: state.detections,
        txWhitelist: {
            enabled: document.getElementById('tx-wl-toggle').checked,
            identifiers: state.txWhitelist.identifiers
        },
        limits: {
            MaxHealth: Number(document.getElementById('lim-health').value),
            MaxArmor: Number(document.getElementById('lim-armor').value),
            MaxFootSpeed: Number(document.getElementById('lim-foot').value),
            MaxVehicleSpeed: Number(document.getElementById('lim-veh').value),
            MaxTeleportDist: Number(document.getElementById('lim-tp').value),
            EntitySpawnRateLimit: Number(document.getElementById('lim-spawn').value)
        },
        discordWebhook: document.getElementById('set-webhook').value.trim()
    };
    postNui('saveSettings', payload);
    showToast('warn', 'Saved', 'AntiCheat configuration updated.');
});

document.getElementById('btn-tx-add').addEventListener('click', () => {
    const val = document.getElementById('tx-id-input').value.trim();
    if (!val) return;
    postNui('adminAction', { action: 'tx_add', identifier: val });
    if (!isFiveM) {
        state.txWhitelist.identifiers.push(val);
        renderWhitelistAndBans();
    }
    document.getElementById('tx-id-input').value = '';
});

document.getElementById('btn-lookup').addEventListener('click', () => {
    const q = document.getElementById('lookup-input').value.trim().toLowerCase();
    const resEl = document.getElementById('lookup-results');
    const matched = (state.players || []).filter(p =>
        p.name.toLowerCase().includes(q) || String(p.id) === q || (p.identifiers || []).some(i => i.toLowerCase().includes(q))
    );
    const matchedLogs = (state.logs || []).filter(l => (l.playerName || '').toLowerCase().includes(q));
    resEl.innerHTML = [
        ...matched.map(p => `<div class="ac-item-row"><div class="ac-item-main"><div class="ac-item-title">[ONLINE] ${p.name} (ID ${p.id})</div><div class="ac-item-sub">${(p.identifiers || []).join(' • ')}</div></div><button class="adm-btn adm-btn-sm adm-btn-accent" onclick="loadPlayerReplay(${p.id}, '${p.name}')"><i class="fas fa-film"></i> Replay</button></div>`),
        ...matchedLogs.map((l, i) => `<div class="ac-item-row"><div class="ac-item-main"><div class="ac-item-title"><span class="ac-badge ac-badge-${l.mode}">${l.mode}</span> ${l.playerName} - ${l.detectionLabel}</div><div class="ac-item-sub">${l.details}</div></div></div>`)
    ].join('') || '<div class="ac-item-sub">No matching players or logs found.</div>';
});

window.addEventListener('message', (e) => {
    const d = e.data;
    if (!d) return;
    if (d.type === 'open') {
        state = d.state;
        renderAll();
        setVisible(true);
    } else if (d.type === 'close') {
        setVisible(false);
    } else if (d.type === 'state') {
        state = d.state;
        renderAll();
    } else if (d.type === 'actionResult' && d.result) {
        if (d.result.state) {
            state = d.result.state;
            renderAll();
        }
        showToast(d.result.ok ? 'warn' : 'ban', 'Action', d.result.message || 'Done');
    } else if (d.type === 'replay' && d.replay) {
        openReplayViewer(`Player #${d.replay.playerId}`, d.replay.frames || []);
    } else if (d.type === 'toast' && d.toast) {
        showToast(d.toast.kind, d.toast.title, d.toast.message);
    }
});

document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
        setVisible(false);
        postNui('close');
    }
});

// Browser Preview Mode
if (!isFiveM) {
    document.body.classList.add('shop-preview-mode');
    state = structuredClone(DEMO_STATE);
    renderAll();
    setVisible(true);
    document.getElementById('btn-preview-toggle').addEventListener('click', () => {
        const panel = document.getElementById('shop-panel');
        setVisible(panel.style.display !== 'flex');
    });
} else {
    setInterval(() => {
        if (document.getElementById('shop-panel').style.display === 'flex') {
            postNui('refresh');
        }
    }, 3000);
}
