TxWhitelist = {}
local txAdminAuthed = {}
local cache = {}

local function getPlayerIds(src)
    local ids = {}
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        ids[#ids + 1] = id
    end
    return ids
end

local function isInManualList(src)
    local ids = getPlayerIds(src)
    -- 1. Vždy najprv kontroluj Config.Owners (nikdy sa neprepíše zo settings.json)
    for _, pid in ipairs(ids) do
        for _, ownerId in ipairs(Config.Owners or {}) do
            if string.lower(pid) == string.lower(ownerId) then
                return true, 'Owner: ' .. ownerId
            end
        end
    end
    -- 2. Potom dodatočné identifikátory z panelu
    local manual = Config.TxWhitelist.Identifiers or {}
    for _, pid in ipairs(ids) do
        for _, allowed in ipairs(manual) do
            if string.lower(pid) == string.lower(allowed) then
                return true, 'Identifier: ' .. allowed
            end
        end
    end
    return false, nil
end

function TxWhitelist.HasPanelAccess(src)
    local numSrc = tonumber(src)
    if not numSrc or numSrc <= 0 then return false, 'Invalid Source' end

    local ok, idReason = isInManualList(numSrc)
    if ok then
        return true, idReason
    end

    if not Config.TxWhitelist.StrictOwnerOnly then
        if Config.TxWhitelist.CheckTxAdminResource and txAdminAuthed[numSrc] then
            return true, 'txAdmin Authenticated'
        end
        for _, ace in ipairs(Config.TxWhitelist.AcePermissions or {}) do
            if IsPlayerAceAllowed(numSrc, ace) then
                return true, 'ACE: ' .. ace
            end
        end
    end

    return false, 'Not Authorized'
end

function TxWhitelist.Check(src)
    if not Config.TxWhitelist.Enabled then
        return false, 'Self-Detection Active (Bypass OFF)'
    end

    local numSrc = tonumber(src)
    if not numSrc or numSrc <= 0 then return false, 'Invalid Source' end

    if cache[numSrc] ~= nil then
        return cache[numSrc].allowed, cache[numSrc].reason
    end

    local allowed, reason = TxWhitelist.HasPanelAccess(numSrc)
    cache[numSrc] = { allowed = allowed, reason = reason }
    return allowed, reason
end

function TxWhitelist.IsWhitelisted(src)
    local ok = TxWhitelist.Check(src)
    return ok
end

function TxWhitelist.Invalidate(src)
    if src then
        cache[tonumber(src)] = nil
    else
        cache = {}
    end
end

function TxWhitelist.AddIdentifier(identifier)
    if not identifier or identifier == '' then return false end
    Config.TxWhitelist.Identifiers = Config.TxWhitelist.Identifiers or {}
    for _, existing in ipairs(Config.TxWhitelist.Identifiers) do
        if string.lower(existing) == string.lower(identifier) then
            return false
        end
    end
    table.insert(Config.TxWhitelist.Identifiers, identifier)
    TxWhitelist.Invalidate()
    if Punishments and Punishments.SaveSettings then
        Punishments.SaveSettings()
    end
    return true
end

function TxWhitelist.RemoveIdentifier(identifier)
    if not identifier or not Config.TxWhitelist.Identifiers then return false end
    for i, existing in ipairs(Config.TxWhitelist.Identifiers) do
        if string.lower(existing) == string.lower(identifier) then
            table.remove(Config.TxWhitelist.Identifiers, i)
            TxWhitelist.Invalidate()
            if Punishments and Punishments.SaveSettings then
                Punishments.SaveSettings()
            end
            return true
        end
    end
    return false
end

-- Listen to txAdmin admin auth events if txAdmin ("monitor") is running
AddEventHandler('txAdmin:events:adminAuth', function(eventData)
    if eventData and eventData.netid then
        local netId = tonumber(eventData.netid)
        if netId and netId > 0 then
            txAdminAuthed[netId] = eventData.isAdmin == true
            TxWhitelist.Invalidate(netId)
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    txAdminAuthed[src] = nil
    cache[src] = nil
end)

exports('IsTxWhitelisted', TxWhitelist.IsWhitelisted)
exports('HasPanelAccess', TxWhitelist.HasPanelAccess)
exports('GetTxWhitelistInfo', TxWhitelist.Check)
