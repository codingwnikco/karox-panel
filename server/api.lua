local startTime = os.time()

local function getOnlinePlayers()
    local list = {}
    for _, pid in ipairs(GetPlayers()) do
        local src = tonumber(pid)
        local ped = GetPlayerPed(src)
        local coords = ped and ped ~= 0 and GetEntityCoords(ped) or vector3(0, 0, 0)
        local whitelisted, wlReason = TxWhitelist.Check(src)
        local ids = {}
        for _, id in ipairs(GetPlayerIdentifiers(src)) do
            ids[#ids + 1] = id
        end
        local tokens = {}
        local numTokens = GetNumPlayerTokens(src)
        for i = 0, numTokens - 1 do
            local t = GetPlayerToken(src, i)
            if t then tokens[#tokens + 1] = t end
        end
        list[#list + 1] = {
            id = src,
            name = GetPlayerName(src),
            ping = GetPlayerPing(src),
            ip = GetPlayerEndpoint(src) or 'N/A',
            coords = { x = coords.x, y = coords.y, z = coords.z },
            txWhitelisted = whitelisted,
            txReason = wlReason,
            identifiers = ids,
            tokens = tokens,
            replayCount = #Punishments.GetReplay(src)
        }
    end
    return list
end

local function buildFullState()
    return {
        brand = Config.Brand,
        uptime = os.time() - startTime,
        players = getOnlinePlayers(),
        detections = Config.Detections,
        logs = Punishments.GetLogs(100),
        bans = Punishments.GetBans(),
        txWhitelist = {
            enabled = Config.TxWhitelist.Enabled,
            acePermissions = Config.TxWhitelist.AcePermissions,
            identifiers = Config.TxWhitelist.Identifiers
        },
        limits = Config.Limits,
        discordWebhook = Config.WebPanel.DiscordWebhook
    }
end

local function applySettingsUpdate(body)
    if type(body) ~= 'table' then return false end

    if type(body.detections) == 'table' then
        for k, v in pairs(body.detections) do
            if Config.Detections[k] then
                if v.enabled ~= nil then Config.Detections[k].enabled = v.enabled == true end
                if v.mode == 'warn' or v.mode == 'kick' or v.mode == 'ban' then
                    Config.Detections[k].mode = v.mode
                end
            end
        end
    end

    if body.txWhitelist then
        if body.txWhitelist.enabled ~= nil then
            Config.TxWhitelist.Enabled = body.txWhitelist.enabled == true
            TxWhitelist.Invalidate()
        end
        if type(body.txWhitelist.identifiers) == 'table' then
            Config.TxWhitelist.Identifiers = body.txWhitelist.identifiers
            TxWhitelist.Invalidate()
        end
    end

    if type(body.limits) == 'table' then
        for k, v in pairs(body.limits) do
            if Config.Limits[k] ~= nil and tonumber(v) then
                Config.Limits[k] = tonumber(v)
            end
        end
    end

    if body.discordWebhook ~= nil then
        Config.WebPanel.DiscordWebhook = tostring(body.discordWebhook)
    end

    Punishments.SaveSettings()
    return true
end

local function handleAction(body, actorName)
    if type(body) ~= 'table' then return false, 'Invalid payload' end
    local action = body.action

    if action == 'warn' then
        local target = tonumber(body.playerId)
        if target and GetPlayerName(target) then
            TriggerClientEvent('nebulac:client:warnNotify', target, 'Staff Warning', body.reason or 'Warning from AntiCheat Panel')
            return true, 'Warning sent'
        end
        return false, 'Player not online'
    elseif action == 'kick' then
        local target = tonumber(body.playerId)
        if target and GetPlayerName(target) then
            DropPlayer(target, ('════════════════════════════════════════\n         🛡️ KAROX ANTICHEAT 🛡️\n       Made by nikco • Ochrana Serveru\n════════════════════════════════════════\n\nByl jsi vyhozen ze serveru!\n\n• Vyhodil: %s\n• Důvod: %s\n════════════════════════════════════════'):format(actorName or 'Staff', body.reason or 'AntiCheat Akce'))
            return true, 'Player kicked'
        end
        return false, 'Player not online'
    elseif action == 'ban' then
        local target = tonumber(body.playerId)
        if target and GetPlayerName(target) then
            Punishments.BanPlayer(target, body.reason or 'Banned via AntiCheat Panel', 'manual', actorName or 'Staff')
            return true, 'Player banned'
        end
        return false, 'Player not online'
    elseif action == 'unban' then
        local ok = Punishments.Unban(body.banId)
        return ok, ok and 'Unbanned' or 'Ban ID not found'
    elseif action == 'tx_add' then
        local ok = TxWhitelist.AddIdentifier(body.identifier)
        return ok, ok and 'Identifier added to TX Whitelist' or 'Already exists or invalid'
    elseif action == 'tx_remove' then
        local ok = TxWhitelist.RemoveIdentifier(body.identifier)
        return ok, ok and 'Identifier removed from TX Whitelist' or 'Not found'
    end

    return false, 'Unknown action'
end

-- ============================================================================
-- UNBAN COMMAND (/acub KRX-123456) — Works in Server Console & In-Game Admin
-- ============================================================================
RegisterCommand(Config.Brand.UnbanCommand or 'acub', function(src, args)
    local isConsole = (src == 0)
    if not isConsole and not TxWhitelist.HasPanelAccess(src) then
        TriggerClientEvent('nebulac:client:warnNotify', src, 'Přístup zamítnut', 'Nemáš oprávnění na /acub.')
        return
    end

    local banId = args and args[1]
    if not banId or banId == '' then
        local usage = '[KaroX AC] Použití: /acub <KRX-XXXXXX>'
        if isConsole then print(usage) else TriggerClientEvent('nebulac:client:warnNotify', src, 'KaroX AC', usage) end
        return
    end

    local ok, removed = Punishments.Unban(banId)
    if ok then
        local msg = ('[KaroX AC] Ban %s (hráč: %s) byl úspěšně odstraněn.'):format(removed.id, removed.name or 'Unknown')
        if isConsole then print(msg) else TriggerClientEvent('nebulac:client:warnNotify', src, 'Unban úspěšný', msg) end
    else
        local msg = ('[KaroX AC] Ban ID "%s" nebylo nalezeno.'):format(banId)
        if isConsole then print(msg) else TriggerClientEvent('nebulac:client:warnNotify', src, 'Unban chyba', msg) end
    end
end, false)

-- ============================================================================
-- IN-GAME COMMAND & NUI BRIDGE
-- ============================================================================
RegisterCommand(Config.Brand.Command or 'acpanel', function(src)
    if src <= 0 then return end
    if not TxWhitelist.HasPanelAccess(src) then
        local ids = {}
        for _, id in ipairs(GetPlayerIdentifiers(src)) do ids[#ids + 1] = id end
        print(('[KaroX AC] Pristup zamietnuty pre %s (ID %d). Jeho IDs: %s'):format(GetPlayerName(src), src, table.concat(ids, ', ')))
        TriggerClientEvent('nebulac:client:warnNotify', src, 'Přístup zamítnut', 'Nemáš oprávnění do KaroX AC panelu.')
        return
    end
    TriggerClientEvent('nebulac:client:openPanel', src, buildFullState())
end, false)

RegisterNetEvent('nebulac:server:requestState', function()
    local src = source
    if not TxWhitelist.HasPanelAccess(src) then return end
    TriggerClientEvent('nebulac:client:receiveState', src, buildFullState())
end)

RegisterNetEvent('nebulac:server:saveSettings', function(payload)
    local src = source
    if not TxWhitelist.HasPanelAccess(src) then return end
    applySettingsUpdate(payload)
    TriggerClientEvent('nebulac:client:receiveState', src, buildFullState())
end)

RegisterNetEvent('nebulac:server:adminAction', function(payload)
    local src = source
    if not TxWhitelist.HasPanelAccess(src) then return end
    local ok, msg = handleAction(payload, GetPlayerName(src))
    TriggerClientEvent('nebulac:client:actionResult', src, { ok = ok, message = msg, state = buildFullState() })
end)

RegisterNetEvent('nebulac:server:requestReplay', function(targetId)
    local src = source
    if not TxWhitelist.HasPanelAccess(src) then return end
    local frames = Punishments.GetReplay(targetId)
    TriggerClientEvent('nebulac:client:receiveReplay', src, { playerId = tonumber(targetId), frames = frames })
end)

-- ============================================================================
-- HTTP REST API FOR GITHUB-HOSTED WEB PANEL
-- Endpoint: http://<server-ip>:30120/<resource-name>/api/...
-- ============================================================================
local function sendJson(res, status, data)
    res.writeHead(status, {
        ['Content-Type'] = 'application/json',
        ['Access-Control-Allow-Origin'] = Config.WebPanel.AllowOrigins or '*',
        ['Access-Control-Allow-Methods'] = 'GET, POST, OPTIONS',
        ['Access-Control-Allow-Headers'] = 'Content-Type, Authorization, X-API-Key'
    })
    res.send(json.encode(data))
end

local function isAuthorized(req)
    if not Config.WebPanel.Enabled then return false end
    local expected = Config.WebPanel.ApiKey
    if not expected or expected == '' then return false end
    local headerKey = req.headers['x-api-key'] or req.headers['X-API-Key']
    if headerKey == expected then return true end
    local auth = req.headers['authorization'] or req.headers['Authorization']
    if auth and auth == ('Bearer ' .. expected) then return true end
    return false
end

SetHttpHandler(function(req, res)
    if req.method == 'OPTIONS' then
        sendJson(res, 200, { ok = true })
        return
    end

    if req.method == 'GET' and (req.path == '/' or req.path == '/health') then
        sendJson(res, 200, { ok = true, brand = Config.Brand.Name, author = 'nikco', status = 'online' })
        return
    end

    -- Public login endpoint (validates Username + Password and returns ApiKey)
    if req.method == 'POST' and req.path == '/api/login' then
        req.setDataHandler(function(rawBody)
            local okDecode, body = pcall(json.decode, rawBody or '{}')
            if not okDecode or type(body) ~= 'table' then
                sendJson(res, 400, { ok = false, error = 'Invalid JSON' })
                return
            end
            local expectedUser = Config.WebPanel.Login and Config.WebPanel.Login.Username or 'nikco'
            local expectedPass = Config.WebPanel.Login and Config.WebPanel.Login.Password or ''
            if tostring(body.username) == tostring(expectedUser) and tostring(body.password) == tostring(expectedPass) and expectedPass ~= '' then
                sendJson(res, 200, { ok = true, apiKey = Config.WebPanel.ApiKey, username = expectedUser })
            else
                sendJson(res, 401, { ok = false, error = 'Nesprávné jméno nebo heslo!' })
            end
        end)
        return
    end

    if not isAuthorized(req) then
        sendJson(res, 401, { ok = false, error = 'Unauthorized: Invalid or missing X-API-Key' })
        return
    end

    local path = req.path:match('^([^?]+)') or req.path

    if req.method == 'GET' then
        if path == '/api/status' or path == '/api/state' then
            sendJson(res, 200, { ok = true, data = buildFullState() })
            return
        elseif path == '/api/players' then
            sendJson(res, 200, { ok = true, players = getOnlinePlayers() })
            return
        elseif path == '/api/detections' then
            sendJson(res, 200, { ok = true, logs = Punishments.GetLogs(150) })
            return
        elseif path == '/api/bans' then
            sendJson(res, 200, { ok = true, bans = Punishments.GetBans() })
            return
        elseif path == '/api/replay' then
            local id = req.path:match('id=(%d+)')
            sendJson(res, 200, { ok = true, playerId = tonumber(id), frames = Punishments.GetReplay(id) })
            return
        elseif path == '/api/lookup' then
            local q = (req.path:match('q=([^&]+)') or ''):lower()
            local matchedPlayers = {}
            for _, p in ipairs(getOnlinePlayers()) do
                if p.name:lower():find(q, 1, true) or tostring(p.id) == q then
                    matchedPlayers[#matchedPlayers + 1] = p
                else
                    for _, id in ipairs(p.identifiers) do
                        if id:lower():find(q, 1, true) then
                            matchedPlayers[#matchedPlayers + 1] = p
                            break
                        end
                    end
                end
            end
            local matchedLogs = {}
            for _, l in ipairs(Punishments.GetLogs(200)) do
                if (l.playerName or ''):lower():find(q, 1, true) then
                    matchedLogs[#matchedLogs + 1] = l
                end
            end
            sendJson(res, 200, { ok = true, players = matchedPlayers, logs = matchedLogs })
            return
        end
        sendJson(res, 404, { ok = false, error = 'Endpoint not found' })
        return
    end

    if req.method == 'POST' then
        req.setDataHandler(function(rawBody)
            local okDecode, body = pcall(json.decode, rawBody or '{}')
            if not okDecode then
                sendJson(res, 400, { ok = false, error = 'Invalid JSON body' })
                return
            end

            if path == '/api/settings' then
                local ok = applySettingsUpdate(body)
                sendJson(res, 200, { ok = ok, data = buildFullState() })
                return
            elseif path == '/api/action' then
                local ok, msg = handleAction(body, 'WebPanel')
                sendJson(res, ok and 200 or 400, { ok = ok, message = msg, data = buildFullState() })
                return
            end

            sendJson(res, 404, { ok = false, error = 'Endpoint not found' })
        end)
        return
    end

    sendJson(res, 405, { ok = false, error = 'Method not allowed' })
end)
