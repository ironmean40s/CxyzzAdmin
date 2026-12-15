local RESOURCE = GetCurrentResourceName()

local reports = {}
local frozenPlayers = {}
local mutedPlayers = {}
local bans = {}
local dutySessions = {}
local joinedAt = {}
local cachedPlayers = {}
local auditLogs = {}
local punishmentHistory = {}
local noclipPlayers = {}

local reportCooldowns = {}
local actionLocks = {}
local reportCounter = 0
local resourceStartedAt = os.time()

local function trim(value)
    return tostring(value or ""):match("^%s*(.-)%s*$")
end

local function permission(node)
    return ("%s.%s"):format(Config.PermissionPrefix, node)
end

local function hasAce(source, node)
    return source == 0 or IsPlayerAceAllowed(source, permission(node))
end

local function onDuty(source)
    return source == 0 or dutySessions[source] ~= nil
end

local function activeStaff(source)
    return hasAce(source, "menu.open") and (not Config.RequireDuty or onDuty(source))
end

AddEventHandler("playerJoining", function()
    joinedAt[tonumber(source)] = os.time()
end)

local function sessionStart(source)
    if Config.RequireDuty then
        return dutySessions[source] and dutySessions[source].clockIn or 0
    end
    if not joinedAt[source] then joinedAt[source] = os.time() end
    return joinedAt[source]
end

local function allowed(source, node)
    if source == 0 then
        return true
    end

    if node == "duty.toggle" then
        return hasAce(source, node)
    end

    return hasAce(source, node)
        and (not Config.RequireDuty or onDuty(source))
end

local function notify(source, message, kind)
    if source and source > 0 then
        TriggerClientEvent("cxyzzadmin:notification", source, {title = kind == "error" and "Action unavailable" or "CxyzzAdmin", message = message, kind = kind})
    end
end

local function getIdentifiers(source)
    local output = {}

    for index = 0, GetNumPlayerIdentifiers(source) - 1 do
        local identifier = GetPlayerIdentifier(source, index)

        if identifier then
            local identifierType = identifier:match("^([^:]+):") or "unknown"
            output[identifierType] = identifier
        end
    end

    return output
end

local function identifierValues(value)
    local output = {}

    if type(value) ~= "table" then
        return output
    end

    for _, identifier in pairs(value) do
        if type(identifier) == "string" and identifier ~= "" then
            output[#output + 1] = identifier
        end
    end

    return output
end

local function identifiersMatch(first, second)
    local lookup = {}

    for _, identifier in ipairs(identifierValues(first)) do
        lookup[identifier] = true
    end

    for _, identifier in ipairs(identifierValues(second)) do
        if lookup[identifier] then
            return true
        end
    end

    return false
end

local function isImmune(player)
    return IsPlayerAceAllowed(player, permission("player.immune"))
end

local function cachedImmune(entry)
    for _, identifier in ipairs(identifierValues(entry.identifiers)) do
        if IsPrincipalAceAllowed("identifier." .. identifier, permission("player.immune")) then
            return true
        end
    end
    for _, id in ipairs(GetPlayers()) do
        local player = tonumber(id)
        if identifiersMatch(entry.identifiers, getIdentifiers(player)) and isImmune(player) then
            return true
        end
    end
    return entry.immune == true
end

local function getDiscordId(source)
    local discordIdentifier = getIdentifiers(source).discord

    if not discordIdentifier then
        return "Not linked"
    end

    return discordIdentifier:gsub("discord:", "")
end

local function getDiscordMention(source)
    local discordId = getDiscordId(source)

    if discordId ~= "Not linked" then
        return ("<@%s>"):format(discordId)
    end

    return GetPlayerName(source) or "Unknown"
end

local function discordMentionFromIdentifiers(identifiers)
    local discordIdentifier = type(identifiers) == "table" and identifiers.discord or nil

    if not discordIdentifier or discordIdentifier == "" then
        return "N/A"
    end

    return ("<@%s>"):format(discordIdentifier:gsub("discord:", ""))
end

local function playerLogInfo(source, fallbackName, storedIdentifiers)
    local playerSource = tonumber(source)
    local online = playerSource and GetPlayerName(playerSource) ~= nil
    local identifiers = online and getIdentifiers(playerSource) or (storedIdentifiers or {})

    return {
        name = online and (GetPlayerName(playerSource) or "Unknown") or (fallbackName or "Unknown"),
        id = playerSource or "N/A",
        discord = discordMentionFromIdentifiers(identifiers),
        steam = identifiers.steam or "N/A",
        license = identifiers.license or "N/A"
    }
end

local function codeValue(value)
    return '`' .. tostring(value or 'N/A'):gsub('`', "'"):gsub('[\r\n]', ' ') .. '`'
end
local function logIdentifiers(player)
    return ('Discord ID: %s\nSteam ID: %s\nLicense: %s'):format(player.discord, codeValue(player.steam), codeValue(player.license))
end
local function punishmentLogDescription(player, reason, staffAction, staffMention, extraLines)
    local lines = {('Player: %s (#%s)'):format(player.name, player.id), ('Reason: %s'):format(reason or 'No reason provided'), ('%s: %s'):format(staffAction, staffMention or 'N/A')}
    if extraLines and #extraLines > 0 then
        lines[#lines+1] = ''
        for _, line in ipairs(extraLines) do lines[#lines+1] = line end
    end
    lines[#lines+1] = ''
    lines[#lines+1] = logIdentifiers(player)
    return table.concat(lines, '\n')
end
local function reportLogDescription(report, staffAction, staffMention, closeNote)
    local player = playerLogInfo(report.playerId, report.playerName, report.identifiers)
    local lines = {('Player: %s (#%s)'):format(player.name, player.id), 'Report ID: '..codeValue(report.id), '**Reason:** '..codeValue(report.reason)}
    if closeNote then lines[#lines+1] = 'Close Note: **'..closeNote..'**' end
    lines[#lines+1] = staffAction..': '..staffMention
    lines[#lines+1] = ''
    lines[#lines+1] = logIdentifiers(player)
    return table.concat(lines, '\n')
end

local function playerLabel(source)
    return ("%s (#%s)"):format(
        GetPlayerName(source) or "Unknown",
        source
    )
end

local function actorLabel(source)
    if source == 0 then
        return "Server Console"
    end

    return playerLabel(source)
end

local function getNestedWebhook(category, title)
    local webhooks = Config.Webhooks or {}
    title = tostring(title or ""):lower()

    if category == "duty" then
        return webhooks.Duty
    end

    if category == "warn" then
        return webhooks.Punishments and webhooks.Punishments.Warn
    end

    if category == "kick" then
        return webhooks.Punishments and webhooks.Punishments.Kick
    end

    if category == "ban" then
        if title:find("permanent", 1, true) then
            return webhooks.Punishments and webhooks.Punishments.PermBan
        end

        return webhooks.Punishments and webhooks.Punishments.TempBan
    end

    if category == "unban" then
        return webhooks.Punishments and webhooks.Punishments.Unban
    end

    if category == "freeze" then
        return webhooks.Punishments and webhooks.Punishments.Freeze
    end

    if category == "mute" then
        return webhooks.Punishments and webhooks.Punishments.Mute
    end

    if category == "reportClaim" then
        return webhooks.Reports and webhooks.Reports.Claimed
    end

    if category == "reportClose" then
        return webhooks.Reports and webhooks.Reports.Closed
    end

    if category == "report" then
        return webhooks.Reports and (
            webhooks.Reports.Created
            or webhooks.Reports.Claimed
            or webhooks.Reports.Closed
        )
    end

    if category == "teleport" then
        return webhooks.Staff and webhooks.Staff.Teleport
    end

    if category == "cleanup" then
        return webhooks.Staff and webhooks.Staff.Cleanup
    end

    if category == "audit" then
        return webhooks.Audit or webhooks.General
    end

    return nil
end

local function webhookFor(category, title)
    local webhooks = Config.Webhooks or {}

    local webhook = getNestedWebhook(category, title)

    if not webhook or webhook == "" then
        webhook = webhooks[category]
    end

    if not webhook or webhook == "" then
        webhook = webhooks.General or webhooks.general
    end

    return webhook
end

local function getDiscordColor(category)
    local colors = Config.DiscordColors or {}

    local categoryColors = {
        duty = colors.Duty,
        kick = colors.Kick,
        ban = colors.Ban,
        warn = colors.Warn,
        mute = colors.Mute,
        freeze = colors.Freeze,
        teleport = colors.Teleport,
        report = colors.Report,
        reportClaim = colors.Report,
        reportClose = colors.Report,
        cleanup = colors.Warning,
        unban = colors.Success,
        audit = colors.Success,
        general = colors.Success
    }

    if categoryColors[category] then
        return categoryColors[category]
    end

    if Config.Colors and Config.Colors[category] then
        return Config.Colors[category]
    end

    return colors.Success or 5793266
end

local function discordLog(category, title, description, fields, color)
    if not Config.EnableDiscordLogs then
        return
    end

    local webhook = webhookFor(category, title)

    if not webhook or webhook == "" then
        return
    end

    local embed = {
        title = tostring(title or "CxyzzAdmin Log"),
        description = tostring(description or ""),
        color = color or getDiscordColor(category),
        fields = fields or {},
        footer = {
            text = "CxyzzAdmin Loging"
        },
        timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ")
    }

    if Config.WebhookLogoURL and Config.WebhookLogoURL:match("^https://") then
        embed.thumbnail = {url = Config.WebhookLogoURL}
    end
    PerformHttpRequest(
        webhook,
        function()
        end,
        "POST",
        json.encode({
            username = "CxyzzAdmin",
            allowed_mentions = { parse = {} },
            embeds = { embed }
        }),
        {
            ["Content-Type"] = "application/json"
        }
    )
end

local function formatDuration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))

    return ("%02dh %02dm %02ds"):format(
        math.floor(seconds / 3600),
        math.floor((seconds % 3600) / 60),
        seconds % 60
    )
end

local function formatDate(timestamp)
    return os.date("%A, %d %B %Y %H:%M", timestamp)
end

local function dutyLog(source, clockedIn, session)
    local now = os.time()
    local fields = {{name='Clocked In', value=('<t:%d:R>'):format(session.clockIn), inline=true}}
    if not clockedIn then fields[#fields+1] = {name='Ended', value=('<t:%d:R>'):format(now), inline=true} end
    fields[#fields+1] = {name='Identifier', value=GetPlayerName(source) or session.name or 'Unknown', inline=false}
    if not clockedIn then
        local elapsed = math.max(0, now-session.clockIn)
        fields[#fields+1] = {name=('Total Time: %d hours %d minutes %d seconds'):format(math.floor(elapsed/3600), math.floor(elapsed%3600/60), elapsed%60), value='\226\128\139', inline=false}
    end
    discordLog('duty','Staff Duty Session',('%s Clocked %s as staff.'):format(getDiscordMention(source),clockedIn and 'on' or 'off'),fields,clockedIn and 5763719 or 15548997)
end

local function loadJsonFile(path, fallback)
    local raw = LoadResourceFile(RESOURCE, path)

    if not raw or raw == "" then
        return fallback
    end

    local success, decoded = pcall(json.decode, raw)

    if not success or type(decoded) ~= "table" then
        return fallback
    end

    return decoded
end

local function saveJsonFile(path, value)
    SaveResourceFile(
        RESOURCE,
        path,
        json.encode(value),
        -1
    )
end

local function loadCachedPlayers()
    cachedPlayers = loadJsonFile("data/cached_players.json", {})
end

local function saveCachedPlayers()
    saveJsonFile("data/cached_players.json", cachedPlayers)
end

local function pruneCachedPlayers()
    local now = os.time()
    local changed = false
    for i = #cachedPlayers, 1, -1 do
        local leftAt = tonumber(cachedPlayers[i].leftAt) or 0
        if leftAt <= now - 1800 then
            table.remove(cachedPlayers, i)
            changed = true
        end
    end
    if changed then saveCachedPlayers() end
    return changed
end

local function publishCachedPlayers()
    for _, id in ipairs(GetPlayers()) do
        local player = tonumber(id)
        if allowed(player, "menu.open") and allowed(player, "cachedplayers.view") then
            TriggerClientEvent("cxyzzadmin:updateData", player, {cachedPlayers = cachedPlayers})
        end
    end
end

local function loadBans()
    bans = loadJsonFile("data/bans.json", {})
end

local function saveBans()
    saveJsonFile("data/bans.json", bans)
end

local function loadAudit()
    auditLogs = loadJsonFile("data/audit_logs.json", {})
end

local function saveAudit()
    saveJsonFile("data/audit_logs.json", auditLogs)
end

local function loadPunishments()
    punishmentHistory = loadJsonFile("data/punishments.json", {})
end

local function savePunishments()
    saveJsonFile("data/punishments.json", punishmentHistory)
end

local function cleanExpiredPunishments()
    if Config.AutoClearPunishmentHistory == false then return end
    local days = tonumber(Config.PunishmentHistoryRetentionDays) or 30
    if days <= 0 or days ~= days or days == math.huge then days = 30 end
    local cutoff = os.time() - days * 24 * 60 * 60
    local changed = false

    for key, entries in pairs(punishmentHistory) do
        if type(entries) == "table" then
            for index = #entries, 1, -1 do
                local timestamp = tonumber(entries[index].timestamp or 0)

                if timestamp <= cutoff then
                    table.remove(entries, index)
                    changed = true
                end
            end

            if #entries == 0 then
                punishmentHistory[key] = nil
                changed = true
            end
        else
            punishmentHistory[key] = nil
            changed = true
        end
    end

    if changed then
        savePunishments()
    end
end

local function historyKey(identifiers)
    if type(identifiers) ~= "table" then
        return nil
    end

    return identifiers.license
        or identifiers.fivem
        or identifiers.discord
        or identifiers.steam
end

local function getPunishmentHistory(identifiers)
    cleanExpiredPunishments()

    local key = historyKey(identifiers)

    if not key then
        return {}
    end

    return punishmentHistory[key] or {}
end

local function addPunishment(
    targetIdentifiers,
    punishmentType,
    reason,
    staff
)
    local key = historyKey(targetIdentifiers)

    if not key then
        return
    end

    punishmentHistory[key] = punishmentHistory[key] or {}

    table.insert(punishmentHistory[key], 1, {
        type = punishmentType,
        reason = reason,
        staff = staff,
        timestamp = os.time()
    })

    savePunishments()
end

local function addAudit(source, action, description, target)
    auditLogs[#auditLogs + 1] = {
        timestamp = os.time(),
        action = action,
        description = description,
        actor = source == 0 and "Server Console" or playerLabel(source),
        actorDiscord = source == 0 and "Console" or getDiscordId(source),
        target = target
    }

    while #auditLogs > 500 do
        table.remove(auditLogs, 1)
    end

    saveAudit()
end

local function cleanExpiredBans()
    local now = os.time()
    local changed = false

    for index = #bans, 1, -1 do
        local expiresAt = tonumber(bans[index].expiresAt or 0)

        if expiresAt > 0 and expiresAt <= now then
            table.remove(bans, index)
            changed = true
        end
    end

    if changed then
        saveBans()
    end
end

local function getDutyStaff()
    local output = {}

    for _, playerId in ipairs(GetPlayers()) do
        local source = tonumber(playerId)
        local session = dutySessions[source]
        if GetPlayerName(source) and activeStaff(source) then
            output[#output + 1] = {
                id = source,
                name = GetPlayerName(source),
                clockIn = sessionStart(source),
                elapsed = math.max(0, os.time() - sessionStart(source)),
                clockedIn = session ~= nil,
                discordId = getDiscordId(source),
                avatar = nil
            }
        end
    end

    table.sort(output, function(first, second)
        return first.clockIn < second.clockIn
    end)

    return output
end

local function getPlayers(requester)
    local output = {}

    for _, playerId in ipairs(GetPlayers()) do
        local source = tonumber(playerId)
        local identifiers = getIdentifiers(source)

        output[#output + 1] = {
            id = source,
            name = GetPlayerName(source) or "Unknown",
            ping = GetPlayerPing(source),
            avatar = nil,
            identifiers = (
                Config.ShowStaffIdentifiers
                and allowed(requester, "player.identifiers")
            ) and identifiers or nil,
            punishmentHistory = getPunishmentHistory(identifiers),
            frozen = frozenPlayers[source] == true,
            muted = mutedPlayers[source] == true,
            onDuty = onDuty(source),
            activeStaff = activeStaff(source)
        }
    end

    table.sort(output, function(first, second)
        return first.id < second.id
    end)

    return output
end

local function reportList()
    local output = {}

    for _, report in pairs(reports) do
        output[#output + 1] = report
    end

    table.sort(output, function(first, second)
        return first.id > second.id
    end)

    return output
end

local function syncStaff()
    local reportData = reportList()

    local data = {
        dutyStaff = getDutyStaff(),
        requireDuty = Config.RequireDuty,
        serverStatus = {
            uptime = os.time() - resourceStartedAt,
            players = #GetPlayers(),
            maxPlayers = GetConvarInt("sv_maxclients", 64),
            reports = #reportData
        }
    }

    for _, playerId in ipairs(GetPlayers()) do
        local source = tonumber(playerId)

        if allowed(source, "menu.open") then
            local session = dutySessions[source]
            data.reports = allowed(source, "reports.view") and reportData or {}
            data.staff = {id = source, name = GetPlayerName(source), clockIn = sessionStart(source), discordId = getDiscordId(source)}
            TriggerClientEvent(
                "cxyzzadmin:syncData",
                source,
                data
            )
        end
    end
end

local function requirePermission(source, node)
    if allowed(source, node) then
        return true
    end

    local message

    if (
        hasAce(source, node)
        and Config.RequireDuty
        and not onDuty(source)
    ) then
        message = "You must use /staffduty first."
    else
        message = ("Missing permission: %s"):format(permission(node))
    end

    notify(source, message, "error")

    return false
end

local function validTarget(source, target)
    target = tonumber(target)

    if not target or not GetPlayerName(target) then
        notify(source, "Player is no longer online.", "error")
        return nil
    end

    return target
end

local function permissionPayload(source)
    local nodes = {
        "cachedplayers.view",
        "cachedplayers.ban",
        "reports.view",
        "reports.claim",
        "reports.close",
        "player.kick",
        "player.ban.temporary",
        "player.ban.permanent",
        "player.freeze",
        "player.spectate",
        "player.teleport.vehicle", "player.heal",
        "player.mute",
        "player.warn",
        "player.teleport.to",
        "player.teleport.bring",
        "player.identifiers",
        "banlist.view",
        "banlist.unban",
        "management.view",
        "server.cleanup.cars",
        "server.cleanup.props",
        "server.cleanup.peds",
        "punishments.clear",
        "staff.noclip"
    }

    local output = {}

    for _, node in ipairs(nodes) do
        output[node:gsub("%.", "_")] = allowed(source, node)
    end

    return output
end

if Config.RequireDuty then
RegisterCommand(Config.DutyCommand, function(source)
    if source == 0 then
        print("CxyzzAdmin: /staffduty is player-only.")
        return
    end

    if not hasAce(source, "duty.toggle") then
        notify(
            source,
            "You are not assigned to a staff ACE group.",
            "error"
        )
        return
    end

    if dutySessions[source] then
        local session = dutySessions[source]

        TriggerClientEvent("cxyzzadmin:setNoclip", source, false)

        if noclipPlayers[source] then
            noclipPlayers[source] = nil

            TriggerClientEvent(
                "cxyzzadmin:noclipVisibility",
                -1,
                source,
                false
            )
        end

        dutyLog(source, false, session)

        addAudit(
            source,
            "Duty Clock Out",
            ("%s clocked out after %s."):format(
                playerLabel(source),
                formatDuration(os.time() - session.clockIn)
            ),
            playerLabel(source)
        )

        dutySessions[source] = nil

        if Config.RequireDuty then
            TriggerClientEvent("cxyzzadmin:forceClose", source, "You are now off duty. Staff access removed.")
        else

        end
        TriggerClientEvent("cxyzzadmin:notification", source, {title="Staff Duty", message="You Deactivated as Staff", kind="dutyOff"})
    else
        local session = {
            clockIn = os.time()
        }

        dutySessions[source] = session
        TriggerClientEvent("cxyzzadmin:notification", source, {title="Staff Duty", message="You Activated as Staff", kind="dutyOn"})

        dutyLog(source, true, session)

        addAudit(
            source,
            "Duty Clock In",
            ("%s clocked in for staff duty."):format(
                playerLabel(source)
            ),
            playerLabel(source)
        )
    end

    syncStaff()
end, false)
end

RegisterNetEvent("cxyzzadmin:requestNoclipToggle", function()
    local source = source

    if (
        not allowed(source, "staff.noclip")
    ) then
        TriggerClientEvent("cxyzzadmin:setNoclip", source, false)
        return
    end

    TriggerClientEvent("cxyzzadmin:toggleNoclip", source)
end)

RegisterNetEvent("cxyzzadmin:noclipStateChanged", function(enabled)
    local source = source
    enabled = enabled == true

    if enabled and (
        not allowed(source, "staff.noclip")
    ) then
        enabled = false
        TriggerClientEvent("cxyzzadmin:setNoclip", source, false)
    end

    if enabled then
        noclipPlayers[source] = true
    else
        noclipPlayers[source] = nil
    end

    TriggerClientEvent(
        "cxyzzadmin:noclipVisibility",
        -1,
        source,
        enabled
    )
end)

RegisterNetEvent("cxyzzadmin:requestOpen", function(returnPlayerId)
    local source = source

    if not requirePermission(source, "menu.open") then
        return
    end

    pruneCachedPlayers()
    local session = dutySessions[source]

    TriggerClientEvent("cxyzzadmin:open", source, {
        returnPlayerId = tonumber(returnPlayerId) or false,
        players = getPlayers(source),
        cachedPlayers = allowed(source, "cachedplayers.view")
            and cachedPlayers
            or {},
        reports = allowed(source, "reports.view")
            and reportList()
            or {},
        dutyStaff = getDutyStaff(),
        requireDuty = Config.RequireDuty,
        bans = allowed(source, "banlist.view")
            and bans
            or {},
        permissions = permissionPayload(source),
        staff = {
            id = source,
            name = GetPlayerName(source) or "Staff",
            clockIn = sessionStart(source),
            discordId = getDiscordId(source)
        },
        serverStatus = {
            uptime = os.time() - resourceStartedAt,
            players = #GetPlayers(),
            maxPlayers = GetConvarInt("sv_maxclients", 64),
            reports = #reportList()
        }
    })
end)

RegisterNetEvent("cxyzzadmin:refresh", function()
    local source = source

    if not allowed(source, "menu.open") then
        return
    end

    pruneCachedPlayers()
    TriggerClientEvent("cxyzzadmin:updateData", source, {
        players = getPlayers(source),
        cachedPlayers = allowed(source, "cachedplayers.view")
            and cachedPlayers
            or {},
        reports = allowed(source, "reports.view")
            and reportList()
            or {},
        dutyStaff = getDutyStaff(),
        requireDuty = Config.RequireDuty,
        bans = allowed(source, "banlist.view")
            and bans
            or {},
        serverStatus = {
            uptime = os.time() - resourceStartedAt,
            players = #GetPlayers(),
            maxPlayers = GetConvarInt("sv_maxclients", 64),
            reports = #reportList()
        }
    })
end)

RegisterNetEvent("cxyzzadmin:createReport", function(reason)
    local source = source

    reason = trim(reason):sub(1, Config.MaxReportLength)

    if reason == "" then
        return
    end

    local playerIdentifiers = getIdentifiers(source)

    local cooldownKey = playerIdentifiers.license
        or playerIdentifiers.fivem
        or tostring(source)

    local now = os.time()
    local cooldown = tonumber(Config.ReportCooldownSeconds) or 60

    local remaining = cooldown - (
        now - (reportCooldowns[cooldownKey] or 0)
    )

    if remaining > 0 then
        return
    end

    local activeReportCount = 0

    for _, existingReport in pairs(reports) do
        if existingReport.status ~= "closed" then
            activeReportCount = activeReportCount + 1
        end
    end

    local maxActiveReports = tonumber(Config.MaxActiveReports) or 50

    if activeReportCount >= maxActiveReports then
        return
    end

    reportCooldowns[cooldownKey] = now
    reportCounter = reportCounter + 1

    reports[reportCounter] = {
        id = reportCounter,
        playerId = source,
        playerName = GetPlayerName(source) or "Unknown",
        identifiers = getIdentifiers(source),
        avatar = nil,
        reason = reason,
        status = "open",
        createdAt = now
    }

    for _, staffId in ipairs(GetPlayers()) do
        local staffSource = tonumber(staffId)

        if allowed(staffSource, "reports.view") then
            TriggerClientEvent(
                "cxyzzadmin:reportCallAlert",
                staffSource,
                {
                    playerName = GetPlayerName(source) or "Unknown",
                    playerId = source,
                    reason = reason,
                    reportId = reportCounter
                }
            )
        end
    end

    discordLog('report','New Report',('%s created a report.\nReport ID: %s\n**Reason:** %s\nDiscord ID: %s'):format(playerLabel(source),codeValue(reportCounter),codeValue(reason),getDiscordMention(source)))

    syncStaff()
end)

RegisterNetEvent("cxyzzadmin:claimReport", function(reportId)
    local source = source

    if not requirePermission(source, "reports.claim") then
        return
    end

    local report = reports[tonumber(reportId)]

    if not report or report.status == "closed" then
        return
    end

    if report.claimedBy and report.claimedBy ~= source then
        return
    end

    report.status = "claimed"
    report.claimedBy = source
    report.claimedByName = GetPlayerName(source) or "Staff"

    discordLog(
        "reportClaim",
        "Report Claimed",
        reportLogDescription(
            report,
            "Claimed By",
            getDiscordMention(source)
        )
    )

    addAudit(
        source,
        "Report Claimed",
        ("%s claimed report #%s from %s."):format(
            playerLabel(source),
            report.id,
            report.playerName
        ),
        ("%s (#%s)"):format(
            report.playerName,
            report.playerId
        )
    )

    syncStaff()
end)

RegisterNetEvent("cxyzzadmin:closeReport", function(reportId, note)
    local source = source

    if not requirePermission(source, "reports.close") then
        return
    end

    local report = reports[tonumber(reportId)]

    if not report then
        return
    end

    if (
        report.claimedBy
        and report.claimedBy ~= source
        and not allowed(source, "reports.close.any")
    ) then
        return
    end

    report.status = "closed"
    report.closedBy = source
    report.closedByName = GetPlayerName(source) or "Staff"
    report.closeNote = trim(note):sub(1, 200)

    discordLog(
        "reportClose",
        "Report Closed",
        reportLogDescription(
            report,
            "Closed By",
            getDiscordMention(source),
            report.closeNote ~= "" and report.closeNote or "Processed"
        )
    )

    addAudit(
        source,
        "Report Closed",
        ("%s closed report #%s."):format(
            playerLabel(source),
            report.id
        ),
        ("%s (#%s)"):format(
            report.playerName,
            report.playerId
        )
    )

    syncStaff()
end)

RegisterNetEvent("cxyzzadmin:action", function(
    action,
    targetId,
    payload
)
    local source = source
    local target = validTarget(source, targetId)

    if not target then
        return
    end

    local selfActions = {
        kick = "kick", warn = "warn", banTemporary = "ban", banPermanent = "ban",
        spectate = "spectate", freeze = "freeze", mute = "mute"
    }
    if tonumber(source) == target and selfActions[action] then
        notify(source, ("You cannot %s yourself."):format(selfActions[action]), "error")
        return
    end

    local lockKey = ("%s:%s:%s"):format(
        source,
        tostring(action),
        target
    )

    local nowMilliseconds = GetGameTimer()

    if (
        actionLocks[lockKey]
        and nowMilliseconds - actionLocks[lockKey] < 750
    ) then
        return
    end

    actionLocks[lockKey] = nowMilliseconds
    payload = type(payload) == "table" and payload or {}

    local reason = trim(payload.reason):sub(
        1,
        Config.MaxBanReasonLength
    )

    if action == "kick" or action == "warn" or action == "banTemporary" or action == "banPermanent" then
        if type(payload.reason) ~= "string" or trim(reason) == "" then
            notify(source, "A reason is required for this punishment.", "error")
            return
        end
    elseif reason == "" then
        reason = "No reason provided"
    end

    local permissionMap = {
        kick = "player.kick",
        warn = "player.warn",
        freeze = "player.freeze",
        mute = "player.mute",
        spectate = "player.spectate",
        vehicle = "player.teleport.vehicle",
        heal = "player.heal",
        teleportTo = "player.teleport.to",
        bring = "player.teleport.bring",
        banTemporary = "player.ban.temporary",
        banPermanent = "player.ban.permanent"
    }

    if (
        not permissionMap[action]
        or not requirePermission(source, permissionMap[action])
    ) then
        return
    end

    if selfActions[action] and action ~= "spectate" and isImmune(target) then
        notify(source, "This player is immune to punishments.", "error")
        return
    end

    if action == "heal" then
        TriggerClientEvent('cxyzzadmin:healPlayer', target)
        addAudit(source, 'Heal', 'Requested full health restore', playerLabel(target))
        return
    elseif action == "vehicle" then
        local ped = GetPlayerPed(target)
        local vehicle = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
        if vehicle == 0 or GetPlayerRoutingBucket(source) ~= GetPlayerRoutingBucket(target) then notify(source, 'No accessible target vehicle.'); return end
        local c = GetEntityCoords(vehicle)
        TriggerClientEvent('cxyzzadmin:enterVehicle', source, NetworkGetNetworkIdFromEntity(vehicle), {x=c.x,y=c.y,z=c.z})
        addAudit(source, 'Enter Vehicle', 'Requested entry into target vehicle', playerLabel(target))
        return
    end
    local targetIdentifiers = getIdentifiers(target)

    if action == "kick" then
        addPunishment(
            targetIdentifiers,
            "Kick",
            reason,
            actorLabel(source)
        )

        local player = playerLogInfo(target)

        discordLog(
            "kick",
            "Player Kicked",
            punishmentLogDescription(
                player,
                reason,
                "Kicked By",
                getDiscordMention(source)
            )
        )

        addAudit(
            source,
            "Kick",
            ("%s kicked %s. Reason: %s"):format(
                playerLabel(source),
                playerLabel(target),
                reason
            ),
            playerLabel(target)
        )

        DropPlayer(target, ("You have been kicked\n\nReason: %s\nKicked By: %s"):format(reason, GetPlayerName(source) or "Unknown"))
        return
    end

    if action == "warn" then
        addPunishment(
            targetIdentifiers,
            "Warn",
            reason,
            actorLabel(source)
        )

        TriggerClientEvent(
            "cxyzzadmin:warning",
            target,
            {
                reason = reason,
                staff = GetPlayerName(source) or "Staff"
            }
        )

        local player = playerLogInfo(target)

        discordLog(
            "warn",
            "Player Warned",
            punishmentLogDescription(
                player,
                reason,
                "Warned By",
                getDiscordMention(source)
            )
        )

        addAudit(
            source,
            "Warn",
            ("%s warned %s. Reason: %s"):format(
                playerLabel(source),
                playerLabel(target),
                reason
            ),
            playerLabel(target)
        )

        return
    end

    if action == "freeze" then
        frozenPlayers[target] = not frozenPlayers[target]

        TriggerClientEvent(
            "cxyzzadmin:setFrozen",
            target,
            frozenPlayers[target]
        )

        TriggerClientEvent(
            "cxyzzadmin:updateData",
            source,
            {
                players = getPlayers(source)
            }
        )

        local state = frozenPlayers[target] and 'Frozen' or 'Unfrozen'
        discordLog('freeze', 'Player '..state, ('%s changed freeze state for %s.\n\n**Action:** %s'):format(getDiscordMention(source),playerLabel(target),codeValue(state)))

        addAudit(
            source,
            frozenPlayers[target] and "Freeze" or "Unfreeze",
            ("%s changed freeze state for %s."):format(
                playerLabel(source),
                playerLabel(target)
            ),
            playerLabel(target)
        )

        return
    end

    if action == "mute" then
        mutedPlayers[target] = not mutedPlayers[target]

        TriggerClientEvent(
            "cxyzzadmin:setMuted",
            -1,
            target,
            mutedPlayers[target]
        )

        TriggerClientEvent(
            "cxyzzadmin:updateData",
            source,
            {
                players = getPlayers(source)
            }
        )

        local state = mutedPlayers[target] and 'Muted' or 'Unmuted'
        discordLog('mute', 'Player '..state, ('%s changed mute state for %s.\n\n**Action:** %s'):format(getDiscordMention(source),playerLabel(target),codeValue(state)))

        addAudit(
            source,
            mutedPlayers[target] and "Mute" or "Unmute",
            ("%s changed mute state for %s."):format(
                playerLabel(source),
                playerLabel(target)
            ),
            playerLabel(target)
        )

        return
    end

    if action == "spectate" then
        local targetPed = GetPlayerPed(target)
        local targetCoords

        if targetPed and targetPed ~= 0 then
            local coords = GetEntityCoords(targetPed)

            targetCoords = {
                x = coords.x,
                y = coords.y,
                z = coords.z
            }
        end

        TriggerClientEvent(
            "cxyzzadmin:spectate",
            source,
            target,
            targetCoords
        )

        addAudit(
            source,
            "Spectate",
            ("%s started spectating %s."):format(
                playerLabel(source),
                playerLabel(target)
            ),
            playerLabel(target)
        )

        return
    end

    if action == "teleportTo" then
        TriggerClientEvent(
            "cxyzzadmin:requestCoords",
            target,
            source,
            "to"
        )

        discordLog(
            "teleport",
            "Teleported To Player",
            ("%s teleported to %s."):format(
                getDiscordMention(source),
                playerLabel(target)
            )
        )

        addAudit(
            source,
            "Teleport To",
            ("%s teleported to %s."):format(
                playerLabel(source),
                playerLabel(target)
            ),
            playerLabel(target)
        )

        return
    end

    if action == "bring" then
        TriggerClientEvent(
            "cxyzzadmin:requestCoords",
            source,
            target,
            "bring"
        )

        discordLog(
            "teleport",
            "Brought Player",
            ("%s brought %s."):format(
                getDiscordMention(source),
                playerLabel(target)
            )
        )

        addAudit(
            source,
            "Bring",
            ("%s brought %s."):format(
                playerLabel(source),
                playerLabel(target)
            ),
            playerLabel(target)
        )

        return
    end

    local minutes

    if action == "banPermanent" then
        minutes = 0
    else
        minutes = math.max(
            1,
            math.floor(
                tonumber(payload.minutes)
                or Config.DefaultBanMinutes
            )
        )
    end

    local banRecord = {
        id = ("CA-%s-%s"):format(
            os.time(),
            math.random(1000, 9999)
        ),
        name = GetPlayerName(target) or "Unknown",
        identifiers = targetIdentifiers,
        reason = reason,
        bannedBy = actorLabel(source),
        createdAt = os.time(),
        expiresAt = minutes == 0
            and 0
            or os.time() + minutes * 60
    }

    bans[#bans + 1] = banRecord
    saveBans()

    addPunishment(
        targetIdentifiers,
        minutes == 0 and "Permanent Ban" or "Temporary Ban",
        reason,
        actorLabel(source)
    )

    local player = playerLogInfo(target)
    local durationLabel = minutes == 0 and "Permanent" or ("%s minutes"):format(minutes)

    discordLog(
        "ban",
        minutes == 0 and "Player Permanently Banned" or "Player Temporarily Banned",
        punishmentLogDescription(
            player,
            reason,
            "Banned By",
            getDiscordMention(source),
            {
                ("Ban Type: **%s**"):format(minutes == 0 and "Permanent Ban" or "Temporary Ban"),
                ("Duration: %s"):format(codeValue(durationLabel)),
                ("Ban ID: `%s`"):format(banRecord.id)
            }
        )
    )

    addAudit(
        source,
        minutes == 0 and "Permanent Ban" or "Temporary Ban",
        ("%s banned %s. Reason: %s"):format(
            playerLabel(source),
            playerLabel(target),
            reason
        ),
        playerLabel(target)
    )

    DropPlayer(
        target,
        ("You have been %s banned\n\nReason: %s\nBanned By: %s\nDuration: %s\nBan ID: %s"):format(
            minutes == 0 and "permanently" or "temporarily",
            reason,
            GetPlayerName(source) or "Unknown",
            durationLabel,
            banRecord.id
        )
    )
end)

RegisterNetEvent("cxyzzadmin:offlineBan", function(cacheKey, payload)
    local source = source

    if not requirePermission(source, "cachedplayers.ban") then
        return
    end

    pruneCachedPlayers()
    cacheKey = tostring(cacheKey or "")
    payload = type(payload) == "table" and payload or {}

    local reason = trim(payload.reason):sub(
        1,
        Config.MaxBanReasonLength
    )

    if type(payload.reason) ~= "string" or trim(reason) == "" then
        notify(source, "A reason is required for this punishment.", "error")
        return
    end

    local target
    local targetIndex

    for index, entry in ipairs(cachedPlayers) do
        if tostring(entry.cacheKey or "") == cacheKey then
            target = entry
            targetIndex = index
            break
        end
    end

    if not target then
        TriggerClientEvent(
            "cxyzzadmin:offlineBanResult",
            source,
            {
                ok = false,
                message = "Cached player could not be found."
            }
        )
        return
    end

    local storedIdentifiers = target.identifiers or {}

    if #identifierValues(storedIdentifiers) == 0 then
        TriggerClientEvent(
            "cxyzzadmin:offlineBanResult",
            source,
            {
                ok = false,
                message = "This cached player has no stored identifiers."
            }
        )
        return
    end

    local permanent = payload.permanent == true
        or payload.permanent == 1
        or payload.permanent == "true"

    if not requirePermission(source, permanent and "player.ban.permanent" or "player.ban.temporary") then return end

    local blockedMessage
    if identifiersMatch(storedIdentifiers, getIdentifiers(source)) then
        blockedMessage = "You cannot ban yourself."
    elseif cachedImmune(target) then
        blockedMessage = "This player is immune to punishments."
    end
    if blockedMessage then
        TriggerClientEvent("cxyzzadmin:offlineBanResult", source, {ok = false, message = blockedMessage})
        notify(source, blockedMessage, "error")
        return
    end

    local minutes = permanent
        and 0
        or math.max(
            1,
            math.floor(
                tonumber(payload.minutes)
                or Config.DefaultBanMinutes
            )
        )

    cleanExpiredBans()

    for index = #bans, 1, -1 do
        if identifiersMatch(
            bans[index].identifiers,
            storedIdentifiers
        ) then
            table.remove(bans, index)
        end
    end

    local banRecord = {
        id = ("CA-%s-%s"):format(
            os.time(),
            math.random(1000, 9999)
        ),
        name = target.name or "Unknown",
        identifiers = storedIdentifiers,
        reason = reason,
        bannedBy = actorLabel(source),
        createdAt = os.time(),
        expiresAt = minutes == 0
            and 0
            or os.time() + minutes * 60,
        offline = true
    }

    bans[#bans + 1] = banRecord

    addPunishment(
        storedIdentifiers,
        permanent and "Permanent Ban" or "Temporary Ban",
        reason,
        actorLabel(source)
    )

    target.banned = true
    target.banId = banRecord.id
    target.bannedAt = banRecord.createdAt

    if targetIndex then
        cachedPlayers[targetIndex] = target
    end

    saveBans()
    saveCachedPlayers()

    local player = playerLogInfo(
        target.lastServerId,
        target.name or "Unknown",
        storedIdentifiers
    )
    local durationLabel = permanent and "Permanent" or ("%s minutes"):format(minutes)

    discordLog(
        "ban",
        permanent and "Offline Player Permanently Banned" or "Offline Player Temporarily Banned",
        punishmentLogDescription(
            player,
            reason,
            "Banned By",
            getDiscordMention(source),
            {
                ("Ban Type: **%s**"):format(permanent and "Permanent Ban" or "Temporary Ban"),
                ("Duration: %s"):format(codeValue(durationLabel)),
                ("Ban ID: `%s`"):format(banRecord.id)
            }
        )
    )

    addAudit(
        source,
        permanent
            and "Offline Permanent Ban"
            or "Offline Temporary Ban",
        ("%s offline banned %s. Reason: %s"):format(
            playerLabel(source),
            target.name or "Unknown",
            reason
        ),
        target.name or "Unknown"
    )

    TriggerClientEvent("cxyzzadmin:updateData", source, {
        bans = bans,
        cachedPlayers = cachedPlayers
    })

    TriggerClientEvent(
        "cxyzzadmin:offlineBanResult",
        source,
        {
            ok = true,
            message = ("Offline ban created for %s."):format(
                target.name or "Unknown"
            ),
            banId = banRecord.id
        }
    )
end)

RegisterNetEvent(
    "cxyzzadmin:coordsResponse",
    function(destination, mode, coords)
        local sender = source
        destination = tonumber(destination)

        if (
            not destination
            or not GetPlayerName(destination)
            or type(coords) ~= "table"
        ) then
            return
        end

        if mode == "to" then
            if not allowed(destination, "player.teleport.to") then
                return
            end
        elseif mode == "bring" then
            if not allowed(sender, "player.teleport.bring") then
                return
            end
        else
            return
        end

        TriggerClientEvent(
            "cxyzzadmin:teleportCoords",
            destination,
            coords
        )
    end
)

RegisterNetEvent("cxyzzadmin:clearPunishments", function(targetId)
    local source = source

    if not requirePermission(source, "punishments.clear") then
        TriggerClientEvent(
            "cxyzzadmin:punishmentsCleared",
            source,
            { ok = false }
        )
        return
    end

    local target = validTarget(source, targetId)

    if not target then
        TriggerClientEvent(
            "cxyzzadmin:punishmentsCleared",
            source,
            { ok = false }
        )
        return
    end

    local identifiers = getIdentifiers(target)
    local key = historyKey(identifiers)

    if key then
        punishmentHistory[key] = nil
        savePunishments()
    end

    TriggerClientEvent("cxyzzadmin:updateData", source, {
        players = getPlayers(source)
    })

    TriggerClientEvent(
        "cxyzzadmin:punishmentsCleared",
        source,
        {
            ok = true,
            targetId = target
        }
    )
end)

AddEventHandler(
    "playerConnecting",
    function(_, setKickReason)
        cleanExpiredBans()

        local source = source
        local identifiers = getIdentifiers(source)

        for _, ban in ipairs(bans) do
            if identifiersMatch(
                identifiers,
                ban.identifiers or {}
            ) then
                setKickReason(
                    (
                        "CxyzzAdmin Ban\n\n"
                        .. "Reason: %s\n"
                        .. "Banned By: %s\n"
                        .. "Expires: %s\n"
                        .. "Ban ID: %s"
                    ):format(
                        ban.reason,
                        (tostring(ban.bannedBy or "Unknown"):gsub("%s*%(%#%d+%)$", "")),
                        ban.expiresAt == 0
                            and "Permanent"
                            or os.date(
                                "%Y-%m-%d %H:%M:%S",
                                ban.expiresAt
                            ),
                        ban.id
                    )
                )

                CancelEvent()
                return
            end
        end
    end
)

RegisterNetEvent("cxyzzadmin:requestBans", function()
    local source = source

    if not requirePermission(source, "banlist.view") then
        return
    end

    cleanExpiredBans()

    TriggerClientEvent("cxyzzadmin:updateData", source, {
        bans = bans
    })
end)

RegisterNetEvent("cxyzzadmin:unban", function(banId)
    local source = source

    if not requirePermission(source, "banlist.unban") then
        return
    end

    banId = trim(banId)

    for index = #bans, 1, -1 do
        if bans[index].id == banId then
            local ban = table.remove(bans, index)
            saveBans()

            local player = playerLogInfo(
                nil,
                ban.name or "Unknown",
                ban.identifiers or {}
            )

            discordLog(
                "unban",
                "Player Unbanned",
                punishmentLogDescription(
                    player,
                    ban.reason or "N/A",
                    "Unbanned By",
                    getDiscordMention(source),
                    {
                        ("Ban ID: `%s`"):format(ban.id)
                    }
                )
            )

            addAudit(
                source,
                "Revoke Ban",
                ("%s revoked ban %s for %s."):format(
                    playerLabel(source),
                    ban.id,
                    ban.name or "Unknown"
                ),
                ban.name or "Unknown"
            )

            TriggerClientEvent("cxyzzadmin:updateData", source, {
                bans = bans
            })

            return
        end
    end
end)

local function cleanupWorld(source, cleanupType)
    cleanupType = tostring(cleanupType or "")

    local permissionByType = {
        cars = "server.cleanup.cars",
        props = "server.cleanup.props",
        peds = "server.cleanup.peds"
    }

    local node = permissionByType[cleanupType]

    if not node or not requirePermission(source, node) then
        return
    end

        local removed = 0
        local entities = {}

        if cleanupType == "cars" then
            entities = GetAllVehicles()

            local occupiedVehicles = {}

            for _, playerId in ipairs(GetPlayers()) do
                local playerSource = tonumber(playerId)
                local ped = GetPlayerPed(playerSource)

                if ped and ped ~= 0 then
                    local vehicle = GetVehiclePedIsIn(ped, false)

                    if vehicle and vehicle ~= 0 then
                        occupiedVehicles[vehicle] = true
                    end
                end
            end

            for _, entity in ipairs(entities or {}) do
                if (
                    entity
                    and entity ~= 0
                    and DoesEntityExist(entity)
                    and not occupiedVehicles[entity]
                ) then
                    if SetEntityOrphanMode then
                        SetEntityOrphanMode(entity, 2)
                    end

                    DeleteEntity(entity)

                    if not DoesEntityExist(entity) then
                        removed = removed + 1
                    end
                end
            end
        else
            if cleanupType == "props" then
                entities = GetAllObjects()
            else
                entities = GetAllPeds()
            end

            for _, entity in ipairs(entities or {}) do
                if (
                    entity
                    and entity ~= 0
                    and DoesEntityExist(entity)
                ) then
                    local protected = cleanupType == "peds"
                        and IsPedAPlayer(entity)

                    if not protected then
                        if SetEntityOrphanMode then
                            SetEntityOrphanMode(entity, 2)
                        end

                        DeleteEntity(entity)

                        if not DoesEntityExist(entity) then
                            removed = removed + 1
                        end
                    end
                end
            end
        end

        TriggerClientEvent(
            "cxyzzadmin:cleanupWorldEntities",
            -1,
            cleanupType
        )

        local label = cleanupType == "cars"
            and "vehicles"
            or cleanupType == "props"
            and "props"
            or "peds"

        discordLog('cleanup','Server Cleanup',('Started a full %s cleanup.\nStaff: %s\n\nCleanup Type: %s\nServer Removed: %s'):format(label,source == 0 and 'Console' or getDiscordMention(source),codeValue(cleanupType),codeValue(removed)))

        addAudit(
            source,
            "Clear " .. label,
            (
                "%s started a full %s cleanup. "
                .. "Server removed %s immediately."
            ):format(
                playerLabel(source),
                label,
                removed
            )
        )

        TriggerClientEvent(
            "cxyzzadmin:cleanupResult",
            source,
            {
                ok = true,
                type = cleanupType,
                count = removed,
                message = (
                    "Cleanup request sent for all %s."
                ):format(label)
            }
        )
end

local wipePending = false
local function scheduleWipe(source, types, title)

    for _, kind in ipairs(types) do
        if source ~= 0 and not IsPlayerAceAllowed(source, permission("server.cleanup." .. kind)) then
            notify(source, "Missing cleanup permission.", "error")
            return
        end
        if not requirePermission(source, "server.cleanup." .. kind) then return end
    end
    if wipePending then notify(source, "A wipe is already pending.", "error"); return end
    wipePending = true
    TriggerClientEvent("cxyzzadmin:notification", -1, {title=title, message="World cleanup starts in 5 seconds. Occupied vehicles and players are protected."})
    CreateThread(function()
        Wait(5000)
        local ok, err = pcall(function()
            for _, kind in ipairs(types) do
                if source ~= 0 and not IsPlayerAceAllowed(source, permission("server.cleanup." .. kind)) then return end
            end
            for _, kind in ipairs(types) do cleanupWorld(source, kind) end
            TriggerClientEvent("cxyzzadmin:notification", -1, {title=title, message="Cleanup complete."})
        end)
        wipePending = false
        if not ok then print("[CxyzzAdmin] Cleanup failed: " .. tostring(err)); notify(source, "Cleanup failed.", "error") end
    end)
end
RegisterCommand("serverclear", function(source) scheduleWipe(source, {"cars", "props", "peds"}, "Server Wipe") end, false)
RegisterCommand("carclear", function(source) scheduleWipe(source, {"cars"}, "Car Wipe Incoming") end, false)
RegisterCommand("pedclear", function(source) scheduleWipe(source, {"peds"}, "Ped Wipe Incoming") end, false)

AddEventHandler("playerDropped", function(reason)
    joinedAt[tonumber(source)] = nil
    local source = source

    TriggerClientEvent("cxyzzadmin:setNoclip", source, false)

    if noclipPlayers[source] then
        noclipPlayers[source] = nil

        TriggerClientEvent(
            "cxyzzadmin:noclipVisibility",
            -1,
            source,
            false
        )
    end

    local identifiers = getIdentifiers(source)
    local discordId = getDiscordId(source)

    local entry = {
        cacheKey = (
            identifiers.license
            or discordId
            or tostring(source)
        ) .. ":" .. os.time(),
        name = GetPlayerName(source) or "Unknown",
        lastServerId = source,
        immune = isImmune(source),
        identifiers = identifiers,
        avatar = nil,
        leftAt = os.time(),
        leaveReason = tostring(reason or "Disconnected")
    }

    table.insert(cachedPlayers, 1, entry)

    pruneCachedPlayers()
    saveCachedPlayers()
    publishCachedPlayers()

    if dutySessions[source] then
        dutyLog(source, false, dutySessions[source])
        dutySessions[source] = nil
    end

    frozenPlayers[source] = nil
    mutedPlayers[source] = nil

    for _, report in pairs(reports) do
        if (
            report.claimedBy == source
            and report.status == "claimed"
        ) then
            report.status = "open"
            report.claimedBy = nil
            report.claimedByName = nil
        end
    end

    syncStaff()
end)

RegisterCommand(
    "cxyzzadmin_unban",
    function(source, arguments)
        if not requirePermission(source, "banlist.unban") then
            return
        end

        local banId = trim(arguments[1])

        for index = #bans, 1, -1 do
            if bans[index].id == banId then
                local ban = table.remove(bans, index)
                saveBans()

                local player = playerLogInfo(
                    nil,
                    ban.name or "Unknown",
                    ban.identifiers or {}
                )

                discordLog(
                    "unban",
                    "Player Unbanned",
                    punishmentLogDescription(
                        player,
                        ban.reason or "N/A",
                        "Unbanned By",
                        getDiscordMention(source),
                        {
                            ("Ban ID: `%s`"):format(ban.id)
                        }
                    )
                )

                addAudit(
                    source,
                    "Revoke Ban",
                    ("%s revoked ban %s for %s."):format(
                        playerLabel(source),
                        ban.id,
                        ban.name or "Unknown"
                    ),
                    ban.name or "Unknown"
                )

                return
            end
        end
    end,
    false
)

loadBans()
loadCachedPlayers()
pruneCachedPlayers()
loadAudit()
loadPunishments()
cleanExpiredPunishments()
cleanExpiredBans()

CreateThread(function()
    while true do
        Wait(60 * 60 * 1000)
        cleanExpiredPunishments()
        cleanExpiredBans()
    end
end)

CreateThread(function()
    while true do
        Wait(1000)
        if pruneCachedPlayers() then publishCachedPlayers() end
    end
end)

local performanceSamples = {}
local performanceSnapshot = nil
CreateThread(function()
    while true do
        local start = GetGameTimer()
        Wait(1000)
        local delay = math.max(0, GetGameTimer() - start - 1000)
        local total, peak, count = 0, 0, 0
        local players = GetPlayers()
        for _, id in ipairs(players) do
            local ping = GetPlayerPing(tonumber(id))
            if ping and ping >= 0 then total = total + ping; peak = math.max(peak, ping); count = count + 1 end
        end
        local now = os.time()
        performanceSamples[#performanceSamples+1] = {time=now, delay=delay}
        while #performanceSamples > 60 or (performanceSamples[1] and performanceSamples[1].time <= now-60) do table.remove(performanceSamples, 1) end
        performanceSnapshot = {delay=delay, averagePing=count>0 and math.floor(total/count+0.5) or nil, peakPing=count>0 and peak or nil, players=#players, maxPlayers=GetConvarInt("sv_maxclients",64), uptime=now-resourceStartedAt, samples=performanceSamples}
    end
end)
local performanceRequests = {}
RegisterNetEvent("cxyzzadmin:requestPerformance", function()
    local src = source
    if not allowed(src,"menu.open") or not allowed(src,"management.view") then return end
    local now = GetGameTimer()
    if performanceRequests[src] and now-performanceRequests[src]<750 then return end
    performanceRequests[src]=now
    if performanceSnapshot then TriggerClientEvent("cxyzzadmin:performance",src,performanceSnapshot) end
end)
AddEventHandler("playerDropped",function() performanceRequests[source]=nil end)

for _, id in ipairs(GetPlayers()) do joinedAt[tonumber(id)] = os.time() end

CreateThread(function()
    while true do
        Wait(5000)
        syncStaff()
    end
end)
