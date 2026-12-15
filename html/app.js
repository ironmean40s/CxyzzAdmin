const app = document.querySelector('#app');
let modalAction = null;
let selectedPlayerId = null;
let selectedBanMinutes = 360;
let state = { players: [], cachedPlayers: [], reports: [], dutyStaff: [], bans: [], permissions: {}, staff: {}, serverStatus: {}, page: 'dashboard', reportFilter: 'active', selectedBan: null };
const post = (name, data = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) }).catch(() => null);
const esc = v => String(v ?? '').replace(/[&<>'"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#39;', '"': '&quot;' }[c]));
const perm = n => !!state.permissions[n.replaceAll('.', '_')];
const duration = s => { s = Math.max(0, Math.floor(s || 0)); return `${String(Math.floor(s / 3600)).padStart(2, '0')}h ${String(Math.floor(s % 3600 / 60)).padStart(2, '0')}m ${String(s % 60).padStart(2, '0')}s`; };
const avatar = p => `<div class="avatar fallback cfx-fallback" aria-label="${esc(p.name || 'Player')}">${esc((p.name || '?')[0].toUpperCase())}</div>`;
window.addEventListener('message', e => { const m = e.data; if (m.action === 'open') {
    state = { ...state, ...m.data };
    app.classList.remove('hidden');
    setupAccess();
    if (state.page === 'management' && !perm('management.view'))
        goPage('dashboard');
    render();
    if (m.data.returnPlayerId) {
        goPage('players');
        if (state.players.some(p => Number(p.id) === Number(m.data.returnPlayerId)))
            openPlayer(m.data.returnPlayerId);
        else {
            selectedPlayerId = null;
            document.querySelector('#playerModal').classList.add('hidden');
        }
    }
} if (m.action === 'updateData') {
    Object.assign(state, m.data);
    render();
    if (selectedPlayerId && !document.querySelector('#playerModal').classList.contains('hidden'))
        renderPlayerModal();
} if (m.action === 'syncData') {
    Object.assign(state, m.data);
    render();
    if (selectedPlayerId && !document.querySelector('#playerModal').classList.contains('hidden'))
        renderPlayerModal();
} if (m.action === 'forceClose') {
    app.classList.add('hidden');
} if (m.action === 'warning')
    showStaffWarning(m.data || {}); if (m.action === 'warningHold')
    warningHold(!!m.holding); if (m.action === 'cleanupResult')
    renderCleanupResult(m.data || {}); if (m.action === 'offlineBanResult')
    renderOfflineBanResult(m.data || {}); if (m.action === 'notification')
    showNotification(m.data?.title || 'CxyzzAdmin', m.data?.message || '', m.data?.kind); if (m.action === 'reportCallAlert')
    showReportCallAlert(m.data || {}); if (m.action === 'punishmentsCleared')
    handlePunishmentsCleared(m.data || {}); });
document.querySelector('#close').onclick = () => { app.classList.add('hidden'); post('close'); };
document.querySelector('#refresh').onclick = () => post('refresh');
document.addEventListener('keydown', e => { if (e.key === 'Escape') {
    if (!document.querySelector('#appearance').classList.contains('hidden'))
        document.querySelector('#appearance').classList.add('hidden');
    else if (!document.querySelector('#modal').classList.contains('hidden'))
        document.querySelector('#modalCancel').click();
    else if (!document.querySelector('#punishmentModal').classList.contains('hidden'))
        document.querySelector('#punishmentClose').click();
    else if (!document.querySelector('#identifierModal').classList.contains('hidden'))
        closeDetail('identifierModal');
    else if (!document.querySelector('#playerModal').classList.contains('hidden'))
        document.querySelector('#playerModal').classList.add('hidden');
    else {
        app.classList.add('hidden');
        post('close');
    }
} });
document.addEventListener('contextmenu', e => e.preventDefault());
document.querySelectorAll('.nav').forEach(b => b.onclick = () => goPage(b.dataset.page));
document.querySelectorAll('.tab').forEach(b => b.onclick = () => { state.reportFilter = b.dataset.filter; document.querySelectorAll('.tab').forEach(x => x.classList.toggle('active', x === b)); renderReports(); });
document.querySelector('#search').oninput = renderPlayers;
document.querySelector('#banSearch').oninput = renderBans;
document.querySelector('#cachedSearch').oninput = renderCached;
function setupAccess() { document.querySelector('#banNav').classList.toggle('hidden', !perm('banlist.view')); document.querySelector('#cachedNav').classList.toggle('hidden', !perm('cachedplayers.view')); document.querySelector('#managementNav').classList.toggle('hidden', !perm('management.view')); }
function goPage(p) { if (p === 'management' && !perm('management.view'))
    p = 'dashboard'; state.page = p; document.querySelectorAll('.page').forEach(x => x.classList.add('hidden')); document.querySelector(`#${p}Page`).classList.remove('hidden'); document.querySelectorAll('.nav').forEach(x => x.classList.toggle('active', x.dataset.page === p)); if (p === 'bans')
    post('requestBans'); if (p === 'management')
    post('requestPerformance'); render(); }
function render() { document.querySelector('#statStaff').previousElementSibling.textContent = state.requireDuty === false ? 'ACTIVE STAFF' : 'ON-DUTY STAFF'; document.querySelector('#statPlayers').textContent = state.players.length; document.querySelector('#statReports').textContent = state.reports.filter(r => r.status !== 'closed').length; document.querySelector('#statStaff').textContent = state.dutyStaff.length; renderDashboard(); renderPlayers(); renderCached(); renderReports(); renderBans(); renderMonitor(); }
function renderDashboard() { const ss = state.serverStatus || {}; const open = state.reports.filter(r => r.status !== 'closed'); document.querySelector('#serverUptime').textContent = duration(ss.uptime || 0); document.querySelector('#serverResolvedReports').textContent = `${state.reports.filter(r => r.status === 'closed').length} closed`; document.querySelector('#serverReports').textContent = `${open.length} open`; document.querySelector('#serverCoverage').textContent = `${state.dutyStaff.length} ${state.requireDuty === false ? 'Active' : 'On Duty'}`; }
function renderPlayers() { const q = document.querySelector('#search').value.toLowerCase(); const rows = state.players.filter(p => `${p.id} ${p.name}`.toLowerCase().includes(q)); document.querySelector('#onlineCount').textContent = state.players.length; document.querySelector('#playerList').className = 'player-list-horizontal'; document.querySelector('#playerList').innerHTML = rows.map(p => `<div class="player-row-wide" data-id="${p.id}"><div class="wide-main"><strong>${esc(p.name)} <span class="muted">(#${p.id})</span></strong><span>Ping ${p.ping}ms</span></div><div class="wide-badges"><span class="status ${p.activeStaff ? 'good' : ''}">${p.onDuty ? 'STAFF DUTY' : p.activeStaff ? 'STAFF' : 'ONLINE'}</span></div></div>`).join('') || '<div class="ban-empty-message">No players found.</div>'; document.querySelectorAll('.player-row-wide[data-id]').forEach(el => el.onclick = () => openPlayer(Number(el.dataset.id))); }
function cachedLastSeen(leftAt) { const minutes = Math.max(0, Math.floor((Date.now() / 1000 - Number(leftAt)) / 60)); return !Number.isFinite(minutes) ? "Unknown" : minutes === 0 ? "Just Now" : minutes === 1 ? "1 Minute Ago" : `${minutes} Minutes Ago`; }
function renderCached() { if (!perm('cachedplayers.view'))
    return; const q = (document.querySelector('#cachedSearch')?.value || '').toLowerCase(); const rows = (state.cachedPlayers || []).filter(p => JSON.stringify(p).toLowerCase().includes(q)); document.querySelector('#cachedBadge').textContent = state.cachedPlayers.length; document.querySelector('#cachedCount').textContent = `${state.cachedPlayers.length} cached · Refreshes every 30 minutes`; document.querySelector('#cachedList').innerHTML = rows.map(p => `<div class="player-row-wide cached-row" data-cache="${esc(p.cacheKey)}"><div class="wide-main"><strong>${esc(p.name)} (#${esc(p.lastServerId)})</strong><span>Last Seen・${cachedLastSeen(p.leftAt)}</span></div><div class="wide-badges"><span class="status ${p.banned ? 'warn' : 'warn'}">${p.banned ? 'BANNED' : 'OFFLINE'}</span></div></div>`).join('') || `<div class="ban-empty-message">${q ? 'No matching cached players' : 'No cached players'}</div>`; document.querySelectorAll('[data-cache]').forEach(el => el.onclick = () => openCached(el.dataset.cache)); }
function openCached(key) { const p = state.cachedPlayers.find(x => x.cacheKey === key); if (!p)
    return; document.querySelector('#playerModalTitle').textContent = `${p.name}`; document.querySelector('#playerModalBody').innerHTML = `<div class="details cached-details"><div class="detail"><small>Last Server ID</small>${p.lastServerId}</div><div class="detail"><small>Disconnected</small>${new Date(p.leftAt * 1000).toLocaleString()}</div></div><button id="showIdentifiers" class="section-button cached-ident"><span aria-hidden="true"  class="png-icon cached-id-icon" style="--icon-image:url(icons/id.png)"></span><span><b>Stored Identifiers</b><small>Discord, FiveM, Steam and Rockstar license</small></span></button><div class="actions cached-actions">${perm('cachedplayers.ban') ? `${perm('player.ban.temporary') ? `<button class="action red" id="offlineTemp"><span class="action-symbol">${staffIcon('banTemporary')}</span>Temporary Ban</button>` : ''}${perm('player.ban.permanent') ? `<button class="action red" id="offlinePerm"><span class="action-symbol">${staffIcon('banPermanent')}</span>Permanent Ban</button>` : ''}` : ''}</div>`; document.querySelector('#playerModal').classList.remove('hidden'); syncPanels(); document.querySelector('#showIdentifiers').onclick = () => showIdentifiers(p); const temp = document.querySelector('#offlineTemp'), permBtn = document.querySelector('#offlinePerm'); if (temp)
    temp.onclick = () => openOfflineBan(p, false); if (permBtn)
    permBtn.onclick = () => openOfflineBan(p, true); }
function punishmentNeedsReason() { return ['warn', 'kick', 'banTemporary', 'banPermanent', 'offlineBan'].includes(modalAction?.action); }
function updateReasonRequirement() { const input = document.querySelector('#modalReason'); const required = punishmentNeedsReason(); input.required = required; document.querySelector('#modalConfirm').disabled = required && !input.value.trim(); }
document.querySelector('#modalReason').addEventListener('input', updateReasonRequirement);
function openOfflineBan(p, permanent) { modalAction = { action: 'offlineBan', cacheKey: p.cacheKey, permanent }; document.querySelector('#modalTitle').textContent = `${permanent ? 'Permanent' : 'Temporary'} Ban`; document.querySelector('#modalText').textContent = 'This ban uses the identifiers saved when the player disconnected.'; document.querySelector('#modalReason').classList.remove('hidden'); document.querySelector('#modalReason').value = ''; updateReasonRequirement(); document.querySelector('#modalMinutes').classList.toggle('hidden', permanent); selectBanPreset(120); document.querySelector('#modal').classList.remove('hidden'); }
const actions = [['spectate', 'Spectate', 'player.spectate', ''], ['vehicle', 'Enter Vehicle', 'player.teleport.vehicle', ''], ['heal', 'Heal', 'player.heal', ''], ['teleportTo', 'Teleport To Player', 'player.teleport.to', ''], ['bring', 'Bring Player', 'player.teleport.bring', ''], ['freeze', 'Freeze', 'player.freeze', ''], ['mute', 'Mute', 'player.mute', ''], ['warn', 'Warn', 'player.warn', 'red'], ['kick', 'Kick', 'player.kick', 'red'], ['banTemporary', 'Temporary Ban', 'player.ban.temporary', 'red'], ['banPermanent', 'Permanent Ban', 'player.ban.permanent', 'red']];
function openPlayer(id) { selectedPlayerId = Number(id); renderPlayerModal(); document.querySelector('#playerModal').classList.remove('hidden'); syncPanels(); }
function renderPlayerModal() { const p = state.players.find(x => x.id === selectedPlayerId); if (!p) {
    selectedPlayerId = null;
    document.querySelector('#playerModal').classList.add('hidden');
    return;
} const history = (p.punishmentHistory || []).slice().sort((a, b) => (b.timestamp || 0) - (a.timestamp || 0)); document.querySelector('#playerModalTitle').textContent = `${p.name} (#${p.id})`; document.querySelector('#playerModalBody').innerHTML = `<div class="profile-head"><div><span class="status good">ONLINE</span></div></div><div class="details"><div class="detail"><small>Ping</small>${p.ping} ms</div><div class="detail"><small>Staff Duty</small>${p.onDuty ? 'On Duty' : 'Off Duty'}</div></div>${perm('player.identifiers') ? `<button id="showIdentifiers" class="section-button"><span><b>Identifiers</b></span><span>Open</span></button>` : ''}<button id="showPunishments" class="section-button"><span><b>Punishment History</b></span><span>Open</span></button><div class="actions">${actions.filter(a => perm(a[2])).map(a => { const active = (a[0] === 'freeze' && p.frozen) || (a[0] === 'mute' && p.muted); const label = a[0] === 'freeze' ? (p.frozen ? 'Unfreeze' : 'Freeze') : a[0] === 'mute' ? (p.muted ? 'Unmute' : 'Mute') : a[1]; return `<button class="action ${a[3]} ${active ? 'active-toggle' : ''}" data-action="${a[0]}"><span class="action-symbol">${staffIcon(a[0])}</span><span class="action-label">${label}</span></button>`; }).join('') || '<p class="muted">No available actions for your role.</p>'}</div>`; groupStaffActions(); document.querySelector('#playerModalBody').querySelectorAll('.action').forEach(b => b.onclick = () => openAction(b.dataset.action, p, b)); const ib = document.querySelector('#showIdentifiers'); if (ib)
    ib.onclick = () => showIdentifiers(p); const pb = document.querySelector('#showPunishments'); if (pb)
    pb.onclick = () => showPunishmentHistory(p, history); }
document.querySelector('#playerModalClose').onclick = () => { selectedPlayerId = null; document.querySelector('#playerModal').classList.add('hidden'); };
function copyIdentifier(value, button) { if (!value || value === 'Not linked')
    return; const done = () => { button.classList.add('copied'); button.setAttribute('aria-label', 'Copied'); setTimeout(() => { button.classList.remove('copied'); button.setAttribute('aria-label', 'Copy identifier'); }, 1200); }; if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(value).then(done).catch(() => fallbackCopy(value, done));
}
else
    fallbackCopy(value, done); }
function fallbackCopy(value, done) { const area = document.createElement('textarea'); area.value = value; area.style.position = 'fixed'; area.style.opacity = '0'; document.body.appendChild(area); area.select(); try {
    if (document.execCommand('copy'))
        done();
}
catch (_) { } area.remove(); }
function showPunishmentHistory(p, history) { hideProfileForDetail(); document.querySelector('#punishmentTitle').textContent = `${p.name}${p.id != null ? ` (#${p.id})` : ''} — Punishment History`; const list = document.querySelector('#punishmentList'); list.innerHTML = `<div class="history-summary"><div><small>RECORDED ACTIONS</small><strong>${history.length}</strong></div><div><small>LATEST RECORD</small><strong>${history.length ? esc(/^warn(?:ing)?$/i.test(history[0].type || '') ? 'Warning' : history[0].type || 'Punishment') : 'None'}</strong></div></div>` + (history.length ? history.map(h => `<article class="history-entry"><div class="record-pill"><div class="record-heading"><div class="record-description"><span class="punishment-type-badge">Punishment: <strong>${esc(/^warn(?:ing)?$/i.test(h.type || '') ? 'Warning' : h.type || 'Punishment')}</strong></span> <span class="record-inline-reason">(Reason: ${esc(h.reason || 'No reason provided')})</span></div><time>${h.timestamp ? esc(new Date(h.timestamp * 1000).toLocaleString()) : 'Unknown date'}</time></div><div class="record-staff">By: ${esc(String(h.staff || 'Unknown').replace(/\s*\[ID:\s*[^\]]+\]\s*$/i, ''))}</div></div></article>`).join('') : '<div class="empty-history">No recorded punishments.</div>') + (perm('punishments.clear') ? '<div class="punishment-clear-wrap"><button id="clearPunishments" class="action red full">Clear All Punishments</button></div>' : ''); document.querySelector('#punishmentModal').classList.remove('hidden'); const clear = document.querySelector('#clearPunishments'); if (clear)
    clear.onclick = () => { if (clear.disabled)
        return; if (clear.dataset.armed !== 'yes') {
        clear.dataset.armed = 'yes';
        clear.textContent = 'Confirm permanent clear';
        setTimeout(() => { if (!clear.disabled) {
            clear.dataset.armed = '';
            clear.textContent = 'Clear All Punishments';
        } }, 5000);
        return;
    } clear.disabled = true; clear.textContent = 'Clearing...'; post('clearPunishments', { targetId: p.id }); }; }
function handlePunishmentsCleared(data) { const clear = document.querySelector('#clearPunishments'); if (data.ok) {
    const player = state.players.find(x => Number(x.id) === Number(data.targetId));
    if (player)
        player.punishmentHistory = [];
    const list = document.querySelector('#punishmentList');
    if (list && Number(selectedPlayerId) === Number(data.targetId) && !document.querySelector('#punishmentModal').classList.contains('hidden'))
        list.innerHTML = '<div class="history-summary"><div><small>RECORDED ACTIONS</small><strong>0</strong></div><div><small>LATEST RECORD</small><strong>None</strong></div></div><div class="empty-history">No recorded punishments.</div>';
    if (selectedPlayerId)
        renderPlayerModal();
}
else if (clear) {
    clear.disabled = false;
    clear.textContent = 'Clear All Punishments';
} }
function showIdentifiers(p) { hideProfileForDetail(); document.querySelector('#identifierTitle').textContent = `${p.name}${p.id != null ? ` (#${p.id})` : ''} — Identifiers`; const ids = p.identifiers || {}; const labels = { discord: 'Discord ID', fivem: 'FiveM ID', steam: 'Steam ID', license: 'Rockstar License' }; document.querySelector('#identifierGrid').innerHTML = Object.keys(labels).map(k => { const value = ids[k] || 'Not linked'; return `<div class="identifier-item"><button class="copy-identifier" data-copy="${esc(value)}" aria-label="Copy identifier"><span aria-hidden="true"  class="png-icon " style="--icon-image:url(icons/copy.png)"></span></button><small>${labels[k]}</small><code>${esc(value)}</code></div>`; }).join(''); document.querySelector('#identifierGrid').querySelectorAll('[data-copy]').forEach(button => button.onclick = () => copyIdentifier(button.dataset.copy, button)); document.querySelector('#identifierModal').classList.remove('hidden'); }
document.querySelector('#identifierClose').onclick = () => closeDetail('identifierModal');
document.querySelector('#punishmentClose').onclick = () => closeDetail('punishmentModal');
function openAction(action, p, button) { if (['freeze', 'mute', 'spectate', 'teleportTo', 'bring', 'vehicle', 'heal'].includes(action)) {
    if (action === 'freeze' || action === 'mute') {
        const key = action === 'freeze' ? 'frozen' : 'muted';
        p[key] = !p[key];
        if (button) {
            button.classList.toggle('active-toggle', p[key]);
            (button.querySelector('.action-label') || button).textContent = p[key] ? (action === 'freeze' ? 'Unfreeze' : 'Unmute') : (action === 'freeze' ? 'Freeze' : 'Mute');
        }
    }
    post('action', { action, targetId: p.id });
    return;
} modalAction = { action, targetId: p.id }; document.querySelector('#modalTitle').textContent = `${actions.find(a => a[0] === action)?.[1] || action}: ${p.name}`; document.querySelector('#modalText').textContent = 'Provide a clear reason. This action is logged to Discord.'; document.querySelector('#modalReason').classList.remove('hidden'); document.querySelector('#modalReason').value = ''; updateReasonRequirement(); document.querySelector('#modalMinutes').classList.toggle('hidden', action !== 'banTemporary'); selectBanPreset(120); document.querySelector('#modal').classList.remove('hidden'); }
const banDuration = document.querySelector('#banDuration'), banAmount = document.querySelector('#banAmount'), banUnit = document.querySelector('#banUnit'), banCustom = document.querySelector('#banCustom');
function updateBanDuration() { const custom = banDuration.value === 'custom'; banCustom.classList.toggle('hidden', !custom); banAmount.max = banUnit.selectedOptions[0].dataset.max; selectedBanMinutes = custom ? Number(banAmount.value) * Number(banUnit.value) : Number(banDuration.value); }
function selectBanPreset(minutes) { banDuration.value = String(minutes); banAmount.value = '1'; banUnit.value = '60'; updateBanDuration(); }
banDuration.onchange = banUnit.onchange = banAmount.oninput = updateBanDuration;
document.querySelectorAll('[data-cleanup]').forEach(button => button.onclick = () => { const type = button.dataset.cleanup; const labels = { cars: 'Clear All Cars', props: 'Clear All Props', peds: 'Clear All Peds' }; modalAction = { action: 'serverCleanup', cleanupType: type }; document.querySelector('#modalTitle').textContent = labels[type]; document.querySelector('#modalText').textContent = 'This will remove matching world entities for every player. This action cannot be undone.'; document.querySelector('#modalReason').value = 'Server cleanup'; updateReasonRequirement(); document.querySelector('#modalReason').classList.add('hidden'); document.querySelector('#modalMinutes').classList.add('hidden'); document.querySelector('#modal').classList.remove('hidden'); });
function setCleanupBusy(busy) { document.querySelectorAll('[data-cleanup]').forEach(b => b.disabled = busy); }
function renderOfflineBanResult(data = {}) { const box = document.querySelector('#cleanupResult'); if (!box)
    return; box.innerHTML = `<span class="status ${data.ok ? 'good' : 'warn'}">${data.ok ? 'BAN CREATED' : 'BAN FAILED'}</span><div><strong>${esc(data.message || 'Offline ban finished')}</strong>${data.banId ? `<p>Ban ID: ${esc(data.banId)}</p>` : ''}</div>`; }
function renderCleanupResult(data = {}) { const box = document.querySelector('#cleanupResult'); if (!box)
    return; setCleanupBusy(false); box.classList.remove('hidden'); box.innerHTML = `<span class="status ${data.ok ? 'good' : 'warn'}">${data.ok ? 'COMPLETE' : 'FAILED'}</span><div><strong>${esc(data.message || 'Cleanup finished')}</strong><p>${data.count ?? 0} entities removed${data.type ? ` • ${esc(data.type)}` : ''}</p></div>`; }
document.querySelector('#modalCancel').onclick = () => document.querySelector('#modal').classList.add('hidden');
document.querySelector('#modalConfirm').onclick = () => { if (!modalAction)
    return; if (punishmentNeedsReason() && !document.querySelector('#modalReason').value.trim()) {
    updateReasonRequirement();
    return;
} if (!document.querySelector('#modalMinutes').classList.contains('hidden')) {
    updateBanDuration();
    if (!Number.isInteger(selectedBanMinutes) || selectedBanMinutes < 1 || selectedBanMinutes > 43200 || (banDuration.value === 'custom' && (!banAmount.checkValidity() || !Number.isInteger(Number(banAmount.value))))) {
        banAmount.reportValidity();
        return;
    }
} if (modalAction.action === 'serverCleanup') {
    setCleanupBusy(true);
    post('serverCleanup', { type: modalAction.cleanupType });
}
else if (modalAction.action === 'offlineBan')
    post('offlineBan', { cacheKey: modalAction.cacheKey, payload: { reason: document.querySelector('#modalReason').value, minutes: selectedBanMinutes, permanent: modalAction.permanent } });
else
    post('action', { ...modalAction, payload: { reason: document.querySelector('#modalReason').value, minutes: selectedBanMinutes } }); document.querySelector('#modalReason').classList.remove('hidden'); document.querySelector('#modal').classList.add('hidden'); };
function renderReports() { const badge = state.reports.filter(r => r.status !== 'closed').length; document.querySelector('#reportBadge').textContent = badge; let list = state.reports.filter(r => state.reportFilter === 'closed' ? r.status === 'closed' : state.reportFilter === 'mine' ? r.claimedBy === state.staff.id && r.status !== 'closed' : r.status !== 'closed'); document.querySelector('#reportList').innerHTML = list.map(r => `<article class="report-ticket"><div class="report-player"><div><span class="report-number">REPORT #${r.id}</span><div class="report-details"><h3><span class="report-player-label"><b>Player:</b> ${esc(r.playerName)} <small>(#${r.playerId})</small></span></h3><p><b>Reason:</b> ${esc(r.reason)}</p></div><div class="report-meta"><span class="report-state ${r.status === 'closed' ? 'closed' : r.status === 'claimed' ? 'claimed' : 'open'}">${r.status.toUpperCase()}</span>${r.claimedByName ? `<span>Claimed by ${esc(r.claimedByName)}</span>` : ''}</div></div></div><div class="report-actions">${r.status === 'open' && perm('reports.claim') ? `<button data-claim="${r.id}">Claim</button>` : ''}${r.status !== 'closed' ? `<button class="ghost" data-player="${r.playerId}">Profile</button>` : ''}${r.status !== 'closed' && perm('reports.close') ? `<button class="ghost danger" data-close-report="${r.id}">Close</button>` : ''}</div></article>`).join('') || '<div class="empty-state">No reports in this view.</div>'; document.querySelectorAll('[data-claim]').forEach(b => b.onclick = () => post('claimReport', { reportId: Number(b.dataset.claim) })); document.querySelectorAll('[data-close-report]').forEach(b => b.onclick = () => post('closeReport', { reportId: Number(b.dataset.closeReport), note: 'Processed' })); document.querySelectorAll('[data-player]').forEach(b => b.onclick = () => openPlayer(Number(b.dataset.player))); }
function renderBans() { if (!perm('banlist.view'))
    return; const q = (document.querySelector('#banSearch')?.value || '').toLowerCase(); const rows = (state.bans || []).filter(b => JSON.stringify(b).toLowerCase().includes(q)); document.querySelector('#banBadge').textContent = state.bans.length; document.querySelector('#banCount').textContent = `${state.bans.length} bans`; const layout = document.querySelector('#bansPage .layout'); layout.classList.toggle('ban-empty', !rows.length); if (!rows.some(b => b.id === state.selectedBan))
    state.selectedBan = rows[0]?.id ?? null; document.querySelector('#banList').innerHTML = rows.map(b => `<div class="player-row ${state.selectedBan === b.id ? 'selected' : ''}" data-ban="${esc(b.id)}"><div class="row-top"><strong>${esc(b.name)}</strong><span class="status ${b.expiresAt === 0 ? 'warn' : 'good'}">${b.expiresAt === 0 ? 'PERMANENT' : 'TEMPORARY'}</span></div><div class="muted">${esc(b.id)} • ${esc(b.reason)}</div></div>`).join('') || `<div class="ban-empty-message">${q ? 'No matching bans' : 'No bans'}</div>`; document.querySelectorAll('[data-ban]').forEach(el => el.onclick = () => { state.selectedBan = el.dataset.ban; renderBans(); renderBanPanel(); }); renderBanPanel(); }
function renderBanPanel() { const b = state.bans.find(x => x.id === state.selectedBan), box = document.querySelector('#banPanel'); if (!b) {
    box.className = 'panel empty';
    box.innerHTML = '';
    return;
} box.className = 'panel'; box.innerHTML = `<p class="eyebrow">BAN RECORD</p><h2>${esc(b.name)}</h2><span class="status ${b.expiresAt === 0 ? 'warn' : 'good'}">${b.expiresAt === 0 ? 'PERMANENT BAN' : 'TEMPORARY BAN'}</span><div class="details one"><div class="detail"><small>Ban ID</small><code>${esc(b.id)}</code></div><div class="detail"><small>Reason</small>${esc(b.reason)}</div><div class="detail"><small>Banned By</small>${esc(b.bannedBy)}</div><div class="detail"><small>Created</small>${new Date(b.createdAt * 1000).toLocaleString()}</div><div class="detail"><small>Expires</small>${b.expiresAt === 0 ? 'Never' : new Date(b.expiresAt * 1000).toLocaleString()}</div></div><button id="banIdentifiers" class="section-button"><span><b>Stored Identifiers</b><small>Discord, FiveM, Steam and Rockstar license</small></span></button>${perm('banlist.unban') ? '<button id="unbanButton" class="action red full">Revoke Ban</button>' : ''}`; document.querySelector('#banIdentifiers').onclick = () => showIdentifiers({ name: b.name, identifiers: b.identifiers || {} }); const ub = document.querySelector('#unbanButton'); if (ub)
    ub.onclick = () => post('unban', { banId: b.id }); }
setInterval(() => { if (!app.classList.contains('hidden')) {
    const elapsed = Math.floor(Date.now() / 1000) - (state.staff.clockIn || Math.floor(Date.now() / 1000));
    document.querySelector('#statSession').textContent = duration(elapsed).replace(/s$/, '');
    state.dutyStaff.forEach(s => { if (s.clockedIn || state.requireDuty === false)
        s.elapsed++; });
    if (state.serverStatus)
        state.serverStatus.uptime = (state.serverStatus.uptime || 0) + 1;
    if (state.page === 'dashboard')
        renderDashboard();
} }, 1000);
let warningActive = false, warningHeldAt = 0, warningFrame;
function showStaffWarning(data) { const box = document.querySelector('#staffWarning'); document.querySelector('#warningReason').textContent = data.reason || 'No reason provided'; document.querySelector('#warningStaff').textContent = `Warned by: ${data.staff || 'Staff'}`; box.classList.remove('hidden'); warningActive = true; warningHeldAt = 0; document.querySelector('#warningHoldBar').style.width = '0%'; }
function warningHold(holding) { if (!warningActive)
    return; cancelAnimationFrame(warningFrame); if (!holding) {
    warningHeldAt = 0;
    document.querySelector('#warningHoldBar').style.width = '0%';
    return;
} const start = performance.now(); const tick = now => { const pct = Math.min(100, (now - start) / 10000 * 100); document.querySelector('#warningHoldBar').style.width = pct + '%'; if (pct >= 100) {
    document.querySelector('#staffWarning').classList.add('hidden');
    warningActive = false;
    return;
} warningFrame = requestAnimationFrame(tick); }; warningFrame = requestAnimationFrame(tick); }
function showNotification(title, message, kind = 'report') {
    const stack = document.querySelector('#notificationStack');
    const toast = document.createElement('article');
    toast.className = 'cy-toast';
    toast.dataset.shape = prefs.notification;
    toast.dataset.kind = kind;
    toast.innerHTML = '<div class="cy-symbol"><span aria-hidden="true"  class="png-icon " style="--icon-image:url(icons/noti.png)"></span></div><div class="cy-copy"><strong></strong><p></p></div><i class="cy-progress"></i>';
    if (kind === 'dutyOn' || kind === 'dutyOff')
        toast.querySelector('.png-icon').style.setProperty('--icon-image', 'url(icons/notification-' + kind + '.png)');
    toast.querySelector('strong').textContent = title;
    toast.querySelector('p').textContent = message;
    stack.append(toast);
    while (stack.children.length > 4)
        stack.firstElementChild.remove();
    setTimeout(() => { toast.classList.add('leaving'); setTimeout(() => toast.remove(), 200); }, 5000);
}
function showReportCallAlert(data) { showNotification('New report (#' + (data.playerId ?? '?') + ')', (data.playerName || 'Unknown') + ' — ' + (data.reason || 'No reason provided')); }
const defaults = { mode: 'compact', notification: 'bubble', scale: 80, opacity: 96, color: '#a855f7', anchor: 'right', x: null, y: null };
let prefs = { ...defaults };
try {
    prefs = { ...defaults, ...JSON.parse(localStorage.getItem('cxyzzadmin.appearance.v18') || '{}') };
}
catch (e) { }
prefs.scale = 80;
const shell = document.querySelector('.shell'), appearance = document.querySelector('#appearance');
app.appendChild(appearance);
const ui = id => document.getElementById(id);
function saveAppearance() { try {
    localStorage.setItem('cxyzzadmin.appearance.v18', JSON.stringify(prefs));
}
catch (e) { } }
let frame = 0;
function scheduleAppearance() { if (!frame)
    frame = requestAnimationFrame(() => { frame = 0; updateCxyzzAdminScale(); }); }
function updateCxyzzAdminScale() {
    const compact = prefs.mode === 'compact', baseW = compact ? 420 : 960, baseH = compact ? 650 : 640;
    const fit = Math.min(.84, (innerWidth - 24) / baseW, (innerHeight - 24) / baseH);
    const w = Math.round(baseW * fit), h = Math.round(baseH * fit);
    prefs.scale = 80;
    shell.dataset.layout = prefs.mode;
    shell.classList.toggle('compact-mode', compact);
    shell.style.setProperty('--menu-w', w + 'px');
    shell.style.setProperty('--menu-h', h + 'px');
    const marginX = Math.max(12, Math.round(innerWidth * .035)), marginY = Math.max(12, Math.round(innerHeight * .055));
    const anchorX = prefs.anchor === 'left' ? marginX : prefs.anchor === 'center' ? (innerWidth - w) / 2 : innerWidth - w - marginX;
    const savedX = prefs.x == null ? null : prefs.x * (innerWidth / (prefs.viewportWidth || innerWidth));
    const savedY = prefs.y == null ? null : prefs.y * (innerHeight / (prefs.viewportHeight || innerHeight));
    const x = Math.max(12, Math.min(innerWidth - w - 12, savedX ?? (compact ? anchorX : (innerWidth - w) / 2)));
    const y = Math.max(12, Math.min(innerHeight - h - 12, savedY ?? (compact ? marginY : (innerHeight - h) / 2)));
    shell.style.left = Math.round(x) + 'px';
    shell.style.top = Math.round(y) + 'px';
    shell.style.transform = 'none';
    document.documentElement.style.setProperty('--modal-scale', 1);
    document.documentElement.style.setProperty('--accent', /^#[0-9a-f]{6}$/i.test(prefs.color) ? prefs.color : defaults.color);
    document.documentElement.style.setProperty('--surface-opacity', Math.max(.90, Math.min(1, Number(prefs.opacity) / 100)));
    ui('positionSetting').hidden = !compact;
    ui('positionValue').textContent = ({ left: 'Top Left', center: 'Center', right: 'Top Right' })[prefs.anchor] || 'Top Right';
    ui('layoutToggle').title = compact ? 'Expand to Classic Dashboard' : 'Return to Compact Overlay';
    ui('layoutToggle').setAttribute('aria-label', ui('layoutToggle').title);
    ui('layoutIcon').style.setProperty('--icon-image', compact ? 'url(icons/layout-expand.png)' : 'url(icons/layout-collapse.png)');
    ui('uiNotification').value = prefs.notification;
    ui('uiScale').value = prefs.scale;
    ui('uiOpacity').value = prefs.opacity;
    ui('uiColor').value = prefs.color;
    ui('hexReadout').textContent = String(prefs.color).toUpperCase();
    for (const b of document.querySelectorAll('[data-position]'))
        b.setAttribute('aria-pressed', String(b.dataset.position === prefs.anchor));
    ui('scaleValue').textContent = prefs.scale + '%';
    ui('opacityValue').textContent = prefs.opacity + '%';
    appearance.dataset.anchor = prefs.anchor;
    ui('uiOpacity').style.setProperty('--range-fill', ((Number(prefs.opacity) - 90) * 10) + '%');
    for (const b of ui('uiSwatches').children) {
        b.setAttribute('aria-pressed', String(b.style.getPropertyValue('--swatch').toLowerCase() === String(prefs.color).toLowerCase()));
    }
}
const anchors = ['left', 'center', 'right'];
let compactPosition = null;
ui('layoutToggle').onclick = () => { if (prefs.mode === 'compact') {
    compactPosition = { x: prefs.x, y: prefs.y };
    prefs.mode = 'classic';
    prefs.x = prefs.y = null;
}
else {
    prefs.mode = 'compact';
    prefs.x = compactPosition?.x ?? null;
    prefs.y = compactPosition?.y ?? null;
} appearance.classList.add('hidden'); updateCxyzzAdminScale(); saveAppearance(); };
function placeAppearanceAtAnchor() { const w = appearance.offsetWidth || 310, h = appearance.offsetHeight || 400; const marginX = Math.max(12, Math.round(innerWidth * .035)), marginY = Math.max(12, Math.round(innerHeight * .055)); const x = prefs.anchor === 'left' ? marginX : prefs.anchor === 'center' ? (innerWidth - w) / 2 : innerWidth - w - marginX; appearance.style.left = Math.round(Math.max(12, Math.min(innerWidth - w - 12, x))) + 'px'; appearance.style.top = Math.round(Math.max(12, Math.min(innerHeight - h - 12, marginY))) + 'px'; }
function cyclePosition(delta) { prefs.anchor = anchors[(Math.max(0, anchors.indexOf(prefs.anchor)) + delta + 3) % 3]; prefs.x = prefs.y = null; compactPosition = null; updateCxyzzAdminScale(); placeAppearanceAtAnchor(); saveAppearance(); }
ui('positionPrev').onclick = () => cyclePosition(-1);
ui('positionNext').onclick = () => cyclePosition(1);
for (const b of document.querySelectorAll('[data-position]'))
    b.onclick = () => { prefs.anchor = b.dataset.position; prefs.x = prefs.y = null; compactPosition = null; updateCxyzzAdminScale(); placeAppearanceAtAnchor(); saveAppearance(); };
ui('uiSettings').onclick = () => { const r = shell.getBoundingClientRect(); appearance.style.left = Math.round(Math.max(12, Math.min(innerWidth - 322, r.right - 310))) + 'px'; appearance.style.top = Math.round(Math.max(12, Math.min(innerHeight - 420, r.top))) + 'px'; appearance.classList.remove('hidden'); syncPanels(); };
ui('appearanceClose').onclick = () => { appearance.classList.add('hidden'); syncPanels(); };
const appearanceObserver = new MutationObserver(syncPanels);
appearanceObserver.observe(appearance, { attributes: true, attributeFilter: ['class'] });
window.addEventListener('message', e => { if (e.data.action === 'open')
    appearance.classList.add('hidden'); });
for (const [id, key] of [['uiScale', 'scale'], ['uiOpacity', 'opacity'], ['uiColor', 'color'], ['uiNotification', 'notification']])
    ui(id).addEventListener('input', e => { prefs[key] = e.target.value; if (key === 'mode') {
        prefs.x = null;
        prefs.y = null;
    } scheduleAppearance(); });
for (const id of ['uiScale', 'uiOpacity', 'uiColor', 'uiNotification'])
    ui(id).addEventListener('change', saveAppearance);
for (const color of ['#65dfca', '#a855f7', '#38bdf8', '#f472b6', '#fbbf24', '#fb7185']) {
    const b = document.createElement('button');
    b.style.setProperty("--swatch", color);
    b.style.setProperty("background-color", color, "important");
    b.style.setProperty("background-image", "none", "important");
    b.title = color;
    b.setAttribute('aria-label', 'Accent ' + color);
    b.onclick = () => { prefs.color = color; updateCxyzzAdminScale(); saveAppearance(); };
    ui('uiSwatches').append(b);
}
ui('previewNotification').onclick = () => showNotification('New report · ID 2', 'Preview player — Example report');
ui('uiReset').onclick = () => { prefs = { ...defaults }; compactPosition = null; updateCxyzzAdminScale(); placeAppearanceAtAnchor(); saveAppearance(); };
let drag = null;
const handle = shell;
handle.addEventListener('pointerdown', e => { if (e.button !== 0 || e.target.closest('button,input,select,textarea,a,.player-row-wide,.report-ticket,.appearance'))
    return; const r = shell.getBoundingClientRect(); const edge = Math.min(e.clientX - r.left, r.right - e.clientX, e.clientY - r.top, r.bottom - e.clientY) < 12; if (!edge && !e.target.closest('header,.brand,.workspace-top'))
    return; drag = { dx: e.clientX - r.left, dy: e.clientY - r.top }; handle.setPointerCapture(e.pointerId); e.preventDefault(); });
handle.addEventListener('pointermove', e => { if (!drag)
    return; prefs.x = e.clientX - drag.dx; prefs.y = e.clientY - drag.dy; prefs.viewportWidth = innerWidth; prefs.viewportHeight = innerHeight; scheduleAppearance(); });
for (const event of ['pointerup', 'pointercancel', 'lostpointercapture'])
    handle.addEventListener(event, () => { if (drag) {
        updateCxyzzAdminScale();
        const r = shell.getBoundingClientRect();
        prefs.x = r.left;
        prefs.y = r.top;
        prefs.viewportWidth = innerWidth;
        prefs.viewportHeight = innerHeight;
        drag = null;
        saveAppearance();
    } });
window.addEventListener('resize', () => {
    updateCxyzzAdminScale();
    for (const el of document.querySelectorAll('.modal-card, #appearance')) {
        if (!el.style.left || el.closest('.hidden')) continue;
        const rect = el.getBoundingClientRect();
        el.style.left = Math.round(Math.max(0, Math.min(innerWidth - rect.width, rect.left))) + 'px';
        el.style.top = Math.round(Math.max(0, Math.min(innerHeight - rect.height, rect.top))) + 'px';
    }
});
updateCxyzzAdminScale();
function groupStaffActions() { const root = document.querySelector('#playerModalBody .actions'); if (!root)
    return; const groups = [['Observation', ['spectate']], ['Movement', ['teleportTo', 'bring', 'vehicle']], ['Player control', ['freeze', 'mute', 'heal']], ['Moderation', ['warn', 'kick', 'banTemporary', 'banPermanent']]]; const buttons = [...root.querySelectorAll('[data-action]')]; if (!buttons.length)
    return; root.classList.add('grouped-actions'); for (const [label, keys] of groups) {
    const matches = buttons.filter(b => keys.includes(b.dataset.action));
    if (!matches.length)
        continue;
    const section = document.createElement('section');
    section.className = 'action-group';
    const title = document.createElement('h4');
    title.textContent = label;
    section.append(title, ...matches);
    root.append(section);
} }
function renderMonitor() { }
let perfReceived = 0;
const perfTone = (v, limit) => !Number.isFinite(v) ? 'neutral' : v >= limit ? 'bad' : v >= limit * .6 ? 'caution' : 'good';
function perfValue(id, value, tone) { const el = document.getElementById(id); el.textContent = value; el.parentElement.dataset.tone = tone; }
function perfWarnings(messages, tone) { const el = document.getElementById('perfWarnings'); el.dataset.tone = tone; el.replaceChildren(...messages.map(message => { const row = document.createElement('div'); row.className = 'perf-warning-row'; row.textContent = typeof message === 'string' ? message : message.text; row.dataset.severity = typeof message === 'string' ? tone : message.tone; return row; })); }
window.addEventListener('message', e => {
    if (e.data.action !== 'performance' || !perm('management.view'))
        return;
    const d = e.data.data || {};
    perfReceived = Date.now();
    const ms = v => Number.isFinite(v) ? `${v} ms` : '—';
    perfValue('perfDelay', ms(d.delay), perfTone(d.delay, 50));
    perfValue('perfAvg', ms(d.averagePing), perfTone(d.averagePing, 150));
    perfValue('perfPeak', ms(d.peakPing), perfTone(d.peakPing, 250));
    perfValue('perfPlayers', `${d.players} / ${d.maxPlayers}`, 'neutral');
    document.getElementById('perfUptime').textContent = duration(d.uptime);
    const warnings = [];
    for (const [value, limit, label] of [[d.delay, 50, 'scheduler delay'], [d.averagePing, 150, 'average player ping'], [d.peakPing, 250, 'individual player ping']]) {
        const tone = perfTone(value, limit);
        if (tone === 'bad' || tone === 'caution')
            warnings.push({ text: (tone === 'bad' ? 'High ' : 'Elevated ') + label, tone });
    }
    const severity = warnings.some(w => w.tone === 'bad') ? 'bad' : warnings.length ? 'caution' : 'good';
    perfWarnings(warnings.length ? warnings : ['No active performance warnings'], severity);
    const status = document.getElementById('perfStatus');
    status.textContent = warnings.length ? 'WARNING' : 'LIVE';
    status.className = 'status ' + (warnings.length ? 'warn' : 'good');
    const samples = Array.isArray(d.samples) ? d.samples : [];
    const max = Math.max(10, ...samples.map(x => Number(x.delay) || 0));
    const top = Math.ceil(max / 10) * 10;
    const grid = [0, 0.5, 1].map(t => `<path d="M30 ${8 + t * 90} H316" stroke="currentColor" opacity=".13"/><text x="0" y="${12 + t * 90}" fill="currentColor" font-size="9">${Math.round(top * (1 - t))}</text>`).join('');
    const last = samples.at(-1)?.time || 0;
    const bars = samples.map(x => { const h = Math.max(1, Math.min(90, (Number(x.delay) || 0) / top * 90)); return `<rect x="${Math.max(30, 312 - (last - x.time) * 4.7)}" y="${98 - h}" width="3.5" height="${h}" rx="1" fill="${x.delay >= 50 ? '#ef4444' : x.delay >= 30 ? '#eab308' : '#22c55e'}"/>`; }).join('');
    document.getElementById('perfGraph').innerHTML = grid + bars;
});
setInterval(() => { if (!app.classList.contains('hidden') && state.page === 'management' && perm('management.view')) {
    post('requestPerformance');
    if (Date.now() - perfReceived > 4000) {
        const s = document.getElementById('perfStatus');
        s.textContent = 'WAITING';
        s.className = 'status';
        perfWarnings(['Waiting for fresh server data…'], 'neutral');
        for (const id of ['perfDelay', 'perfAvg', 'perfPeak', 'perfPlayers'])
            perfValue(id, '—', 'neutral');
        document.getElementById('perfUptime').textContent = '—';
        document.getElementById('perfGraph').replaceChildren();
    }
} }, 1000);
let restoreProfile = false;
function hideProfileForDetail() { const el = document.querySelector('#playerModal'); restoreProfile = !el.classList.contains('hidden'); el.classList.add('hidden'); }
function closeDetail(id) { document.getElementById(id).classList.add('hidden'); if (restoreProfile) {
    document.querySelector('#playerModal').classList.remove('hidden');
    if (selectedPlayerId)
        renderPlayerModal();
} restoreProfile = false; }
function staffIcon(k) { return `<span aria-hidden="true" class="png-icon" style="--icon-image:url(icons/${k}.png)"></span>`; }
const panels = [...document.querySelectorAll('.modal')];
function syncPanels() { const visible = panels.filter(p => !p.classList.contains('hidden')); const settings = !appearance.classList.contains('hidden'); shell.classList.toggle('panel-covered', visible.length > 0 || settings); panels.forEach(p => { const covered = visible.length > 0 && p !== visible[visible.length - 1]; if (p.classList.contains('panel-covered') !== covered)
    p.classList.toggle('panel-covered', covered); }); }
const panelObserver = new MutationObserver(syncPanels);
panels.forEach(p => panelObserver.observe(p, { attributes: true, attributeFilter: ['class'] }));
function makeDraggable(el) { let d = null; el.addEventListener('pointerdown', e => { if (e.button !== 0 || e.target.closest('button,input,select,textarea,a'))
    return; const r = el.getBoundingClientRect(); if (Math.min(e.clientX - r.left, r.right - e.clientX, e.clientY - r.top, r.bottom - e.clientY) > 12 && !e.target.closest('.modal-head,.capture-head,.appearance-head'))
    return; d = { x: e.clientX - r.left, y: e.clientY - r.top, w: r.width, h: r.height }; el.style.position = 'fixed'; el.style.inset = 'auto'; el.style.left = r.left + 'px'; el.style.top = r.top + 'px'; el.setPointerCapture(e.pointerId); e.preventDefault(); }); el.addEventListener('pointermove', e => { if (!d)
    return; el.style.left = Math.round(Math.max(0, Math.min(innerWidth - d.w, e.clientX - d.x))) + 'px'; el.style.top = Math.round(Math.max(0, Math.min(innerHeight - d.h, e.clientY - d.y))) + 'px'; }); for (const ev of ['pointerup', 'pointercancel', 'lostpointercapture'])
    el.addEventListener(ev, () => d = null); }
document.querySelectorAll('.modal-card').forEach(makeDraggable);
makeDraggable(appearance);
syncPanels();
window.addEventListener('message', e => { if (e.data.action === 'open') {
    panels.forEach(p => p.classList.add('hidden'));
    selectedPlayerId = null;
    restoreProfile = false;
} });
const spEl = document.getElementById('spectatePreview');
window.addEventListener('message', e => { const m = e.data || {}; if (m.action === 'spectateStop') {
    spEl.classList.add('hidden');
    return;
} if (m.action !== 'spectateUpdate')
    return; const d = m.data || {}; spEl.style.setProperty('--accent', getComputedStyle(document.querySelector('.shell')).getPropertyValue('--accent')); spEl.classList.remove('hidden'); document.getElementById('spName').textContent = (d.name || 'Player') + (d.id != null ? ' (#' + d.id + ')' : ''); const stats = spEl.querySelectorAll('.sp-stat'); [[d.health, d.maxHealth], [d.armour, 100]].forEach(([v, max], i) => { max = Math.max(1, Number(max) || 100); v = Math.max(0, Number(v) || 0); stats[i].querySelector('strong').textContent = v + ' / ' + max; stats[i].querySelector('.sp-fill').style.width = Math.min(100, v / max * 100) + '%'; const track = stats[i].querySelector('.sp-track'); track.setAttribute('aria-valuenow', Math.min(v, max)); track.setAttribute('aria-valuemax', max); }); });
setInterval(() => { if (!app.classList.contains("hidden") && state.page === "cached")
    renderCached(); }, 15000);
