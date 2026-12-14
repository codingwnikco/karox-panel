let mode = 'demo'; // 'demo' | 'live'
let serverUrl = localStorage.getItem('nebulac_url') || '';
let apiKey = localStorage.getItem('nebulac_key') || '';
let loggedUser = localStorage.getItem('karox_user') || '';
let state = null;
let replayFrames = [];

const DEMO = {
    players: [
        { id: 1, name: 'NikoAdmin', ping: 21, txWhitelisted: true, txReason: 'txAdmin Authenticated', identifiers: ['license:abc111', 'discord:999111'] },
        { id: 2, name: 'TestSuspect', ping: 54, txWhitelisted: false, txReason: 'Not Whitelisted', identifiers: ['license:xyz222', 'discord:888222'] }
    ],
    detections: {
        godmode: { label: 'God Mode', category: 'player_health', enabled: true, mode: 'warn', description: 'Flags full player invincibility.' },
        semi_godmode: { label: 'Semi-God Mode', category: 'player_health', enabled: true, mode: 'warn', description: 'Flags abnormal damage proofs or regen.' },
        health_armor_limit: { label: 'Health / Armor Limit', category: 'player_health', enabled: true, mode: 'kick', description: 'Flags health/armor above configured limits.' },
        invisibility: { label: 'Invisibility', category: 'player_health', enabled: true, mode: 'warn', description: 'Flags invisible ped state.' },
        disabled_ragdoll: { label: 'Disabled Ragdoll', category: 'player_health', enabled: true, mode: 'warn', description: 'Flags disabled ragdoll.' },
        vehicle_throwing_anim: { label: 'Vehicle-Throwing Animations', category: 'player_health', enabled: true, mode: 'kick', description: 'Detects malicious vehicle-throwing anims.' },
        speed_hack: { label: 'Speed Hack', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Targets on-foot & vehicle speed hacks.' },
        noclip: { label: 'Noclip / Freecam', category: 'movement_combat', enabled: true, mode: 'kick', description: 'Targets noclip & freecam.' },
        teleport: { label: 'Teleporting', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Targets coordinate teleportation.' },
        aimbot: { label: 'Aimbot / Silent Aim', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Targets aimbot & damage modifiers.' },
        wallhack: { label: 'Wallhack / ESP', category: 'movement_combat', enabled: true, mode: 'warn', description: 'Targets thermal/nightvision & ESP.' },
        entity_spawn: { label: 'Unauthorized Entity/Vehicle Spawn', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Catches unauthorized spawns.' },
        weapon_injection: { label: 'Weapon Injection', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Catches weapon injection.' },
        blocked_trigger: { label: 'Blocked Server Trigger Calls', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Catches blocked server triggers.' },
        anti_stop: { label: 'Anti-Stop / Resource Tamper', category: 'spawning_events', enabled: true, mode: 'ban', description: 'Bans players attempting to stop KaroX AC.' }
    },
    logs: [
        {
            id: 'DET-101', timestamp: Math.floor(Date.now() / 1000) - 30, playerId: 2, playerName: 'TestSuspect',
            detection: 'noclip', detectionLabel: 'Noclip / Freecam', mode: 'kick', details: 'Hovering 14.2m above ground',
            replay: Array.from({ length: 16 }, (_, i) => ({ x: 200 + i * 12, y: -300 + Math.cos(i) * 35, z: 30 + (i > 10 ? 14 : 0), hp: 200, ar: 0, spd: 11.2 }))
        }
    ],
    bans: [{ id: 'KRX-482910', name: 'Cheater99', reason: 'Weapon Injection (WEAPON_RAILGUN)', by: 'KaroX AC' }],
    txWhitelist: { enabled: true, identifiers: ['license:abc111'] }
};

document.getElementById('srv-url').value = serverUrl;
document.getElementById('srv-key').value = apiKey;
document.getElementById('login-url').value = serverUrl;
document.getElementById('login-user').value = loggedUser || 'nikco';

function showDashboard(userLabel) {
    document.getElementById('wp-login-screen').style.display = 'none';
    document.getElementById('wp-app-shell').style.display = 'flex';
    document.getElementById('logged-user-lbl').innerHTML = `<i class="fas fa-user-shield"></i> ${userLabel}`;
}

function showLoginError(msg) {
    const el = document.getElementById('login-error');
    el.textContent = msg;
    el.style.display = 'block';
}

document.getElementById('btn-login').addEventListener('click', async () => {
    let url = document.getElementById('login-url').value.trim().replace(/\/+$/, '');
    if (url && !/^https?:\/\//i.test(url)) {
        url = 'http://' + url;
    }
    const username = document.getElementById('login-user').value.trim();
    const password = document.getElementById('login-pass').value;
    if (!url || !username || !password) return showLoginError('Vyplň URL servera, jméno i heslo.');

    try {
        const res = await fetch(`${url}/api/login`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ username, password })
        });
        const data = await res.json();
        if (data.ok && data.apiKey) {
            serverUrl = url;
            apiKey = data.apiKey;
            loggedUser = data.username || username;
            localStorage.setItem('nebulac_url', serverUrl);
            localStorage.setItem('nebulac_key', apiKey);
            localStorage.setItem('karox_user', loggedUser);
            document.getElementById('srv-url').value = serverUrl;
            document.getElementById('srv-key').value = apiKey;
            mode = 'live';
            showDashboard(loggedUser);
            syncState();
            startLivePolling();
        } else {
            showLoginError(data.error || 'Nesprávné jméno nebo heslo.');
        }
    } catch (e) {
        showLoginError('Nelze se připojit k serveru. Zkontroluj URL (http://IP:30120/karox-ac) nebo Mixed Content.');
    }
});

document.getElementById('btn-login-demo').addEventListener('click', () => {
    mode = 'demo';
    state = structuredClone(DEMO);
    showDashboard('Demo');
    syncState();
});

document.getElementById('btn-logout').addEventListener('click', () => {
    if (liveTimer) clearInterval(liveTimer);
    localStorage.removeItem('nebulac_key');
    localStorage.removeItem('karox_user');
    apiKey = '';
    loggedUser = '';
    document.getElementById('wp-app-shell').style.display = 'none';
    document.getElementById('wp-login-screen').style.display = 'flex';
});

async function apiFetch(path, method = 'GET', body = null) {
    const cleanUrl = serverUrl.replace(/\/+$/, '');
    const res = await fetch(`${cleanUrl}${path}`, {
        method,
        headers: {
            'Content-Type': 'application/json',
            'X-API-Key': apiKey
        },
        body: body ? JSON.stringify(body) : null
    });
    return res.json();
}

let liveTimer = null;

function startLivePolling() {
    if (liveTimer) clearInterval(liveTimer);
    liveTimer = setInterval(() => {
        if (mode === 'live') syncState(true);
    }, 3000);
}

async function syncState(silent = false) {
    if (mode === 'demo') {
        if (!state) state = structuredClone(DEMO);
        document.getElementById('conn-badge').textContent = 'Made by nikco • Demo';
        render();
        return;
    }
    try {
        const res = await apiFetch('/api/status');
        if (res.ok && res.data) {
            state = res.data;
            document.getElementById('conn-badge').textContent = 'Connected (Live)';
            render();
        } else if (!silent) {
            alert(res.error || 'Failed to connect');
        }
    } catch (e) {
        if (!silent) {
            alert('Connection failed. Check server URL (e.g. http://ip:30120/karox-ac), port 30120, and X-API-Key.');
        }
    }
}

function render() {
    if (!state) return;
    document.getElementById('kpi-players').textContent = (state.players || []).length;
    document.getElementById('kpi-logs').textContent = (state.logs || []).length;
    document.getElementById('kpi-bans').textContent = (state.bans || []).length;
    document.getElementById('kpi-tx').textContent = state.txWhitelist?.enabled ? 'ON' : 'OFF';

    document.getElementById('wp-logs').innerHTML = (state.logs || []).map((l, idx) => `
        <div class="wp-row">
            <div>
                <div style="font-size:13px;font-weight:700;"><span class="wp-badge wp-badge-${l.mode}">${l.mode}</span> ${l.detectionLabel || l.detection}</div>
                <div style="font-size:11px;color:#9bb0b1;margin-top:2px;">${l.playerName} (ID ${l.playerId}) • ${l.details || ''}</div>
            </div>
            <button class="wp-btn wp-btn-sm" onclick="openReplay(${idx})"><i class="fas fa-film"></i> Replay</button>
        </div>
    `).join('') || '<div style="font-size:12px;color:#9bb0b1;">No detections yet.</div>';

    document.getElementById('wp-players').innerHTML = (state.players || []).map(p => `
        <div class="wp-row" style="cursor:pointer;" onclick="openPlayerProfile(${p.id})">
            <div>
                <div style="font-size:13px;font-weight:700;">[${p.id}] ${p.name} ${p.txWhitelisted ? '<span class="wp-badge wp-badge-tx">OWNER / WL</span>' : ''}</div>
                <div style="font-size:11px;color:#9bb0b1;margin-top:2px;">Ping: ${p.ping}ms • Klikni pro detail & kopírování ID</div>
            </div>
            <div style="display:flex;gap:5px;" onclick="event.stopPropagation()">
                <button class="wp-btn wp-btn-sm" onclick="openActionModal('warn', ${p.id}, '${p.name.replace(/'/g, '')}')">Warn</button>
                <button class="wp-btn wp-btn-sm" onclick="openActionModal('kick', ${p.id}, '${p.name.replace(/'/g, '')}')">Kick</button>
                <button class="wp-btn wp-btn-sm wp-btn-danger" onclick="openActionModal('ban', ${p.id}, '${p.name.replace(/'/g, '')}')">Ban</button>
            </div>
        </div>
    `).join('') || '<div style="font-size:12px;color:#9bb0b1;">No players online.</div>';

    const groups = [
        { key: 'player_health', title: '<i class="fas fa-heart-pulse"></i> Player & Health Checks' },
        { key: 'movement_combat', title: '<i class="fas fa-person-running"></i> Movement & Combat Exploits' },
        { key: 'spawning_events', title: '<i class="fas fa-shield-virus"></i> Spawning, Events & Anti-Stop' }
    ];
    document.getElementById('wp-detections').innerHTML = groups.map(g => {
        const items = Object.entries(state.detections || {}).filter(([, d]) => d.category === g.key);
        if (!items.length) return '';
        return `
            <div class="wp-section-title">${g.title}</div>
            ${items.map(([k, d]) => `
                <div class="wp-row">
                    <div>
                        <div style="font-size:13px;font-weight:700;">${d.label}</div>
                        <div style="font-size:11px;color:#9bb0b1;margin-top:2px;">${d.description}</div>
                    </div>
                    <div style="display:flex;align-items:center;gap:10px;">
                        <div class="wp-mode-group">
                            ${['warn', 'kick', 'ban'].map(m => `
                                <button class="wp-mode-btn m-${m} ${d.mode === m ? 'active' : ''}" onclick="setMode('${k}','${m}')">${m}</button>
                            `).join('')}
                        </div>
                        <label class="adm-switch">
                            <input type="checkbox" ${d.enabled ? 'checked' : ''} onchange="toggleDet('${k}', this.checked)">
                            <span class="adm-slider"></span>
                        </label>
                    </div>
                </div>
            `).join('')}
        `;
    }).join('');

    document.getElementById('wp-tx-toggle').checked = !!state.txWhitelist?.enabled;
    document.getElementById('wp-tx-list').innerHTML = (state.txWhitelist?.identifiers || []).map(id => `
        <div class="wp-row">
            <span style="font-size:12.5px;font-weight:700;">${id}</span>
            <button class="wp-btn wp-btn-sm wp-btn-danger" onclick="removeTx('${id}')"><i class="fas fa-trash"></i></button>
        </div>
    `).join('') || '<div style="font-size:12px;color:#9bb0b1;">No manual identifiers.</div>';

    document.getElementById('wp-bans-list').innerHTML = (state.bans || []).map(b => `
        <div class="wp-row">
            <div>
                <div style="font-size:13px;font-weight:700;">${b.name} <span class="wp-badge wp-badge-ban">${b.id}</span></div>
                <div style="font-size:11px;color:#9bb0b1;">${b.reason} • By ${b.by}</div>
            </div>
            <button class="wp-btn wp-btn-sm" onclick="unban('${b.id}')">Unban</button>
        </div>
    `).join('') || '<div style="font-size:12px;color:#9bb0b1;">No active bans.</div>';
}

window.setMode = (k, m) => { state.detections[k].mode = m; render(); };
window.toggleDet = (k, v) => { state.detections[k].enabled = v; };

window.copyText = (text) => {
    const ta = document.createElement('textarea');
    ta.value = text;
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand('copy'); } catch (_) {}
    document.body.removeChild(ta);
    if (navigator.clipboard) navigator.clipboard.writeText(text).catch(() => {});
};

window.openPlayerProfile = (playerId) => {
    const p = (state.players || []).find(x => x.id === playerId);
    if (!p) return;
    const safeName = p.name.replace(/'/g, '');
    document.getElementById('wpm-title').innerHTML = `<i class="fas fa-user"></i> [${p.id}] ${p.name}`;
    document.getElementById('wpm-meta').textContent = `Ping: ${p.ping}ms • IP: ${p.ip || 'N/A'} • ${p.txWhitelisted ? 'TX Whitelist (Nedetekuje se)' : 'Detekuje se'}`;
    document.getElementById('wpm-actions').innerHTML = `
        <button class="wp-btn wp-btn-sm" onclick="openActionModal('warn', ${p.id}, '${safeName}')">Warn</button>
        <button class="wp-btn wp-btn-sm" onclick="openActionModal('kick', ${p.id}, '${safeName}')">Kick</button>
        <button class="wp-btn wp-btn-sm wp-btn-danger" onclick="openActionModal('ban', ${p.id}, '${safeName}')">Ban</button>
    `;
    const allIds = [...(p.identifiers || [])];
    if (p.ip && p.ip !== 'N/A') allIds.push(`ip:${p.ip}`);
    (p.tokens || []).forEach((t, i) => allIds.push(`hwid_${i + 1}:${t}`));

    document.getElementById('wpm-ids').innerHTML = allIds.map(id => `
        <div class="wp-row" style="padding:6px 10px;">
            <span style="font-size:12px;font-family:monospace;word-break:break-all;">${id}</span>
            <button class="wp-btn wp-btn-sm wp-btn-main" onclick="copyText('${id.replace(/'/g, '')}')"><i class="fas fa-copy"></i> Copy</button>
        </div>
    `).join('') || '<div style="font-size:12px;color:#9bb0b1;">Žádné identifikátory.</div>';

    const pLogs = (state.logs || []).filter(l => l.playerId === p.id || l.playerName === p.name);
    document.getElementById('wpm-logs').innerHTML = pLogs.map(l => `
        <div class="wp-row" style="padding:6px 10px;">
            <div><span class="wp-badge wp-badge-${l.mode}">${l.mode}</span> <strong>${l.detectionLabel || l.detection}</strong> <span style="font-size:11px;color:#9bb0b1;">${l.details || ''}</span></div>
        </div>
    `).join('') || '<div style="font-size:12px;color:#9bb0b1;">Žádné záznamy.</div>';

    document.getElementById('wp-player-modal').classList.add('open');
};

document.getElementById('wpm-close').addEventListener('click', () => {
    document.getElementById('wp-player-modal').classList.remove('open');
});

let wpPendingAction = null;

window.openActionModal = (action, playerId, playerName) => {
    wpPendingAction = { action, playerId, playerName };
    const labels = { warn: 'Varovat hráče', kick: 'Vyhodit hráče (Kick)', ban: 'Zabanovat hráče (Ban)' };
    document.getElementById('wp-modal-title').textContent = labels[action] || 'Akce';
    document.getElementById('wp-modal-sub').textContent = `Hráč: ${playerName} (ID ${playerId}) — Zadej důvod:`;
    document.getElementById('wp-modal-input').value = '';
    document.getElementById('wp-reason-modal').classList.add('open');
    setTimeout(() => document.getElementById('wp-modal-input').focus(), 50);
};

document.getElementById('wp-modal-cancel').addEventListener('click', () => {
    document.getElementById('wp-reason-modal').classList.remove('open');
    wpPendingAction = null;
});

document.getElementById('wp-modal-confirm').addEventListener('click', async () => {
    if (!wpPendingAction) return;
    const reason = document.getElementById('wp-modal-input').value.trim() || `WebPanel ${wpPendingAction.action}`;
    const { action, playerId, playerName } = wpPendingAction;
    document.getElementById('wp-reason-modal').classList.remove('open');
    wpPendingAction = null;
    if (mode === 'demo') return alert(`[DEMO] ${action.toUpperCase()} -> ${playerName}: ${reason}`);
    const res = await apiFetch('/api/action', 'POST', { action, playerId, reason });
    if (res.data) state = res.data;
    render();
});

window.unban = async (banId) => {
    if (mode === 'demo') {
        state.bans = state.bans.filter(b => b.id !== banId);
        return render();
    }
    const res = await apiFetch('/api/action', 'POST', { action: 'unban', banId });
    if (res.data) state = res.data;
    render();
};

window.removeTx = async (identifier) => {
    if (mode === 'demo') {
        state.txWhitelist.identifiers = state.txWhitelist.identifiers.filter(x => x !== identifier);
        return render();
    }
    const res = await apiFetch('/api/action', 'POST', { action: 'tx_remove', identifier });
    if (res.data) state = res.data;
    render();
};

function drawReplay(frames, idx) {
    const c = document.getElementById('wp-replay-canvas');
    const ctx = c.getContext('2d');
    ctx.clearRect(0, 0, c.width, c.height);
    if (!frames.length) return;
    const xs = frames.map(f => f.x), ys = frames.map(f => f.y);
    const minX = Math.min(...xs) - 10, maxX = Math.max(...xs) + 10;
    const minY = Math.min(...ys) - 10, maxY = Math.max(...ys) + 10;
    const mx = x => 30 + ((x - minX) / Math.max(1, maxX - minX)) * (c.width - 60);
    const my = y => 25 + ((y - minY) / Math.max(1, maxY - minY)) * (c.height - 50);

    ctx.strokeStyle = '#128f8b';
    ctx.lineWidth = 2.5;
    ctx.beginPath();
    frames.forEach((f, i) => i === 0 ? ctx.moveTo(mx(f.x), my(f.y)) : ctx.lineTo(mx(f.x), my(f.y)));
    ctx.stroke();

    const cur = frames[idx] || frames[frames.length - 1];
    ctx.fillStyle = '#2EE8DD';
    ctx.beginPath();
    ctx.arc(mx(cur.x), my(cur.y), 6, 0, Math.PI * 2);
    ctx.fill();
    document.getElementById('wp-replay-info').textContent = `Frame ${idx + 1}/${frames.length} • HP:${cur.hp} SPD:${cur.spd}m/s`;
}

let wpReplayTimer = null;

window.openReplay = (idx) => {
    const l = state.logs[idx];
    if (!l) return;
    if (wpReplayTimer) { clearInterval(wpReplayTimer); wpReplayTimer = null; }
    document.querySelector('[data-pane="lookup"]').click();
    replayFrames = l.replay || [];
    document.getElementById('wp-replay-box').style.display = 'block';
    document.getElementById('wp-replay-name').textContent = l.playerName;

    const ssWrap = document.getElementById('wp-ss-wrap');
    const ssImg = document.getElementById('wp-ss-img');
    if (l.screenshotUrl) {
        ssImg.src = l.screenshotUrl;
        ssWrap.style.display = 'block';
    } else {
        ssWrap.style.display = 'none';
    }

    const sl = document.getElementById('wp-replay-slider');
    sl.max = Math.max(0, replayFrames.length - 1);
    sl.value = Math.max(0, replayFrames.length - 1);
    drawReplay(replayFrames, Number(sl.value));
};

document.getElementById('btn-wp-play').addEventListener('click', () => {
    if (wpReplayTimer) {
        clearInterval(wpReplayTimer);
        wpReplayTimer = null;
        document.getElementById('btn-wp-play').innerHTML = '<i class="fas fa-play"></i> Play 10s';
        return;
    }
    if (!replayFrames.length) return;
    const sl = document.getElementById('wp-replay-slider');
    let idx = 0;
    document.getElementById('btn-wp-play').innerHTML = '<i class="fas fa-pause"></i> Pause';
    wpReplayTimer = setInterval(() => {
        sl.value = idx;
        drawReplay(replayFrames, idx);
        idx++;
        if (idx >= replayFrames.length) {
            clearInterval(wpReplayTimer);
            wpReplayTimer = null;
            document.getElementById('btn-wp-play').innerHTML = '<i class="fas fa-play"></i> Play 10s';
        }
    }, 500);
});

document.getElementById('wp-replay-slider').addEventListener('input', e => drawReplay(replayFrames, Number(e.target.value)));

document.querySelectorAll('.wp-nav-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.wp-nav-btn').forEach(b => b.classList.remove('active'));
        document.querySelectorAll('.wp-pane').forEach(p => p.classList.remove('active'));
        btn.classList.add('active');
        document.getElementById(`pane-${btn.dataset.pane}`).classList.add('active');
    });
});

document.getElementById('btn-connect').addEventListener('click', () => {
    serverUrl = document.getElementById('srv-url').value.trim();
    apiKey = document.getElementById('srv-key').value.trim();
    localStorage.setItem('nebulac_url', serverUrl);
    localStorage.setItem('nebulac_key', apiKey);
    mode = 'live';
    if (serverUrl && apiKey && loggedUser) {
    mode = 'live';
    showDashboard(loggedUser);
    syncState();
    startLivePolling();
}
    startLivePolling();
});

document.getElementById('btn-demo').addEventListener('click', () => {
    mode = 'demo';
    if (liveTimer) clearInterval(liveTimer);
    state = structuredClone(DEMO);
    if (serverUrl && apiKey && loggedUser) {
    mode = 'live';
    showDashboard(loggedUser);
    syncState();
    startLivePolling();
}
});

document.getElementById('btn-sync').addEventListener('click', syncState);

document.getElementById('btn-save-dets').addEventListener('click', async () => {
    if (mode === 'demo') return alert('[DEMO] Settings saved locally.');
    const res = await apiFetch('/api/settings', 'POST', { detections: state.detections, txWhitelist: state.txWhitelist });
    if (res.data) state = res.data;
    render();
});

document.getElementById('wp-tx-toggle').addEventListener('change', async (e) => {
    state.txWhitelist.enabled = e.target.checked;
    if (mode === 'live') await apiFetch('/api/settings', 'POST', { txWhitelist: state.txWhitelist });
    render();
});

document.getElementById('btn-wp-tx-add').addEventListener('click', async () => {
    const val = document.getElementById('wp-tx-input').value.trim();
    if (!val) return;
    if (mode === 'demo') {
        state.txWhitelist.identifiers.push(val);
        document.getElementById('wp-tx-input').value = '';
        return render();
    }
    const res = await apiFetch('/api/action', 'POST', { action: 'tx_add', identifier: val });
    if (res.data) state = res.data;
    document.getElementById('wp-tx-input').value = '';
    render();
});

document.getElementById('btn-wp-lookup').addEventListener('click', () => {
    const q = document.getElementById('wp-lookup-q').value.trim().toLowerCase();
    const players = (state.players || []).filter(p => p.name.toLowerCase().includes(q) || String(p.id) === q || (p.identifiers || []).some(i => i.toLowerCase().includes(q)));
    document.getElementById('wp-lookup-res').innerHTML = players.map(p => `
        <div class="wp-row">
            <div><strong>${p.name}</strong> (ID ${p.id})<div style="font-size:11px;color:#9bb0b1;">${(p.identifiers || []).join(' • ')}</div></div>
        </div>
    `).join('') || '<div style="font-size:12px;color:#9bb0b1;">No matching players found.</div>';
});

if (serverUrl && apiKey && loggedUser) {
    mode = 'live';
    showDashboard(loggedUser);
    syncState();
    startLivePolling();
}
