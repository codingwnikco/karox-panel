# KaroX AC (FiveM) — Made by nikco

Electron-inspired FiveM AntiCheat s **TX Whitelistom**, **Anti-Stop ochranou**, **In-Game NUI panelom** a **Live Online Web Panelom** pripraveným na bezplatný hosting cez **GitHub Pages**.

## Funkcie a Detekcie

### 1. Player & Health Checks
- **God Mode** (`godmode`) — detekcia nesmrteľnosti (`GetPlayerInvincible` / `CanBeDamaged`)
- **Semi-God Mode** (`semi_godmode`) — detekcia damage proofs (`GetEntityProofs`)
- **Health / Armor Limit** (`health_armor_limit`) — prekročenie maximálneho HP alebo Armor
- **Invisibility** (`invisibility`) — neviditeľnosť peda alebo nízka alpha
- **Disabled Ragdoll** (`disabled_ragdoll`) — vypnutý ragdoll (`CanPedRagdoll`)
- **Vehicle-Throwing Animations** (`vehicle_throwing_anim`) — detekcia zakázaných animácií na hádzanie vozidiel

### 2. Movement & Combat Exploits
- **Speed Hack** (`speed_hack`) — prekročenie max rýchlosti pešo aj vo vozidle
- **Noclip / Freecam** (`noclip`) — lietanie nad zemou alebo vzdialená kamera
- **Teleporting** (`teleport`) — náhle skoky súradníc
- **Aimbot / Silent Aim** (`aimbot`) — úprava damage modifiera zbraní
- **Wallhack / ESP** (`wallhack`) — zneužitie thermal/nightvision nativov

### 3. Spawning, Events & Anti-Stop
- **Unauthorized Entity/Vehicle Spawn** (`entity_spawn`) — blacklist modelov + rate limit spawnov (`entityCreating`)
- **Weapon Injection** (`weapon_injection`) — blokovanie `giveWeaponEvent` a zakázaných zbraní
- **Blocked Server Trigger Calls** (`blocked_trigger`) — honeypot eventy + export `ProtectTrigger`
- **Anti-Stop / Resource Tamper** (`anti_stop`) — heartbeat watchdog + `onClientResourceStop` ochrana (okamžitý ban pri pokuse stopnúť alebo zamraziť KaroX AC)

## TX Whitelist (Aby adminov nedetekovalo)
V `shared/config.lua` je zapnutý `Config.TxWhitelist`:
- Automaticky rozpoznáva **txAdmin** adminov (`txAdmin:events:adminAuth`).
- Kontroluje ACE oprávnenia (`txadmin.operator`, `txadmin.menu`, `command.tx`, `anticheat.bypass`, `group.admin`, `group.superadmin`).
- Podporuje manuálne identifikátory (`license:`, `discord:`, `steam:`), ktoré môžeš pridávať aj priamo cez in-game alebo web panel.

## Ban ID (`KRX-XXXXXX`) a Unban príkaz
- Každý ban dostane unikátne ID vo formáte `KRX-123456` a hráčovi sa zobrazí česká ban obrazovka.
- Odstránenie banu cez konzolu servera (alebo v hre pre TX-whitelisted adminov):
  ```
  acub KRX-123456
  ```
  (alebo v hre `/acub KRX-123456`)

## Inštalácia do FiveM
1. Skopíruj celý priečinok (okrem `web-panel/`, ak chceš) do `resources/[local]/karox-ac`.
2. V `shared/config.lua` si zmeň `Config.WebPanel.ApiKey` na vlastné tajné heslo.
3. Do `server.cfg` pridaj:
   ```cfg
   ensure karox-ac
   ```
4. V hre otvoríš admin panel príkazom `/acpanel` (alebo klávesou `F10`).

## Online Live Web Panel zadarmo cez GitHub Pages
1. Nahraj repozitár na GitHub a zapni **Settings → Pages**.
2. Na stránke zadaj:
   - **Server URL**: `http://tvoja-ip-servera:30120/karox-ac`
   - **X-API-Key**: rovnaký kľúč ako v `Config.WebPanel.ApiKey`
3. Klikni **Connect** — panel sa automaticky aktualizuje každé 3 sekundy (alebo použi **Demo Mode** pre náhľad).
