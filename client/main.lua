local panelOpen = false

local function setPanel(open, stateData)
    panelOpen = open
    SetNuiFocus(open, open)
    SendNUIMessage({
        type = open and 'open' or 'close',
        state = stateData
    })
end

RegisterNetEvent('nebulac:client:openPanel', function(stateData)
    setPanel(true, stateData)
end)

RegisterNetEvent('nebulac:client:receiveState', function(stateData)
    if panelOpen then
        SendNUIMessage({ type = 'state', state = stateData })
    end
end)

RegisterNetEvent('nebulac:client:actionResult', function(res)
    if panelOpen then
        SendNUIMessage({ type = 'actionResult', result = res })
    end
end)

RegisterNetEvent('nebulac:client:receiveReplay', function(data)
    if panelOpen then
        SendNUIMessage({ type = 'replay', replay = data })
    end
end)

RegisterNetEvent('nebulac:client:warnNotify', function(title, msg)
    SendNUIMessage({
        type = 'toast',
        toast = { kind = 'warn', title = title, message = msg or '' }
    })
end)

RegisterNetEvent('nebulac:client:staffNotify', function(entry)
    SendNUIMessage({
        type = 'toast',
        toast = {
            kind = entry.mode or 'warn',
            title = ('[%s] %s'):format(string.upper(entry.mode or 'WARN'), entry.detectionLabel or entry.detection),
            message = ('%s (ID %s) - %s'):format(entry.playerName or 'Unknown', tostring(entry.playerId), entry.details or '')
        }
    })
end)

-- NUI Callbacks
RegisterNUICallback('close', function(_, cb)
    setPanel(false)
    cb({ ok = true })
end)

RegisterNUICallback('refresh', function(_, cb)
    TriggerServerEvent('nebulac:server:requestState')
    cb({ ok = true })
end)

RegisterNUICallback('saveSettings', function(data, cb)
    TriggerServerEvent('nebulac:server:saveSettings', data)
    cb({ ok = true })
end)

RegisterNUICallback('adminAction', function(data, cb)
    TriggerServerEvent('nebulac:server:adminAction', data)
    cb({ ok = true })
end)

RegisterNUICallback('requestReplay', function(data, cb)
    TriggerServerEvent('nebulac:server:requestReplay', data and data.playerId)
    cb({ ok = true })
end)

if Config.Brand.Keybind and Config.Brand.Keybind ~= '' then
    RegisterKeyMapping(Config.Brand.Command or 'acpanel', 'Open AntiCheat Admin Panel', 'keyboard', Config.Brand.Keybind)
end
