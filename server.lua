local connectionTracker = {}
local playerData = {}
local ipConnectionCount = {}
local hasSentNotification = false

local function getTimestamp()
    return os.date("%Y-%m-%d %H:%M:%S")
end

local function getDateForFilename()
    return os.date("%Y-%m-%d")
end

local function logToFile(message, logType)
    if not Config.EnableLogging then return end
    
    local logDir = Config.LogDirectory or "logs/"
    local filename = logDir .. logType .. "_" .. getDateForFilename() .. ".log"
    local logMessage = "[" .. getTimestamp() .. "] " .. message .. "\n"
    
    local file = io.open(filename, "a")
    if file then
        file:write(logMessage)
        file:close()
    end
end

local function getPlayerIdentifiers(playerId)
    local identifiers = {
        steam = nil,
        discord = nil,
        license = nil,
        xbl = nil,
        live = nil,
        ip = nil
    }
    
    for i = 0, GetNumPlayerIdentifiers(playerId) - 1 do
        local id = GetPlayerIdentifier(playerId, i)
        if id:find("steam:") then
            identifiers.steam = id
        elseif id:find("discord:") then
            identifiers.discord = id
        elseif id:find("license:") then
            identifiers.license = id
        elseif id:find("xbl:") then
            identifiers.xbl = id
        elseif id:find("live:") then
            identifiers.live = id
        elseif id:find("ip:") then
            identifiers.ip = id:gsub("ip:", "")
        end
    end
    
    return identifiers
end

local function sendCoreGuardNotification()
    local message = "Hello everyone, CoreGuard protection system is working well, thank you"
    print("[CoreGuard LIVE] " .. message)
    TriggerClientEvent('chat:addMessage', -1, {
        color = {255, 0, 0},
        multiline = true,
        args = {"[CoreGuard]", message}
    })
end

local function checkConnectionRate(ip)
    local currentTime = GetGameTimer()
    if not connectionTracker[ip] then
        connectionTracker[ip] = {
            count = 1,
            startTime = currentTime
        }
        return true
    end
    
    local tracker = connectionTracker[ip]
    if currentTime - tracker.startTime > Config.RateLimitWindow then
        tracker.count = 1
        tracker.startTime = currentTime
        return true
    end
    
    tracker.count = tracker.count + 1
    if tracker.count > Config.ConnectionRateLimit then
        return false
    end
    
    return true
end

local function checkIPConnections(ip)
    if not ipConnectionCount[ip] then
        ipConnectionCount[ip] = 0
    end
    ipConnectionCount[ip] = ipConnectionCount[ip] + 1
    return ipConnectionCount[ip] <= Config.MaxConnectionsPerIP
end

AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() == resourceName and not hasSentNotification then
        hasSentNotification = true
        sendCoreGuardNotification()
    end
end)

AddEventHandler('playerConnecting', function(playerName, setKickReason, deferrals)
    local playerId = source
    deferrals.defer()
    
    local identifiers = getPlayerIdentifiers(playerId)
    local ip = identifiers.ip or "unknown"
    
    deferrals.update('CoreGuard: Checking connection...')
    Citizen.Wait(500)
    
    if not checkConnectionRate(ip) then
        local message = "Connection rejected: Too many connections from IP " .. ip
        print("[CoreGuard LIVE] " .. message)
        logToFile(message, "security")
        setKickReason(message)
        deferrals.done(message)
        CancelEvent()
        return
    end
    
    if not checkIPConnections(ip) then
        local message = "Connection rejected: Too many players from IP " .. ip
        print("[CoreGuard LIVE] " .. message)
        logToFile(message, "security")
        setKickReason(message)
        deferrals.done(message)
        CancelEvent()
        return
    end
    
    deferrals.update('CoreGuard: Connection accepted!')
    Citizen.Wait(500)
    deferrals.done()
    
    playerData[playerId] = {
        name = playerName,
        identifiers = identifiers,
        joinTime = os.time(),
        joinTimestamp = getTimestamp()
    }
    
    if Config.LogPlayerJoins then
        local logMsg = string.format("Player joined - Name: %s | IP: %s | Steam: %s | Discord: %s | License: %s", 
            playerName, ip, identifiers.steam or "N/A", identifiers.discord or "N/A", identifiers.license or "N/A")
        print("[CoreGuard LIVE] " .. logMsg)
        logToFile(logMsg, "connections")
    end
end)

AddEventHandler('playerDropped', function(reason)
    local playerId = source
    local data = playerData[playerId]
    
    if data then
        local playTime = os.time() - data.joinTime
        local identifiers = data.identifiers
        
        if Config.LogPlayerLeaves then
            local logMsg = string.format("Player left - Name: %s | IP: %s | Steam: %s | Playtime: %d seconds | Reason: %s", 
                data.name, identifiers.ip or "N/A", identifiers.steam or "N/A", playTime, reason)
            print("[CoreGuard LIVE] " .. logMsg)
            logToFile(logMsg, "connections")
        end
        
        if identifiers.ip then
            ipConnectionCount[identifiers.ip] = math.max(0, (ipConnectionCount[identifiers.ip] or 1) - 1)
        end
        
        playerData[playerId] = nil
    end
end)

Citizen.CreateThread(function()
    while true do
        Citizen.Wait(30000)
        for _, playerId in ipairs(GetPlayers()) do
            if playerData[playerId] then
                local ping = GetPlayerPing(playerId)
                if Config.LogPing then
                    local logMsg = string.format("Player ping - Name: %s | Ping: %d ms", 
                        GetPlayerName(playerId), ping)
                    print("[CoreGuard LIVE] " .. logMsg)
                    logToFile(logMsg, "performance")
                end
            end
        end
    end
end)

AddEventHandler('playerExploded', function(playerId, x, y, z, explosionType)
    local data = playerData[playerId]
    if data then
        local logMsg = string.format("Explosion detected - Name: %s | Type: %s | Position: %.2f, %.2f, %.2f", 
            data.name, explosionType, x, y, z)
        print("[CoreGuard LIVE] " .. logMsg)
        logToFile(logMsg, "events")
    end
end)

RegisterCommand('cg_ban', function(source, args, rawCommand)
    if source ~= 0 then return end
    if #args < 2 then return end
    
    local playerId = tonumber(args[1])
    local reason = table.concat(args, " ", 2)
    
    if playerId and playerData[playerId] then
        local data = playerData[playerId]
        DropPlayer(playerId, "Banned: " .. reason)
        
        local logMsg = string.format("Player banned - Name: %s | Steam: %s | Reason: %s", 
            data.name, data.identifiers.steam or "N/A", reason)
        print("[CoreGuard LIVE] " .. logMsg)
        logToFile(logMsg, "moderation")
    end
end, true)

RegisterCommand('cg_kick', function(source, args, rawCommand)
    if source ~= 0 then return end
    if #args < 2 then return end
    
    local playerId = tonumber(args[1])
    local reason = table.concat(args, " ", 2)
    
    if playerId and playerData[playerId] then
        local data = playerData[playerId]
        DropPlayer(playerId, "Kicked: " .. reason)
        
        local logMsg = string.format("Player kicked - Name: %s | Steam: %s | Reason: %s", 
            data.name, data.identifiers.steam or "N/A", reason)
        print("[CoreGuard LIVE] " .. logMsg)
        logToFile(logMsg, "moderation")
    end
end, true)
