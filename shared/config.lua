Config = {}

Config.Brand = {
    Name = 'KAROX AC',
    Subtitle = 'Made by nikco • Live Protection & TX Whitelist',
    Command = 'acpanel', -- Command to open in-game admin panel
    UnbanCommand = 'acub', -- Console / Admin unban command: /acub KRX-123456
    Keybind = 'F10',     -- Default keybind (optional)
    PersistBans = true   -- Ukladá bany natrvalo do databázy
}

Config.Database = {
    -- 'auto' = použije oxmysql ak beží, inak vstavanú FiveM KVP databázu (LevelDB/SQLite)
    -- Možnosti: 'auto' | 'oxmysql' | 'kvp'
    Driver = 'auto'
}

-- ============================================================================
-- OWNERS & TX WHITELIST (Tieto ID majú VŽDY plný prístup, nikdy sa neprepíšu)
-- ============================================================================
Config.Owners = {
    'license:6fe7113097dcdd357b819feb7d3862e3d9f30a5d',
    'license2:6fe7113097dcdd357b819feb7d3862e3d9f30a5d',
    'discord:750809211398651954',
    'fivem:1938706'
}

Config.TxWhitelist = {
    Enabled = true,              -- true = adminov nedetekuje | false = detekuje aj adminov (test mód)
    StrictOwnerOnly = true,      -- true = prístup do /acpanel a /acub majú LEN Config.Owners + Identifiers
    CheckTxAdminResource = false,
    AcePermissions = {
        'anticheat.owner'
    },
    Identifiers = {}
}

-- ============================================================================
-- WEB PANEL & DISCORD INTEGRATION
-- ============================================================================
Config.WebPanel = {
    Enabled = true,
    ApiKey = 'CHANGE_ME_SUPER_SECRET_KEY_12345', -- Used by GitHub Pages Web Panel
    Login = {
        Username = 'nikco',
        Password = 'karox123' -- Zmeň si na vlastné heslo!
    },
    AllowOrigins = '*',
    ScreenshotEnabled = true, -- Snímanie obrazovky (vyžaduje screenshot-basic na serveri)
    DiscordWebhook = 'https://discord.com/api/webhooks/1581610453417857105/APDTK0sceP6B_MPFuaNM6jCxZFfknRTlwirJ_VbnojA4AQ3lNuhuI129u-JVVDUP09Zh'
}

-- ============================================================================
-- TESTING & FALSE-POSITIVE PROTECTION
-- Start with "warn" mode on new servers to spot false positives!
-- ============================================================================
Config.Safezones = {
    -- Example safezones where combat/damage/ragdoll checks are relaxed
    { name = 'Pillbox Hospital', coords = vector3(298.6, -584.4, 43.2), radius = 45.0 },
    { name = 'Legion Square',    coords = vector3(195.1, -933.9, 30.7), radius = 60.0 }
}

Config.Limits = {
    MaxHealth = 200,
    MaxArmor = 100,
    MaxFootSpeed = 10.5,       -- m/s (wx.antiFastRun)
    MaxVehicleSpeed = 115.0,   -- m/s (~414 km/h)
    MaxTeleportDist = 120.0,   -- meters per check interval without vehicle/spawn
    FreecamDistance = 80.0,    -- meters (wx.freecamDistance)
    MaximumModifier = 1.15,    -- max weapon/defense modifier (wx.maximumModifier)
    EntitySpawnRateLimit = 6,  -- max entities per 5 seconds per player
    ExplosionRateLimit = 10,   -- max explosions per 10 seconds
    TriggerRateLimit = 12      -- max protected trigger calls per 5 seconds
}

Config.BlacklistedTasks = { 100, 101, 151, 221, 222 }

-- ============================================================================
-- KEY DETECTION CATEGORIES
-- Modes: "warn" | "kick" | "ban"
-- ============================================================================
Config.Detections = {
    -- 1. Player & Health Checks
    godmode = {
        label = 'God Mode',
        category = 'player_health',
        enabled = true,
        mode = 'warn',
        description = 'Detects full player invincibility flags.'
    },
    semi_godmode = {
        label = 'Semi-God Mode',
        category = 'player_health',
        enabled = true,
        mode = 'warn',
        description = 'Detects abnormal health regeneration or proof flags.'
    },
    health_armor_limit = {
        label = 'Health / Armor Limit',
        category = 'player_health',
        enabled = true,
        mode = 'kick',
        description = 'Flags health or armor above configured maximums.'
    },
    invisibility = {
        label = 'Invisibility',
        category = 'player_health',
        enabled = true,
        mode = 'warn',
        description = 'Detects invisible ped state or zero alpha.'
    },
    disabled_ragdoll = {
        label = 'Disabled Ragdoll',
        category = 'player_health',
        enabled = true,
        mode = 'warn',
        description = 'Flags anti-ragdoll / CanPedRagdoll bypasses.'
    },
    vehicle_throwing_anim = {
        label = 'Vehicle-Throwing Animations',
        category = 'player_health',
        enabled = true,
        mode = 'kick',
        description = 'Detects malicious animations used to fling vehicles/peds.'
    },

    -- 2. Movement & Combat Exploits
    speed_hack = {
        label = 'Speed Hack',
        category = 'movement_combat',
        enabled = true,
        mode = 'warn',
        description = 'Detects on-foot or vehicle speed multiplier hacks.'
    },
    noclip = {
        label = 'Noclip / Freecam',
        category = 'movement_combat',
        enabled = true,
        mode = 'kick',
        description = 'Detects disabled collision, flying, or unauthorized freecam.'
    },
    teleport = {
        label = 'Teleporting',
        category = 'movement_combat',
        enabled = true,
        mode = 'warn',
        description = 'Flags sudden coordinate jumps without legitimate teleport.'
    },
    aimbot = {
        label = 'Aimbot / Silent Aim',
        category = 'movement_combat',
        enabled = true,
        mode = 'warn',
        description = 'Detects abnormal camera snap angles & damage modifiers.'
    },
    wallhack = {
        label = 'Wallhack / ESP',
        category = 'movement_combat',
        enabled = true,
        mode = 'warn',
        description = 'Detects thermal/nightvision & entity ESP native abuse.'
    },

    -- 3. Spawning & Events
    entity_spawn = {
        label = 'Unauthorized Entity/Vehicle Spawn',
        category = 'spawning_events',
        enabled = true,
        mode = 'ban',
        description = 'Blocks blacklisted or rate-limited vehicle/ped/prop spawns.'
    },
    weapon_injection = {
        label = 'Weapon Injection',
        category = 'spawning_events',
        enabled = true,
        mode = 'ban',
        description = 'Catches unauthorized weapon spawning and explosive ammo.'
    },
    blocked_trigger = {
        label = 'Blocked Server Trigger Calls',
        category = 'spawning_events',
        enabled = true,
        mode = 'ban',
        description = 'Catches honeypot & blacklisted server event triggers.'
    },
    anti_stop = {
        label = 'Anti-Stop / Resource Tamper',
        category = 'spawning_events',
        enabled = true,
        mode = 'ban',
        description = 'Bans players attempting to stop or block KaroX AC.'
    }
}

Config.BlacklistedModels = {
    'rhino', 'hydra', 'lazer', 'khanjali', 'oppressor', 'oppressor2',
    'avenger', 'chernobog', 'cargoplane', 'jet', 'titan', 'blimp', 'blimp2'
}

Config.BlacklistedWeapons = {
    'WEAPON_RAILGUN', 'WEAPON_MINIGUN', 'WEAPON_RPG', 'WEAPON_HOMINGLAUNCHER',
    'WEAPON_GRENADELAUNCHER', 'WEAPON_COMPACTLAUNCHER', 'WEAPON_RAYMINIGUN',
    'WEAPON_RAYCARBINE', 'WEAPON_RAYPISTOL'
}

Config.BlockedEvents = {
    'esx_ambulancejob:revive',
    'esx:giveInventoryItem',
    'esx_society:withdrawMoney',
    'QBCore:Server:AddItem',
    'adminmenu:allowall',
    'antilynx8:anticheat',
    'mellotrainer:adminTempBan'
}

Config.BlacklistedAnims = {
    { dict = 'rcmpaparazzo_2', anim = 'shag_loop_poppy' },
    { dict = 'mp_player_int_upperwank', anim = 'mp_player_int_wank_01' },
    { dict = 'anim@mp_player_intcelebrationmale@air_shagging', anim = 'air_shagging' },
    { dict = 'misscarsteal4@actor', anim = 'actor_berating_loop' }
}
