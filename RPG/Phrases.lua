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
    { key = "target", field = "targetTypes", label = "Creature type", options = {
        { value = "beast", label = "Beast" }, { value = "dragonkin", label = "Dragonkin" },
        { value = "demon", label = "Demon" }, { value = "elemental", label = "Elemental" },
        { value = "giant", label = "Giant" }, { value = "undead", label = "Undead" },
        { value = "humanoid", label = "Humanoid" }, { value = "critter", label = "Critter" },
        { value = "mechanical", label = "Mechanical" }, { value = "not-specified", label = "Not specified" },
        { value = "totem", label = "Totem" }, { value = "non-combat-pet", label = "Non-combat pet" },
        { value = "gas-cloud", label = "Gas cloud" }, { value = "wild-pet", label = "Wild pet" },
        { value = "aberration", label = "Aberration" },
    } },
    { key = "reaction", field = "reactions", label = "Attitude", options = {
        { value = "friendly", label = "Friendly" }, { value = "neutral", label = "Neutral" },
        { value = "hostile", label = "Hostile" },
    } },
    { key = "social", field = "social", label = "Relationship", options = {
        { value = "guild", label = "Guildmate" }, { value = "recent-group", label = "Recent ally" },
    } },
}
local reactionTypes, socialTypes = {}, {}
for _, option in ipairs(RPG.ConditionGroups[2].options) do reactionTypes[option.value] = true end
for _, option in ipairs(RPG.ConditionGroups[3].options) do socialTypes[option.value] = true end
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
    local text, conditions = trim(line), {}
    while text:sub(1, 1) == "[" do
        local tag, rest = text:match("^%[([^%]]*)%]%s*(.*)$")
        if not tag then return nil, "Unclosed condition tag; use [target=undead] Text." end
        local key, values = tag:match("^%s*([%a][%w_-]*)%s*=%s*(.-)%s*$")
        if not key then return nil, "Use [target=undead], [reaction=friendly] or [social=guild], or \\[ for a literal leading bracket." end
        key = key:lower()
        local allowed, valueLabel
        if key == "target" then
            allowed, valueLabel = targetTypeIDs, "target type"
        elseif key == "reaction" then
            allowed, valueLabel = reactionTypes, "reaction"
        elseif key == "social" then
            allowed, valueLabel = socialTypes, "social relationship"
        else
            return nil, 'Unknown condition "' .. key .. '"; use target, reaction or social.'
        end
        if conditions[key] then return nil, "Duplicate " .. key .. " condition; use commas for alternatives." end
        local entries = {}
        local seen = {}
        for value in (values .. ","):gmatch("(.-),") do
            value = trim(value):lower()
            if value == "" then return nil, "Empty " .. valueLabel .. "; list one or more comma-separated values." end
            if not allowed[value] then return nil, 'Unknown ' .. valueLabel .. ' "' .. value .. '".' end
            if not seen[value] then
                entries[#entries + 1], seen[value] = value, true
            end
        end
        conditions[key] = entries
        text = trim(rest)
    end
    -- Escape leading brackets/backslashes so legacy text can always round-trip.
    if text:sub(1, 2) == "\\[" or text:sub(1, 2) == "\\\\" then text = text:sub(2) end
    if text == "" then return nil, "Enter phrase text after the condition tag." end
    if #text > 255 or text:find("%c") then
        return nil, "Phrase text must be at most 255 bytes and contain no control characters."
    end
    return { text = text, targetTypes = conditions.target, reactions = conditions.reaction, social = conditions.social }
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

local function phraseFields(phrase)
    local text, targets, reactions, social
    if type(phrase) == "string" then
        text = phrase -- Also accept legacy entries supplied during a session.
    elseif type(phrase) == "table" then
        text, targets, reactions, social = phrase.text, phrase.targetTypes, phrase.reactions, phrase.social
    end
    if type(text) ~= "string" or text == "" or #text > 255 or text:find("%c") then return nil end
    if not validConditionList(targets, targetTypeIDs) or not validConditionList(reactions, reactionTypes)
        or not validConditionList(social, socialTypes) then return nil end
    return text, targets, reactions, social
end

function RPG.FormatPhrases(phrases)
    if type(phrases) ~= "table" then return nil, "This phrasebook has invalid saved phrases." end
    local lines = {}
    for index, phrase in ipairs(phrases) do
        local text, targets, reactions, social = phraseFields(phrase)
        if not text then return nil, "Phrase " .. index .. " has invalid saved data." end
        if text:sub(1, 1) == "[" or text:sub(1, 1) == "\\" then text = "\\" .. text end
        local tags = {}
        if targets then tags[#tags + 1] = "[target=" .. table.concat(targets, ",") .. "]" end
        if reactions then tags[#tags + 1] = "[reaction=" .. table.concat(reactions, ",") .. "]" end
        if social then tags[#tags + 1] = "[social=" .. table.concat(social, ",") .. "]" end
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

function RPG.EligiblePhrases(book, targetType, targetName, targetReaction, targetSocial)
    if type(book) ~= "table" or type(book.phrases) ~= "table" then return nil end
    targetName = readableTargetName(targetName)
    if issecretvalue and issecretvalue(targetReaction) then targetReaction = nil end
    local eligible = {}
    for _, phrase in ipairs(book.phrases) do
        local text, targets, reactions, social = phraseFields(phrase)
        if not text then return nil end
        if matchesCondition(targets, targetType) and matchesCondition(reactions, targetReaction)
            and matchesSocial(social, targetSocial) then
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
        RPG.Print("No phrases match the current target. Check its type, reaction, social relationships, name and the 255-byte message limit, or add a plain phrase.")
    else
        RPG.Print("This phrasebook needs editing. Use /rpg.")
    end
    return phrase ~= nil
end
