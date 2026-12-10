local _, RPG = ...
local prefix = "RPGSocial"
local lifetime = 60

local function readable(value, limit, allowPipes)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "string"
        and #value > 0 and #value <= limit and not value:find("%c")
        and (allowPipes or not value:find("|", 1, true))
end

local function address(value)
    -- The event may include a realm suffix; Forever's surname remains part of the name.
    return value:gsub("%-[^%-]+$", ""):lower()
end

local function knownCategory(value)
    if not readable(value, 20) or value == "none" then return false end
    for _, category in ipairs(RPG.Categories) do if category.value == value then return true end end
    return false
end

local function logValue(value)
    if issecretvalue and issecretvalue(value) then return "<restricted>" end
    if type(value) ~= "string" then return "<unavailable>" end
    if #value > 256 then return "<oversized>" end
    return (value:gsub("%c", " "):gsub("|", "||"))
end

local function debug(message)
    if RPG.CommsDebugEnabled() then RPG.Print("Social " .. message) end
end

local function sendResultText(result)
    if Enum and Enum.SendAddonMessageResult then
        for name, value in pairs(Enum.SendAddonMessageResult) do
            if value == result then return name .. " (" .. tostring(result) .. ")" end
        end
    end
    return tostring(result)
end

local function suppressed()
    if RPG.db.disableInPvP and C_PvP and (C_PvP.IsBattleground() or C_PvP.IsArena()) then return true end
    if RPG.db.disableInDungeons and IsInInstance then
        local inside, kind = IsInInstance()
        if inside and kind == "party" then return true end
    end
    return false
end

function RPG.CreateInteractions()
    if not C_ChatInfo or not C_ChatInfo.RegisterAddonMessagePrefix or not C_ChatInfo.SendAddonMessage then
        debug("disabled: addon messaging API is unavailable.")
        return
    end
    local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    if not ok or (result ~= 0 and result ~= 1) then
        debug("disabled: could not register the RPGSocial prefix.")
        return
    end
    local controller = { queue = {} }
    local seen, received, sent = {}, {}, {}
    local sequence = math.floor(GetTime() * 1000)
    local lastIncoming, lastOutgoing = -math.huge, -math.huge

    local function prune(entries, now)
        local count = 0
        for key, at in pairs(entries) do
            if now - at >= lifetime or now < at then entries[key] = nil else count = count + 1 end
        end
        return count
    end

    function controller:Confirmed(attempt)
        local target = attempt.categoryTarget
        if attempt.isReply then
            debug('REPLY CONFIRMED [' .. logValue(attempt.name) .. ']: /' .. attempt.channel:lower() .. '; no follow-up notification.')
            return
        end
        if not knownCategory(attempt.category) then return end
        if not target or not readable(target.recipient, 128) then
            debug("SKIP [" .. attempt.category .. "]: no readable player target for the hidden notification.")
            return
        end
        local destination = "[WHISPER to " .. logValue(target.recipient) .. "]"
        if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
            debug("SKIP " .. destination .. ": chat messaging is locked down.")
            return
        end
        local now = GetTime()
        if now - lastOutgoing < 1 then debug("SKIP " .. destination .. ": outgoing message spacing (1 second)."); return end
        if prune(sent, now) >= 100 or now - (sent[target.recipient] or -math.huge) < 5 then
            debug("SKIP " .. destination .. ": outgoing peer limit (5 seconds) or tracking capacity.")
            return
        end
        sequence = sequence + 1
        local packet = "I1|" .. GetServerTime() .. "-" .. sequence .. "|" .. attempt.category .. "|" .. attempt.channel
        lastOutgoing, sent[target.recipient] = now, now
        local success, status = pcall(C_ChatInfo.SendAddonMessage, prefix, packet, "WHISPER", target.recipient)
        if success then
            debug((status == 0 and "OUT " or "SKIP ") .. destination .. ": " .. logValue(packet)
                .. " - " .. (status == 0 and "queued; " or "rejected; ") .. "result: " .. sendResultText(status))
        else debug("SKIP " .. destination .. ": " .. logValue(packet) .. " - addon send API raised an error.") end
    end

    function controller:Attempted(attempt)
        if attempt.confirmed or (not attempt.isReply and not knownCategory(attempt.category)) then return end
        local description = '[' .. logValue(attempt.name) .. ']: /' .. attempt.channel:lower()
        debug("WAIT " .. description .. " awaiting chat confirmation.")
        if C_Timer and C_Timer.NewTimer and RPG.CommsDebugEnabled() then
            C_Timer.NewTimer(10, function()
                if not attempt.confirmed then
                    debug("SKIP " .. description .. " has no readable chat confirmation after 10 seconds; "
                        .. (attempt.isReply and "reply delivery is unconfirmed." or "hidden notification was not sent."))
                end
            end)
        end
    end

    local function senderContext(sender)
        local context = { name = sender:gsub("%-[^%-]+$", "") }
        local target = RPG.WhisperTarget()
        if target and address(target.recipient) == address(sender) then
            context.name, context.creatureType = target.name, RPG.TargetCreatureType()
            context.reaction, context.social = RPG.TargetReaction(), RPG.TargetSocial()
        end
        -- Unavailable sender conditions stay unknown, never borrowed from another target.
        return context
    end

    local function responseBook(category)
        local overridden = {}
        local ignored = false
        for _, scope in ipairs({ "character", "global" }) do
            for _, name in ipairs(RPG.BookNames(scope)) do
                local book = RPG.Books(scope)[name]
                local key = name:lower()
                if not overridden[key] and book.respondsTo == category then
                    if book.replyMode ~= "ignore" then return name, book, scope end
                    ignored = true
                end
                overridden[key] = true
            end
        end
        return nil, nil, nil, ignored and "matching response books use Ignore" or "no response book matches this category"
    end

    function controller:Finish(request)
        local found = false
        for index, candidate in ipairs(self.queue) do
            if candidate == request then table.remove(self.queue, index); found = true; break end
        end
        if found and RPG.ShowReplyPrompt then RPG.ShowReplyPrompt(self.queue[1]) end
    end

    function controller:Offer(request)
        if #self.queue >= 5 then debug("SKIP [" .. logValue(request.sender) .. "]: reply prompt queue is full."); return end
        debug('PROMPT [' .. logValue(request.sender) .. ']: ' .. #request.choices .. ' choices from ['
            .. RPG.ScopeLabel(request.scope) .. '] "' .. logValue(request.name) .. '".')
        self.queue[#self.queue + 1] = request
        if #self.queue == 1 and RPG.ShowReplyPrompt then RPG.ShowReplyPrompt(request) end
        if C_Timer and C_Timer.NewTimer then
            C_Timer.NewTimer(lifetime, function()
                for _, pending in ipairs(self.queue) do
                    if pending == request then debug("SKIP [" .. logValue(request.sender) .. "]: reply prompt expired."); break end
                end
                self:Finish(request)
            end)
        end
    end

    local function attemptReply(request, phrase)
        local book = RPG.Books(request.scope)[request.name]
        if GetTime() - request.started >= lifetime or book ~= request.book
            or book.respondsTo ~= request.category or book.replyMode == "ignore" then return "stale" end
        request.phrase = phrase
        local command = request.channel == "WHISPER" and "whisper" or "say"
        return RPG.HandleCommand(command .. " " .. request.scope .. ' "' .. request.name .. '"', request)
    end

    function controller:Reply(request, phrase)
        if self.queue[1] ~= request then return end
        local allowed = false
        for _, candidate in ipairs(request.choices) do if candidate == phrase then allowed = true; break end end
        if not allowed then return end
        local status = attemptReply(request, phrase)
        debug('REPLY [' .. logValue(request.sender) .. ']: selected line from "' .. logValue(request.name) .. '" -> ' .. tostring(status) .. '.')
        if status ~= "chat-rejected" then self:Finish(request) end
        if status ~= "sent" and status ~= "chat-rejected" then
            RPG.Print("Reply skipped: the interaction expired, the book changed, or its conditions or cooldown no longer allow it.")
        end
        return status
    end

    function controller:OnEvent(event, receivedPrefix, packet, channel, sender)
        if event ~= "CHAT_MSG_ADDON" or not readable(receivedPrefix, 16) or receivedPrefix ~= prefix then return end
        local source = "[" .. logValue(channel) .. " from " .. logValue(sender) .. "]"
        debug("IN " .. source .. ": " .. logValue(packet))
        if not readable(packet, 100, true) or not readable(channel, 20) or channel ~= "WHISPER"
            or not readable(sender, 128) then
            debug("SKIP " .. source .. ": malformed, restricted, or unsupported addon message.")
            return
        end
        if suppressed() then debug("SKIP " .. source .. ": announcements are disabled in this location."); return end
        local id, category, delivery = packet:match("^I1|(%d+%-%d+)|([a-z]+)|([A-Z]+)$")
        if not id or not knownCategory(category) or (delivery ~= "SAY" and delivery ~= "WHISPER") then
            debug("SKIP " .. source .. ": unsupported packet format, category, or reply channel.")
            return
        end
        local now, senderKey = GetTime(), address(sender)
        local key = senderKey .. "|" .. id
        if prune(seen, now) >= 100 or prune(received, now) >= 100 then
            debug("SKIP " .. source .. ": incoming tracking capacity reached."); return
        end
        if seen[key] then debug("SKIP " .. source .. ": duplicate interaction."); return end
        if now - (received[senderKey] or -math.huge) < 5 or now - lastIncoming < 1 then
            debug("SKIP " .. source .. ": incoming rate limit (1 second overall, 5 seconds per sender)."); return
        end
        seen[key], received[senderKey], lastIncoming = now, now, now
        local name, book, scope, reason = responseBook(category)
        if not book then debug("SKIP " .. source .. ": " .. category .. "; " .. reason .. "."); return end
        debug('MATCH ' .. source .. ': ' .. category .. ' -> [' .. RPG.ScopeLabel(scope) .. '] "'
            .. logValue(name) .. '" (Reply mode: ' .. book.replyMode .. ').')
        local wait, limit = RPG.CooldownRemaining(name, GetServerTime(), now, scope)
        if wait > 0 then
            debug(string.format("SKIP %s: %s cooldown has %.2f seconds remaining.", source, limit, wait)); return
        end
        local context = senderContext(sender)
        local choices = RPG.EligiblePhrases(book, context.creatureType, context.name, context.reaction, context.social)
        if not choices or #choices == 0 then debug("SKIP " .. source .. ": no eligible reply phrases for this sender."); return end
        local phrase, outcome, roll = RPG.Roll(book, nil, context.creatureType, context.name, context.reaction, context.social)
        if not phrase then
            debug("SKIP " .. source .. ": reply " .. tostring(outcome) .. (roll and string.format(" (roll %.2f%%, chance %s%%)", roll, book.chance) or "."))
            return
        end
        RPG.Print(RPG.InteractionNotice(sender, category))
        local request = { name = name, book = book, scope = scope, category = category, sender = sender,
            context = context, choices = choices, started = now, channel = delivery }
        if book.replyMode == "auto" then
            local status = attemptReply(request, phrase)
            debug('REPLY ' .. source .. ': auto using "' .. logValue(name) .. '" -> ' .. tostring(status) .. '.')
            if status ~= "chat-rejected" then return end
            RPG.Print("Automatic reply was blocked. Choose a reply to send it yourself.")
        end
        self:Offer(request)
    end

    return controller
end
