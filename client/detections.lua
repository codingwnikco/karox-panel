local strikes = {}
local lastCoords = nil
local spawned = false
local blacklistedWeaponHashes = {}

AddEventHandler('playerSpawned', function()
    spawned = true
end)

CreateThread(function()
    Wait(2000)
    spawned = true
    for _, w in ipairs(Config.BlacklistedWeapons or {}) do
        blacklistedWeaponHashes[GetHashKey(w)] = w
    end
end)

local function isInSafezone(coords)
    for _, sz in ipairs(Config.Safezones or {}) do
        if #(coords - sz.coords) <= sz.radius then
            return true
        end
    end
    return false
end

local function flag(key, details, coords, requiredStrikes)
    requiredStrikes = requiredStrikes or 2
    strikes[key] = (strikes[key] or 0) + 1
    if strikes[key] >= requiredStrikes then
        strikes[key] = 0
        TriggerServerEvent('nebulac:server:reportDetection', key, details, {
            x = math.floor(coords.x * 100) / 100,
            y = math.floor(coords.y * 100) / 100,
            z = math.floor(coords.z * 100) / 100
        })
    end
end

local function resetStrike(key)
    strikes[key] = 0
end

-- ============================================================================
-- 1. MAGIC BULLET CHECK (wx_anticheat style: CEventNetworkEntityDamage)
-- ============================================================================
AddEventHandler('gameEventTriggered', function(event, data)
    if event ~= 'CEventNetworkEntityDamage' then return end
    if not Config.Detections.aimbot or not Config.Detections.aimbot.enabled then return end
    local victim, victimDied = data[1], data[4]
    if not IsPedAPlayer(victim) then return end
    local player = PlayerId()
    local playerPed = PlayerPedId()
    if victimDied and NetworkGetPlayerIndexFromPed(victim) == player and (IsPedDeadOrDying(victim, true) or IsPedFatallyInjured(victim)) then
        local killerEntity = GetPedSourceOfDeath(playerPed)
        local killerClientId = NetworkGetPlayerIndexFromPed(killerEntity)
        if killerEntity ~= playerPed and killerClientId and NetworkIsPlayerActive(killerClientId) then
            local attackerPed = GetPlayerPed(killerClientId)
            CreateThread(function()
                local attempt = 0
                for _ = 1, 3 do
                    if not HasEntityClearLosToEntityInFront(attackerPed, victim) and not HasEntityClearLosToEntity(attackerPed, victim, 17) then
                        attempt = attempt + 1
                    end
                    Wait(400)
                end
                if attempt >= 3 then
                    local coords = GetEntityCoords(playerPed)
                    TriggerServerEvent('nebulac:server:reportDetection', 'aimbot', 'Magic Bullet / Shot through solid wall', {
                        x = coords.x, y = coords.y, z = coords.z
                    })
                end
            end)
        end
    end
end)

-- ============================================================================
-- 2. NOCLIP CHECK (wx_anticheat style: 1.5s position delta while hovering)
-- ============================================================================
CreateThread(function()
    Wait(5000)
    while true do
        Wait(500)
        if Config.Detections.noclip.enabled and spawned then
            local ped = PlayerPedId()
            local oldCoords = GetEntityCoords(ped, true)
            local speed = GetEntitySpeed(ped)
            Wait(1500)
            local newCoords = GetEntityCoords(ped, true)
            local dist = #(oldCoords - newCoords)
            if dist > 10.0
                and not IsPedInParachuteFreeFall(ped)
                and not IsPedFalling(ped)
                and GetEntityHeightAboveGround(ped) > 5.0
                and not IsPedInAnyVehicle(ped, false)
                and not IsPedStill(ped)
                and not IsPedInAnyBoat(ped)
                and speed < 1.0
                and not IsPedSwimming(ped)
                and not IsPedSwimmingUnderWater(ped)
                and not IsEntityInWater(ped)
                and not IsPlayerSwitchInProgress()
            then
                flag('noclip', ('NoClip movement %.1fm in air'):format(dist), newCoords, 1)
            else
                resetStrike('noclip')
            end
        end
    end
end)

-- ============================================================================
-- 3. MAIN DETECTION LOOP (wx_anticheat checks)
-- ============================================================================
CreateThread(function()
    Wait(5000)
    while true do
        Wait(1200)
        local ped = PlayerPedId()
        if DoesEntityExist(ped) and not IsEntityDead(ped) and not IsPlayerSwitchInProgress() and spawned then
            local playerId = PlayerId()
            local coords = GetEntityCoords(ped)
            local inSafezone = isInSafezone(coords)
            local inVeh = IsPedInAnyVehicle(ped, false)
            local maxMod = Config.Limits.MaximumModifier or 1.15

            -- God Mode
            if Config.Detections.godmode.enabled and not inSafezone then
                if GetPlayerInvincible(playerId) or GetPlayerInvincible_2(playerId) or not GetEntityCanBeDamaged(ped) then
                    flag('godmode', 'Invincibility / CanBeDamaged=false', coords, 2)
                else
                    resetStrike('godmode')
                end
            end

            -- Semi-God Mode & Defense Boost (wx.antiDefenseBoost)
            if Config.Detections.semi_godmode.enabled and not inSafezone then
                local _, bulletProof, _, explosionProof, _, meleeProof = GetEntityProofs(ped)
                local defMod = GetPlayerWeaponDefenseModifier(playerId)
                local meleeDefMod = GetPlayerMeleeWeaponDefenseModifier(playerId)
                if bulletProof == 1 or explosionProof == 1 or meleeProof == 1 then
                    flag('semi_godmode', 'Entity damage proofs enabled', coords, 2)
                elseif defMod > maxMod or meleeDefMod > maxMod then
                    flag('semi_godmode', ('Defense modifier %.2fx'):format(math.max(defMod, meleeDefMod)), coords, 1)
                else
                    resetStrike('semi_godmode')
                end
            end

            -- Health & Armor Limits
            if Config.Detections.health_armor_limit.enabled then
                local hp = GetEntityHealth(ped)
                local armor = GetPedArmour(ped)
                if hp > (Config.Limits.MaxHealth or 200) then
                    flag('health_armor_limit', ('Health %d > %d'):format(hp, Config.Limits.MaxHealth), coords, 1)
                elseif armor > (Config.Limits.MaxArmor or 100) then
                    flag('health_armor_limit', ('Armor %d > %d'):format(armor, Config.Limits.MaxArmor), coords, 1)
                else
                    resetStrike('health_armor_limit')
                end
            end

            -- Invisibility (wx.antiInvisible)
            if Config.Detections.invisibility.enabled then
                local alpha = GetEntityAlpha(ped)
                if (not IsEntityVisible(ped) and not IsEntityVisibleToScript(ped)) or (alpha <= 150 and alpha ~= 0) then
                    flag('invisibility', ('Visible=%s Alpha=%d'):format(tostring(IsEntityVisible(ped)), alpha), coords, 2)
                else
                    resetStrike('invisibility')
                end
            end

            -- Disabled Ragdoll & Small Ped (wx.antiSmallPed)
            if Config.Detections.disabled_ragdoll.enabled and not inVeh and not inSafezone then
                if GetPedConfigFlag(ped, 223, true) then
                    flag('disabled_ragdoll', 'Small / Tiny Ped flag (223)', coords, 1)
                elseif not CanPedRagdoll(ped) and not IsPedClimbing(ped) and not IsPedSwimming(ped) then
                    flag('disabled_ragdoll', 'CanPedRagdoll returned false', coords, 3)
                else
                    resetStrike('disabled_ragdoll')
                end
            end

            -- Vehicle-Throwing Animations & Blacklisted Tasks (wx.TaskList)
            if Config.Detections.vehicle_throwing_anim.enabled then
                local flaggedAnim = false
                for _, item in ipairs(Config.BlacklistedAnims or {}) do
                    if IsEntityPlayingAnim(ped, item.dict, item.anim, 3) then
                        flaggedAnim = true
                        flag('vehicle_throwing_anim', ('Blacklisted anim: %s/%s'):format(item.dict, item.anim), coords, 1)
                        break
                    end
                end
                if not flaggedAnim then
                    for _, taskId in ipairs(Config.BlacklistedTasks or {}) do
                        if GetIsTaskActive(ped, taskId) then
                            flaggedAnim = true
                            flag('vehicle_throwing_anim', ('Blacklisted Task [%d]'):format(taskId), coords, 1)
                            break
                        end
                    end
                end
                if not flaggedAnim then resetStrike('vehicle_throwing_anim') end
            end

            -- Speed Hack / Fast Run / Super Jump (wx.antiFastRun & wx.antiSuperJump)
            if Config.Detections.speed_hack.enabled then
                local speed = GetEntitySpeed(ped)
                if not inVeh and IsPedRunning(ped) and not IsPedRagdoll(ped) and not IsPedClimbing(ped) and not IsPedDiving(ped) and not IsPedFalling(ped) and not IsPedInCover(ped) then
                    if speed > (Config.Limits.MaxFootSpeed or 10.5) then
                        flag('speed_hack', ('FastRun %.1f m/s'):format(speed), coords, 2)
                    else
                        resetStrike('speed_hack')
                    end
                elseif not inVeh and IsPedJumping(ped) and GetEntityHeightAboveGround(ped) > 7.0 and speed > 8.0 and not IsPedFalling(ped) and not IsPedDiving(ped) then
                    flag('speed_hack', ('SuperJump (height %.1fm)'):format(GetEntityHeightAboveGround(ped)), coords, 1)
                elseif inVeh then
                    local vehSpeed = GetEntitySpeed(GetVehiclePedIsIn(ped, false))
                    if vehSpeed > (Config.Limits.MaxVehicleSpeed or 115.0) then
                        flag('speed_hack', ('Vehicle speed %.1f m/s'):format(vehSpeed), coords, 2)
                    else
                        resetStrike('speed_hack')
                    end
                end
            end

            -- FreeCam & Spectate (wx.antiFreeCam & wx.antiSpectate)
            if Config.Detections.noclip.enabled then
                local camDist = #(coords - GetFinalRenderedCamCoord())
                local maxCam = Config.Limits.FreecamDistance or 80.0
                if NetworkIsInSpectatorMode() then
                    flag('noclip', 'Unauthorized Spectate Mode', coords, 1)
                elseif not inVeh and camDist > maxCam and not IsCinematicCamRendering() then
                    flag('noclip', ('FreeCam distance %.1fm'):format(camDist), coords, 2)
                end
            end

            -- Teleporting (wx.antiTeleport)
            if Config.Detections.teleport.enabled and lastCoords then
                local dist = #(coords - lastCoords)
                if not inVeh and dist > (Config.Limits.MaxTeleportDist or 120.0) then
                    flag('teleport', ('Teleported %.1fm'):format(dist), coords, 2)
                else
                    resetStrike('teleport')
                end
            end

            -- Aimbot / Damage Boost / Silent Aim / Explosive Ammo (wx_anticheat)
            if Config.Detections.aimbot.enabled then
                local dmgMod = GetPlayerWeaponDamageModifier(playerId)
                local meleeMod = GetPlayerMeleeWeaponDamageModifier(playerId)
                local weapon = GetSelectedPedWeapon(ped)
                local dmgType = GetWeaponDamageType(weapon)
                local minDim, maxDim = GetModelDimensions(GetEntityModel(ped))

                if dmgMod > maxMod or meleeMod > maxMod then
                    flag('aimbot', ('Weapon damage modifier %.2fx'):format(math.max(dmgMod, meleeMod)), coords, 1)
                elseif dmgType == 4 or dmgType == 5 or dmgType == 6 or dmgType == 13 then
                    flag('aimbot', ('Explosive Ammo (type %d)'):format(dmgType), coords, 1)
                elseif minDim.y < -0.29 or maxDim.z > 0.98 then
                    flag('aimbot', 'SilentAim / Modified Hitbox (x64a.rpf)', coords, 1)
                else
                    resetStrike('aimbot')
                end
            end

            -- Wallhack / Thermal / NightVision / Player Blips (wx_anticheat)
            if Config.Detections.wallhack.enabled then
                if (GetUsingseethrough() or GetUsingnightvision()) and not IsPedInAnyHeli(ped) then
                    flag('wallhack', 'Thermal / NightVision native active', coords, 2)
                else
                    local hasCheatBlip = false
                    for _, p in ipairs(GetActivePlayers()) do
                        if p ~= playerId and DoesBlipExist(GetBlipFromEntity(GetPlayerPed(p))) then
                            hasCheatBlip = true
                            break
                        end
                    end
                    if hasCheatBlip then
                        flag('wallhack', 'Player Blips ESP detected', coords, 2)
                    else
                        resetStrike('wallhack')
                    end
                end
            end

            -- Blacklisted Weapon Check
            if Config.Detections.weapon_injection.enabled then
                local weapon = GetSelectedPedWeapon(ped)
                if blacklistedWeaponHashes[weapon] then
                    RemoveWeaponFromPed(ped, weapon)
                    flag('weapon_injection', 'Blacklisted weapon: ' .. blacklistedWeaponHashes[weapon], coords, 1)
                end
            end

            lastCoords = coords
        end
    end
end)

-- ============================================================================
-- 4. ANTI LUA MOD MENUS (wx.antiMenus - texture dictionary scan)
-- ============================================================================
CreateThread(function()
    local modMenus = {
        { txd = 'HydroMenu', txt = 'HydroMenuHeader', name = 'HydroMenu' },
        { txd = 'CKGang', txt = 'VlastnimTiFotra', name = 'CKGang' },
        { txd = 'ISMMENU', txt = 'ISMMENUHeader', name = 'ISMMENU' },
        { txd = 'Fallout', txt = 'FalloutMenu', name = 'Fallout Menu' },
        { txd = 'Dopamine', txt = 'Dopameme', name = 'Dopamine Menu' },
        { txd = 'Luxmenu', txt = 'Lux meme', name = 'LuxMenu' },
        { txd = 'absoluteeulen', txt = 'Absolut', name = 'Absolut Menu' },
        { txd = 'Maestro', txt = 'maestro', name = 'Maestro Menu' },
        { txd = 'SkidMenu', txt = 'skidmenu', name = 'Skid Menu' },
        { txd = 'Lynxmenu', txt = 'Lynx', name = 'Lynx Menu' },
        { txd = 'Hydramenu', txt = 'hydramenu', name = 'Hydra Menu' },
        { txd = 'wave', txt = 'logo', name = 'Wave Menu' }
    }
    Wait(8000)
    while true do
        Wait(8000)
        if Config.Detections.wallhack.enabled then
            local ped = PlayerPedId()
            local coords = GetEntityCoords(ped)
            for _, m in ipairs(modMenus) do
                if GetTextureResolution(m.txd, m.txt).x ~= 4.0 then
                    flag('wallhack', 'Mod Menu Detected: ' .. m.name, coords, 1)
                    break
                end
            end
        end
    end
end)

-- ============================================================================
-- 5. HEARTBEAT, ANTI-STOP & SCREENSHOT + 10s REPLAY
-- ============================================================================
CreateThread(function()
    Wait(3000)
    while true do
        TriggerServerEvent('nebulac:server:heartbeat')
        Wait(5000)
    end
end)

AddEventHandler('onClientResourceStop', function(resName)
    if resName == GetCurrentResourceName() then
        local ped = PlayerPedId()
        local coords = DoesEntityExist(ped) and GetEntityCoords(ped) or vector3(0.0, 0.0, 0.0)
        TriggerServerEvent('nebulac:server:reportDetection', 'anti_stop', 'Stopped client resource: ' .. resName, {
            x = coords.x, y = coords.y, z = coords.z
        })
    end
end)

RegisterNetEvent('nebulac:client:takeScreenshot', function(webhookUrl, requestId)
    if not webhookUrl or webhookUrl == '' then
        TriggerServerEvent('nebulac:server:screenshotResult', requestId, nil)
        return
    end
    if GetResourceState('screenshot-basic') == 'started' then
        exports['screenshot-basic']:requestScreenshotUpload(webhookUrl, 'files[]', function(data)
            local url = nil
            local ok, decoded = pcall(json.decode, data or '{}')
            if ok and decoded and decoded.attachments and decoded.attachments[1] then
                url = decoded.attachments[1].url
            end
            TriggerServerEvent('nebulac:server:screenshotResult', requestId, url)
        end)
    else
        TriggerServerEvent('nebulac:server:screenshotResult', requestId, nil)
    end
end)

-- Session Replay Telemetry Loop (every 500ms -> 20 frames = posledných 10 sekúnd)
CreateThread(function()
    Wait(5000)
    while true do
        Wait(500)
        local ped = PlayerPedId()
        if DoesEntityExist(ped) then
            local coords = GetEntityCoords(ped)
            TriggerServerEvent('nebulac:server:replayFrame', {
                x = math.floor(coords.x * 10) / 10,
                y = math.floor(coords.y * 10) / 10,
                z = math.floor(coords.z * 10) / 10,
                alt = math.floor(GetEntityHeightAboveGround(ped) * 10) / 10,
                h = math.floor(GetEntityHeading(ped)),
                hp = GetEntityHealth(ped),
                ar = GetPedArmour(ped),
                spd = math.floor(GetEntitySpeed(ped) * 10) / 10,
                veh = IsPedInAnyVehicle(ped, false),
                wpn = GetSelectedPedWeapon(ped)
            })
        end
    end
end)
