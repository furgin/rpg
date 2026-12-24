local addonName, RPG = ...

function RPG.Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffbb88ffRPG:|r " .. message)
end

local lastChatWarning
-- These entries only match server echoes; they never schedule or resend chat.
local pendingSays = {}
local confirmationWindow = 10
local interactions

function RPG.UpdatePendingBook(oldName, oldScope, newName, newScope)
    for _, attempt in ipairs(pendingSays) do
        if attempt.name == oldName and attempt.scope == oldScope then
            attempt.name, attempt.scope = newName, newScope
        end
    end
end

local function prunePending(now)
    for index = #pendingSays, 1, -1 do
        local age = now - pendingSays[index].started
        if age < 0 or age >= confirmationWindow then table.remove(pendingSays, index) end
    end
end

local function chatWarning(message)
    local now = GetTime()
    if not lastChatWarning or now - lastChatWarning >= 10 then
        RPG.Print(message)
        lastChatWarning = now
    end
end

local function speak(phrase, channel, recipient)
    -- Built-in chat commands and addon Lua have separate restrictions.
    -- Never defer a send to a timer or spell event: it loses the input event.
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
        and C_ChatInfo.InChatMessagingLockdown() then
        chatWarning("WoW is restricting addon chat here; the phrase was skipped.")
        return false
    end
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not send then
        chatWarning("This client does not expose a supported chat API.")
        return false
    end
    local ok
    if channel == "WHISPER" then ok = pcall(send, phrase, channel, nil, recipient)
    else ok = pcall(send, phrase, channel) end
    if not ok then
        local command = channel == "WHISPER" and "whisper" or "say"
        chatWarning("WoW rejected the /" .. command .. " attempt. Check addon chat permissions in this context.")
        return false
    end
    return true
end

local function confirmMessage(message, channel, guid, recipient)
    if issecretvalue and issecretvalue(message) then return end
    if channel == "SAY" then
        if issecretvalue and issecretvalue(guid) then return end
        local playerGUID = UnitGUID("player")
        if issecretvalue and issecretvalue(playerGUID) then return end
        if not playerGUID or guid ~= playerGUID then return end
    else
        if issecretvalue and issecretvalue(recipient) then return end
        if type(recipient) ~= "string" or recipient == "" then return end
    end
    local clockNow = GetTime()
    prunePending(clockNow)
    for index, attempt in ipairs(pendingSays) do
        if attempt.channel == channel and attempt.phrase == message
            and (channel == "SAY" or attempt.recipient:lower() == recipient:lower()) then
            attempt.confirmed = true
            table.remove(pendingSays, index)
            RPG.RecordSay(attempt.name, attempt.phrase, GetServerTime(), clockNow, attempt.scope, channel, attempt.recipient)
            if RPG.db.debugRolls then
                RPG.Print('Debug ["' .. attempt.name .. '"]: /' .. (channel == "WHISPER" and "whisper" or "say") .. ' confirmed; last-message timestamp saved.')
            end
            if interactions then interactions:Confirmed(attempt) end
            return
        end
    end
end

function RPG.HandleCommand(text, response, weatherChoices)
    local command, name, scope = RPG.ParseCommand(text)
    if not command then RPG.Print(name); return end
    if command == "ui" then RPG.ToggleUI(); return end
    if command == "help" then
        RPG.Print('/rpg opens the editor. /rpg say "Name" speaks; /rpg whisper "Name" whispers your targeted player; /rpg preview "Name" previews privately; /rpg list lists books; /rpg status shows the last confirmed message.')
        RPG.Print('Character books take priority by name. Use /rpg say global "Name" or /rpg say character "Name" to choose explicitly (also works with whisper and preview).')
        return
    end
    if command == "status" then
        local serverNow, clockNow = GetServerTime(), GetTime()
        local sharedRemaining = RPG.CooldownRemaining(nil, serverNow, clockNow)
        RPG.Print(string.format("Shared cooldown: %s seconds; %.2fs remaining.", RPG.db.cooldownSeconds, sharedRemaining))
        for _, bookScope in ipairs({ "global", "character" }) do
            for _, key in ipairs(RPG.BookNames(bookScope)) do
                local book = RPG.Books(bookScope)[key]
                local seconds = RPG.CooldownRemaining(key, serverNow, clockNow, bookScope)
                local sharedNote = book.alwaysActive and " (always active; still restarts shared cooldown)" or " including shared cooldown"
                RPG.Print(string.format('Book "%s": cooldown %ss; %.2fs remaining%s. [%s]%s',
                    key, book.cooldownSeconds or 0, seconds, sharedNote, RPG.ScopeLabel(bookScope),
                    book.weatherChange and " Weather change: Say" or ""))
            end
        end
        local last = RPG.character.lastSay
        if not last then
            RPG.Print("No confirmed RPG /say or whisper recorded for this character.")
        else
            local age = math.max(0, serverNow - last.at)
            local delivery = last.channel == "WHISPER" and ("/whisper to " .. last.recipient) or "/say"
            RPG.Print(string.format('Last confirmed %s: "%s", %.0f seconds ago: %s [%s]', delivery,
                last.book, age, last.phrase, RPG.ScopeLabel(last.scope)))
        end
        return
    end
    if command == "list" then
        local count = 0
        for _, bookScope in ipairs({ "global", "character" }) do
            for _, key in ipairs(RPG.BookNames(bookScope)) do
                local book = RPG.Books(bookScope)[key]
                RPG.Print("[" .. RPG.ScopeLabel(bookScope) .. "] " .. key .. " - " .. book.chance .. "%, " .. #book.phrases .. " phrases, cooldown " .. (book.cooldownSeconds or 0) .. "s"
                    .. (book.weatherChange and "; say on weather change" or "")
                    .. (book.alwaysActive and "; always active; still restarts shared cooldown" or ""))
                count = count + 1
            end
        end
        if count == 0 then RPG.Print("No phrasebooks yet. Use /rpg to create one.") end
        return
    end
    local key, book, bookScope = RPG.FindBook(name, scope)
    if response and book ~= response.book then return "stale" end
    local alwaysActive = type(book) == "table" and book.alwaysActive == true
    if command ~= "preview" and RPG.db.disableInPvP
        and (C_PvP.IsBattleground() or C_PvP.IsArena()) then
        if RPG.db.debugRolls then
            RPG.Print('Debug ["' .. name .. '"]: SKIPPED (PvP; no roll).')
        end
        return "suppressed"
    end
    if command ~= "preview" and RPG.db.disableInDungeons then
        local inInstance, instanceType = IsInInstance()
        if inInstance and instanceType == "party" then
            if RPG.db.debugRolls then
                RPG.Print('Debug ["' .. name .. '"]: SKIPPED (dungeon instance; no roll).')
            end
            return "suppressed"
        end
    end
    if not book then RPG.Print('No phrasebook named "' .. name .. '". Use /rpg to create it.'); return end
    if command == "preview" then
        RPG.PreviewBook(book)
        return
    end
    if type(book.phrases) == "table" and #book.phrases == 0 then
        if RPG.db.debugRolls then RPG.Print('Debug ["' .. key .. '"]: SKIPPED (empty phrasebook, no roll).') end
        return "empty"
    end
    local channel = command == "whisper" and "WHISPER" or "SAY"
    local target
    if channel == "WHISPER" then
        target = response and { name = response.context.name, recipient = response.sender } or RPG.WhisperTarget()
        if not target then
            chatWarning("Whisper skipped: target a player whose full character name is readable.")
            return "nomatch"
        end
    end
    local clockNow = GetTime()
    local seconds, limit = RPG.CooldownRemaining(key, GetServerTime(), clockNow, bookScope)
    if seconds > 0 then
        if RPG.db.debugRolls then
            RPG.Print(string.format('Debug ["%s"]: SKIPPED (%s cooldown: %.2fs remaining; no roll).', key, limit, seconds))
        end
        return "cooldown"
    end
    prunePending(clockNow)
    local bookCooldown = type(book) == "table" and book.cooldownSeconds or 0
    for _, attempt in ipairs(pendingSays) do
        local sameBook = attempt.name == key and attempt.scope == bookScope
        -- Prevent recursive re-entry only while this book's API call is running.
        -- Once it returns, an always active book may send again without its echo.
        if sameBook and attempt.inFlight then
            if RPG.db.debugRolls then RPG.Print('Debug ["' .. key .. '"]: SKIPPED (send already in progress; no roll).') end
            return "cooldown"
        end
        if not alwaysActive and (RPG.db.cooldownSeconds > 0 or (sameBook and (bookCooldown or 0) > 0)) then
            if RPG.db.debugRolls then
                RPG.Print('Debug ["' .. key .. '"]: SKIPPED (waiting for /' .. (attempt.channel == "WHISPER" and "whisper" or "say") .. ' confirmation; no roll).')
            end
            return "cooldown"
        end
    end
    local categoryTarget
    local category = not weatherChoices and book.category or nil
    if not response and category and category ~= "none" then categoryTarget = target or RPG.WhisperTarget() end
    local phrase, result, roll
    if response then
        local context = response.context
        local eligible = RPG.EligiblePhrases(book, context.creatureType, context.name, context.reaction, context.social)
        for _, candidate in ipairs(eligible or {}) do
            if candidate == response.phrase then phrase, result = candidate, "hit"; break end
        end
        result = result or "nomatch"
    elseif weatherChoices then
        -- The event already filtered this pool against a single weather reading.
        result, roll = RPG.RollChance(book)
        if result == "pass" then phrase, result = weatherChoices[math.random(#weatherChoices)], "hit" end
    else
        phrase, result, roll = RPG.Roll(book, nil,
            RPG.TargetCreatureType(), (target or categoryTarget) and (target or categoryTarget).name or RPG.TargetName(), RPG.TargetReaction(), RPG.TargetSocial())
    end
    if not response and RPG.db.debugRolls and result ~= "invalid" then
        if alwaysActive then
            RPG.Print('Debug ["' .. key .. '"]: ALWAYS ACTIVE (chance and cooldowns bypassed; phrase conditions still apply; no chance roll).')
        elseif roll == nil then
            RPG.Print('Debug ["' .. key .. '"]: chance 0% -> MISS (no roll; chance is zero).')
        else
            -- Keep full precision so rounding cannot disguise threshold boundaries.
            RPG.Print(string.format('Debug ["%s"]: roll %.17g%% %s chance %.17g%% -> %s.',
                key, roll, roll < book.chance and "<" or ">=", book.chance,
                roll < book.chance and "PASS" or "MISS"))
        end
        if result == "nomatch" then
            RPG.Print('Debug ["' .. key .. '"]: SKIPPED (no phrases match the current target and weather or expanded text exceeds 255 bytes; no phrase selected).')
        end
    end
    if phrase then
        local attempt = { name = key, scope = bookScope, phrase = phrase, channel = channel,
            recipient = target and target.recipient, started = clockNow, inFlight = true,
            category = category, categoryTarget = categoryTarget, isReply = response ~= nil }
        pendingSays[#pendingSays + 1] = attempt -- Install before a possible synchronous echo.
        local accepted = speak(phrase, channel, attempt.recipient)
        attempt.inFlight = false
        if accepted then
            RPG.RecordAttempt(attempt.name, GetServerTime(), GetTime(), attempt.scope)
            if interactions then interactions:Attempted(attempt) end
            return "sent"
        else
            for index = #pendingSays, 1, -1 do
                if pendingSays[index] == attempt then table.remove(pendingSays, index); break end
            end
            return "chat-rejected"
        end
    elseif result == "invalid" then
        RPG.Print('Phrasebook "' .. key .. '" needs editing. Use /rpg.')
    end
    return result
end

local function triggerWeatherBook(weather)
    local overridden, context = {}
    for _, scope in ipairs({ "character", "global" }) do
        for _, name in ipairs(RPG.BookNames(scope)) do
            local book, key = RPG.Books(scope)[name], name:lower()
            if not overridden[key] and type(book) == "table" and book.weatherChange == true then
                context = context or { creatureType = RPG.TargetCreatureType(), name = RPG.TargetName(),
                    reaction = RPG.TargetReaction(), social = RPG.TargetSocial() }
                local choices = RPG.EligiblePhrases(book, context.creatureType, context.name, context.reaction,
                    context.social, weather)
                if choices and #choices > 0 then
                    -- One attempt per change, even on a chance miss or a blocked send.
                    if RPG.db.debugRolls then
                        RPG.Print('Weather change: ' .. (weather.intensity and weather.intensity .. " " or "")
                            .. weather.type .. ' -> [' .. RPG.ScopeLabel(scope) .. '] "' .. name .. '".')
                    end
                    return RPG.HandleCommand('say ' .. scope .. ' "' .. name .. '"', nil, choices)
                end
            end
            overridden[key] = true
        end
    end
end

local inWorld, lastWeather
local function weatherChanged()
    if not inWorld then return end
    local weather = RPG.CurrentWeather()
    if not weather then return end
    local previous = lastWeather
    -- A missing intensity is not a change. Keep the last comparable bucket.
    if previous and previous.type == weather.type and not weather.intensity then return end
    lastWeather = weather
    if previous and (previous.type ~= weather.type or
        (previous.intensity and previous.intensity ~= weather.intensity)) then
        triggerWeatherBook(weather)
    end
end

local events = CreateFrame("Frame")
local versionCheck
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, ...)
    if versionCheck then versionCheck:OnEvent(event, ...) end
    if interactions then interactions:OnEvent(event, ...) end
    if event == "PLAYER_ENTERING_WORLD" then
        inWorld, lastWeather = true, RPG.CurrentWeather()
        return
    elseif event == "PLAYER_LEAVING_WORLD" then
        inWorld, lastWeather = false, nil
        return
    elseif event == "WEATHER_CHANGED" then
        weatherChanged()
        return
    elseif event == "CHAT_MSG_SAY" then
        local message = ...
        confirmMessage(message, "SAY", select(12, ...))
        return
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        local message, recipient = ...
        confirmMessage(message, "WHISPER", nil, recipient)
        return
    end
    local loaded = ...
    if event ~= "ADDON_LOADED" or loaded ~= addonName then return end
    RPGPhrasebooksDB = RPG.Initialize(RPGPhrasebooksDB, RPGPhrasebooksCharacterDB)
    RPGPhrasebooksCharacterDB = RPG.character
    SLASH_RPGPHRASEBOOKS1 = "/rpg"
    SlashCmdList.RPGPHRASEBOOKS = function(text)
        if text:match("^%s*%[") then
            -- Ignore WoW's optional unit. HandleCommand's second argument is reserved for replies.
            local resolved = SecureCmdOptionParse(text)
            if not resolved or not resolved:find("%S") then return end
            text = resolved
        end
        return RPG.HandleCommand(text)
    end
    self:RegisterEvent("CHAT_MSG_SAY")
    self:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    if type(C_Weather) == "table" and type(C_Weather.GetCurrentWeather) == "function"
        and pcall(self.RegisterEvent, self, "WEATHER_CHANGED") then
        self:RegisterEvent("PLAYER_LEAVING_WORLD")
    end
    self:UnregisterEvent("ADDON_LOADED")
    local version = C_AddOns.GetAddOnMetadata(addonName, "Version") or "unknown"
    local startup = "|cff3399ffRPG Phrasebooks:|r |cffffffff" .. version .. "|r"
    local summary = RPG.ReleaseSummary
    local showSummary = version ~= "unknown" and type(summary) == "string" and summary ~= ""
        and RPG.db.seenReleaseSummaries[version] ~= true
    if showSummary then startup = startup .. " - " .. summary end
    DEFAULT_CHAT_FRAME:AddMessage(startup)
    if showSummary then RPG.db.seenReleaseSummaries[version] = true end
    versionCheck = RPG.CreateVersionCheck(version)
    if RPG.CreateInteractions then interactions = RPG.CreateInteractions(); RPG.interactions = interactions end
    if interactions then self:RegisterEvent("CHAT_MSG_ADDON") end
    if versionCheck then
        for _, eventName in ipairs({ "GROUP_JOINED", "GROUP_LEFT",
            "GROUP_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "CHAT_MSG_ADDON" }) do
            self:RegisterEvent(eventName)
        end
    end
end)
