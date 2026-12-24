local _, RPG = ...

local function trim(value)
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end
RPG.Trim = trim

function RPG.CommsDebugEnabled()
    return RPG.CommsDebug == true or (RPG.db ~= nil and RPG.db.debugRolls == true)
end

RPG.Categories = {
    { value = "none", label = "None" },
    { value = "greeting", label = "Greeting" },
    { value = "goodbye", label = "Goodbye" },
    { value = "thanks", label = "Thanks" },
    { value = "congratulations", label = "Congratulations" },
}
RPG.ReplyModes = {
    { value = "ignore", label = "Ignore" },
    { value = "prompt", label = "Prompt" },
    { value = "auto", label = "Auto" },
}

local function knownChoice(choices, value)
    if issecretvalue and issecretvalue(value) then return false end
    for _, choice in ipairs(choices) do if choice.value == value then return true end end
    return false
end

function RPG.InteractionSettings(settings)
    if settings == nil then settings = {} end
    if type(settings) ~= "table" then return nil, "Interaction settings must be a table." end
    local category = settings.category == nil and "none" or settings.category
    local respondsTo = settings.respondsTo == nil and "none" or settings.respondsTo
    local replyMode = settings.replyMode == nil and "ignore" or settings.replyMode
    if not knownChoice(RPG.Categories, category) or not knownChoice(RPG.Categories, respondsTo) then
        return nil, "Choose a supported category: none, greeting, goodbye, thanks, or congratulations."
    end
    if not knownChoice(RPG.ReplyModes, replyMode) then return nil, "Reply mode must be auto, prompt, or ignore." end
    return { category = category, respondsTo = respondsTo, replyMode = replyMode }
end

function RPG.CategoryLabel(value)
    for _, choice in ipairs(RPG.Categories) do if choice.value == value then return choice.label end end
    return "None"
end

function RPG.InteractionNotice(sender, category)
    local article = (category == "thanks" or category == "congratulations") and "" or "a "
    return sender .. " sent you " .. article .. RPG.CategoryLabel(category):lower() .. "."
end

local function validCooldown(value)
    return type(value) == "number" and value >= 0 and value <= 86400
end

local function validTimestamp(value)
    return type(value) == "number" and value >= 0 and value < math.huge
end

function RPG.ParseCooldown(value)
    local seconds = tonumber(value)
    if not validCooldown(seconds) then
        return nil, "Cooldown must be a number from 0 to 86400 seconds (0 disables it)."
    end
    return seconds
end

function RPG.Initialize(saved, characterSaved)
    if type(saved) ~= "table" then
        saved = {
            version = 1,
            books = {
                ["Shadow Bolt"] = { chance = 5, phrases = { "Burn!", "Die!", "Begone!" } },
            },
        }
    end
    if type(saved.books) ~= "table" then saved.books = {} end
    if type(saved.seenReleaseSummaries) ~= "table" then saved.seenReleaseSummaries = {} end
    if type(saved.disableInPvP) ~= "boolean" then saved.disableInPvP = false end
    if type(saved.disableInDungeons) ~= "boolean" then saved.disableInDungeons = false end
    if type(saved.debugRolls) ~= "boolean" then saved.debugRolls = false end
    if not validCooldown(saved.cooldownSeconds) then saved.cooldownSeconds = 0 end
    if type(characterSaved) ~= "table" then characterSaved = {} end
    if type(characterSaved.books) ~= "table" then characterSaved.books = {} end
    for _, books in ipairs({ saved.books, characterSaved.books }) do
        for _, book in pairs(books) do
            if type(book) == "table" then
                if not validCooldown(book.cooldownSeconds) then book.cooldownSeconds = 0 end
                if book.alwaysActive == nil then book.alwaysActive = book.ignoreSharedCooldown == true end
                if type(book.alwaysActive) ~= "boolean" then book.alwaysActive = false end
                book.weatherChange = book.weatherChange == true
                book.ignoreSharedCooldown = nil
                if not knownChoice(RPG.Categories, book.category) then book.category = "none" end
                if not knownChoice(RPG.Categories, book.respondsTo) then book.respondsTo = "none" end
                if not knownChoice(RPG.ReplyModes, book.replyMode) then book.replyMode = "ignore" end
                RPG.MigratePhrases(book.phrases)
            end
        end
    end
    if type(characterSaved.lastByBook) ~= "table" then characterSaved.lastByBook = {} end
    if type(characterSaved.lastAttemptByBook) ~= "table" then characterSaved.lastAttemptByBook = {} end
    if type(characterSaved.characterBookHistory) ~= "table" then characterSaved.characterBookHistory = {} end
    local history = characterSaved.characterBookHistory
    if type(history.lastByBook) ~= "table" then history.lastByBook = {} end
    if type(history.lastAttemptByBook) ~= "table" then history.lastAttemptByBook = {} end
    if not validTimestamp(characterSaved.lastAttemptAt) then characterSaved.lastAttemptAt = nil end
    local last = characterSaved.lastSay
    if type(last) ~= "table" or not validTimestamp(last.at)
        or type(last.book) ~= "string" or type(last.phrase) ~= "string" then
        characterSaved.lastSay = nil
    end
    if not validTimestamp(characterSaved.lastSharedSayAt) then characterSaved.lastSharedSayAt = nil end
    -- Before version 4, every confirmed SAY participated in the shared cooldown.
    -- Initialize once without overwriting separately tracked version 4 history.
    if (type(characterSaved.version) ~= "number" or characterSaved.version < 4)
        and characterSaved.lastSharedSayAt == nil and characterSaved.lastSay then
        characterSaved.lastSharedSayAt = characterSaved.lastSay.at
    end
    saved.version = 6
    characterSaved.version = 6
    RPG.db = saved
    RPG.character = characterSaved
    -- Monotonic timestamps are only meaningful in the current running client.
    RPG.session = { lastByBook = {}, lastAttemptByBook = {},
        characterBookHistory = { lastByBook = {}, lastAttemptByBook = {} } }
    return saved
end

function RPG.Books(scope)
    return scope == "character" and RPG.character.books or RPG.db.books
end

function RPG.ScopeLabel(scope)
    return scope == "character" and "Character" or "Global"
end

local function historyFor(scope)
    if scope == "character" then return RPG.character.characterBookHistory, RPG.session.characterBookHistory end
    -- Keep legacy global-book timestamps in place when upgrading existing saves.
    return RPG.character, RPG.session
end

local function transferHistory(oldName, oldScope, newName, newScope)
    local persisted, session = historyFor(oldScope)
    local nextPersisted, nextSession = historyFor(newScope)
    for _, field in ipairs({ "lastByBook", "lastAttemptByBook" }) do
        nextPersisted[field][newName] = persisted[field][oldName]
        persisted[field][oldName] = nil
        nextSession[field][newName] = session[field][oldName]
        session[field][oldName] = nil
    end
    if RPG.UpdatePendingBook then RPG.UpdatePendingBook(oldName, oldScope, newName, newScope) end
end

function RPG.SetGlobalCooldown(value)
    local seconds, err = RPG.ParseCooldown(value)
    if not seconds then return nil, err end
    RPG.db.cooldownSeconds = seconds
    return seconds
end

function RPG.RecordSay(name, phrase, serverNow, clockNow, scope, channel, recipient)
    scope = scope or select(3, RPG.FindBook(name)) or "global"
    local persisted, session = historyFor(scope)
    RPG.character.lastSay = { book = name, phrase = phrase, at = serverNow, scope = scope }
    if channel == "WHISPER" then
        RPG.character.lastSay.channel = channel
        RPG.character.lastSay.recipient = recipient
    end
    persisted.lastByBook[name] = serverNow
    session.lastByBook[name] = clockNow
    RPG.character.lastSharedSayAt = serverNow
    RPG.session.lastSharedSayAt = clockNow
end

function RPG.RecordAttempt(name, serverNow, clockNow, scope)
    -- Reserve the full limit even if the client's readable chat echo never arrives.
    -- This is separate from lastSay: an API call is not proof of delivery.
    scope = scope or select(3, RPG.FindBook(name)) or "global"
    local persisted, session = historyFor(scope)
    persisted.lastAttemptByBook[name] = serverNow
    session.lastAttemptByBook[name] = clockNow
    -- Always active books also restart the shared wait for ordinary books.
    RPG.character.lastAttemptAt = serverNow
    RPG.session.lastAttemptAt = clockNow
end

local function remaining(seconds, persistedAt, sessionAt, serverNow, clockNow)
    if not validCooldown(seconds) or seconds == 0 or not validTimestamp(persistedAt) then return 0 end
    local elapsed
    if sessionAt ~= nil then
        elapsed = clockNow - sessionAt
    else
        if persistedAt > serverNow then return 0 end -- Ignore invalid future history.
        -- Server timestamps have whole-second resolution. Be conservative on reload.
        elapsed = serverNow - persistedAt - 1
    end
    return math.max(0, seconds - math.max(0, elapsed))
end

function RPG.CooldownRemaining(name, serverNow, clockNow, scope)
    local shared = math.max(
        remaining(RPG.db.cooldownSeconds, RPG.character.lastSharedSayAt, RPG.session.lastSharedSayAt, serverNow, clockNow),
        remaining(RPG.db.cooldownSeconds, RPG.character.lastAttemptAt, RPG.session.lastAttemptAt, serverNow, clockNow))
    local book
    if name then
        local _, foundBook, resolvedScope = RPG.FindBook(name, scope)
        book = foundBook
        scope = resolvedScope or scope
    end
    if type(book) == "table" and book.alwaysActive == true then return 0 end
    local persisted, session = historyFor(scope)
    local seconds = type(book) == "table" and book.cooldownSeconds or 0
    local specific = math.max(
        remaining(seconds, name and persisted.lastByBook[name], name and session.lastByBook[name], serverNow, clockNow),
        remaining(seconds, name and persisted.lastAttemptByBook[name], name and session.lastAttemptByBook[name], serverNow, clockNow))
    if shared == 0 and specific == 0 then return 0 end
    if shared >= specific then return shared, "shared" end
    return specific, "phrasebook"
end

function RPG.FindBook(name, scope)
    local wanted = trim(name):lower()
    -- A character book overrides a global book only for unqualified commands.
    local scopes = scope and { scope } or { "character", "global" }
    for _, currentScope in ipairs(scopes) do
        for key, book in pairs(RPG.Books(currentScope)) do
            if key:lower() == wanted then return key, book, currentScope end
        end
    end
end

function RPG.BookNames(scope)
    local names = {}
    for name in pairs(RPG.Books(scope)) do names[#names + 1] = name end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

-- Validate everything before changing saved data.
function RPG.BuildBook(name, chance, text, cooldown, alwaysActive, options)
    name = trim(name)
    if name == "" or #name > 64 or name:find('[%c"|]') then
        return nil, "Use a name of 1-64 bytes without double quotes, pipes, or control characters."
    end
    if type(chance) == "string" then
        chance = trim(chance):gsub("%%$", "")
    end
    chance = tonumber(chance)
    if not chance or chance ~= chance or chance < 0 or chance > 100 then
        return nil, "Chance must be a number from 0 to 100."
    end
    local seconds, cooldownError = RPG.ParseCooldown(cooldown == nil and 0 or cooldown)
    if not seconds then return nil, cooldownError end
    if alwaysActive ~= nil and type(alwaysActive) ~= "boolean" then
        return nil, "Always active must be true or false."
    end
    local settings, interactionError = RPG.InteractionSettings(options)
    if not settings then return nil, interactionError end
    if options and options.weatherChange ~= nil and type(options.weatherChange) ~= "boolean" then
        return nil, "Weather change must be true or false."
    end
    local phrases = {}
    if text ~= nil then
        local parsed, phraseError = RPG.ParsePhrases(text)
        if not parsed then return nil, phraseError end
        phrases = parsed
    end
    return { chance = chance, phrases = phrases, cooldownSeconds = seconds,
        alwaysActive = alwaysActive == true, weatherChange = options ~= nil and options.weatherChange == true,
        category = settings.category,
        respondsTo = settings.respondsTo, replyMode = settings.replyMode }, nil, name
end

function RPG.SaveBook(oldName, name, chance, text, cooldown, scope, alwaysActive, options)
    scope = scope or "global"
    local books = RPG.Books(scope)
    local oldBook = oldName and books[oldName]
    if cooldown == nil and type(oldBook) == "table" then cooldown = oldBook.cooldownSeconds end
    if alwaysActive == nil and type(oldBook) == "table" then alwaysActive = oldBook.alwaysActive end
    if options == nil and type(oldBook) == "table" then options = oldBook end
    local book, err, cleanName = RPG.BuildBook(name, chance, text, cooldown, alwaysActive, options)
    if not book then return nil, err end
    -- Settings-only edits keep the existing lines. A new book starts empty.
    if text == nil and type(oldBook) == "table" then book.phrases = oldBook.phrases end
    local existing = RPG.FindBook(cleanName, scope)
    if existing and existing ~= oldName then
        return nil, "A phrasebook with that name already exists."
    end
    if oldName and not books[oldName] then
        return nil, "That phrasebook no longer exists. Create a new one."
    end
    if oldName then books[oldName] = nil end
    books[cleanName] = book
    if oldName and oldName ~= cleanName then
        transferHistory(oldName, scope, cleanName, scope)
    end
    return cleanName
end

function RPG.MoveBook(name, fromScope, toScope)
    fromScope, toScope = fromScope or "global", toScope or "global"
    local source, destination = RPG.Books(fromScope), RPG.Books(toScope)
    if not source[name] then return nil, "That phrasebook no longer exists. Create a new one." end
    if fromScope == toScope then return name end
    if RPG.FindBook(name, toScope) then
        return nil, "A phrasebook with that name already exists in " .. RPG.ScopeLabel(toScope) .. ". Rename it before moving."
    end
    destination[name] = source[name]
    source[name] = nil
    transferHistory(name, fromScope, name, toScope)
    return name
end

function RPG.DeleteBook(name, scope)
    RPG.Books(scope)[name] = nil
    local persisted, session = historyFor(scope)
    persisted.lastByBook[name] = nil
    session.lastByBook[name] = nil
    persisted.lastAttemptByBook[name] = nil
    session.lastAttemptByBook[name] = nil
end

function RPG.RollChance(book, rng)
    if type(book) ~= "table" or type(book.phrases) ~= "table" then
        return "invalid"
    end
    if #book.phrases == 0 then return "empty" end
    if book.alwaysActive == true then return "pass" end
    if type(book.chance) ~= "number" or book.chance ~= book.chance
        or book.chance < 0 or book.chance > 100 then
        return "invalid"
    end
    if book.chance == 0 then return "miss" end
    local roll = (rng or math.random)() * 100
    return roll < book.chance and "pass" or "miss", roll
end

function RPG.Roll(book, rng, ...)
    local status, roll = RPG.RollChance(book, rng)
    if status ~= "pass" then return nil, status, roll end
    local phrase, result = RPG.PickPhrase(book, rng, ...)
    return phrase, result, roll
end

function RPG.ParseCommand(text)
    text = trim(text)
    if text == "" then return "ui" end
    local command, rest = text:match("^(%S+)%s*(.-)$")
    command = command:lower()
    rest = trim(rest)
    if command == "say" or command == "whisper" or command == "preview" then
        local scope, scopedName = rest:match('^(%S+)%s+"([^"]+)"$')
        if scope then scope = scope:lower() end
        if scope == "global" or scope == "character" then
            rest = scopedName
        elseif rest:sub(1, 1) == '"' then
            scope = nil
            rest = rest:match('^"([^"]+)"$')
        elseif rest:find('"', 1, true) then
            rest = nil
        else
            scope = nil
        end
        if not rest or trim(rest) == "" then
            return nil, 'Use /rpg ' .. command .. ' "Phrasebook Name".'
        end
        return command, trim(rest), scope
    end
    if (command == "ui" or command == "list" or command == "help" or command == "status") and rest == "" then
        return command
    end
    return nil, 'Use /rpg to edit books, /rpg list, /rpg status, /rpg preview "Name", /rpg say "Name", or /rpg whisper "Name".'
end
