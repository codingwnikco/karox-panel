local spawnTracker = {}
local triggerTracker = {}
local heartbeatTracker = {}
local serverShuttingDown = false

local blacklistedModelHashes = {}
local blacklistedWeaponHashes = {}

CreateThread(function()
    for _, name in ipairs(Config.BlacklistedModels or {}) do
        blacklistedModelHashes[GetHashKey(name)] = name
    end
    for _, name in ipairs(Config.BlacklistedWeapons or {}) do
        blacklistedWeaponHashes[GetHashKey(name)] = name
    end
end)

-- Client -> Server detection report
RegisterNetEvent('nebulac:server:reportDetection', function(detectionKey, details, coords)
    local src = source
    if not src or src <= 0 then return end
    if TxWhitelist.IsWhitelisted(src) then return end
    Punishments.Trigger(src, detectionKey, details, coords)
end)

-- Client -> Server session replay frame
RegisterNetEvent('nebulac:server:replayFrame', function(frame)
    local src = source
    if not src or src <= 0 then return end
    if type(frame) ~= 'table' then return end
    Punishments.PushReplayFrame(src, frame)
end)

-- Entity / Vehicle spawn protection
AddEventHandler('entityCreating', function(entity)
    if not DoesEntityExist(entity) then return end
    local det = Config.Detections.entity_spawn
    if not det or not det.enabled then return end

    local owner = NetworkGetEntityOwner(entity)
    if not owner or owner <= 0 then return end
    if TxWhitelist.IsWhitelisted(owner) then return end

    local model = GetEntityModel(entity)
    local blacklistedName = blacklistedModelHashes[model]
    if blacklistedName then
        CancelEvent()
        Punishments.Trigger(owner, 'entity_spawn', 'Blacklisted model: ' .. blacklistedName)
        return
    end

    -- Rate limit entity spawns
    local now = os.time()
    local tracker = spawnTracker[owner]
    if not tracker or (now - tracker.windowStart) > 5 then
        spawnTracker[owner] = { windowStart = now, count = 1 }
    else
        tracker.count = tracker.count + 1
        if tracker.count > (Config.Limits.EntitySpawnRateLimit or 6) then
            CancelEvent()
            Punishments.Trigger(owner, 'entity_spawn', ('Mass entity spawn (%d in 5s)'):format(tracker.count))
        end
    end
end)

-- Weapon injection & remove weapon protection (wx.antiGiveWeapons / wx.antiRemoveWeapons)
AddEventHandler('giveWeaponEvent', function(sender, data)
    local det = Config.Detections.weapon_injection
    if not det or not det.enabled then return end
    if not sender or sender <= 0 then return end
    if TxWhitelist.IsWhitelisted(sender) then return end

    local weaponHash = data and data.weaponType
    if weaponHash and blacklistedWeaponHashes[weaponHash] then
        CancelEvent()
        Punishments.Trigger(sender, 'weapon_injection', 'Blacklisted weapon: ' .. blacklistedWeaponHashes[weaponHash])
        return
    end

    if data and data.givenAsPickup == false then
        CancelEvent()
        Punishments.Trigger(sender, 'weapon_injection', 'Unauthorized giveWeaponEvent')
    end
end)

AddEventHandler('removeWeaponEvent', function(sender, data)
    local det = Config.Detections.weapon_injection
    if not det or not det.enabled then return end
    if not sender or sender <= 0 then return end
    if TxWhitelist.IsWhitelisted(sender) then return end
    CancelEvent()
    Punishments.Trigger(sender, 'weapon_injection', 'Unauthorized removeWeaponEvent')
end)

-- ClearPedTasks protection (wx.antiClearTasks - prevents kicking players from cars)
AddEventHandler('clearPedTasksEvent', function(sender, data)
    local det = Config.Detections.vehicle_throwing_anim
    if not det or not det.enabled then return end
    if not sender or sender <= 0 then return end
    if TxWhitelist.IsWhitelisted(sender) then return end
    if data and data.immediately then
        CancelEvent()
        Punishments.Trigger(sender, 'vehicle_throwing_anim', 'Unauthorized ClearPedTasksImmediately')
    end
end)

-- Explosion protection (wx.antiExplosionMods & explosion limit)
local explosionTracker = {}
AddEventHandler('explosionEvent', function(sender, ev)
    local det = Config.Detections.entity_spawn
    if not det or not det.enabled then return end
    if not sender or sender <= 0 then return end
    if TxWhitelist.IsWhitelisted(sender) then return end

    if ev.isAudible == false or ev.isInvisible == true or (ev.damageScale and ev.damageScale > 1.0) then
        CancelEvent()
        Punishments.Trigger(sender, 'entity_spawn', 'Modified explosion (invisible/inaudible/boosted)')
        return
    end

    local now = os.time()
    local tr = explosionTracker[sender]
    if not tr or (now - tr.windowStart) > 10 then
        explosionTracker[sender] = { windowStart = now, count = 1 }
    else
        tr.count = tr.count + 1
        if tr.count > (Config.Limits.ExplosionRateLimit or 10) then
            CancelEvent()
            Punishments.Trigger(sender, 'entity_spawn', ('Explosion spam (%d in 10s)'):format(tr.count))
        end
    end
end)

-- Blocked server-side trigger calls (honeypot events)
for _, eventName in ipairs(Config.BlockedEvents or {}) do
    RegisterNetEvent(eventName)
    AddEventHandler(eventName, function()
        local src = source
        if not src or src <= 0 then return end
        if TxWhitelist.IsWhitelisted(src) then return end
        Punishments.Trigger(src, 'blocked_trigger', 'Triggered blocked event: ' .. eventName)
    end)
end

-- Exported helper for custom resources to rate-limit protected triggers
exports('ProtectTrigger', function(src, eventName)
    local numSrc = tonumber(src)
    if not numSrc or numSrc <= 0 then return true end
    if TxWhitelist.IsWhitelisted(numSrc) then return true end

    local now = os.time()
    triggerTracker[numSrc] = triggerTracker[numSrc] or {}
    local t = triggerTracker[numSrc][eventName]
    if not t or (now - t.windowStart) > 5 then
        triggerTracker[numSrc][eventName] = { windowStart = now, count = 1 }
        return true
    end
    t.count = t.count + 1
    if t.count > (Config.Limits.TriggerRateLimit or 12) then
        Punishments.Trigger(numSrc, 'blocked_trigger', ('Trigger spam on %s (%d/5s)'):format(eventName, t.count))
        return false
    end
    return true
end)

AddEventHandler('onResourceStop', function(resName)
    if resName == GetCurrentResourceName() then
        serverShuttingDown = true
    end
end)

RegisterNetEvent('nebulac:server:heartbeat', function()
    local src = source
    if not src or src <= 0 then return end
    local now = os.time()
    if not heartbeatTracker[src] then
        heartbeatTracker[src] = { joined = now, last = now }
    else
        heartbeatTracker[src].last = now
    end
end)

-- Watchdog: if a player stops or freezes KaroX AC on client, ban them
CreateThread(function()
    while true do
        Wait(5000)
        if not serverShuttingDown and Config.Detections.anti_stop and Config.Detections.anti_stop.enabled then
            local now = os.time()
            for _, pid in ipairs(GetPlayers()) do
                local src = tonumber(pid)
                if src and not TxWhitelist.IsWhitelisted(src) then
                    local hb = heartbeatTracker[src]
                    if hb and (now - hb.joined) > 30 and (now - hb.last) > 20 then
                        heartbeatTracker[src] = nil
                        Punishments.Trigger(src, 'anti_stop', 'Client heartbeat lost (resource stopped or frozen)')
                    end
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    spawnTracker[src] = nil
    triggerTracker[src] = nil
    heartbeatTracker[src] = nil
end)
