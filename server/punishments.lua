Punishments = {}

local resourceName = GetCurrentResourceName()
local bans = {}
local logs = {}
local replayBuffer = {} -- [src] = { frames... }
local warningsCount = {} -- [src] = count

local function useOxMySQL()
    local drv = Config.Database and Config.Database.Driver or 'auto'
    if drv == 'oxmysql' then return true end
    if drv == 'kvp' then return false end
    return GetResourceState('oxmysql') == 'started'
end

local function loadJson(path, fallback)
    -- Skúsi najprv vstavanú FiveM KVP databázu (prežije každý reštart/refresh)
    local kvpKey = 'karox_ac_' .. path
    local kvpRaw = GetResourceKvpString(kvpKey)
    if kvpRaw and kvpRaw ~= '' then
        local ok, decoded = pcall(json.decode, kvpRaw)
        if ok and type(decoded) == 'table' then
            return decoded
        end
    end

    local raw = LoadResourceFile(resourceName, path)
    if not raw or raw == '' then return fallback end
    local ok, decoded = pcall(json.decode, raw)
    if ok and type(decoded) == 'table' then
        return decoded
    end
    return fallback
end

local function saveJson(path, data)
    local encoded = json.encode(data, { indent = true })
    SetResourceKvp('karox_ac_' .. path, encoded)
    SaveResourceFile(resourceName, path, encoded, -1)
end

local function initOxMySQL()
    if not useOxMySQL() then return end
    exports.oxmysql:query([[
        CREATE TABLE IF NOT EXISTS karox_bans (
            id VARCHAR(32) PRIMARY KEY,
            name VARCHAR(128) NOT NULL,
            reason TEXT NOT NULL,
            detection VARCHAR(64) NOT NULL,
            banned_by VARCHAR(128) NOT NULL,
            timestamp BIGINT NOT NULL,
            ip VARCHAR(64) DEFAULT '',
            tokens LONGTEXT,
            identifiers LONGTEXT NOT NULL
        )
    ]], {}, function()
        exports.oxmysql:query('ALTER TABLE karox_bans ADD COLUMN IF NOT EXISTS ip VARCHAR(64) DEFAULT ""', {}, function() end)
        exports.oxmysql:query('ALTER TABLE karox_bans ADD COLUMN IF NOT EXISTS tokens LONGTEXT', {}, function() end)
        exports.oxmysql:query('SELECT * FROM karox_bans', {}, function(rows)
            if type(rows) == 'table' then
                local loaded = {}
                for _, r in ipairs(rows) do
                    local okIds, ids = pcall(json.decode, r.identifiers or '[]')
                    local okTok, toks = pcall(json.decode, r.tokens or '[]')
                    loaded[#loaded + 1] = {
                        id = r.id,
                        name = r.name,
                        reason = r.reason,
                        detection = r.detection,
                        by = r.banned_by,
                        timestamp = tonumber(r.timestamp) or os.time(),
                        ip = r.ip or '',
                        tokens = okTok and toks or {},
                        identifiers = okIds and ids or {}
                    }
                end
                bans = loaded
                print(('[KaroX AC] Načteno %d banů z MySQL (oxmysql).'):format(#bans))
            end
        end)
    end)
end

function Punishments.LoadAll()
    if useOxMySQL() then
        initOxMySQL()
    else
        bans = loadJson('bans.json', {})
        print(('[KaroX AC] Načteno %d banů z databáze (FiveM KVP / JSON).'):format(#bans))
    end
    logs = loadJson('logs.json', {})

    local savedSettings = loadJson('settings.json', nil)
    if savedSettings then
        if savedSettings.TxWhitelist then
            if savedSettings.TxWhitelist.Enabled ~= nil then
                Config.TxWhitelist.Enabled = savedSettings.TxWhitelist.Enabled
            end
            if type(savedSettings.TxWhitelist.Identifiers) == 'table' then
                Config.TxWhitelist.Identifiers = savedSettings.TxWhitelist.Identifiers
            end
        end
        if type(savedSettings.Detections) == 'table' then
            for k, v in pairs(savedSettings.Detections) do
                if Config.Detections[k] then
                    if v.enabled ~= nil then Config.Detections[k].enabled = v.enabled end
                    if v.mode then Config.Detections[k].mode = v.mode end
                end
            end
        end
        if savedSettings.DiscordWebhook ~= nil then
            Config.WebPanel.DiscordWebhook = savedSettings.DiscordWebhook
        end
        if type(savedSettings.Limits) == 'table' then
            for k, v in pairs(savedSettings.Limits) do
                if Config.Limits[k] ~= nil then
                    Config.Limits[k] = v
                end
            end
        end
    end
end

function Punishments.SaveSettings()
    local detOut = {}
    for k, v in pairs(Config.Detections) do
        detOut[k] = { enabled = v.enabled, mode = v.mode }
    end
    saveJson('settings.json', {
        TxWhitelist = {
            Enabled = Config.TxWhitelist.Enabled,
            Identifiers = Config.TxWhitelist.Identifiers
        },
        Detections = detOut,
        DiscordWebhook = Config.WebPanel.DiscordWebhook,
        Limits = Config.Limits
    })
end

function Punishments.GetBans()
    return bans
end

function Punishments.GetLogs(limit)
    limit = limit or 100
    local out = {}
    local startIdx = math.max(1, #logs - limit + 1)
    for i = #logs, startIdx, -1 do
        out[#out + 1] = logs[i]
    end
    return out
end

function Punishments.PushReplayFrame(src, frame)
    local numSrc = tonumber(src)
    if not numSrc then return end
    replayBuffer[numSrc] = replayBuffer[numSrc] or {}
    local buf = replayBuffer[numSrc]
    frame.ts = os.time()
    buf[#buf + 1] = frame
    -- 20 snímok po 0.5s = presne posledných 10 sekúnd
    if #buf > 20 then
        table.remove(buf, 1)
    end
end

function Punishments.GetReplay(src)
    return replayBuffer[tonumber(src)] or {}
end

local function getIdentifiersMap(src)
    local map = { all = {}, tokens = {}, ip = GetPlayerEndpoint(src) or '' }
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        map.all[#map.all + 1] = id
        local prefix = id:match('^(%w+):')
        if prefix then
            map[prefix] = id
        end
    end
    local numTok = GetNumPlayerTokens(src)
    for i = 0, numTok - 1 do
        local tok = GetPlayerToken(src, i)
        if tok and tok ~= '' then
            map.tokens[#map.tokens + 1] = tok
        end
    end
    return map
end

local pendingScreenshots = {}

RegisterNetEvent('nebulac:server:screenshotResult', function(reqId, url)
    if reqId and pendingScreenshots[reqId] then
        pendingScreenshots[reqId].done = true
        pendingScreenshots[reqId].url = url
    end
end)

local function capturePlayerScreenshot(src)
    local url = Config.WebPanel.DiscordWebhook
    if not Config.WebPanel.ScreenshotEnabled or not url or url == '' then return nil end
    if not GetPlayerName(src) then return nil end

    local reqId = ('SS-%d-%d'):format(src, math.random(10000, 99999))
    pendingScreenshots[reqId] = { done = false, url = nil }
    TriggerClientEvent('nebulac:client:takeScreenshot', src, url, reqId)

    local waited = 0
    while not pendingScreenshots[reqId].done and waited < 1800 do
        Wait(100)
        waited = waited + 100
    end
    local imgUrl = pendingScreenshots[reqId].url
    pendingScreenshots[reqId] = nil
    return imgUrl
end

local function build10sReplaySummary(frames)
    if not frames or #frames == 0 then
        return 'Žádný záznam za posledních 10s.'
    end
    local lines = {}
    local step = math.max(1, math.floor(#frames / 5))
    for i = 1, #frames, step do
        local f = frames[i]
        local secAgo = math.max(0, math.floor((#frames - i) * 0.5))
        lines[#lines + 1] = ('`T-%ds` SPD: **%.1f m/s** | ALT: **%.1fm** | HP: **%d** | `[%.0f, %.0f, %.0f]`'):format(
            secAgo, f.spd or 0, f.alt or 0, f.hp or 0, f.x or 0, f.y or 0, f.z or 0
        )
    end
    local last = frames[#frames]
    lines[#lines + 1] = ('`T-0s` SPD: **%.1f m/s** | ALT: **%.1fm** | HP: **%d** | `[%.0f, %.0f, %.0f]`'):format(
        last.spd or 0, last.alt or 0, last.hp or 0, last.x or 0, last.y or 0, last.z or 0
    )
    return table.concat(lines, '\n')
end

local function sendDiscordAlert(entry)
    local url = Config.WebPanel.DiscordWebhook
    if not url or url == '' then return end
    local color = 973250 -- #0EC8C2
    if entry.mode == 'ban' then color = 16739179
    elseif entry.mode == 'kick' then color = 16755200 end

    local embed = {
        title = ('🛡️ [%s] %s'):format(string.upper(entry.mode), entry.detectionLabel),
        color = color,
        fields = {
            { name = '👤 Hráč', value = ('%s (ID: %s)'):format(entry.playerName, tostring(entry.playerId)), inline = true },
            { name = '🆔 Ban / Log ID', value = entry.banId or entry.id, inline = true },
            { name = '📂 Kategorie', value = entry.category, inline = true },
            { name = '📝 Detaily', value = entry.details or 'N/A', inline = false },
            { name = '🔑 Identifikátory', value = ('License: `%s`\nDiscord: `%s`'):format(entry.identifiers.license or 'N/A', entry.identifiers.discord or 'N/A'), inline = false },
            { name = '🎬 Záznam posledních 10 sekund', value = build10sReplaySummary(entry.replay), inline = false }
        },
        footer = { text = ('KaroX AC • Made by nikco • %s'):format(os.date('%d.%m.%Y %H:%M:%S', entry.timestamp)) }
    }

    if entry.screenshotUrl and entry.screenshotUrl ~= '' then
        embed.image = { url = entry.screenshotUrl }
    end

    local payload = {
        username = 'KaroX AC • Made by nikco',
        embeds = { embed }
    }
    PerformHttpRequest(url, function() end, 'POST', json.encode(payload), { ['Content-Type'] = 'application/json' })
end

local function notifyStaff(entry)
    for _, pid in ipairs(GetPlayers()) do
        local pSrc = tonumber(pid)
        if TxWhitelist.HasPanelAccess(pSrc) then
            TriggerClientEvent('nebulac:client:staffNotify', pSrc, entry)
        end
    end
end

local function generateBanId()
    math.randomseed(os.time() + math.random(1, 99999))
    for _ = 1, 20 do
        local candidate = ('KRX-%06d'):format(math.random(100000, 999999))
        local exists = false
        for _, b in ipairs(bans) do
            if b.id == candidate then exists = true break end
        end
        if not exists then return candidate end
    end
    return ('KRX-%d'):format(os.time() % 1000000)
end

local function formatCzechBanMessage(ban)
    local dateStr = os.date('%d.%m.%Y %H:%M:%S', ban.timestamp or os.time())
    return table.concat({
        '════════════════════════════════════════',
        '         🛡️ KAROX ANTICHEAT 🛡️',
        '       Made by nikco • Ochrana Serveru',
        '════════════════════════════════════════',
        '',
        'Byl jsi zabanován na tomto serveru!',
        '',
        '• ID Banu: ' .. tostring(ban.id),
        '• Důvod: ' .. tostring(ban.reason),
        '• Zabanoval: ' .. tostring(ban.by or 'KaroX AC'),
        '• Datum: ' .. dateStr,
        '',
        'Pokud si myslíš, že jde o chybu,',
        'kontaktuj vedení serveru s tímto ID banu.',
        '════════════════════════════════════════'
    }, '\n')
end

local function formatCzechKickMessage(detLabel, details)
    return table.concat({
        '════════════════════════════════════════',
        '         🛡️ KAROX ANTICHEAT 🛡️',
        '       Made by nikco • Ochrana Serveru',
        '════════════════════════════════════════',
        '',
        'Byl jsi vyhozen ze serveru!',
        '',
        '• Detekce: ' .. tostring(detLabel),
        '• Detaily: ' .. tostring(details or 'N/A'),
        '════════════════════════════════════════'
    }, '\n')
end

function Punishments.BanPlayer(src, reason, detectionKey, adminName)
    local numSrc = tonumber(src)
    if not numSrc or not GetPlayerName(numSrc) then return nil end

    local idMap = getIdentifiersMap(numSrc)
    local banId = generateBanId()
    local banEntry = {
        id = banId,
        name = GetPlayerName(numSrc),
        reason = reason or 'Cheating / AntiCheat Ban',
        detection = detectionKey or 'manual',
        by = adminName or 'KaroX AC',
        timestamp = os.time(),
        ip = idMap.ip,
        tokens = idMap.tokens,
        identifiers = idMap.all
    }
    bans[#bans + 1] = banEntry
    if useOxMySQL() then
        exports.oxmysql:insert(
            'INSERT INTO karox_bans (id, name, reason, detection, banned_by, timestamp, ip, tokens, identifiers) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { banEntry.id, banEntry.name, banEntry.reason, banEntry.detection, banEntry.by, banEntry.timestamp, banEntry.ip or '', json.encode(banEntry.tokens or {}), json.encode(banEntry.identifiers) }
        )
    else
        saveJson('bans.json', bans)
    end
    DropPlayer(numSrc, formatCzechBanMessage(banEntry))
    return banEntry
end

function Punishments.Unban(banId)
    if not banId or banId == '' then return false end
    local target = string.upper(tostring(banId))
    for i, b in ipairs(bans) do
        if string.upper(tostring(b.id)) == target then
            table.remove(bans, i)
            if useOxMySQL() then
                exports.oxmysql:execute('DELETE FROM karox_bans WHERE UPPER(id) = ?', { target })
            else
                saveJson('bans.json', bans)
            end
            return true, b
        end
    end
    return false, nil
end

function Punishments.Trigger(src, detectionKey, details, coords)
    local numSrc = tonumber(src)
    if not numSrc or not GetPlayerName(numSrc) then return end

    -- TX Whitelist check: admins never get detected/punished
    if TxWhitelist.IsWhitelisted(numSrc) then
        return
    end

    local det = Config.Detections[detectionKey]
    if not det or not det.enabled then
        return
    end

    CreateThread(function()
        if not GetPlayerName(numSrc) then return end
        local mode = det.mode or 'warn'
        local idMap = getIdentifiersMap(numSrc)
        warningsCount[numSrc] = (warningsCount[numSrc] or 0) + 1

        -- Zachytenie screenshotu obrazovky pred kickom/banom
        local screenshotUrl = capturePlayerScreenshot(numSrc)
        if not GetPlayerName(numSrc) then return end

        local banId = nil
        if mode == 'ban' then
            banId = generateBanId()
        end

        local entry = {
            id = ('DET-%d-%d'):format(os.time(), math.random(100, 999)),
            banId = banId,
            timestamp = os.time(),
            playerId = numSrc,
            playerName = GetPlayerName(numSrc),
            detection = detectionKey,
            detectionLabel = det.label,
            category = det.category,
            mode = mode,
            details = details or '',
            coords = coords or { x = 0, y = 0, z = 0 },
            identifiers = idMap,
            screenshotUrl = screenshotUrl,
            replay = Punishments.GetReplay(numSrc)
        }

        logs[#logs + 1] = entry
        if #logs > 500 then
            table.remove(logs, 1)
        end
        saveJson('logs.json', logs)

        notifyStaff(entry)
        sendDiscordAlert(entry)

        if mode == 'warn' then
            TriggerClientEvent('nebulac:client:warnNotify', numSrc, det.label, details)
        elseif mode == 'kick' then
            DropPlayer(numSrc, formatCzechKickMessage(det.label, details))
        elseif mode == 'ban' then
            local banEntry = {
                id = banId,
                name = entry.playerName,
                reason = ('%s (%s)'):format(det.label, details or 'Auto'),
                detection = detectionKey,
                by = 'KaroX AC',
                timestamp = entry.timestamp,
                ip = idMap.ip,
                tokens = idMap.tokens,
                identifiers = idMap.all,
                screenshotUrl = screenshotUrl,
                replay = entry.replay
            }
            bans[#bans + 1] = banEntry
            if useOxMySQL() then
                exports.oxmysql:insert(
                    'INSERT INTO karox_bans (id, name, reason, detection, banned_by, timestamp, ip, tokens, identifiers) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    { banEntry.id, banEntry.name, banEntry.reason, banEntry.detection, banEntry.by, banEntry.timestamp, banEntry.ip or '', json.encode(banEntry.tokens or {}), json.encode(banEntry.identifiers) }
                )
            else
                saveJson('bans.json', bans)
            end
            DropPlayer(numSrc, formatCzechBanMessage(banEntry))
        end
    end)
end

-- Check bans on playerConnecting (Identifiers + HWID Tokens + IP Anti-Spoof)
AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
    local src = source
    deferrals.defer()
    Wait(50)

    local pids = GetPlayerIdentifiers(src)
    local pIp = GetPlayerEndpoint(src) or ''
    local pTokens = {}
    local numTok = GetNumPlayerTokens(src)
    for i = 0, numTok - 1 do
        local t = GetPlayerToken(src, i)
        if t and t ~= '' then pTokens[#pTokens + 1] = t end
    end

    for _, ban in ipairs(bans) do
        for _, bannedId in ipairs(ban.identifiers or {}) do
            for _, pid in ipairs(pids) do
                if pid == bannedId then
                    deferrals.done(formatCzechBanMessage(ban))
                    return
                end
            end
        end
        if ban.ip and ban.ip ~= '' and pIp ~= '' and ban.ip == pIp then
            deferrals.done(formatCzechBanMessage(ban))
            return
        end
        for _, bannedTok in ipairs(ban.tokens or {}) do
            for _, pTok in ipairs(pTokens) do
                if pTok == bannedTok then
                    deferrals.done(formatCzechBanMessage(ban))
                    return
                end
            end
        end
    end
    deferrals.done()
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    replayBuffer[src] = nil
    warningsCount[src] = nil
end)

CreateThread(function()
    Punishments.LoadAll()
end)
