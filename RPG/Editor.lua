local _, RPG = ...
local trim = RPG.Trim
local transferHeader = "# RPG Phrasebook 1"

function RPG.CopyPhrases(phrases)
    local copy = {}
    for index, phrase in ipairs(phrases or {}) do
        local entry = { text = type(phrase) == "string" and phrase or (type(phrase) == "table" and phrase.text or nil) }
        if type(phrase) == "table" then
            for _, group in ipairs(RPG.ConditionGroups) do
                if type(phrase[group.field]) == "table" then
                    entry[group.field] = {}
                    for i, value in ipairs(phrase[group.field]) do entry[group.field][i] = value end
                else
                    entry[group.field] = phrase[group.field]
                end
            end
        end
        copy[index] = entry
    end
    return copy
end

function RPG.PhraseSummary(phrase)
    local parts = {}
    for _, group in ipairs(RPG.ConditionGroups) do
        local values = phrase[group.field]
        if values then
            local names = {}
            for _, value in ipairs(values) do
                for _, option in ipairs(group.options) do
                    if value == option.value then names[#names + 1] = option.label end
                end
            end
            parts[#parts + 1] = group.label .. ": " .. table.concat(names, " or ")
        end
    end
    return #parts > 0 and table.concat(parts, " / ") or "No conditions"
end

function RPG.EditorPhraseText(phrases)
    if type(phrases) ~= "table" or #phrases == 0 then return nil, "Add or import at least one phrase." end
    local normalized = RPG.CopyPhrases(phrases)
    for index, phrase in ipairs(normalized) do
        if type(phrase.text) ~= "string" or trim(phrase.text) == "" then
            return nil, "Phrase " .. index .. ": enter some spoken text."
        end
        if #trim(phrase.text) > 255 or phrase.text:find("%c") then
            return nil, "Phrase " .. index .. ": use one line of at most 255 UTF-8 bytes."
        end
        phrase.text = trim(phrase.text)
    end
    return RPG.FormatPhrases(normalized)
end

-- A nil candidate removes the selected line. Validate only the changed phrase,
-- then replace the book so outstanding reply prompts become stale.
function RPG.UpdatePhrase(name, scope, index, candidate)
    local books = RPG.Books(scope)
    local book = books[name]
    if not book then return nil, "That phrasebook no longer exists." end
    if not book.phrases[index] and not (candidate and index == #book.phrases + 1) then
        return nil, "That phrase no longer exists."
    end
    if candidate then
        local text, err = RPG.EditorPhraseText({ candidate })
        if not text then return nil, err end
        candidate = RPG.ParsePhrases(text)[1]
    end
    local updated = {}
    for key, value in pairs(book) do updated[key] = value end
    updated.phrases = {}
    for i, phrase in ipairs(book.phrases) do updated.phrases[i] = phrase end
    if candidate then updated.phrases[index] = candidate else table.remove(updated.phrases, index) end
    books[name] = updated
    return updated
end

function RPG.ExportPhrasebook(name, book, includeSettings)
    local text, err = RPG.EditorPhraseText(book.phrases)
    if not text then return nil, err end
    if not includeSettings then return text end
    local valid, validationError, cleanName = RPG.BuildBook(name, book.chance, text, book.cooldownSeconds, book.alwaysActive, book)
    if not valid then return nil, validationError end
    local lines = { transferHeader, "name: " .. cleanName, "chance: " .. valid.chance,
        "cooldown: " .. valid.cooldownSeconds, "always-active: " .. tostring(valid.alwaysActive) }
    if valid.weatherChange then lines[#lines + 1] = "weather-change: true" end
    if valid.category ~= "none" or valid.respondsTo ~= "none" or valid.replyMode ~= "ignore" then
        lines[#lines + 1] = "category: " .. valid.category
        lines[#lines + 1] = "responds-to: " .. valid.respondsTo
        lines[#lines + 1] = "reply-mode: " .. valid.replyMode
    end
    lines[#lines + 1], lines[#lines + 2] = "", text
    return table.concat(lines, "\n")
end

function RPG.UniquePhrasebookName(name, scope)
    local candidate, number = name, 0
    while RPG.FindBook(candidate, scope) do
        number = number + 1
        local suffix = " (" .. number .. ")"
        local length = math.min(#name, 64 - #suffix)
        -- Leave room for the suffix without splitting a UTF-8 character.
        while length > 0 do
            local nextByte = name:byte(length + 1)
            if not nextByte or nextByte < 128 or nextByte >= 192 then break end
            length = length - 1
        end
        candidate = trim(name:sub(1, length)) .. suffix
    end
    return candidate
end

function RPG.ImportPhrasebook(text)
    if type(text) ~= "string" then return nil, "Paste phrasebook text first." end
    text = text:gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\r", "\n")
    local originalText, leadingLines = text, 0
    while text:match("^[ \t]*\n") do
        text = text:gsub("^[ \t]*\n", "", 1)
        leadingLines = leadingLines + 1
    end
    if not text:match("^# RPG Phrasebook") then
        local phrases, err = RPG.ParsePhrases(originalText)
        if not phrases then return nil, err end
        return { phrases = phrases }
    end
    local first = text:match("^([^\n]*)")
    if first ~= transferHeader then return nil, "Unsupported phrasebook format. Expected " .. transferHeader .. "." end
    local header, body = text:match("^(.-)\n[ \t]*\n(.*)$")
    if not header then return nil, "Separate the book settings and phrases with a blank line." end
    local metadata, headerLines = {}, 0
    local allowed = { name = true, chance = true, cooldown = true, ["always-active"] = true, ["weather-change"] = true,
        category = true, ["responds-to"] = true, ["reply-mode"] = true }
    for line in (header .. "\n"):gmatch("(.-)\n") do
        headerLines = headerLines + 1
        if headerLines > 1 then
            local key, value = line:match("^([%a-]+):%s*(.-)%s*$")
            key = key and key:lower()
            if not key or not allowed[key] then return nil, "Line " .. (headerLines + leadingLines) .. ": unknown book setting." end
            if metadata[key] then return nil, "Line " .. (headerLines + leadingLines) .. ": duplicate " .. key .. " setting." end
            metadata[key] = value
        end
    end
    for _, key in ipairs({ "name", "chance", "cooldown", "always-active" }) do
        if metadata[key] == nil then return nil, "Missing " .. key .. " book setting." end
    end
    local active = metadata["always-active"]:lower()
    if active ~= "true" and active ~= "false" then return nil, "Always active must be true or false." end
    local weather = (metadata["weather-change"] or "false"):lower()
    if weather ~= "true" and weather ~= "false" then return nil, "Weather change must be true or false." end
    local book, err, name = RPG.BuildBook(metadata.name, metadata.chance, body, metadata.cooldown, active == "true",
        { weatherChange = weather == "true", category = metadata.category,
            respondsTo = metadata["responds-to"], replyMode = metadata["reply-mode"] })
    if not book then
        err = err:gsub("^Line (%d+):", function(line) return "Line " .. (tonumber(line) + headerLines + leadingLines + 1) .. ":" end)
        return nil, err
    end
    book.name = name
    return book
end
