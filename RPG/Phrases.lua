local _, RPG = ...
local trim = RPG.Trim

-- CreatureType.db2 IDs are independent of the client's display language.
local targetTypeIDs = {
    beast = 1, dragonkin = 2, demon = 3, elemental = 4, giant = 5,
    undead = 6, humanoid = 7, critter = 8, mechanical = 9,
    ["not-specified"] = 10, totem = 11, ["non-combat-pet"] = 12,
    ["gas-cloud"] = 13, ["wild-pet"] = 14, aberration = 15,
}
local targetTypesByID = {}
for name, id in pairs(targetTypeIDs) do targetTypesByID[id] = name end
RPG.ConditionGroups = {
    { key = "target", field = "targetTypes", label = "Creature type", valueLabel = "target type", options = {
        { value = "beast", label = "Beast" }, { value = "dragonkin", label = "Dragonkin" },
        { value = "demon", label = "Demon" }, { value = "elemental", label = "Elemental" },
        { value = "giant", label = "Giant" }, { value = "undead", label = "Undead" },
        { value = "humanoid", label = "Humanoid" }, { value = "critter", label = "Critter" },
        { value = "mechanical", label = "Mechanical" }, { value = "not-specified", label = "Not specified" },
        { value = "totem", label = "Totem" }, { value = "non-combat-pet", label = "Non-combat pet" },
        { value = "gas-cloud", label = "Gas cloud" }, { value = "wild-pet", label = "Wild pet" },
        { value = "aberration", label = "Aberration" },
    } },
    { key = "reaction", field = "reactions", label = "Attitude", valueLabel = "reaction", options = {
        { value = "friendly", label = "Friendly" }, { value = "neutral", label = "Neutral" },
        { value = "hostile", label = "Hostile" },
    } },
    { key = "social", field = "social", label = "Relationship", valueLabel = "social relationship", options = {
        { value = "guild", label = "Guildmate" }, { value = "recent-group", label = "Recent ally" },
    } },
    { key = "weather", field = "weatherTypes", label = "Weather", valueLabel = "weather type", options = {
        { value = "clear", label = "Clear", enum = "Clear" },
        { value = "rain", label = "Rain", enum = "Rain" },
        { value = "snow", label = "Snow", enum = "Snow" },
        { value = "sandstorm", label = "Sandstorm", enum = "Sandstorm" },
        { value = "miscellaneous", label = "Miscellaneous", enum = "Miscellaneous" },
    } },
    { key = "intensity", field = "intensities", label = "Weather intensity", valueLabel = "weather intensity", options = {
        { value = "light", label = "Light" }, { value = "medium", label = "Medium" },
        { value = "heavy", label = "Heavy" },
    } },
}
local groupsByKey = {}
for _, group in ipairs(RPG.ConditionGroups) do
    groupsByKey[group.key] = group
    group.allowed = {}
    for _, option in ipairs(group.options) do group.allowed[option.value] = true end
end
-- These first names need a surname to make sense when addressing someone.
local fullTargetNamePrefixes = {
    a = true, an = true, the = true,
    sir = true, dame = true, lord = true, lady = true,
    mr = true, mrs = true, ms = true, miss = true, mister = true,
    master = true, mistress = true, dr = true, doctor = true, professor = true,
    king = true, queen = true, prince = true, princess = true,
    duke = true, duchess = true, baron = true, baroness = true, count = true, countess = true,
    captain = true, commander = true, general = true, sergeant = true,
    saint = true, father = true, mother = true, brother = true, sister = true,
}

function RPG.TargetCreatureType()
    if not UnitCreatureType then return nil end
    local ok, _, id = pcall(UnitCreatureType, "target")
    if not ok or (issecretvalue and issecretvalue(id)) then return nil end
    if type(id) ~= "number" then return nil end
    return targetTypesByID[id]
end

local function readableTargetName(name)
    if issecretvalue and issecretvalue(name) then return nil end
    if type(name) ~= "string" or not name:find("%S") or name:find("%c") then return nil end
    return name
end

function RPG.TargetName()
    if not UnitName then return nil end
    -- Forever returns a first name and surname, rather than a name and realm.
    local ok, name, surname = pcall(UnitName, "target")
    if not ok then return nil end
    name = readableTargetName(name)
    if not name then return nil end
    surname = readableTargetName(surname)
    local fullName = surname and (name .. " " .. surname) or nil
    local prefix = name:lower():gsub("%.$", "")
    if fullTargetNamePrefixes[prefix] and fullName then return fullName, fullName end
    return name, fullName
end

function RPG.TargetReaction()
    if not UnitReaction then return nil end
    -- Read the target's attitude toward the player, rather than attackability.
    local ok, rank = pcall(UnitReaction, "target", "player")
    if not ok or (issecretvalue and issecretvalue(rank)) then return nil end
    if type(rank) ~= "number" or rank % 1 ~= 0 or rank < 1 or rank > 8 then return nil end
    if rank < 4 then return "hostile" end
    if rank == 4 then return "neutral" end
    return "friendly"
end

local function publicAPIResult(api, ...)
    if type(api) ~= "function" then return nil end
    local ok, value = pcall(api, ...)
    if not ok or (issecretvalue and issecretvalue(value)) then return nil end
    return value
end

local function intensityBucket(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) ~= "number" or not (value >= 0 and value <= 1) then return nil end
    if value < 1 / 3 then return "light" end
    if value < 2 / 3 then return "medium" end
    return "heavy"
end

function RPG.CurrentWeather()
    local types = Enum and Enum.WeatherType
    if type(types) ~= "table" or type(C_Weather) ~= "table" then return end
    local info = publicAPIResult(C_Weather.GetCurrentWeather)
    if type(info) ~= "table" then return end
    local kind = info.type
    if (issecretvalue and issecretvalue(kind)) or type(kind) ~= "number" then return end
    for _, option in ipairs(groupsByKey.weather.options) do
        if kind == types[option.enum] then
            local weather = { type = option.value }
            if weather.type ~= "clear" then weather.intensity = intensityBucket(info.intensity) end
            return weather
        end
    end
end

function RPG.WhisperTarget()
    if publicAPIResult(UnitIsPlayer, "target") ~= true then return nil end
    local guid = publicAPIResult(UnitGUID, "target")
    if type(guid) ~= "string" or not guid:match("^Player%-%S+$") then return nil end
    local name, recipient = RPG.TargetName()
    -- On Forever the surname is part of the address, not a realm suffix.
    if not recipient then return nil end
    return { name = name, recipient = recipient, guid = guid }
end

function RPG.TargetSocial()
    local social = {}
    if publicAPIResult(UnitIsPlayer, "target") ~= true then return social end
    social.guild = publicAPIResult(UnitIsInMyGuild, "target") == true
    local recent = C_RecentAllies
    if type(recent) ~= "table" or publicAPIResult(recent.IsSystemSupported) ~= true
        or publicAPIResult(recent.IsSystemEnabled) ~= true
        or publicAPIResult(recent.IsRecentAllyDataReady) ~= true then return social end
    local guid = publicAPIResult(UnitGUID, "target")
    if type(guid) ~= "string" or guid == "" then return social end
    -- Read the client's cache only; requesting recent allies data is restricted.
    social["recent-group"] = publicAPIResult(recent.IsRecentAllyByGUID, guid) == true
    return social
end

-- Old strings are literal text, including anything that resembles a condition.
function RPG.MigratePhrases(phrases)
    if type(phrases) ~= "table" then return end
    for index, phrase in ipairs(phrases) do
        if type(phrase) == "string" then phrases[index] = { text = phrase } end
    end
end

local function parseLine(line)
    local text, phrase = trim(line), {}
    while text:sub(1, 1) == "[" do
        local tag, rest = text:match("^%[([^%]]*)%]%s*(.*)$")
        if not tag then return nil, "Unclosed condition tag; use [target=undead] Text." end
        local key, values = tag:match("^%s*([%a][%w_-]*)%s*=%s*(.-)%s*$")
        if not key then return nil, "Use a condition like [target=undead] or [weather=rain], or \\[ for a literal leading bracket." end
        key = key:lower()
        local group = groupsByKey[key]
        if not group then
            return nil, 'Unknown condition "' .. key .. '". Use target, reaction, social, weather or intensity.'
        end
        if phrase[group.field] then return nil, "Duplicate " .. key .. " condition; use commas for alternatives." end
        local entries = {}
        local seen = {}
        for value in (values .. ","):gmatch("(.-),") do
            value = trim(value):lower()
            if value == "" then return nil, "Empty " .. group.valueLabel .. "; list one or more comma-separated values." end
            if not group.allowed[value] then return nil, 'Unknown ' .. group.valueLabel .. ' "' .. value .. '".' end
            if not seen[value] then
                entries[#entries + 1], seen[value] = value, true
            end
        end
        phrase[group.field] = entries
        text = trim(rest)
    end
    -- Escape leading brackets/backslashes so legacy text can always round-trip.
    if text:sub(1, 2) == "\\[" or text:sub(1, 2) == "\\\\" then text = text:sub(2) end
    if text == "" then return nil, "Enter phrase text after the condition tag." end
    if #text > 255 or text:find("%c") then
        return nil, "Phrase text must be at most 255 bytes and contain no control characters."
    end
    phrase.text = text
    return phrase
end

function RPG.ParsePhrases(text)
    local phrases, lineNumber = {}, 0
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lineNumber = lineNumber + 1
        if trim(line) ~= "" then
            local phrase, err = parseLine(line)
            if not phrase then return nil, "Line " .. lineNumber .. ": " .. err end
            phrases[#phrases + 1] = phrase
        end
    end
    if #phrases == 0 then return nil, "Enter at least one phrase, one per line." end
    return phrases
end

local function validConditionList(values, allowed)
    if values == nil then return true end
    if type(values) ~= "table" or #values == 0 then return false end
    for _, value in ipairs(values) do
        if type(value) ~= "string" or not allowed[value] then return false end
    end
    return true
end

local unrestricted = {}
local function phraseFields(phrase)
    local text
    if type(phrase) == "string" then
        text, phrase = phrase, unrestricted -- Legacy entries supplied during a session.
    elseif type(phrase) == "table" then
        text = phrase.text
    end
    if type(text) ~= "string" or text == "" or #text > 255 or text:find("%c") then return nil end
    for _, group in ipairs(RPG.ConditionGroups) do
        if not validConditionList(phrase[group.field], group.allowed) then return nil end
    end
    return text, phrase
end

function RPG.FormatPhrases(phrases)
    if type(phrases) ~= "table" then return nil, "This phrasebook has invalid saved phrases." end
    local lines = {}
    for index, phrase in ipairs(phrases) do
        local text, fields = phraseFields(phrase)
        if not text then return nil, "Phrase " .. index .. " has invalid saved data." end
        if text:sub(1, 1) == "[" or text:sub(1, 1) == "\\" then text = "\\" .. text end
        local tags = {}
        for _, group in ipairs(RPG.ConditionGroups) do
            local values = fields[group.field]
            if values then tags[#tags + 1] = "[" .. group.key .. "=" .. table.concat(values, ",") .. "]" end
        end
        if #tags > 0 then text = table.concat(tags, " ") .. " " .. text end
        lines[#lines + 1] = text
    end
    return table.concat(lines, "\n")
end

local function expandPhrase(text, targetName)
    if text:find("{target}", 1, true) then
        if not targetName then return nil end
        -- A function replacement preserves percent signs and never re-expands the name.
        text = text:gsub("{target}", function() return targetName end)
    end
    -- Filter before selection so an oversized line cannot crowd out usable ones.
    if #text > 255 then return nil end
    return text
end

local function matchesCondition(values, current)
    if values == nil then return true end
    for _, value in ipairs(values) do
        if value == current then return true end
    end
    return false
end

local function matchesSocial(values, current)
    if values == nil then return true end
    if (issecretvalue and issecretvalue(current)) or type(current) ~= "table" then return false end
    for _, value in ipairs(values) do
        local matches = current[value]
        if not (issecretvalue and issecretvalue(matches)) and matches == true then return true end
    end
    return false
end

function RPG.EligiblePhrases(book, targetType, targetName, targetReaction, targetSocial, weather)
    if type(book) ~= "table" or type(book.phrases) ~= "table" then return nil end
    targetName = readableTargetName(targetName)
    if issecretvalue and issecretvalue(targetReaction) then targetReaction = nil end
    local eligible = {}
    for _, phrase in ipairs(book.phrases) do
        local text, fields = phraseFields(phrase)
        if not text then return nil end
        -- Use one reading for the entire pool, including when the API is unavailable.
        if not weather and (fields.weatherTypes or fields.intensities) then
            weather = RPG.CurrentWeather() or {}
        end
        if matchesCondition(fields.targetTypes, targetType) and matchesCondition(fields.reactions, targetReaction)
            and matchesSocial(fields.social, targetSocial) and matchesCondition(fields.weatherTypes, weather and weather.type)
            and matchesCondition(fields.intensities, weather and weather.intensity) then
            local expanded = expandPhrase(text, targetName)
            if expanded then eligible[#eligible + 1] = expanded end
        end
    end
    return eligible
end

function RPG.PickPhrase(book, rng, targetType, targetName, targetReaction, targetSocial)
    local eligible = RPG.EligiblePhrases(book, targetType, targetName, targetReaction, targetSocial)
    if not eligible then return nil, "invalid" end
    if #eligible == 0 then return nil, #book.phrases == 0 and "empty" or "nomatch" end
    return eligible[(rng or math.random)(#eligible)], "hit"
end

function RPG.PreviewBook(book)
    local phrase, result = RPG.PickPhrase(book, nil,
        RPG.TargetCreatureType(), RPG.TargetName(), RPG.TargetReaction(), RPG.TargetSocial())
    if phrase then
        RPG.Print("Preview (chance ignored): " .. phrase)
    elseif result == "empty" then
        RPG.Print("This phrasebook is empty. Use /rpg to add a phrase.")
    elseif result == "nomatch" then
        RPG.Print("No phrases match the current target and weather. Check the conditions, target name and 255-byte message limit, or add a plain phrase.")
    else
        RPG.Print("This phrasebook needs editing. Use /rpg.")
    end
    return phrase ~= nil
end
