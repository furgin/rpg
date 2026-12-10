local _, RPG = ...
local prefix = "RPGVersion"
local sendInterval = 30

local function publicString(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "string"
end

local function identifiers(text, prerelease)
    local result = {}
    for item in (text .. "."):gmatch("(.-)%.") do
        if not item:match("^[0-9A-Za-z-]+$") then return end
        if prerelease and item:match("^%d+$") and #item > 1 and item:sub(1, 1) == "0" then return end
        result[#result + 1] = item
    end
    return result
end

local function parseVersion(text)
    if not publicString(text) or #text > 64 then return end
    local major, minor, patch, tail = text:match("^(%d+)%.(%d+)%.(%d+)(.*)$")
    if not major then return end
    local core = { major, minor, patch }
    for _, part in ipairs(core) do if #part > 1 and part:sub(1, 1) == "0" then return end end
    local prerelease, build
    if tail:sub(1, 1) == "-" then
        prerelease, build = tail:match("^%-([^+]+)%+(.+)$")
        prerelease = prerelease or tail:sub(2)
    elseif tail:sub(1, 1) == "+" then build = tail:sub(2)
    elseif tail ~= "" then return end
    if build and not identifiers(build, false) then return end
    if prerelease then
        prerelease = identifiers(prerelease, true)
        if not prerelease then return end
    end
    return { text = text, core = core, prerelease = prerelease }
end

local function compareNumber(a, b)
    if #a ~= #b then return #a > #b and 1 or -1 end
    if a == b then return 0 end
    return a > b and 1 or -1
end

local function compare(a, b)
    for index = 1, 3 do
        local order = compareNumber(a.core[index], b.core[index])
        if order ~= 0 then return order end
    end
    if not a.prerelease then return b.prerelease and 1 or 0 end
    if not b.prerelease then return -1 end
    for index = 1, math.max(#a.prerelease, #b.prerelease) do
        local left, right = a.prerelease[index], b.prerelease[index]
        if not left then return -1 end
        if not right then return 1 end
        if left ~= right then
            local leftNumeric, rightNumeric = left:match("^%d+$"), right:match("^%d+$")
            if leftNumeric and rightNumeric then return compareNumber(left, right) end
            if leftNumeric then return -1 end
            if rightNumeric then return 1 end
            return left > right and 1 or -1
        end
    end
    return 0 -- Build metadata does not affect SemVer precedence.
end

function RPG.CreateVersionCheck(version)
    local own = parseVersion(version)
    if not own or not C_ChatInfo or not C_ChatInfo.RegisterAddonMessagePrefix
        or not C_ChatInfo.SendAddonMessage or not C_Timer or not C_Timer.NewTimer then return end
    local function debug(message)
        if RPG.CommsDebugEnabled() then RPG.Print("Comms " .. message) end
    end
    local function sendResultText(result)
        if Enum and Enum.SendAddonMessageResult then
            for name, value in pairs(Enum.SendAddonMessageResult) do
                if value == result then return name .. " (" .. tostring(result) .. ")" end
            end
        end
        return tostring(result)
    end
    local ok, registration = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    if not ok or (registration ~= 0 and registration ~= 1) then
        debug("disabled: could not register the version prefix.")
        return
    end
    local ready, warned, highest, noticeTimer = false, false, own, nil
    local channels, lastSend = {}, {}
    local groupGeneration = 0
    local checker = {}

    local function destinations()
        local wanted = {}
        if IsInGuild() then
            local guild = GetGuildInfo("player")
            if publicString(guild) and guild ~= "" then wanted.GUILD = guild end
        end
        if IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) then wanted.INSTANCE_CHAT = groupGeneration
        elseif IsInRaid() then wanted.RAID = groupGeneration
        elseif IsInGroup() then wanted.PARTY = groupGeneration end
        return wanted
    end

    local function cancel(state)
        if state.timer then state.timer:Cancel(); state.timer = nil end
        state.kind = nil
    end

    local function queue(state, kind)
        if state.timer then
            if kind == "Q" then state.kind = "Q" end
            return
        end
        state.kind = kind
        local delay = kind == "Q" and (1 + math.random()) or (1 + math.random() * 3)
        delay = math.max(delay, sendInterval - (GetTime() - (lastSend[state.channel] or -math.huge)))
        state.timer = C_Timer.NewTimer(delay, function()
            local outgoing = state.kind
            state.timer, state.kind = nil, nil
            if channels[state.channel] ~= state or destinations()[state.channel] ~= state.identity then return end
            -- Forever can report AreOutgoingAddonChatMessagesRestricted while guild/group comms still work.
            if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
                debug("SKIP [" .. state.channel .. "]: chat messaging is locked down.")
                return
            end
            local message = outgoing .. "1|" .. own.text
            lastSend[state.channel] = GetTime()
            local sent, result = pcall(C_ChatInfo.SendAddonMessage, prefix, message, state.channel)
            if sent and result == 0 then
                debug("OUT [" .. state.channel .. "]: " .. message .. " - queued, result: " .. sendResultText(result))
            elseif sent then
                debug("SKIP [" .. state.channel .. "]: send result " .. sendResultText(result) .. ".")
            else debug("SKIP [" .. state.channel .. "]: the send API raised an error.") end
        end)
    end

    local function refresh()
        if not ready then return end
        local wanted = destinations()
        for channel, state in pairs(channels) do
            if wanted[channel] ~= state.identity then cancel(state); channels[channel] = nil end
        end
        for channel, identity in pairs(wanted) do
            if not channels[channel] then
                local state = { channel = channel, identity = identity }
                channels[channel] = state
                queue(state, "Q")
            end
        end
    end

    local function remember(remote)
        if compare(remote, highest) <= 0 then return end
        highest = remote
        if warned or noticeTimer then return end
        -- Collect replies briefly so the single notice names the highest version heard.
        noticeTimer = C_Timer.NewTimer(5, function()
            noticeTimer, warned = nil, true
            RPG.Print("A newer RPG Phrasebooks version was reported: " .. highest.text
                .. " (installed: " .. own.text .. "). Check CurseForge for updates.")
        end)
    end

    function checker:OnEvent(event, ...)
        if event == "PLAYER_ENTERING_WORLD" then
            ready = true
            refresh()
        elseif event == "GROUP_JOINED" or event == "GROUP_LEFT" then
            groupGeneration = groupGeneration + 1
            refresh()
        elseif event == "GROUP_ROSTER_UPDATE" then refresh()
        elseif event == "PLAYER_GUILD_UPDATE" then
            local unit = ...
            if unit == "player" then refresh() end
        elseif event == "CHAT_MSG_ADDON" then
            if not ready then return end
            local receivedPrefix, message, channel, sender = ...
            if not publicString(receivedPrefix) or receivedPrefix ~= prefix or not publicString(channel)
                or not publicString(message) or #message > 68 or not publicString(sender)
                or sender == "" or sender:find("[%c|]") then return end
            local state = channels[channel]
            if not state or destinations()[channel] ~= state.identity then return end
            local kind, text = message:match("^([QV])1|(.+)$")
            local remote = text and parseVersion(text)
            if not remote then return end
            local description = kind == "Q" and "announced" or "replied with"
            debug("IN [" .. channel .. "] " .. sender .. ": " .. description .. " version " .. remote.text
                .. " (" .. message .. ")")
            remember(remote)
            if compare(remote, own) >= 0 and state.kind == "V" then
                cancel(state)
                debug("CANCEL [" .. channel .. "]: an equal or newer version already answered.")
            end
            if kind == "Q" and compare(own, remote) > 0 then queue(state, "V") end
        end
    end
    return checker
end
