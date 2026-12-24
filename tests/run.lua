local RPG = {}
assert(loadfile("RPG/Core.lua"))("RPG", RPG)
assert(loadfile("RPG/Phrases.lua"))("RPG", RPG)
assert(loadfile("RPG/Version.lua"))("RPG", RPG)

local passed = 0
local function test(name, run)
    local ok, err = pcall(run)
    if not ok then
        io.stderr:write(name .. ": " .. tostring(err) .. "\n")
        os.exit(1) -- Fengari's CLI can otherwise print a Lua error and exit successfully.
    end
    passed = passed + 1
    print("PASS " .. name)
end
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function empty()
    RPG.Initialize({ books = {} })
end

local function withRandom(rng, run)
    local previous = math.random
    math.random = rng
    local ok, err = pcall(run)
    math.random = previous
    if not ok then error(err, 0) end
end

test("first-run example and saved-data identity", function()
    local db = RPG.Initialize(nil)
    equal(db.books["Shadow Bolt"].chance, 5)
    equal(#db.books["Shadow Bolt"].phrases, 3)
    equal(db.disableInPvP, false)
    equal(db.disableInDungeons, false)
    equal(db.debugRolls, false)
    equal(RPG.Initialize(db), db)
end)

test("debug option defaults off, preserves saved options and survives reload", function()
    local books = { Custom = { chance = 5, phrases = { "Saved phrase" } } }
    local saved = { books = books, disableInPvP = true }
    equal(RPG.Initialize(saved), saved)
    equal(saved.debugRolls, false)
    equal(saved.disableInPvP, true)
    equal(saved.books, books)
    saved.debugRolls = true
    RPG.Initialize(saved)
    equal(saved.debugRolls, true)
    equal(saved.books.Custom.phrases[1].text, "Saved phrase")
    saved.debugRolls = false
    RPG.Initialize(saved)
    equal(saved.debugRolls, false)
    saved.debugRolls = "false"
    RPG.Initialize(saved)
    equal(saved.debugRolls, false)
end)

test("PvP option migrates existing saves without changing phrasebooks and survives reload", function()
    local books = { Custom = { chance = 25, phrases = { "My saved phrase" } } }
    local saved = { books = books }
    equal(RPG.Initialize(saved), saved)
    equal(saved.books, books)
    equal(saved.books.Custom.phrases[1].text, "My saved phrase")
    equal(saved.disableInPvP, false)
    saved.disableInPvP = true
    RPG.Initialize(saved)
    equal(saved.disableInPvP, true)
    saved.disableInPvP = false
    RPG.Initialize(saved)
    equal(saved.disableInPvP, false)
    saved.disableInPvP = "false"
    RPG.Initialize(saved)
    equal(saved.disableInPvP, false)
end)

test("dungeon option defaults off and preserves other settings and saved history on reload", function()
    local books = { Custom = { chance = 5, phrases = { "Saved phrase" }, cooldownSeconds = 30 } }
    local saved = { books = books, disableInPvP = true, debugRolls = true, cooldownSeconds = 10 }
    local character = { lastSay = { book = "Custom", phrase = "Saved phrase", at = 1000 },
        lastAttemptAt = 1000, lastAttemptByBook = { Custom = 1000 } }
    equal(RPG.Initialize(saved, character), saved)
    equal(saved.disableInDungeons, false)
    saved.disableInDungeons = true
    RPG.Initialize(saved, character)
    equal(saved.disableInDungeons, true)
    equal(saved.books, books)
    equal(saved.books.Custom.cooldownSeconds, 30)
    equal(saved.disableInPvP, true)
    equal(saved.debugRolls, true)
    equal(saved.cooldownSeconds, 10)
    equal(RPG.character, character)
    equal(character.lastSay.at, 1000)
    equal(character.lastAttemptByBook.Custom, 1000)
    saved.disableInDungeons = false
    RPG.Initialize(saved, character)
    equal(saved.disableInDungeons, false)
    saved.disableInDungeons = "false"
    RPG.Initialize(saved, character)
    equal(saved.disableInDungeons, false)
end)

test("deleting all books survives reload", function()
    local db = RPG.Initialize(nil)
    RPG.DeleteBook("Shadow Bolt")
    RPG.Initialize(db)
    equal(#RPG.BookNames(), 0)
end)

test("save trims and accepts decimal percentages and CRLF", function()
    empty()
    local name = RPG.SaveBook(nil, "  Shadow Bolt  ", " 1.25% ", " Burn!\r\n\r\n Die! \nBegone!")
    equal(name, "Shadow Bolt")
    local key, book = RPG.FindBook(" shadow BOLT ")
    equal(key, name)
    equal(book.chance, 1.25)
    equal(RPG.FormatPhrases(book.phrases), "Burn!\nDie!\nBegone!")
end)

test("name collisions and atomic invalid edits", function()
    empty()
    assert(RPG.SaveBook(nil, "Shadow Bolt", 5, "Burn!"))
    assert(RPG.SaveBook(nil, "Greeting", 100, "Hello"))
    local original = RPG.db.books["Shadow Bolt"]
    equal(RPG.SaveBook(nil, "shadow bolt", 5, "New"), nil)
    equal(RPG.SaveBook("Shadow Bolt", "Greeting", 5, "New"), nil)
    equal(RPG.SaveBook("Shadow Bolt", "New", 101, "New"), nil)
    equal(RPG.db.books["Shadow Bolt"], original)
    equal(RPG.SaveBook("Missing", "New", 50, "New"), nil)
end)

test("rename including capitalization", function()
    empty()
    assert(RPG.SaveBook(nil, "Shadow Bolt", 5, "Burn!"))
    equal(RPG.SaveBook("Shadow Bolt", "shadow bolt", 50, "Die!"), "shadow bolt")
    equal(RPG.db.books["Shadow Bolt"], nil)
    equal(RPG.SaveBook("shadow bolt", "Curse", 10, "Begone!"), "Curse")
    equal(#RPG.BookNames(), 1)
end)

test("invalid names, chances, and phrases", function()
    for _, name in ipairs({ "", "  ", 'Bad"Name', "Bad|Name", "Bad\nName", string.rep("x", 65) }) do
        equal(RPG.BuildBook(name, 5, "Hello"), nil)
    end
    for _, chance in ipairs({ "", "no", "-1", "100.1", "inf", "5%%" }) do
        equal(RPG.BuildBook("Test", chance, "Hello"), nil)
    end
    equal(RPG.BuildBook("Test", 0/0, "Hello"), nil)
    equal(RPG.BuildBook("Test", 5, "\n \n"), nil)
    equal(RPG.BuildBook("Test", 5, "Hello\000world"), nil)
    equal(RPG.BuildBook("Test", 5, string.rep("x", 256)), nil)
    assert(RPG.BuildBook("Test", 5, string.rep("x", 255)))
    assert(RPG.BuildBook("Test", 5, "Brûle!"))
end)

test("zero chance never selects a phrase", function()
    local phrase, result = RPG.Roll({ chance = 0, phrases = { "Burn!" } }, function() error("must not roll") end)
    equal(phrase, nil)
    equal(result, "miss")
end)

test("five percent boundary and selection only on success", function()
    local calls = 0
    local book = { chance = 5, phrases = { "Burn!", "Die!", "Begone!" } }
    local phrase = RPG.Roll(book, function(size)
        calls = calls + 1
        if size then equal(size, 3); return 3 end
        return 0.049999
    end)
    equal(phrase, "Begone!")
    equal(calls, 2)
    calls = 0
    local missed, result = RPG.Roll(book, function(size)
        assert(not size, "a missed roll must not select a phrase")
        calls = calls + 1
        return 0.05
    end)
    equal(missed, nil)
    equal(result, "miss")
    equal(calls, 1)
end)

test("100 percent and fractional chance boundaries", function()
    equal(RPG.Roll({ chance = 100, phrases = { "Yes" } }, function(size)
        return size and 1 or 0.999999
    end), "Yes")
    equal(RPG.Roll({ chance = 1.25, phrases = { "Yes" } }, function(size)
        return size and 1 or 0.012499
    end), "Yes")
    equal(RPG.Roll({ chance = 1.25, phrases = { "Yes" } }, function() return 0.0125 end), nil)
end)

test("all phrase entries are selectable", function()
    local book = { chance = 100, phrases = { "A", "B", "C" } }
    for index = 1, #book.phrases do
        equal(RPG.Roll(book, function(size) return size and index or 0 end), book.phrases[index])
    end
end)

test("roll returns the percentage actually used for hits and misses", function()
    local book = { chance = 5, phrases = { "A", "B" } }
    local calls = 0
    local phrase, result, roll = RPG.Roll(book, function(size)
        calls = calls + 1
        return size and 2 or 0.03125
    end)
    equal(phrase, "B")
    equal(result, "hit")
    equal(roll, 3.125)
    equal(calls, 2)
    phrase, result, roll = RPG.Roll(book, function(size)
        assert(not size, "a miss must not select a phrase")
        return 0.625
    end)
    equal(phrase, nil)
    equal(result, "miss")
    equal(roll, 62.5)
    _, result, roll = RPG.Roll({ chance = 0, phrases = { "Never" } }, function() error("must not roll") end)
    equal(result, "miss")
    equal(roll, nil)
    _, result, roll = RPG.Roll({ chance = -1, phrases = { "Invalid" } }, function() error("must not roll") end)
    equal(result, "invalid")
    equal(roll, nil)
end)

test("slash command names and quoting", function()
    equal(RPG.ParseCommand(" "), "ui")
    local command, name = RPG.ParseCommand(' SAY "Shadow Bolt" ')
    equal(command, "say")
    equal(name, "Shadow Bolt")
    command, name = RPG.ParseCommand("preview Shadow Bolt")
    equal(command, "preview")
    equal(name, "Shadow Bolt")
    command, name = RPG.ParseCommand('WHISPER "Greetings"')
    equal(command, "whisper")
    equal(name, "Greetings")
    for _, text in ipairs({ 'say', 'say ""', 'say "Shadow Bolt', 'say Shadow"Bolt', 'say "A" extra', 'whisper', 'whisper ""', 'whisper "A" extra', 'unknown', 'ui extra' }) do
        equal(RPG.ParseCommand(text), nil)
    end
end)

test("cooldown migration preserves settings, books, and separate character history", function()
    local phrases = { "Saved phrase" }
    local saved = { debugRolls = true, disableInPvP = true, books = {
        Old = { chance = 5, phrases = phrases },
        Existing = { chance = 100, phrases = { "Yes" }, cooldownSeconds = 2.5 },
        Broken = { chance = 5, phrases = { "Keep" }, cooldownSeconds = math.huge },
    } }
    local character = { lastSay = { book = "Old", phrase = "Saved phrase", at = 1000 }, lastByBook = { Old = 1000 } }
    equal(RPG.Initialize(saved, character), saved)
    equal(saved.cooldownSeconds, 0)
    equal(saved.books.Old.cooldownSeconds, 0)
    equal(saved.books.Existing.cooldownSeconds, 2.5)
    equal(saved.books.Broken.cooldownSeconds, 0)
    equal(saved.books.Old.phrases, phrases)
    equal(saved.debugRolls, true)
    equal(saved.disableInPvP, true)
    equal(RPG.character, character)
    equal(RPG.character.lastSay.at, 1000)
end)

test("cooldown validation is bounded and failed saves are atomic", function()
    empty()
    for _, value in ipairs({ 0, 0.5, 86400, "2.5", " 10 " }) do
        equal(RPG.ParseCooldown(value), tonumber(value))
    end
    local name = RPG.SaveBook(nil, "Limited", 100, "Hello", "30")
    equal(name, "Limited")
    local original = RPG.db.books.Limited
    equal(original.cooldownSeconds, 30)
    equal(RPG.SetGlobalCooldown("10"), 10)
    for _, value in ipairs({ -1, 86400.1, math.huge, -math.huge, 0/0, "", "no", false, {} }) do
        equal(RPG.ParseCooldown(value), nil)
        equal(RPG.SetGlobalCooldown(value), nil)
        equal(RPG.db.cooldownSeconds, 10)
        equal(RPG.SaveBook("Limited", "Renamed", 5, "New phrase", value), nil)
        equal(RPG.db.books.Limited, original)
        equal(RPG.db.books.Renamed, nil)
    end
    equal(RPG.SaveBook("Limited", "Limited", 5, "Changed phrase"), "Limited")
    equal(RPG.db.books.Limited.cooldownSeconds, 30)
    equal(RPG.SetGlobalCooldown(0), 0)
end)

test("shared and phrasebook cooldowns expire independently at their exact boundaries", function()
    RPG.Initialize({ cooldownSeconds = 10, books = {
        A = { chance = 100, phrases = { "A" }, cooldownSeconds = 30 },
        B = { chance = 100, phrases = { "B" }, cooldownSeconds = 0 },
    } })
    equal(RPG.CooldownRemaining("A", 1000, 100), 0)
    RPG.RecordSay("A", "A", 1000, 100)
    local seconds, limit = RPG.CooldownRemaining("A", 1005, 105)
    equal(seconds, 25)
    equal(limit, "phrasebook")
    seconds, limit = RPG.CooldownRemaining("B", 1005, 105)
    equal(seconds, 5)
    equal(limit, "shared")
    equal(RPG.CooldownRemaining("B", 1010, 110), 0)
    equal(RPG.CooldownRemaining("A", 1029, 129.75), 0.25)
    equal(RPG.CooldownRemaining("A", 1030, 130), 0)
    equal(RPG.SetGlobalCooldown(0), 0)
    equal(RPG.CooldownRemaining("B", 1000, 100), 0)
end)

test("success history survives reload and is independent for each character", function()
    local saved = { cooldownSeconds = 10, books = {
        A = { chance = 100, phrases = { "A" }, cooldownSeconds = 30 },
    } }
    local character = {}
    RPG.Initialize(saved, character)
    RPG.RecordSay("A", "Recorded phrase", 1000, 100)
    RPG.Initialize(saved, character)
    equal(RPG.CooldownRemaining("A", 1005, 0), 26) -- Conservative server-time precision.
    equal(RPG.CooldownRemaining("A", 1031, 26), 0)
    equal(RPG.character.lastSay.phrase, "Recorded phrase")
    RPG.Initialize(saved, {})
    equal(RPG.CooldownRemaining("A", 1005, 5), 0)
    equal(RPG.character.lastSay, nil)
    RPG.Initialize(saved, character)
    equal(RPG.character.lastSay.at, 1000)
    equal(RPG.CooldownRemaining("A", 1005, 5), 26)
end)

test("renaming preserves current-character book timers and deletion keeps the shared timer", function()
    empty()
    RPG.SetGlobalCooldown(10)
    RPG.SaveBook(nil, "Original", 100, "Hello", 30)
    RPG.RecordSay("Original", "Hello", 1000, 100)
    equal(RPG.SaveBook("Original", "Renamed", 100, "Hello"), "Renamed")
    equal(RPG.CooldownRemaining("Renamed", 1005, 105), 25)
    equal(RPG.character.lastByBook.Original, nil)
    equal(RPG.db.books.Renamed.cooldownSeconds, 30)
    RPG.DeleteBook("Renamed")
    equal(RPG.CooldownRemaining(nil, 1005, 105), 5)
    equal(RPG.character.lastSay.phrase, "Hello")
end)

test("invalid and future history cannot lock a character into an endless cooldown", function()
    RPG.Initialize({ cooldownSeconds = 10, books = {
        A = { chance = 100, phrases = { "A" }, cooldownSeconds = 30 },
    } }, { lastSay = { at = math.huge }, lastByBook = { A = "invalid" },
        lastAttemptAt = math.huge, lastAttemptByBook = { A = "invalid" } })
    equal(RPG.character.lastSay, nil)
    equal(RPG.CooldownRemaining("A", 1000, 100), 0)
    RPG.character.lastByBook.A = 1000000
    RPG.character.lastAttemptAt = 1000000
    RPG.character.lastAttemptByBook.A = 1000000
    equal(RPG.CooldownRemaining("A", 1000, 100), 0)
end)

test("scope upgrade keeps existing global books and cooldown history in place", function()
    local books = { Legacy = { chance = 25, phrases = { "Saved" }, cooldownSeconds = 30 } }
    local saved = { version = 1, books = books }
    local history = { Legacy = 1000 }
    local character = { lastByBook = history, lastAttemptByBook = { Legacy = 1000 } }
    equal(RPG.Initialize(saved, character), saved)
    equal(saved.version, 6)
    equal(saved.books, books)
    equal(character.lastByBook, history)
    equal(next(character.books), nil)
    equal(RPG.CooldownRemaining("Legacy", 1005, 0, "global"), 26)
    equal(next(character.characterBookHistory.lastByBook), nil)
    RPG.Initialize(nil, {})
    equal(RPG.BookNames("global")[1], "Shadow Bolt")
    equal(#RPG.BookNames("character"), 0)
end)

test("character books persist on reload and remain private to their character", function()
    local saved, first, second = { books = {} }, {}, {}
    RPG.Initialize(saved, first)
    RPG.SaveBook(nil, "Shared", 100, "Everyone", 0, "global")
    RPG.SaveBook(nil, "Private", 50, "First character", 12, "character")
    equal(saved.books.Private, nil)
    local private = first.books.Private
    RPG.Initialize(saved, first)
    equal(first.books.Private, private)
    equal(private.cooldownSeconds, 12)
    RPG.Initialize(saved, second)
    equal(RPG.FindBook("Private"), nil)
    equal(RPG.FindBook("Shared"), "Shared")
    RPG.SaveBook(nil, "Private", 25, "Second character", 0, "character")
    RPG.Initialize(saved, first)
    equal(select(2, RPG.FindBook("Private")).phrases[1].text, "First character")
    RPG.DeleteBook("Private", "character")
    RPG.Initialize(saved, first)
    equal(#RPG.BookNames("character"), 0)
    equal(RPG.FindBook("Shared"), "Shared")
    equal(second.books.Private.phrases[1].text, "Second character")
end)

test("same names across scopes resolve character first and can be explicitly selected", function()
    empty()
    RPG.SaveBook(nil, "Greeting", 100, "Global hello", 30, "global")
    RPG.SaveBook(nil, "greeting", 5, "Character hello", 10, "character")
    local name, book, scope = RPG.FindBook(" GREETING ")
    equal(name, "greeting")
    equal(book.phrases[1].text, "Character hello")
    equal(scope, "character")
    name, book, scope = RPG.FindBook("greeting", "global")
    equal(name, "Greeting")
    equal(book.phrases[1].text, "Global hello")
    equal(scope, "global")
    equal(RPG.SaveBook(nil, "GREETING", 50, "Duplicate", 0, "character"), nil)
    equal(RPG.SaveBook(nil, "GREETING", 50, "Duplicate", 0, "global"), nil)
    equal(table.concat(RPG.BookNames("global"), ","), "Greeting")
    equal(table.concat(RPG.BookNames("character"), ","), "greeting")
    RPG.DeleteBook("greeting", "character")
    equal(RPG.FindBook("Greeting"), "Greeting")
    equal(RPG.FindBook("Greeting", "character"), nil)
end)

test("character edits and deletes leave a same-named global book and timers intact", function()
    empty()
    RPG.SaveBook(nil, "Test", 100, "Global", 30, "global")
    RPG.SaveBook(nil, "Test", 5, "Character", 20, "character")
    RPG.RecordSay("Test", "Global", 1000, 100, "global")
    RPG.RecordAttempt("Test", 1001, 101, "character")
    equal(RPG.SaveBook("Test", "Broken", 101, "Invalid", 0, "character"), nil)
    equal(RPG.character.books.Test.phrases[1].text, "Character")
    equal(RPG.SaveBook("Test", "Renamed", 25, "Edited", nil, "character"), "Renamed")
    equal(RPG.character.books.Renamed.cooldownSeconds, 20)
    equal(RPG.CooldownRemaining("Renamed", 1005, 105, "character"), 16)
    equal(RPG.CooldownRemaining("Test", 1005, 105, "global"), 25)
    RPG.DeleteBook("Renamed", "character")
    equal(RPG.db.books.Test.phrases[1].text, "Global")
    equal(RPG.CooldownRemaining("Test", 1005, 105, "global"), 25)
end)

test("scope commands preserve existing quoted and unquoted names", function()
    for _, command in ipairs({ "say", "whisper", "preview" }) do
        for _, scope in ipairs({ "global", "character" }) do
            local parsed, name, selected = RPG.ParseCommand(command .. " " .. scope .. ' "Shadow Bolt"')
            equal(parsed, command)
            equal(name, "Shadow Bolt")
            equal(selected, scope)
        end
        for _, name in ipairs({ "global", "character", "global greetings", "character greetings" }) do
            local _, parsedName, scope = RPG.ParseCommand(command .. " " .. name)
            equal(parsedName, name)
            equal(scope, nil)
            _, parsedName, scope = RPG.ParseCommand(command .. ' "' .. name .. '"')
            equal(parsedName, name)
            equal(scope, nil)
        end
    end
    equal(select(3, RPG.ParseCommand('SAY GLOBAL "Test"')), "global")
    for _, text in ipairs({ 'say global ""', 'say character " "', 'say account "Test"',
        'say global "Test" extra', 'preview character "Test', 'say "global" "Test"' }) do
        equal(RPG.ParseCommand(text), nil)
    end
end)

test("same-named books have independent cooldowns while the shared cooldown covers both scopes", function()
    local saved, character = { books = {} }, {}
    RPG.Initialize(saved, character)
    RPG.SaveBook(nil, "Test", 100, "Global", 30, "global")
    RPG.SaveBook(nil, "Test", 100, "Character", 20, "character")
    RPG.RecordAttempt("Test", 1000, 100, "global")
    equal(RPG.CooldownRemaining("Test", 1005, 105, "global"), 25)
    equal(RPG.CooldownRemaining("Test", 1005, 105), 0)
    RPG.RecordSay("Test", "Character", 1002, 102, "character")
    equal(RPG.CooldownRemaining("Test", 1005, 105, "character"), 17)
    equal(RPG.CooldownRemaining("Test", 1005, 105, "global"), 25)
    RPG.Initialize(saved, character)
    equal(RPG.CooldownRemaining("Test", 1005, 0, "character"), 18)
    equal(RPG.CooldownRemaining("Test", 1005, 0, "global"), 26)
    equal(character.lastSay.scope, "character")
    RPG.SetGlobalCooldown(60)
    equal(RPG.CooldownRemaining("Test", 1005, 0, "global"), 58)
    equal(RPG.CooldownRemaining("Test", 1005, 0, "character"), 58)
    RPG.Initialize(saved, {})
    equal(RPG.CooldownRemaining("Test", 1005, 0, "global"), 0)
end)

test("moving a book preserves contents and cooldowns in both directions", function()
    empty()
    RPG.SetGlobalCooldown(10)
    RPG.SaveBook(nil, "Move", 25, "Keep me", 30, "global")
    local book = RPG.db.books.Move
    RPG.RecordSay("Move", "Keep me", 1000, 100, "global")
    RPG.RecordAttempt("Move", 1001, 101, "global")
    equal(RPG.MoveBook("Move", "global", "character"), "Move")
    equal(RPG.db.books.Move, nil)
    equal(RPG.character.books.Move, book)
    equal(RPG.CooldownRemaining("Move", 1005, 105, "character"), 26)
    equal(RPG.CooldownRemaining(nil, 1005, 105), 6)
    equal(RPG.character.lastByBook.Move, nil)
    equal(RPG.MoveBook("Move", "character", "global"), "Move")
    equal(RPG.db.books.Move, book)
    equal(RPG.character.books.Move, nil)
    equal(RPG.CooldownRemaining("Move", 1005, 105, "global"), 26)
    equal(RPG.character.characterBookHistory.lastByBook.Move, nil)
end)

test("moving refuses case-insensitive collisions without changing either scope", function()
    empty()
    RPG.SaveBook(nil, "Test", 100, "Global", 30, "global")
    RPG.SaveBook(nil, "test", 100, "Character", 20, "character")
    RPG.RecordAttempt("Test", 1000, 100, "global")
    RPG.RecordAttempt("test", 1002, 102, "character")
    equal(RPG.MoveBook("Test", "global", "character"), nil)
    equal(RPG.MoveBook("test", "character", "global"), nil)
    equal(RPG.db.books.Test.phrases[1].text, "Global")
    equal(RPG.character.books.test.phrases[1].text, "Character")
    equal(RPG.CooldownRemaining("Test", 1005, 105, "global"), 25)
    equal(RPG.CooldownRemaining("test", 1005, 105, "character"), 17)
    equal(RPG.MoveBook("Missing", "global", "character"), nil)
end)

test("character book cooldowns and malformed saved containers are normalized", function()
    local saved, character = { books = {} }, { books = "invalid", characterBookHistory = false }
    RPG.Initialize(saved, character)
    equal(type(character.books), "table")
    equal(type(character.characterBookHistory.lastByBook), "table")
    equal(type(character.characterBookHistory.lastAttemptByBook), "table")
    character.books.Test = { chance = 100, phrases = { "Keep" }, cooldownSeconds = math.huge }
    RPG.Initialize(saved, character)
    equal(character.books.Test.cooldownSeconds, 0)
    equal(character.books.Test.phrases[1].text, "Keep")
end)

-- Exercise the real addon entry point with a small WoW API harness.
local messages, sends, eventFrame = {}, {}, nil
local now, locked, reject = 0, false, false
local instanceType = "none"
IsInInstance = function() return instanceType ~= "none", instanceType end
local echoOnSend, echoSay, echoWhisper = false, nil, nil
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) messages[#messages + 1] = message end }
C_AddOns = { GetAddOnMetadata = function() return "test-version" end }
GetTime = function() return now end
GetServerTime = function() return 1000000 + math.floor(now) end
UnitGUID = function(unit) if unit == "player" then return "Player-Test" end end
SlashCmdList = {}
C_PvP = {
    IsBattleground = function() return instanceType == "pvp" end,
    IsArena = function() return instanceType == "arena" end,
}
C_ChatInfo = {
    InChatMessagingLockdown = function() return locked end,
    SendChatMessage = function(message, channel, language, recipient)
        if reject then error("chat restricted") end
        sends[#sends + 1] = { message, channel, recipient, language }
        if echoOnSend then
            if channel == "WHISPER" then echoWhisper(message, recipient) else echoSay(message, "Player-Test") end
        end
    end,
}
CreateFrame = function()
    eventFrame = {
        RegisterEvent = function() end,
        UnregisterEvent = function() end,
        SetScript = function(self, _, callback) self.callback = callback end,
    }
    return eventFrame
end
local toggles = 0
RPG.ToggleUI = function() toggles = toggles + 1 end
assert(loadfile("RPG/RPG.lua"))("RPG", RPG)
echoSay = function(message, guid)
    local unpackArguments = unpack or table.unpack -- WoW Lua 5.1 and the Fengari runner.
    eventFrame.callback(eventFrame, "CHAT_MSG_SAY", unpackArguments({ [1] = message, [12] = guid }, 1, 12))
end
echoWhisper = function(message, recipient)
    eventFrame.callback(eventFrame, "CHAT_MSG_WHISPER_INFORM", message, recipient)
end

test("registers only after this addon loads and restores saved data", function()
    RPGPhrasebooksDB = { books = { Test = { chance = 100, phrases = { "Hello" } } } }
    RPGPhrasebooksCharacterDB = { lastByBook = {} }
    local character = RPGPhrasebooksCharacterDB
    eventFrame.callback(eventFrame, "ADDON_LOADED", "Other")
    equal(SlashCmdList.RPGPHRASEBOOKS, nil)
    eventFrame.callback(eventFrame, "ADDON_LOADED", "RPG")
    equal(SLASH_RPGPHRASEBOOKS1, "/rpg")
    equal(RPG.db, RPGPhrasebooksDB)
    equal(RPG.character, character)
    equal(RPGPhrasebooksCharacterDB, character)
end)

test("ordinary slash commands bypass macro parsing and preserve quoted punctuation", function()
    local previous = SecureCmdOptionParse
    SecureCmdOptionParse = function() error("unexpected macro evaluation") end
    for _, name in ipairs({ "Hello; goodbye", "[combat] Greetings" }) do
        assert(RPG.SaveBook(nil, name, 100, "Preview of " .. name))
        SlashCmdList.RPGPHRASEBOOKS('  preview global "' .. name .. '"', {})
        assert(messages[#messages]:find("Preview of " .. name, 1, true))
        RPG.DeleteBook(name)
    end
    SecureCmdOptionParse = previous
end)

test("native first, later and fallback results dispatch exactly one command without a unit", function()
    local previous, handle = SecureCmdOptionParse, RPG.HandleCommand
    local bear, boar, fallback = 'say character "Bear Attack"', 'say character "Boar Attack"', 'say global "Pet Attack"'
    local branches = '  \t[pet:bear] ' .. bear .. '; [pet:boar] ' .. boar
    for _, example in ipairs({
        { branches, bear }, { branches, boar },
        { branches .. '; ' .. fallback, fallback }, { branches .. '; [] ' .. fallback, fallback },
    }) do
        local parses, commands = 0, 0
        SecureCmdOptionParse = function(text)
            parses = parses + 1
            equal(text, example[1])
            return example[2], "mouseover"
        end
        RPG.HandleCommand = function(command, ...)
            commands = commands + 1
            equal(command, example[2])
            equal(select("#", ...), 0)
            return "handled"
        end
        equal(SlashCmdList.RPGPHRASEBOOKS(example[1], {}), "handled")
        equal(parses, 1)
        equal(commands, 1)
    end
    SecureCmdOptionParse, RPG.HandleCommand = previous, handle
end)

test("empty books skip speech, whispers, rolls and cooldowns and explain private previews", function()
    assert(RPG.SaveBook(nil, "Empty", 100, nil, 30))
    local count = #messages
    withRandom(function() error("empty books must not roll") end, function()
        local _, result = RPG.Roll(RPG.db.books.Empty)
        equal(result, "empty")
        equal(RPG.HandleCommand("say Empty"), "empty")
        equal(RPG.HandleCommand("whisper Empty"), "empty")
        equal(#messages, count)
        RPG.HandleCommand("preview Empty")
        assert(messages[#messages]:find("empty", 1, true))
        RPG.db.debugRolls = true
        RPG.HandleCommand("say Empty")
        assert(messages[#messages]:find("empty phrasebook, no roll", 1, true))
        RPG.db.debugRolls = false
    end)
    equal(#sends, 0)
    equal(RPG.character.lastAttemptAt, nil)
    equal(RPG.character.lastAttemptByBook.Empty, nil)
    RPG.DeleteBook("Empty")
end)

test("slash say sends a phrase using SAY", function()
    SlashCmdList.RPGPHRASEBOOKS('say "Test"')
    equal(#sends, 1)
    equal(sends[1][1], "Hello")
    equal(sends[1][2], "SAY")
end)

test("failed chance and missing books never send chat", function()
    RPG.db.books.Never = { chance = 0, phrases = { "Never" } }
    RPG.HandleCommand("say Never")
    RPG.HandleCommand("say Missing")
    equal(#sends, 1)
end)

test("preview is private and ignores chance", function()
    RPG.HandleCommand("preview Never")
    equal(#sends, 1)
    assert(messages[#messages]:find("Never", 1, true))
end)

test("chat lockdown skips sending without queueing and throttles warnings", function()
    locked = true
    local count = #messages
    RPG.HandleCommand("say Test")
    RPG.HandleCommand("say Test")
    equal(#sends, 1)
    equal(#messages, count + 1)
    locked = false
    RPG.HandleCommand("say Test")
    equal(#sends, 2)
end)

test("chat API errors do not escape the slash handler", function()
    now, reject = 20, true
    RPG.HandleCommand("say Test")
    equal(#sends, 2)
    assert(messages[#messages]:find("rejected", 1, true))
    reject = false
end)

test("editor, list and help never speak", function()
    SlashCmdList.RPGPHRASEBOOKS("")
    equal(toggles, 1)
    SlashCmdList.RPGPHRASEBOOKS("ui")
    SlashCmdList.RPGPHRASEBOOKS("list")
    SlashCmdList.RPGPHRASEBOOKS("help")
    equal(toggles, 2)
    equal(#sends, 2)
end)

test("enabled PvP option silences all phrasebooks before rolls, warnings or errors", function()
    RPG.db.disableInPvP = true
    RPG.db.books.Another = { chance = 100, phrases = { "Another phrase" } }
    local sendCount, messageCount = #sends, #messages
    local originalRandom = math.random
    math.random = function() error("suppressed announcements must not roll") end
    locked = true
    for _, location in ipairs({ "pvp", "arena" }) do
        instanceType = location
        RPG.HandleCommand("say Test")
        RPG.HandleCommand("say Another")
        RPG.HandleCommand("say Missing")
    end
    math.random = originalRandom
    locked = false
    equal(#sends, sendCount)
    equal(#messages, messageCount)
    instanceType = "none"
    equal(#sends, sendCount) -- Leaving PvP never flushes deferred phrases.
    RPG.HandleCommand("say Test")
    equal(#sends, sendCount + 1)
    RPG.db.disableInPvP = false
end)

test("PvP option leaves outdoor, dungeon and raid announcements enabled", function()
    RPG.db.disableInPvP = true
    local sendCount = #sends
    for _, location in ipairs({ "none", "party", "raid" }) do
        instanceType = location
        RPG.HandleCommand("say Test")
    end
    equal(#sends, sendCount + 3)
    RPG.db.disableInPvP = false
    instanceType = "none"
end)

test("disabled PvP option permits announcements in battlegrounds and arenas", function()
    RPG.db.disableInPvP = false
    local sendCount = #sends
    for _, location in ipairs({ "pvp", "arena" }) do
        instanceType = location
        RPG.HandleCommand("say Test")
    end
    equal(#sends, sendCount + 2)
    instanceType = "none"
end)

test("location and PvP option changes take effect on the next macro press", function()
    RPG.db.disableInPvP = true
    local sendCount = #sends
    instanceType = "none"
    RPG.HandleCommand("say Test")
    equal(#sends, sendCount + 1)
    instanceType = "pvp"
    RPG.HandleCommand("say Test")
    equal(#sends, sendCount + 1)
    RPG.db.disableInPvP = false
    RPG.HandleCommand("say Test")
    equal(#sends, sendCount + 2)
    RPG.db.disableInPvP = true
    RPG.HandleCommand("say Test")
    equal(#sends, sendCount + 2)
    instanceType = "none"
    RPG.HandleCommand("say Test")
    equal(#sends, sendCount + 3)
    RPG.db.disableInPvP = false
end)

test("private previews and phrasebook management remain available in PvP", function()
    RPG.db.disableInPvP = true
    instanceType = "pvp"
    local sendCount, toggleCount = #sends, toggles
    RPG.HandleCommand("preview Never")
    assert(messages[#messages]:find("Preview", 1, true))
    assert(messages[#messages]:find("Never", 1, true))
    RPG.HandleCommand("ui")
    RPG.HandleCommand("list")
    RPG.HandleCommand("help")
    equal(toggles, toggleCount + 1)
    equal(#sends, sendCount)
    RPG.db.disableInPvP = false
    instanceType = "none"
end)

test("debug logs the saved book's real roll without changing draws or phrase selection", function()
    RPG.db.books["Roll Test"] = { chance = 5, phrases = { "First", "Second" } }
    for _, enabled in ipairs({ false, true }) do
        RPG.db.debugRolls = enabled
        local sendCount, messageCount, calls = #sends, #messages, 0
        withRandom(function(size)
            calls = calls + 1
            if size then equal(size, 2); return 2 end
            return 0.03125
        end, function()
            RPG.HandleCommand('say "roll test"') -- Output uses the saved spelling.
        end)
        equal(calls, 2)
        equal(#sends, sendCount + 1)
        equal(sends[#sends][1], "Second")
        equal(sends[#sends][2], "SAY")
        equal(#messages, messageCount + (enabled and 1 or 0))
        if enabled then
            assert(messages[#messages]:find('Debug ["Roll Test"]: roll 3.125% < chance 5% -> PASS.', 1, true))
        end
    end
    RPG.db.debugRolls = false
end)

test("debug misses compare against each book's saved fractional chance", function()
    RPG.db.debugRolls = true
    RPG.db.books.Decimal = { chance = 1.25, phrases = { "Decimal phrase" } }
    local sendCount, messageCount, calls = #sends, #messages, 0
    withRandom(function(size)
        assert(not size, "a failed chance must not select a phrase")
        calls = calls + 1
        return 0.625
    end, function()
        RPG.HandleCommand('say "Roll Test"')
        assert(messages[#messages]:find('roll 62.5% >= chance 5% -> MISS.', 1, true))
        RPG.HandleCommand("say Decimal")
        assert(messages[#messages]:find('Debug ["Decimal"]: roll 62.5% >= chance 1.25% -> MISS.', 1, true))
    end)
    equal(calls, 2)
    equal(#messages, messageCount + 2)
    equal(#sends, sendCount)
    RPG.db.debugRolls = false
end)

test("debug precision preserves values around the chance boundary and equality misses", function()
    RPG.db.debugRolls = true
    local values = { 0.05 - 1e-16, 0.05, 0.05 + 1e-16 }
    local sendCount = #sends
    for index, value in ipairs(values) do
        withRandom(function(size) return size and 1 or value end, function()
            RPG.HandleCommand('say "Roll Test"')
        end)
        local rollText, operator, chanceText, verdict = messages[#messages]:match(
            "roll ([%d%.e%+%-]+)%% ([<>=]+) chance ([%d%.e%+%-]+)%% %-> (%u+)")
        equal(tonumber(rollText), value * 100)
        equal(tonumber(chanceText), 5)
        equal(operator, index == 1 and "<" or ">=")
        equal(verdict, index == 1 and "PASS" or "MISS")
    end
    equal(#sends, sendCount + 1)
    RPG.db.debugRolls = false
end)

test("debug distinguishes zero chance and invalid books without making up rolls", function()
    RPG.db.debugRolls = true
    RPG.db.books.Broken = { chance = -1, phrases = { "Invalid" } }
    local sendCount, messageCount = #sends, #messages
    withRandom(function() error("no roll should occur") end, function()
        RPG.HandleCommand("say Never")
        assert(messages[#messages]:find('Debug ["Never"]: chance 0% -> MISS (no roll; chance is zero).', 1, true))
        RPG.HandleCommand("say Broken")
        assert(messages[#messages]:find('Phrasebook "Broken" needs editing.', 1, true))
        RPG.HandleCommand("say Missing")
        assert(messages[#messages]:find('No phrasebook named "Missing".', 1, true))
    end)
    equal(#sends, sendCount)
    equal(#messages, messageCount + 3)
    RPG.db.debugRolls = false
end)

test("debug explains PvP skips privately without rolling or sending announcements", function()
    RPG.db.debugRolls, RPG.db.disableInPvP = true, true
    local sendCount, messageCount = #sends, #messages
    withRandom(function() error("suppressed announcements must not roll") end, function()
        for _, location in ipairs({ "pvp", "arena" }) do
            instanceType = location
            RPG.HandleCommand('say "Roll Test"')
            assert(messages[#messages]:find('Debug ["Roll Test"]: SKIPPED (PvP; no roll).', 1, true))
        end
        RPG.db.debugRolls = false
        RPG.HandleCommand('say "Roll Test"')
    end)
    equal(#sends, sendCount)
    equal(#messages, messageCount + 2)
    RPG.db.disableInPvP = false
    instanceType = "none"
end)

test("debug leaves private previews free of chance checks", function()
    RPG.db.debugRolls = true
    local sendCount, messageCount, calls = #sends, #messages, 0
    withRandom(function(size)
        equal(size, 1) -- The only random draw selects the preview phrase.
        calls = calls + 1
        return 1
    end, function()
        RPG.HandleCommand("preview Never")
    end)
    equal(calls, 1)
    equal(#sends, sendCount)
    equal(#messages, messageCount + 1)
    assert(messages[#messages]:find("Preview (chance ignored): Never", 1, true))
    RPG.db.debugRolls = false
end)

test("passing a debug roll does not bypass chat lockdown or chat API errors", function()
    RPG.db.debugRolls = true
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0.03125 end, function()
        now, locked = 100, true
        RPG.HandleCommand('say "Roll Test"')
        assert(messages[#messages - 1]:find("-> PASS.", 1, true))
        assert(messages[#messages]:find("the phrase was skipped", 1, true))
        now, locked, reject = 120, false, true
        RPG.HandleCommand('say "Roll Test"')
        assert(messages[#messages - 1]:find("-> PASS.", 1, true))
        assert(messages[#messages]:find("rejected", 1, true))
    end)
    equal(#sends, sendCount)
    reject, RPG.db.debugRolls = false, false
end)

local function cooldownFixture()
    now = now + 20 -- Expire echo candidates left by earlier tests.
    locked, reject, echoOnSend = false, false, false
    instanceType = "none"
    RPG.Initialize({ cooldownSeconds = 10, debugRolls = true, books = {
        A = { chance = 100, phrases = { "A phrase" }, cooldownSeconds = 30 },
        B = { chance = 100, phrases = { "B phrase" }, cooldownSeconds = 0 },
        Never = { chance = 0, phrases = { "Never" }, cooldownSeconds = 30 },
    } }, {})
end

test("matching a synchronous own SAY echo records success before another macro can run", function()
    cooldownFixture()
    echoOnSend = true
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function()
        RPG.HandleCommand("say A")
    end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay.book, "A")
    equal(RPG.character.lastSay.phrase, "A phrase")
    equal(RPG.character.lastSay.at, GetServerTime())
    equal(RPG.character.lastByBook.A, GetServerTime())
    equal(RPG.CooldownRemaining("A", GetServerTime(), now), 30)
    assert(messages[#messages]:find("/say confirmed", 1, true))
    withRandom(function() error("cooldown must skip RNG") end, function()
        RPG.HandleCommand("say B")
    end)
    equal(#sends, sendCount + 1)
    assert(messages[#messages]:find("shared cooldown", 1, true))
end)

test("shared cooldown permits another book before the first book's own cooldown expires", function()
    cooldownFixture()
    echoOnSend = true
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    now = start + 5
    withRandom(function() error("shared cooldown must skip RNG") end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 1)
    now = start + 10
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 2)
    now = start + 25
    withRandom(function() error("book cooldown must skip RNG") end, function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 2)
    assert(messages[#messages]:find("phrasebook cooldown: 5.00s remaining", 1, true))
    now = start + 30
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 3)
    equal(RPG.character.lastSay.book, "A")
end)

test("accepted sends reserve a cooldown while confirmation alone records success", function()
    cooldownFixture()
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(RPG.character.lastSay, nil)
    now = start + 0.25
    withRandom(function() error("waiting for confirmation must skip RNG") end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 1)
    assert(messages[#messages]:find("shared cooldown", 1, true))
    echoSay("A phrase", "Player-Test")
    equal(RPG.character.lastSay.book, "A")
    now = start + 10
    equal(RPG.CooldownRemaining("B", GetServerTime(), now), 0.25)
end)

test("echo matching ignores other players, unrelated manual chat, and duplicate confirmations", function()
    cooldownFixture()
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    echoSay("A phrase", "Other-Player")
    echoSay("A manual conversation", "Player-Test")
    equal(RPG.character.lastSay, nil)
    echoSay("A phrase", "Player-Test")
    local last = RPG.character.lastSay
    assert(last)
    now = now + 1
    echoSay("A phrase", "Player-Test")
    equal(RPG.character.lastSay, last)
end)

test("unconfirmed sends time out without retries, then a new macro press can try again", function()
    cooldownFixture()
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    now = start + 10
    equal(#sends, sendCount + 1) -- Advancing time alone never sends chat.
    equal(RPG.character.lastSay, nil)
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 2)
    equal(RPG.character.lastSay, nil)
    echoSay("A phrase", "Player-Test") -- The expired attempt cannot update success.
    equal(RPG.character.lastSay, nil)
    echoSay("B phrase", "Player-Test")
    equal(RPG.character.lastSay.book, "B")
end)

test("failed and unsupported sends preserve history and do not leave a confirmation wait", function()
    local originalSend = C_ChatInfo.SendChatMessage
    for _, failure in ipairs({ "lockdown", "error", "missing" }) do
        cooldownFixture()
        echoOnSend = true
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
        local last, sendCount = RPG.character.lastSay, #sends
        now = now + 31
        locked = failure == "lockdown"
        reject = failure == "error"
        if failure == "missing" then C_ChatInfo.SendChatMessage = nil end
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
        equal(#sends, sendCount)
        equal(RPG.character.lastSay, last)
        C_ChatInfo.SendChatMessage = originalSend
        locked, reject = false, false
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
        equal(#sends, sendCount + 1)
        equal(RPG.character.lastSay.book, "B")
    end
end)

test("chance misses, previews and PvP suppression never restart success cooldowns", function()
    cooldownFixture()
    echoOnSend = true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    local last, sendCount = RPG.character.lastSay, #sends
    now = now + 31
    withRandom(function() error("zero chance must not roll") end, function() RPG.HandleCommand("say Never") end)
    RPG.db.books.Miss = { chance = 5, phrases = { "Miss" }, cooldownSeconds = 0 }
    withRandom(function() return 0.5 end, function() RPG.HandleCommand("say Miss") end)
    withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("preview A") end)
    RPG.db.disableInPvP, instanceType = true, "pvp"
    withRandom(function() error("PvP must not roll") end, function() RPG.HandleCommand("say A") end)
    equal(RPG.character.lastSay, last)
    equal(#sends, sendCount)
    equal(RPG.CooldownRemaining("A", GetServerTime(), now), 0)
    instanceType = "none"
end)

test("secret chat payloads are not inspected or used to confirm a send", function()
    cooldownFixture()
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    local secret = {}
    issecretvalue = function(value) return rawequal(value, secret) end
    echoSay(secret, "Player-Test")
    echoSay("A phrase", secret)
    equal(RPG.character.lastSay, nil)
    issecretvalue = nil
    echoSay("A phrase", "Player-Test")
    equal(RPG.character.lastSay.book, "A")
end)

test("a phrasebook-only limit blocks that book while leaving other books eligible", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    withRandom(function() error("pending book must not roll") end, function() RPG.HandleCommand("say A") end)
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 2)
    echoSay("A phrase", "Player-Test")
    echoSay("B phrase", "Player-Test")
    now = now + 1
    withRandom(function() error("book cooldown must not roll") end, function() RPG.HandleCommand("say A") end)
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 3)
    equal(RPG.CooldownRemaining("A", GetServerTime(), now), 29)
end)

test("zero cooldowns permit the original repeated rolling behavior", function()
    cooldownFixture()
    RPG.db.cooldownSeconds, RPG.db.books.A.cooldownSeconds = 0, 0
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function()
        RPG.HandleCommand("say A")
        RPG.HandleCommand("say A")
        RPG.HandleCommand("say B")
    end)
    equal(#sends, sendCount + 3)
    equal(RPG.character.lastSay, nil) -- API calls without echoes are not successes.
end)

test("a missing echo cannot shorten a 30-second book cooldown to 10 seconds", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    now = start + 10.1
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay, nil)
    now = start + 29.999
    withRandom(function() error("book cooldown must still skip RNG") end, function() RPG.HandleCommand("say A") end)
    now = start + 30
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 2)
end)

test("a missing echo cannot shorten a shared cooldown across different books", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(60)
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    now = start + 10.1
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay, nil)
    now = start + 59.999
    withRandom(function() error("shared cooldown must still skip RNG") end, function() RPG.HandleCommand("say B") end)
    now = start + 60
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 2)
end)

test("unconfirmed cooldown reservations survive reload without inventing a success", function()
    cooldownFixture()
    now = math.floor(now)
    RPG.SetGlobalCooldown(60)
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    local saved, character = RPG.db, RPG.character
    equal(character.lastAttemptAt, GetServerTime())
    equal(character.lastAttemptByBook.A, GetServerTime())
    equal(character.lastSay, nil)
    RPG.Initialize(saved, character)
    now = start + 11
    withRandom(function() error("reload must not discard the reservation") end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay, nil)
    now = start + 61 -- Restored timers account for whole-second server timestamps.
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 2)
end)

test("renaming a book cannot bypass an unconfirmed cooldown reservation", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(RPG.SaveBook("A", "Renamed", 100, "A phrase"), "Renamed")
    equal(RPG.character.lastAttemptByBook.A, nil)
    now = start + 1
    withRandom(function() error("rename must not restart eligibility") end, function() RPG.HandleCommand("say Renamed") end)
    equal(#sends, sendCount + 1)
    now = start + 30
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Renamed") end)
    equal(#sends, sendCount + 2)
    equal(RPG.character.lastSay, nil)
end)

test("status exposes configured and active cooldowns even without a chat confirmation", function()
    cooldownFixture()
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    local sendCount, messageCount = #sends, #messages
    now = now + 2
    withRandom(function() error("status must not roll") end, function() RPG.HandleCommand("status") end)
    local output = table.concat(messages, "\n", messageCount + 1)
    assert(output:find("Shared cooldown: 10 seconds; 8.00s remaining.", 1, true))
    assert(output:find('Book "A": cooldown 30s; 28.00s remaining', 1, true))
    assert(output:find('Book "B": cooldown 0s; 8.00s remaining', 1, true))
    assert(output:find("No confirmed RPG /say", 1, true))
    equal(#sends, sendCount)
end)

test("status reports only confirmed history privately without rolling", function()
    cooldownFixture()
    local sendCount = #sends
    withRandom(function() error("status must not roll") end, function() RPG.HandleCommand("status") end)
    assert(messages[#messages]:find("No confirmed RPG /say", 1, true))
    echoOnSend = true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    now = now + 3
    withRandom(function() error("status must not roll") end, function() RPG.HandleCommand("status") end)
    assert(messages[#messages]:find('Last confirmed /say: "A", 3 seconds ago: A phrase', 1, true))
    equal(#sends, sendCount + 1)
end)

test("dungeon suppression skips every book without rolls, warnings or cooldown reservations", function()
    cooldownFixture()
    RPG.db.disableInDungeons, RPG.db.debugRolls = true, false
    instanceType, locked = "party", true
    local sendCount, messageCount = #sends, #messages
    withRandom(function() error("dungeon suppression must skip RNG") end, function()
        RPG.HandleCommand("say A")
        RPG.HandleCommand("say B")
        RPG.HandleCommand("say Missing")
    end)
    equal(#sends, sendCount)
    equal(#messages, messageCount)
    equal(RPG.character.lastSay, nil)
    equal(RPG.character.lastAttemptAt, nil)
    equal(next(RPG.character.lastAttemptByBook), nil)
    RPG.db.debugRolls = true
    withRandom(function() error("debugging must not roll in a dungeon") end, function() RPG.HandleCommand("say A") end)
    equal(#messages, messageCount + 1)
    assert(messages[#messages]:find('Debug ["A"]: SKIPPED (dungeon instance; no roll).', 1, true))
    instanceType, locked = "none", false
    equal(#sends, sendCount) -- Leaving never flushes a deferred announcement.
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 1)
end)

test("dungeon option changes apply on the next macro press independently of PvP", function()
    cooldownFixture()
    RPG.db.cooldownSeconds, RPG.db.books.A.cooldownSeconds = 0, 0
    RPG.db.disableInPvP = true
    instanceType = "party"
    equal(RPG.db.disableInDungeons, false)
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 1)
    RPG.db.disableInDungeons = true
    withRandom(function() error("enabling dungeon suppression must take effect immediately") end,
        function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 1)
    RPG.db.disableInDungeons = false
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    equal(#sends, sendCount + 2)
    instanceType = "none"
end)

test("dungeon option preserves outdoor, raid and PvP behavior and combines with the PvP option", function()
    cooldownFixture()
    RPG.db.disableInDungeons = true
    RPG.db.cooldownSeconds, RPG.db.books.A.cooldownSeconds = 0, 0
    local sendCount = #sends
    for _, location in ipairs({ "none", "raid", "pvp", "arena", "scenario" }) do
        instanceType = location
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    end
    equal(#sends, sendCount + 5)
    RPG.db.disableInPvP = true
    for _, location in ipairs({ "party", "pvp", "arena" }) do
        instanceType = location
        withRandom(function() error("enabled location options must skip RNG") end, function() RPG.HandleCommand("say A") end)
    end
    equal(#sends, sendCount + 5)
    instanceType = "none"
end)

test("dungeon previews and management stay private and leave existing cooldown history intact", function()
    cooldownFixture()
    echoOnSend = true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    local last, attemptAt = RPG.character.lastSay, RPG.character.lastAttemptAt
    local sendCount, toggleCount = #sends, toggles
    now = now + 1
    RPG.db.disableInDungeons, instanceType = true, "party"
    withRandom(function() error("dungeon suppression must skip RNG") end, function() RPG.HandleCommand("say B") end)
    assert(messages[#messages]:find("dungeon instance; no roll", 1, true))
    withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("preview A") end)
    assert(messages[#messages]:find("Preview (chance ignored): A phrase", 1, true))
    withRandom(function() error("management commands must not roll") end, function()
        RPG.HandleCommand("ui")
        RPG.HandleCommand("list")
        RPG.HandleCommand("status")
        RPG.HandleCommand("help")
    end)
    equal(toggles, toggleCount + 1)
    equal(#sends, sendCount)
    equal(RPG.character.lastSay, last)
    equal(RPG.character.lastAttemptAt, attemptAt)
    equal(RPG.CooldownRemaining("A", GetServerTime(), now), 29)
    instanceType = "none"
end)

local function scopeFixture()
    now = now + 20
    locked, reject, echoOnSend, instanceType = false, false, false, "none"
    RPG.Initialize({ books = {
        Greeting = { chance = 100, phrases = { "Global hello" }, cooldownSeconds = 30 },
        Shared = { chance = 100, phrases = { "Shared hello" }, cooldownSeconds = 0 },
    } }, { books = { Greeting = { chance = 100, phrases = { "Character hello" }, cooldownSeconds = 30 } } })
end

test("macro lookup and private previews use character priority and explicit scopes", function()
    scopeFixture()
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function()
        RPG.HandleCommand('say "greeting"')
        equal(sends[#sends][1], "Character hello")
        RPG.HandleCommand('say global "Greeting"')
        equal(sends[#sends][1], "Global hello")
        RPG.HandleCommand('say character "Shared"') -- Explicit scope never falls back.
        RPG.HandleCommand('say "Shared"')
        equal(sends[#sends][1], "Shared hello")
        RPG.HandleCommand('preview "Greeting"')
        assert(messages[#messages]:find("Character hello", 1, true))
        RPG.HandleCommand('preview global "Greeting"')
        assert(messages[#messages]:find("Global hello", 1, true))
    end)
    equal(#sends, sendCount + 3)
    RPG.character.books.Greeting.chance = 0
    RPG.DeleteBook("Greeting", "character")
    -- A deleted override immediately exposes the global book again.
    equal(select(3, RPG.FindBook("Greeting")), "global")
end)

test("a character book miss never falls back to a same-named global book", function()
    scopeFixture()
    RPG.character.books.Greeting.chance = 0
    local sendCount = #sends
    withRandom(function() error("a zero-chance override must not roll") end,
        function() RPG.HandleCommand('say "Greeting"') end)
    equal(#sends, sendCount)
end)

test("SAY echoes and pending guards distinguish same-named books in both scopes", function()
    scopeFixture()
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function()
        RPG.HandleCommand('say global "Greeting"')
        RPG.HandleCommand('say character "Greeting"')
    end)
    equal(#sends, sendCount + 2)
    withRandom(function() error("each scoped book is cooling down") end, function()
        RPG.HandleCommand('say global "Greeting"')
        RPG.HandleCommand('say character "Greeting"')
    end)
    now = now + 1
    echoSay("Global hello", "Player-Test")
    equal(RPG.character.lastSay.scope, "global")
    equal(RPG.character.lastByBook.Greeting, GetServerTime())
    now = now + 1
    echoSay("Character hello", "Player-Test")
    equal(RPG.character.lastSay.scope, "character")
    equal(RPG.CooldownRemaining("Greeting", GetServerTime(), now, "global"), 29)
    equal(RPG.CooldownRemaining("Greeting", GetServerTime(), now, "character"), 30)
end)

test("moving and renaming an unconfirmed book keep its echo in the destination scope", function()
    scopeFixture()
    withRandom(function(size) return size and 1 or 0 end,
        function() RPG.HandleCommand('say global "Shared"') end)
    RPG.MoveBook("Shared", "global", "character")
    RPG.SaveBook("Shared", "Moved", 100, "Shared hello", 30, "character")
    now = now + 2
    echoSay("Shared hello", "Player-Test")
    equal(RPG.character.lastSay.book, "Moved")
    equal(RPG.character.lastSay.scope, "character")
    equal(RPG.CooldownRemaining("Moved", GetServerTime(), now, "character"), 30)
    equal(RPG.character.lastByBook.Shared, nil)
    equal(RPG.character.characterBookHistory.lastByBook.Shared, nil)
end)

test("shared cooldowns also suppress announcements across scopes", function()
    scopeFixture()
    RPG.SetGlobalCooldown(10)
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end,
        function() RPG.HandleCommand('say global "Greeting"') end)
    withRandom(function() error("shared cooldown must cover character books") end,
        function() RPG.HandleCommand('say character "Greeting"') end)
    equal(#sends, sendCount + 1)
end)

test("list and status identify both scopes privately without rolling", function()
    scopeFixture()
    local sendCount, messageCount = #sends, #messages
    withRandom(function() error("management must not roll") end, function()
        RPG.HandleCommand("list")
        RPG.HandleCommand("status")
    end)
    local output = table.concat(messages, "\n", messageCount + 1)
    assert(output:find("[Global] Greeting", 1, true))
    assert(output:find("[Character] Greeting", 1, true))
    local _, count = output:gsub('Book "Greeting":', "")
    equal(count, 2)
    equal(#sends, sendCount)
end)

test("phrase migration preserves literal text and conditions in both scopes across reloads", function()
    local literal = "[target=undead] This was always literal text."
    local existing = { text = "A demon line", targetTypes = { "demon" } }
    local saved = { version = 2, books = { Old = { chance = 25, phrases = { literal, existing } } } }
    local character = { books = { Old = { chance = 50, phrases = { "Private text" } } } }
    RPG.Initialize(saved, character)
    equal(saved.version, 6)
    equal(character.version, 6)
    equal(saved.books.Old.phrases[1].text, literal)
    equal(saved.books.Old.phrases[1].targetTypes, nil)
    equal(saved.books.Old.phrases[2], existing)
    equal(character.books.Old.phrases[1].text, "Private text")
    local migrated = saved.books.Old.phrases[1]
    RPG.Initialize(saved, character)
    equal(saved.books.Old.phrases[1], migrated)
    equal(saved.books.Old.phrases[2], existing)
    local exported = RPG.FormatPhrases(saved.books.Old.phrases)
    equal(exported, "\\" .. literal .. "\n[target=demon] A demon line")
    local imported = assert(RPG.BuildBook("Imported", 25, exported))
    equal(imported.phrases[1].text, literal)
    equal(imported.phrases[1].targetTypes, nil)
    equal(imported.phrases[2].targetTypes[1], "demon")
end)

test("tagged paste accepts plain text, alternatives, whitespace, casing and CRLF", function()
    local book = assert(RPG.BuildBook("Tagged", "5%",
        " Burn!\r\n\r\n [ TARGET = Undead , DEMON,undead ] Back to the grave! \r\n[target=beast] Heel!"))
    equal(#book.phrases, 3)
    equal(book.phrases[1].text, "Burn!")
    equal(book.phrases[1].targetTypes, nil)
    equal(book.phrases[2].text, "Back to the grave!")
    equal(table.concat(book.phrases[2].targetTypes, ","), "undead,demon")
    equal(RPG.FormatPhrases(book.phrases),
        "Burn!\n[target=undead,demon] Back to the grave!\n[target=beast] Heel!")
    local payload = string.rep("x", 255)
    local maximum = assert(RPG.BuildBook("Maximum", 100, "[target=undead,demon] " .. payload))
    equal(maximum.phrases[1].text, payload) -- Tags do not consume chat-message bytes.
    assert(RPG.BuildBook("Unicode", 100, "[target=undead] " .. string.rep("é", 127) .. "!"))
    equal(RPG.BuildBook("Unicode", 100, "[target=undead] " .. string.rep("é", 128)), nil)
end)

test("invalid condition imports identify physical line numbers and leave the saved book intact", function()
    empty()
    assert(RPG.SaveBook(nil, "Original", 5, "Keep me", 30))
    local original = RPG.db.books.Original
    for _, invalid in ipairs({
        '[target=undeadd] Wrong', '[zone=undead] Wrong', '[undead] Wrong',
        '[target=] Wrong', '[target=undead,] Wrong', '[target=,demon] Wrong',
        '[target=undead,,demon] Wrong', '[target=undead', '[target=undead]',
        '[target=undead] [target=demon] Wrong', '[target=undead] Bad\000text',
        '[target=undead] ' .. string.rep("x", 256),
    }) do
        local name, err = RPG.SaveBook("Original", "Renamed", 100, "Good\r\n\r\n" .. invalid)
        equal(name, nil)
        assert(err:find("Line 3:", 1, true), err)
        equal(RPG.db.books.Original, original)
        equal(RPG.db.books.Renamed, nil)
        equal(original.cooldownSeconds, 30)
    end
end)

test("literal leading brackets and backslashes round-trip without acquiring conditions", function()
    local texts = { "[whispers] Hello", "[target=undeadd] Literal", "\\[bracket]", "\\path", "\\\\path", "A [bracket] inside" }
    RPG.Initialize({ books = { Literal = { chance = 100, phrases = texts } } })
    local original = RPG.db.books.Literal
    local formatted = assert(RPG.FormatPhrases(original.phrases))
    local imported = assert(RPG.BuildBook("Imported", 100, formatted))
    for index, phrase in ipairs(original.phrases) do
        equal(imported.phrases[index].text, phrase.text)
        equal(imported.phrases[index].targetTypes, nil)
    end
    equal(RPG.FormatPhrases(imported.phrases), formatted)
    local tagged = assert(RPG.BuildBook("Tagged", 100, "[target=undead] \\[whispers] Hello\n[target=demon] \\\\path"))
    equal(tagged.phrases[1].text, "[whispers] Hello")
    equal(tagged.phrases[2].text, "\\path")
    equal(RPG.FormatPhrases(tagged.phrases), "[target=undead] \\[whispers] Hello\n[target=demon] \\\\path")
end)

test("a long generated phrase list survives save, export and import", function()
    empty()
    local lines = {}
    for index = 1, 1000 do lines[index] = "[target=undead,demon] Generated phrase " .. index end
    local text = table.concat(lines, "\n")
    assert(RPG.SaveBook(nil, "Long list", 5, text))
    local book = RPG.db.books["Long list"]
    equal(#book.phrases, 1000)
    equal(RPG.FormatPhrases(book.phrases), text)
    local imported = assert(RPG.BuildBook("Again", 5, RPG.FormatPhrases(book.phrases)))
    equal(#imported.phrases, 1000)
    equal(imported.phrases[1000].text, "Generated phrase 1000")
    equal(table.concat(imported.phrases[1000].targetTypes, ","), "undead,demon")
end)

test("selection gives each matching line equal odds and counts alternatives only once", function()
    local book = assert(RPG.BuildBook("Matching", 100,
        "General\n[target=undead] Undead only\n[target=demon] Demon only\n[target=undead,demon] Either"))
    local expected = { "General", "Undead only", "Either" }
    for index, text in ipairs(expected) do
        local calls = 0
        local phrase, result = RPG.Roll(book, function(size)
            calls = calls + 1
            if not size then return 0 end
            equal(size, 3)
            return index
        end, "undead")
        equal(phrase, text)
        equal(result, "hit")
        equal(calls, 2)
    end
    equal(table.concat(RPG.EligiblePhrases(book, "demon"), ","), "General,Demon only,Either")
    equal(table.concat(RPG.EligiblePhrases(book, "beast"), ","), "General")
    equal(table.concat(RPG.EligiblePhrases(book, nil), ","), "General")
    local conditional = assert(RPG.BuildBook("Only undead", 5, "[target=undead] Conditional"))
    local calls = 0
    local phrase, result, roll = RPG.Roll(conditional, function(size)
        assert(not size, "no match must not draw a phrase index")
        calls = calls + 1
        return 0
    end, "demon")
    equal(phrase, nil)
    equal(result, "nomatch")
    equal(roll, 0)
    equal(calls, 1)
    _, result = RPG.Roll(conditional, function(size) assert(not size); return 0.05 end, "undead")
    equal(result, "miss") -- The existing chance boundary still applies before selection.
end)

test("invalid saved conditions cannot silently turn into unrestricted lines", function()
    for _, bad in ipairs({ "undead", {}, { "undeadd" }, { 6 } }) do
        local book = { chance = 100, phrases = { { text = "Restricted", targetTypes = bad } } }
        local phrase, result = RPG.PickPhrase(book, function() error("invalid conditions must not select") end, "undead")
        equal(phrase, nil)
        equal(result, "invalid")
    end
end)

test("target matching uses IDs across locales and ignores unavailable or secret identity data", function()
    UnitCreatureType = function(unit) equal(unit, "target"); return "Mort-vivant", 6 end
    equal(RPG.TargetCreatureType(), "undead")
    UnitCreatureType = function() return "Dämon", 3 end
    equal(RPG.TargetCreatureType(), "demon")
    local secret = setmetatable({}, { __tostring = function() error("do not inspect secrets") end })
    issecretvalue = function(value) return rawequal(value, secret) end
    UnitCreatureType = function() return secret, 6 end
    equal(RPG.TargetCreatureType(), "undead") -- Only the readable ID is needed.
    UnitCreatureType = function() return "Undead", secret end
    equal(RPG.TargetCreatureType(), nil)
    issecretvalue = nil
    UnitCreatureType = function() return nil, nil end
    equal(RPG.TargetCreatureType(), nil)
    UnitCreatureType = function() return "Unknown", 999 end
    equal(RPG.TargetCreatureType(), nil)
    UnitCreatureType = function() error("unit identity unavailable") end
    equal(RPG.TargetCreatureType(), nil)
    UnitCreatureType = nil
    equal(RPG.TargetCreatureType(), nil)
end)

test("macro target changes select matching text and previews stay private", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook(nil, "Context", 100, "[target=undead] Back to the grave!\n[target=demon] Begone, demon!"))
    local targetID = 6
    UnitCreatureType = function() return "Localized name", targetID end
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function()
        RPG.HandleCommand("say Context")
        equal(sends[#sends][1], "Back to the grave!")
        targetID = 3
        RPG.HandleCommand("say Context")
        equal(sends[#sends][1], "Begone, demon!")
        RPG.HandleCommand("preview Context")
        assert(messages[#messages]:find("Preview (chance ignored): Begone, demon!", 1, true))
    end)
    equal(#sends, sendCount + 2)
    targetID = nil
    withRandom(function(size) assert(not size); return 0 end, function()
        RPG.HandleCommand("say Context")
    end)
    withRandom(function() error("a preview without matches must not draw") end, function()
        RPG.HandleCommand("preview Context")
    end)
    assert(messages[#messages]:find("No phrases match the current target", 1, true))
    equal(#sends, sendCount + 2)
    assert(RPG.SaveBook("Context", "Context", 100, "General\n[target=undead] Only undead"))
    UnitCreatureType = function() error("identity restricted") end
    withRandom(function(size) if size then equal(size, 1) end; return size and 1 or 0 end, function()
        RPG.HandleCommand("say Context")
    end)
    equal(sends[#sends][1], "General")
    UnitCreatureType = nil
end)

test("a condition mismatch consumes no cooldown or success history and debug reports the real pass", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Conditional", 100, "[target=undead] Conditional text", 30))
    local targetID = 3
    UnitCreatureType = function() return "Localized", targetID end
    local sendCount, messageCount = #sends, #messages
    withRandom(function(size) assert(not size); return 0 end, function()
        RPG.HandleCommand("say Conditional")
    end)
    equal(#sends, sendCount)
    equal(RPG.character.lastAttemptAt, nil)
    equal(RPG.character.lastSay, nil)
    equal(RPG.CooldownRemaining("Conditional", GetServerTime(), now), 0)
    local output = table.concat(messages, "\n", messageCount + 1)
    assert(output:find("roll 0% < chance 100% -> PASS", 1, true))
    assert(output:find("no phrases match the current target", 1, true))
    targetID, echoOnSend = 6, true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Conditional") end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay.phrase, "Conditional text")
    equal(RPG.CooldownRemaining("Conditional", GetServerTime(), now), 30)
    UnitCreatureType = nil
end)

test("a character book with no matching phrases never falls back to the global book", function()
    scopeFixture()
    assert(RPG.SaveBook("Greeting", "Greeting", 100, "[target=undead] Private undead line", 0, "character"))
    UnitCreatureType = function() return "Demon", 3 end
    local sendCount = #sends
    withRandom(function(size) assert(not size); return 0 end, function() RPG.HandleCommand("say Greeting") end)
    equal(#sends, sendCount)
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand('say global "Greeting"') end)
    equal(sends[#sends][1], "Global hello")
    UnitCreatureType = nil
end)

test("target names are read only when public, nonempty and usable", function()
    UnitName = function(unit) equal(unit, "target"); return "Rattlecage Soldier", "UnusedSurname" end
    equal(RPG.TargetName(), "Rattlecage Soldier")
    UnitName = function() return "Méchant 100%" end
    equal(RPG.TargetName(), "Méchant 100%")
    local secret = setmetatable({}, {
        __tostring = function() error("do not inspect secret names") end,
        __concat = function() error("do not concatenate secret names") end,
    })
    issecretvalue = function(value) return rawequal(value, secret) end
    UnitName = function() return secret end
    equal(RPG.TargetName(), nil)
    issecretvalue = nil
    for _, invalid in ipairs({ "", "Bad\nName", "Bad\000Name", false, 6, {} }) do
        UnitName = function() return invalid end
        equal(RPG.TargetName(), nil)
    end
    UnitName = function() error("identity is restricted") end
    equal(RPG.TargetName(), nil)
    UnitName = function() return nil end
    equal(RPG.TargetName(), nil)
    UnitName = nil
    equal(RPG.TargetName(), nil)
end)

test("target prefixes include Forever surnames while ordinary names stay short", function()
    local cases = {
        { "Mr", "Corpse", "Mr Corpse" },
        { "Sir", "Lancelot", "Sir Lancelot" },
        { "The", "Undertaker", "The Undertaker" },
        { "mR", "Corpse", "mR Corpse" },
        { "Mr.", "Corpse", "Mr. Corpse" },
        { "Mr", "Méchant 100%", "Mr Méchant 100%" },
        { "Dr", "Bones", "Dr Bones" },
        { "Lady", "Moon", "Lady Moon" },
        { "Theodore", "Bright", "Theodore" },
        { "Sirius", "Bright", "Sirius" },
        { "Méchant", "100%", "Méchant" },
        { "Mr Corpse", "Corpse", "Mr Corpse" },
    }
    for _, case in ipairs(cases) do
        local reads = 0
        UnitName = function(unit)
            equal(unit, "target")
            reads = reads + 1
            return case[1], case[2]
        end
        equal(RPG.TargetName(), case[3])
        equal(reads, 1)
    end
    UnitName = nil
end)

test("missing or unreadable surnames preserve a readable first name safely", function()
    UnitName = function() return "Mr" end
    equal(RPG.TargetName(), "Mr")
    for _, invalid in ipairs({ "", "Bad\nName", "Bad\000Name", false, 6, {} }) do
        UnitName = function() return "Mr", invalid end
        equal(RPG.TargetName(), "Mr")
    end
    local secret = setmetatable({}, {
        __tostring = function() error("do not inspect secret surnames") end,
        __concat = function() error("do not concatenate secret surnames") end,
    })
    issecretvalue = function(value) return rawequal(value, secret) end
    UnitName = function() return "Mr", secret end
    equal(RPG.TargetName(), "Mr")
    UnitName = function() return "Traveler", secret end
    equal(RPG.TargetName(), "Traveler")
    UnitName, issecretvalue = nil, nil
end)

test("target templates persist unchanged while every exact placeholder expands literally once", function()
    empty()
    local source = "[target=undead,demon] {target}, face me! Again, {target}!\n{skull} {Target} stays literal."
    assert(RPG.SaveBook(nil, "Names", 100, source))
    local book = RPG.db.books.Names
    RPG.Initialize(RPG.db, RPG.character)
    equal(RPG.FormatPhrases(book.phrases), source)
    local name = "Méchant 100% %1 {target}"
    local eligible = RPG.EligiblePhrases(book, "undead", name)
    equal(eligible[1], name .. ", face me! Again, " .. name .. "!")
    equal(eligible[2], "{skull} {Target} stays literal.")
    equal(book.phrases[1].text, "{target}, face me! Again, {target}!")
    equal(RPG.FormatPhrases(book.phrases), source)
end)

test("name requirements and creature conditions filter together before uniform selection", function()
    local book = assert(RPG.BuildBook("Names", 100,
        "Charge!\n{target}, face me!\n[target=undead] Back to the grave, {target}!\n[target=demon] Begone!"))
    local expected = { "Charge!", "Ghoul, face me!", "Back to the grave, Ghoul!" }
    for index, text in ipairs(expected) do
        local phrase = RPG.Roll(book, function(size)
            if size then equal(size, 3); return index end
            return 0
        end, "undead", "Ghoul")
        equal(phrase, text)
    end
    equal(table.concat(RPG.EligiblePhrases(book, "undead", nil), "\n"), "Charge!")
    equal(table.concat(RPG.EligiblePhrases(book, "demon", nil), "\n"), "Charge!\nBegone!")
    equal(table.concat(RPG.EligiblePhrases(book, nil, "Unknown creature"), "\n"),
        "Charge!\nUnknown creature, face me!") -- Names and type IDs can be available independently.
end)

test("expanded messages enforce the UTF-8 byte limit and skip long lines without truncation", function()
    local prefix = string.rep("x", 245)
    local book = assert(RPG.BuildBook("Limits", 100, prefix .. "{target}\nCharge!"))
    local eligible = RPG.EligiblePhrases(book, nil, string.rep("é", 5))
    equal(#eligible, 2)
    equal(#eligible[1], 255)
    equal(eligible[1], prefix .. string.rep("é", 5))
    eligible = RPG.EligiblePhrases(book, nil, string.rep("é", 6))
    equal(#eligible, 1)
    equal(eligible[1], "Charge!")
    local repeated = assert(RPG.BuildBook("Repeated", 100, string.rep("x", 239) .. "{target}{target}"))
    equal(#RPG.EligiblePhrases(repeated, nil, "12345678")[1], 255)
    local calls = 0
    local phrase, result = RPG.Roll(repeated, function(size)
        assert(not size, "oversized output must not draw a phrase index")
        calls = calls + 1
        return 0
    end, nil, "123456789")
    equal(phrase, nil)
    equal(result, "nomatch")
    equal(calls, 1)
end)

test("macro expansion captures the target once and confirms the spoken text after a target change", function()
    cooldownFixture()
    local template = "[target=undead] {target}, face me!"
    assert(RPG.SaveBook(nil, "Names", 100, template, 30))
    local targetName, targetSurname, nameReads = nil, nil, 0
    UnitCreatureType = function() return "Undead", 6 end
    UnitName = function(unit)
        equal(unit, "target")
        nameReads = nameReads + 1
        return targetName, targetSurname
    end
    local sendCount = #sends
    withRandom(function(size) assert(not size); return 0 end, function() RPG.HandleCommand("say Names") end)
    equal(#sends, sendCount)
    equal(RPG.character.lastAttemptAt, nil)
    equal(RPG.character.lastSay, nil)
    equal(RPG.CooldownRemaining("Names", GetServerTime(), now), 0)
    targetName, targetSurname, nameReads = "Mr", "Corpse", 0
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Names") end)
    equal(nameReads, 1)
    equal(#sends, sendCount + 1)
    equal(sends[#sends][1], "Mr Corpse, face me!")
    equal(RPG.character.lastSay, nil)
    equal(RPG.CooldownRemaining("Names", GetServerTime(), now), 30)
    targetName, targetSurname = "The", "Undertaker"
    echoSay("Mr Corpse, face me!", "Player-Test")
    equal(RPG.character.lastSay.phrase, "Mr Corpse, face me!")
    RPG.db.books.Names.chance = 0
    withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("preview Names") end)
    assert(messages[#messages]:find("Preview (chance ignored): The Undertaker, face me!", 1, true))
    equal(#sends, sendCount + 1)
    equal(RPG.FormatPhrases(RPG.db.books.Names.phrases), template)
    targetName = nil
    withRandom(function() error("no-name preview must not select") end, function() RPG.HandleCommand("preview Names") end)
    assert(messages[#messages]:find("No phrases match the current target", 1, true))
    UnitName, UnitCreatureType = nil, nil
end)

test("restricted names and oversized expansions leave ordinary announcements eligible", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook(nil, "Names", 100, "Charge!\n[target=undead] {target}, face me!"))
    UnitCreatureType = function() return "Undead", 6 end
    local secret = setmetatable({}, { __tostring = function() error("secret name") end })
    issecretvalue = function(value) return rawequal(value, secret) end
    local sendCount = #sends
    for _, nameAPI in ipairs({
        function() return secret end,
        function() error("name access unavailable") end,
        function() return nil end,
        function() return string.rep("x", 255) end,
        function() return "Mr", string.rep("é", 125) end,
    }) do
        UnitName = nameAPI
        withRandom(function(size) if size then equal(size, 1) end; return size and 1 or 0 end,
            function() RPG.HandleCommand("say Names") end)
        equal(sends[#sends][1], "Charge!")
    end
    equal(#sends, sendCount + 5)
    UnitName, UnitCreatureType, issecretvalue = nil, nil, nil
end)

test("target reaction distinguishes friendly, neutral and hostile without treating attackability as hostility", function()
    for rank = 1, 8 do
        UnitReaction = function(unit, other) equal(unit, "target"); equal(other, "player"); return rank end
        equal(RPG.TargetReaction(), rank < 4 and "hostile" or (rank == 4 and "neutral" or "friendly"))
    end
    -- A yellow attackable creature remains neutral.
    UnitCanAttack = function() error("reaction must not be inferred from attackability") end
    UnitReaction = function() return 4 end
    equal(RPG.TargetReaction(), "neutral")
    UnitCanAttack = nil
    for _, invalid in ipairs({ 0, -1, 9, 3.5, math.huge, 0/0, "friendly", false, {} }) do
        UnitReaction = function() return invalid end
        equal(RPG.TargetReaction(), nil)
    end
    local secret = setmetatable({}, { __lt = function() error("do not compare secret reactions") end })
    issecretvalue = function(value) return rawequal(value, secret) end
    UnitReaction = function() return secret end
    equal(RPG.TargetReaction(), nil)
    issecretvalue = nil
    UnitReaction = function() error("reaction access unavailable") end
    equal(RPG.TargetReaction(), nil)
    UnitReaction = function() return nil end
    equal(RPG.TargetReaction(), nil)
    UnitReaction = nil
    equal(RPG.TargetReaction(), nil)
end)

test("reaction and type tags normalize in either order and survive export, moves and reload", function()
    empty()
    local text = "[ REACTION = Friendly, Neutral,friendly ][ TARGET = Humanoid, Undead ] Well met, {target}!"
    assert(RPG.SaveBook(nil, "Greetings", 25, text, 12))
    local book = RPG.db.books.Greetings
    equal(table.concat(book.phrases[1].reactions, ","), "friendly,neutral")
    equal(table.concat(book.phrases[1].targetTypes, ","), "humanoid,undead")
    local expected = "[target=humanoid,undead] [reaction=friendly,neutral] Well met, {target}!"
    equal(RPG.FormatPhrases(book.phrases), expected)
    assert(RPG.MoveBook("Greetings", "global", "character"))
    RPG.Initialize(RPG.db, RPG.character)
    equal(RPG.FormatPhrases(RPG.character.books.Greetings.phrases), expected)
    equal(RPG.character.books.Greetings.cooldownSeconds, 12)
    local roundtrip = assert(RPG.BuildBook("Again", 25, expected))
    equal(RPG.FormatPhrases(roundtrip.phrases), expected)
    local escaped = assert(RPG.BuildBook("Literal", 100, "[reaction=friendly] \\[whispers] Hello"))
    equal(escaped.phrases[1].text, "[whispers] Hello")
    equal(RPG.FormatPhrases(escaped.phrases), "[reaction=friendly] \\[whispers] Hello")
end)

test("reaction validation rejects typos, empty lists and duplicate tags without changing saved data", function()
    empty()
    assert(RPG.SaveBook(nil, "Original", 25, "Keep me", 12))
    local original = RPG.db.books.Original
    for _, line in ipairs({
        "[reaction=friendy] Hello", "[reaction=enemy] Hello", "[reaction=] Hello",
        "[reaction=friendly,] Hello", "[reaction=,hostile] Hello", "[reaction=friendly,,neutral] Hello",
        "[reaction=friendly] [reaction=hostile] Hello", "[reaction=friendly] [REACTION=neutral] Hello",
        "[reaction=friendly] [target=humanoid] [target=undead] Hello", "[reaction=friendly",
        "[reaction=friendly]", "[reaction=friendly] [target=humanoid]", "[reaction=friendly] [zone=mulgore] Hello",
    }) do
        local name, err = RPG.SaveBook("Original", "Renamed", 100, "Valid\r\n\r\n" .. line)
        equal(name, nil)
        assert(err:find("Line 3:", 1, true), err)
        equal(RPG.db.books.Original, original)
        equal(RPG.db.books.Renamed, nil)
    end
end)

test("reaction conditions combine with type and name requirements while alternatives retain equal odds", function()
    local book = assert(RPG.BuildBook("Greetings", 100, table.concat({
        "General", "[reaction=friendly] A friend", "[reaction=hostile] An enemy", "[reaction=neutral] A stranger",
        "[reaction=friendly,neutral] A peaceful greeting",
        "[target=humanoid] [reaction=friendly] Well met, {target}!",
        "[reaction=friendly] [target=undead] Rest easy, {target}!",
    }, "\n")))
    local expected = { "General", "A friend", "A peaceful greeting", "Well met, Guard!" }
    for index, phrase in ipairs(expected) do
        equal(RPG.Roll(book, function(size)
            if not size then return 0 end
            equal(size, 4)
            return index
        end, "humanoid", "Guard", "friendly"), phrase)
    end
    equal(table.concat(RPG.EligiblePhrases(book, "humanoid", "Guard", "hostile"), ","), "General,An enemy")
    equal(table.concat(RPG.EligiblePhrases(book, "humanoid", "Guard", "neutral"), ","),
        "General,A stranger,A peaceful greeting")
    equal(table.concat(RPG.EligiblePhrases(book, "humanoid", "Guard", nil), ","), "General")
    equal(table.concat(RPG.EligiblePhrases(book, nil, nil, "friendly"), ","), "General,A friend,A peaceful greeting")
    equal(table.concat(RPG.EligiblePhrases(book, "undead", nil, "friendly"), ","), "General,A friend,A peaceful greeting")
    local secret = {}
    issecretvalue = function(value) return rawequal(value, secret) end
    equal(table.concat(RPG.EligiblePhrases(book, "humanoid", "Guard", secret), ","), "General")
    issecretvalue = nil
end)

test("old phrases remain unrestricted and invalid saved reactions never lose their restriction", function()
    local literal = "[reaction=friendly] Existing literal text"
    local saved = { books = { Legacy = { chance = 100, phrases = { literal, { text = "Old record" } } } } }
    RPG.Initialize(saved)
    equal(saved.books.Legacy.phrases[1].reactions, nil)
    equal(table.concat(RPG.EligiblePhrases(saved.books.Legacy, nil, nil, "hostile"), "\n"), literal .. "\nOld record")
    equal(RPG.FormatPhrases(saved.books.Legacy.phrases), "\\" .. literal .. "\nOld record")
    for _, bad in ipairs({ "friendly", {}, { "friendy" }, { 5 } }) do
        local book = { chance = 100, phrases = { { text = "Greeting", reactions = bad } } }
        local phrase, result = RPG.PickPhrase(book, function() error("invalid reactions must not select") end,
            "humanoid", "Guard", "friendly")
        equal(phrase, nil)
        equal(result, "invalid")
    end
end)

test("macro and slash preview react immediately to target attitude changes and keep tags out of chat", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook(nil, "Greetings", 100, table.concat({
        "[target=humanoid] [reaction=friendly] Well met, {target}!",
        "[target=humanoid] [reaction=hostile] Keep your distance, {target}!",
        "[target=humanoid] [reaction=neutral] Peace, {target}.",
    }, "\n")))
    UnitCreatureType = function() return "Humanoid", 7 end
    UnitName = function() return "Traveler" end
    local rank, reads = 5, 0
    UnitReaction = function() reads = reads + 1; return rank end
    local sendCount = #sends
    withRandom(function(size) if size then equal(size, 1) end; return size and 1 or 0 end, function()
        RPG.HandleCommand("say Greetings")
        equal(sends[#sends][1], "Well met, Traveler!")
        rank = 2
        RPG.HandleCommand("say Greetings")
        equal(sends[#sends][1], "Keep your distance, Traveler!")
        rank = 4
        RPG.HandleCommand("say Greetings")
        equal(sends[#sends][1], "Peace, Traveler.")
    end)
    equal(reads, 3)
    equal(#sends, sendCount + 3)
    RPG.db.books.Greetings.chance = 0
    rank = 5
    withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("preview Greetings") end)
    assert(messages[#messages]:find("Preview (chance ignored): Well met, Traveler!", 1, true))
    equal(#sends, sendCount + 3)
    rank = nil
    withRandom(function() error("an unknown reaction has no preview selection") end,
        function() RPG.HandleCommand("preview Greetings") end)
    assert(messages[#messages]:find("No phrases match the current target", 1, true))
    UnitReaction, UnitCreatureType, UnitName = nil, nil, nil
end)

test("reaction skips leave cooldowns and history untouched and never fall back to another scope", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 100, "[reaction=friendly] Hello, {target}!", 30, "character"))
    assert(RPG.SaveBook(nil, "Greetings", 100, "Global fallback", 0, "global"))
    UnitName = function() return "Guard" end
    local rank = 2
    UnitReaction = function() return rank end
    local sendCount = #sends
    withRandom(function(size) assert(not size); return 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount)
    equal(RPG.character.lastSay, nil)
    equal(RPG.character.lastAttemptAt, nil)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now, "character"), 0)
    rank, echoOnSend = 5, true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay.phrase, "Hello, Guard!")
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now, "character"), 30)
    rank = 2
    withRandom(function() error("cooldown must still skip RNG") end, function() RPG.HandleCommand("say Greetings") end)
    now = now + 31
    local last, attemptAt = RPG.character.lastSay, RPG.character.lastAttemptAt
    withRandom(function(size) assert(not size); return 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay, last)
    equal(RPG.character.lastAttemptAt, attemptAt)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now, "character"), 0)
    UnitReaction, UnitName = nil, nil
end)

test("always active defaults off, preserves old history and counts new sends", function()
    local saved = { version = 3, cooldownSeconds = 10, books = {
        Default = { chance = 100, phrases = { "Default" } },
        Invalid = { chance = 100, phrases = { "Invalid" }, alwaysActive = "true" },
        Greeting = { chance = 100, phrases = { "Hello" }, alwaysActive = true },
    } }
    local character = { version = 3, lastSay = { book = "Default", phrase = "Default", at = 1000 },
        books = { Private = { chance = 100, phrases = { "Private" } } } }
    RPG.Initialize(saved, character)
    equal(saved.version, 6)
    equal(character.version, 6)
    equal(saved.books.Default.alwaysActive, false)
    equal(saved.books.Invalid.alwaysActive, false)
    equal(saved.books.Greeting.alwaysActive, true)
    equal(character.books.Private.alwaysActive, false)
    equal(character.lastSharedSayAt, 1000)
    equal(RPG.CooldownRemaining("Default", 1005, 50), 6)
    RPG.RecordSay("Greeting", "Hello", 1006, 51, "global")
    equal(character.lastSay.book, "Greeting")
    equal(character.lastSharedSayAt, 1006)
    RPG.Initialize(saved, character)
    equal(character.lastSharedSayAt, 1006)
    equal(RPG.CooldownRemaining("Default", 1007, 52), 10)
    equal(RPG.CooldownRemaining("Greeting", 1007, 52), 0)
end)

test("legacy shared cooldown flags migrate to always active in both scopes without overwriting explicit values", function()
    local saved = { version = 4, books = {
        Enabled = { chance = 0, phrases = { "Hello" }, cooldownSeconds = 30, ignoreSharedCooldown = true },
        Disabled = { chance = 100, phrases = { "Hello" }, ignoreSharedCooldown = false },
        Explicit = { chance = 100, phrases = { "Hello" }, ignoreSharedCooldown = true, alwaysActive = false },
        Invalid = { chance = 100, phrases = { "Hello" }, ignoreSharedCooldown = "true" },
    } }
    local character = { version = 4, books = {
        Private = { chance = 0, phrases = { "Private hello" }, ignoreSharedCooldown = true },
    }, lastSharedSayAt = 1000, lastAttemptAt = 1001, lastAttemptByBook = { Enabled = 1001 } }
    RPG.Initialize(saved, character)
    equal(saved.version, 6)
    equal(character.version, 6)
    equal(saved.books.Enabled.alwaysActive, true)
    equal(saved.books.Enabled.chance, 0)
    equal(saved.books.Enabled.cooldownSeconds, 30)
    equal(saved.books.Enabled.phrases[1].text, "Hello")
    equal(saved.books.Disabled.alwaysActive, false)
    equal(saved.books.Explicit.alwaysActive, false)
    equal(saved.books.Invalid.alwaysActive, false)
    equal(character.books.Private.alwaysActive, true)
    for _, books in ipairs({ saved.books, character.books }) do
        for _, book in pairs(books) do equal(book.ignoreSharedCooldown, nil) end
    end
    equal(character.lastSharedSayAt, 1000)
    equal(character.lastAttemptAt, 1001)
    equal(character.lastAttemptByBook.Enabled, 1001)
    saved.books.Enabled.alwaysActive = false
    RPG.Initialize(saved, character)
    equal(saved.books.Enabled.alwaysActive, false)
    equal(character.books.Private.alwaysActive, true)
end)

test("always active validates atomically and survives omitted edit settings, renames and moves", function()
    empty()
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello", 30, "global", true))
    RPG.RecordAttempt("Greetings", 1000, 100, "global")
    equal(RPG.SaveBook("Greetings", "Renamed", 50, "Edited"), "Renamed")
    equal(RPG.db.books.Renamed.alwaysActive, true)
    equal(RPG.db.books.Renamed.cooldownSeconds, 30)
    equal(RPG.CooldownRemaining("Renamed", 1005, 105), 0)
    local original = RPG.db.books.Renamed
    for _, bad in ipairs({ "true", "false", 1, {} }) do
        equal(RPG.SaveBook("Renamed", "Bad", 100, "Bad", 0, "global", bad), nil)
        equal(RPG.db.books.Renamed, original)
        equal(RPG.db.books.Bad, nil)
    end
    assert(RPG.MoveBook("Renamed", "global", "character"))
    RPG.Initialize(RPG.db, RPG.character)
    equal(RPG.character.books.Renamed.alwaysActive, true)
    equal(RPG.CooldownRemaining("Renamed", 1005, 0, "character"), 0)
    assert(RPG.SaveBook("Renamed", "Renamed", 50, "Edited", nil, "character", false))
    equal(RPG.character.books.Renamed.alwaysActive, false)
    equal(RPG.CooldownRemaining("Renamed", 1005, 0, "character"), 26)
    equal(RPG.BuildBook("Default", 100, "Hello").alwaysActive, false)
end)

test("books bypass shared waits but every accepted send and confirmation restarts the shared cooldown", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello", 0, "character", true))
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say A") end)
    now, echoOnSend = start + 1, true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount + 2)
    equal(RPG.character.lastSay.book, "Greetings")
    equal(RPG.character.lastSharedSayAt, GetServerTime())
    equal(RPG.character.lastAttemptAt, GetServerTime())
    equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
    now = start + 2
    echoSay("A phrase", "Player-Test")
    now = start + 3
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(RPG.character.lastSay.book, "Greetings")
    equal(RPG.character.lastSharedSayAt, GetServerTime())
    equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now, "character"), 0)
    withRandom(function() error("participating books must still wait") end, function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 3)
end)

test("an unconfirmed bypassed send reserves the shared cooldown for ordinary books", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello", 0, "global", true))
    local sendCount = #sends
    withRandom(function(size) return size and 1 or 0 end, function()
        RPG.HandleCommand("say Greetings")
        equal(RPG.character.lastAttemptAt, GetServerTime())
        equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
    end)
    withRandom(function() error("the greeting must start the ordinary book's shared wait") end,
        function() RPG.HandleCommand("say B") end)
    equal(#sends, sendCount + 1)
    equal(RPG.character.lastSay, nil)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 0)
    equal(RPG.CooldownRemaining("A", GetServerTime(), now), 10)
end)

test("always active bypasses own wait and retains both reservations across missing echoes and reloads", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(60)
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello", 30, "character", true))
    now = math.floor(now)
    local start, sendCount = now, #sends
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(RPG.character.lastAttemptAt, GetServerTime())
    equal(RPG.character.characterBookHistory.lastAttemptByBook.Greetings, GetServerTime())
    RPG.Initialize(RPG.db, RPG.character)
    now = start + 11
    equal(RPG.CooldownRemaining("B", GetServerTime(), now), 50)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 0)
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount + 2)
    equal(RPG.CooldownRemaining("B", GetServerTime(), now), 60)
    equal(RPG.character.lastSay, nil)
    RPG.Initialize(RPG.db, RPG.character)
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook("Greetings", "Greetings", 100, "Hello", nil, "character", false))
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 30)
    withRandom(function() error("turning off always active must restore its own wait") end,
        function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount + 2)
end)

test("reloading after a bypassed confirmation preserves the shared cooldown it started", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello", 30, "global", true))
    echoOnSend = true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    equal(RPG.character.lastSay.book, "Greetings")
    equal(RPG.character.lastSharedSayAt, GetServerTime())
    equal(RPG.character.lastAttemptAt, GetServerTime())
    RPG.Initialize(RPG.db, RPG.character)
    equal(RPG.character.lastSharedSayAt, GetServerTime())
    equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 0)
    assert(RPG.SaveBook("Greetings", "Greetings", 100, "Hello", nil, "global", false))
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 30)
end)

test("delayed confirmations always count toward shared cooldown through toggles, renames and moves", function()
    for _, initialActive in ipairs({ true, false }) do
        cooldownFixture()
        assert(RPG.SaveBook(nil, "Changing", 100, "Changing phrase", 0, "global", initialActive))
        local start = now
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Changing") end)
        assert(RPG.SaveBook("Changing", "Renamed", 100, "Changing phrase", 0, "global", not initialActive))
        assert(RPG.MoveBook("Renamed", "global", "character"))
        now = start + 1
        echoSay("Changing phrase", "Player-Test")
        equal(RPG.character.lastSay.book, "Renamed")
        equal(RPG.character.lastSay.scope, "character")
        equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
    end
end)

test("synchronous bypass setting changes never suppress shared reservation or confirmation", function()
    local originalSend = C_ChatInfo.SendChatMessage
    for _, initialActive in ipairs({ true, false }) do
        cooldownFixture()
        echoOnSend = true
        assert(RPG.SaveBook(nil, "Changing", 100, "Changing phrase", 0, "global", initialActive))
        C_ChatInfo.SendChatMessage = function(message, channel)
            assert(RPG.SaveBook("Changing", "Changing", 100, "Changing phrase", 0, "global", not initialActive))
            originalSend(message, channel)
        end
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Changing") end)
        equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
        equal(RPG.character.lastSharedSayAt, GetServerTime())
        equal(RPG.character.lastAttemptAt, GetServerTime())
        C_ChatInfo.SendChatMessage = originalSend
    end
end)

test("pending bypassed sends block ordinary books but allow another bypassed book through", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello", 30, "global", true))
    assert(RPG.SaveBook(nil, "OtherGreeting", 100, "Another hello", 0, "global", true))
    local originalSend, sendCount = C_ChatInfo.SendChatMessage, #sends
    C_ChatInfo.SendChatMessage = function(message, channel)
        if message == "Hello" then
            withRandom(function() error("reentrant own-book call must not roll") end,
                function() RPG.HandleCommand("say Greetings") end)
            withRandom(function() error("the pending greeting must guard the shared cooldown") end,
                function() RPG.HandleCommand("say B") end)
            RPG.HandleCommand("say OtherGreeting")
        end
        originalSend(message, channel)
    end
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    C_ChatInfo.SendChatMessage = originalSend
    equal(#sends, sendCount + 2)
    equal(RPG.CooldownRemaining("A", GetServerTime(), now), 10)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 0)
    withRandom(function(size) assert(size); return 1 end, function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount + 3)
end)

test("always active preserves uniform selection among matching target types and reactions", function()
    local text = table.concat({
        "General", "[reaction=hostile] Hostile only", "[reaction=neutral] Neutral only",
        "[target=humanoid,undead] [reaction=neutral] A neutral player",
        "[target=wild-pet] Wild pet only", "[target=non-combat-pet] Companion only",
    }, "\n")
    local cases = {
        { "humanoid", "neutral", { "General", "Neutral only", "A neutral player" } },
        { "undead", "neutral", { "General", "Neutral only", "A neutral player" } },
        { "humanoid", "friendly", { "General" } },
        { "humanoid", "hostile", { "General", "Hostile only" } },
        { "wild-pet", "neutral", { "General", "Neutral only", "Wild pet only" } },
        { "non-combat-pet", "friendly", { "General", "Companion only" } },
        { false, false, { "General" } },
    }
    for _, alwaysActive in ipairs({ false, true }) do
        local book = assert(RPG.BuildBook("Targets", alwaysActive and 0 or 100, text, 30, alwaysActive))
        for _, case in ipairs(cases) do
            for index, expected in ipairs(case[3]) do
                local draws = 0
                local phrase, result = RPG.Roll(book, function(size)
                    draws = draws + 1
                    if size == nil then
                        equal(alwaysActive, false)
                        return 0
                    end
                    equal(size, #case[3])
                    return index
                end, case[1] or nil, "Traveler", case[2] or nil)
                equal(phrase, expected)
                equal(result, "hit")
                equal(draws, alwaysActive and 1 or 2)
            end
        end
    end
end)

test("always active target mismatches stay silent in macros and previews without changing history", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 0, table.concat({
        "[target=humanoid] [reaction=hostile] Keep back, {target}!",
        "[target=humanoid] [reaction=neutral] Peace, {target}.",
        "[target=wild-pet] A wild pet",
        "[target=non-combat-pet] A companion",
    }, "\n"), 30, "character", true))
    local oldType, oldName, oldReaction = UnitCreatureType, UnitName, UnitReaction
    local targetID, rank = 7, 5
    UnitCreatureType = function() return "Localized", targetID end
    UnitName = function() return "Traveler" end
    UnitReaction = function() return rank end
    local sendCount = #sends
    withRandom(function() error("a friendly player must not select hostile or pet phrases") end, function()
        RPG.HandleCommand("say Greetings")
        RPG.HandleCommand("preview Greetings")
    end)
    equal(#sends, sendCount)
    equal(RPG.character.lastAttemptAt, nil)
    equal(RPG.character.lastSay, nil)
    assert(messages[#messages]:find("No phrases match the current target", 1, true))
    echoOnSend = true
    for _, case in ipairs({
        { 7, 4, "Peace, Traveler." }, { 7, 2, "Keep back, Traveler!" },
        { 14, 4, "A wild pet" }, { 12, 5, "A companion" },
    }) do
        targetID, rank = case[1], case[2]
        withRandom(function(size) equal(size, 1); return 1 end, function()
            RPG.HandleCommand("say Greetings")
            equal(sends[#sends][1], case[3])
            RPG.HandleCommand("preview Greetings")
            assert(messages[#messages]:find("Preview (chance ignored): " .. case[3], 1, true))
        end)
        now = now + 1
    end
    equal(#sends, sendCount + 4)
    local lastSay, lastAttempt, lastBookAttempt = RPG.character.lastSay, RPG.character.lastAttemptAt,
        RPG.character.characterBookHistory.lastAttemptByBook.Greetings
    equal(lastBookAttempt, lastAttempt)
    targetID, rank = 7, 5
    withRandom(function() error("a mismatch must not select a phrase or roll chance") end,
        function() RPG.HandleCommand("say Greetings") end)
    equal(#sends, sendCount + 4)
    equal(RPG.character.lastSay, lastSay)
    equal(RPG.character.lastAttemptAt, lastAttempt)
    equal(RPG.character.characterBookHistory.lastAttemptByBook.Greetings, lastBookAttempt)
    assert(messages[#messages]:find("no phrases match the current target", 1, true))
    UnitCreatureType, UnitName, UnitReaction = oldType, oldName, oldReaction
end)

test("always active bypasses chance and both timers while keeping matching target conditions", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 0, "[target=undead] [reaction=friendly] Hello", 30, "global", true))
    local oldType, oldName, oldReaction = UnitCreatureType, UnitName, UnitReaction
    UnitCreatureType = function() return "Undead", 6 end
    UnitName = function() return nil end
    UnitReaction = function() return 5 end
    RPG.RecordAttempt("B", GetServerTime(), now, "global")
    local sendCount = #sends
    local draws = 0
    for _, location in ipairs({ "pvp", "arena", "party", "raid", "none" }) do
        instanceType = location
        now = now + 1
        withRandom(function(size)
            equal(size, 1) -- Only phrase selection, never the chance roll.
            draws = draws + 1
            return 1
        end, function() RPG.HandleCommand("say Greetings") end)
        equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 0)
        equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
        equal(RPG.character.lastAttemptByBook.Greetings, GetServerTime())
    end
    equal(draws, 5)
    equal(#sends, sendCount + 5)
    equal(sends[#sends][1], "Hello")
    local output = table.concat(messages, "\n")
    assert(output:find("ALWAYS ACTIVE", 1, true))
    assert(output:find("no chance roll", 1, true))
    equal(RPG.character.lastSay, nil)
    UnitCreatureType, UnitName, UnitReaction = oldType, oldName, oldReaction
end)

test("always active cannot send through chat lockdown or a rejected chat API call", function()
    for _, failure in ipairs({ "lockdown", "rejection" }) do
        cooldownFixture()
        assert(RPG.SaveBook(nil, "Greetings", 0, "Hello", 30, "global", true))
        local sendCount = #sends
        locked, reject = failure == "lockdown", failure == "rejection"
        withRandom(function(size) assert(size); return 1 end, function() RPG.HandleCommand("say Greetings") end)
        equal(#sends, sendCount)
        equal(RPG.character.lastAttemptAt, nil)
        equal(RPG.character.lastAttemptByBook.Greetings, nil)
        equal(RPG.character.lastSay, nil)
        locked, reject = false, false
    end
end)

test("always active requires usable names and length while respecting target tags", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 0,
        "[target=undead] [reaction=friendly] Hello, {target}!", 30, "global", true))
    local oldType, oldName, oldReaction = UnitCreatureType, UnitName, UnitReaction
    UnitCreatureType = function() return "Undead", 6 end
    UnitReaction = function() return 5 end
    UnitName = function() return nil end
    local sendCount = #sends
    withRandom(function() error("no usable name must not select a phrase") end,
        function() RPG.HandleCommand("say Greetings") end)
    equal(RPG.character.lastAttemptAt, nil)
    UnitName = function() return string.rep("x", 250) end
    withRandom(function() error("oversized expansion must not select a phrase") end,
        function() RPG.HandleCommand("say Greetings") end)
    equal(RPG.character.lastAttemptAt, nil)
    equal(#sends, sendCount)
    UnitName = function() return "Traveler" end
    withRandom(function(size) equal(size, 1); return 1 end,
        function() RPG.HandleCommand("say Greetings") end)
    equal(sends[#sends][1], "Hello, Traveler!")
    equal(RPG.CooldownRemaining("B", GetServerTime(), now), 10)
    UnitCreatureType, UnitName, UnitReaction = oldType, oldName, oldReaction
end)

test("always active respects location suppression and uses the resolved book's scope for chance and cooldowns", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 0, "Global hello", 30, "global", true))
    assert(RPG.SaveBook(nil, "Greetings", 100, "Character hello", 0, "character", false))
    RPG.db.disableInPvP, RPG.db.disableInDungeons = true, true
    local sendCount = #sends
    for _, location in ipairs({ "pvp", "arena", "party" }) do
        instanceType = location
        withRandom(function() error("every book must respect location suppression") end, function()
            RPG.HandleCommand('say "Greetings"')
            RPG.HandleCommand('say character "Greetings"')
            RPG.HandleCommand('say global "Greetings"')
        end)
        equal(#sends, sendCount)
        equal(RPG.character.lastAttemptAt, nil)
        equal(RPG.character.lastSay, nil)
        withRandom(function(size) equal(size, 1); return 1 end,
            function() RPG.HandleCommand('preview global "Greetings"') end)
        assert(messages[#messages]:find("Preview (chance ignored): Global hello", 1, true))
    end
    instanceType = "none"
    withRandom(function(size) equal(size, 1); return 1 end,
        function() RPG.HandleCommand('say global "Greetings"') end)
    equal(#sends, sendCount + 1)
    equal(sends[#sends][1], "Global hello")
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now), 10)
    equal(RPG.CooldownRemaining("Greetings", GetServerTime(), now, "global"), 0)
    withRandom(function() error("ordinary character book must still wait on the shared cooldown") end, function()
        RPG.HandleCommand('say "Greetings"')
        RPG.HandleCommand('say character "Greetings"')
    end)
    equal(#sends, sendCount + 1)
end)

test("list and status show bypassed waits while shared status counts their latest success", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello", 0, "character", true))
    echoOnSend = true
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say B") end)
    now = now + 2
    withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Greetings") end)
    local messageCount = #messages
    withRandom(function() error("management must not roll") end, function()
        RPG.HandleCommand("list")
        RPG.HandleCommand("status")
    end)
    local output = table.concat(messages, "\n", messageCount + 1)
    assert(output:find("always active; still restarts shared cooldown", 1, true))
    assert(output:find("Shared cooldown: 10 seconds; 10.00s remaining.", 1, true))
    assert(output:find('Book "Greetings": cooldown 0s; 0.00s remaining (always active; still restarts shared cooldown). [Character]', 1, true))
    assert(output:find('Last confirmed /say: "Greetings"', 1, true))
end)

test("existing version 4 history is retained without retroactively counting old nonparticipating sends", function()
    local saved = { version = 4, cooldownSeconds = 10, books = {
        Greetings = { chance = 100, phrases = { "Hello" }, alwaysActive = true },
        Normal = { chance = 100, phrases = { "Normal" } },
    } }
    local character = { version = 4, lastSay = { book = "Greetings", phrase = "Old hello", at = 1000 } }
    RPG.Initialize(saved, character)
    equal(character.lastSharedSayAt, nil)
    equal(RPG.CooldownRemaining("Normal", 1001, 101), 0)
    RPG.RecordAttempt("Greetings", 1001, 101, "global")
    equal(RPG.CooldownRemaining("Normal", 1001, 101), 10)
    equal(RPG.CooldownRemaining("Greetings", 1001, 101), 0)
end)

test("social tags normalize with other conditions and survive copy, rename, moves and reload", function()
    empty()
    local source = "[ SOCIAL = Guild, Recent-Group,guild ][reaction=Friendly][target=Humanoid] Hello, {target}!"
    assert(RPG.SaveBook(nil, "Social", 25, source, 12))
    local expected = "[target=humanoid] [reaction=friendly] [social=guild,recent-group] Hello, {target}!"
    equal(RPG.FormatPhrases(RPG.db.books.Social.phrases), expected)
    equal(table.concat(RPG.db.books.Social.phrases[1].social, ","), "guild,recent-group")
    assert(RPG.SaveBook("Social", "Greetings", 25, expected, 12))
    assert(RPG.MoveBook("Greetings", "global", "character"))
    RPG.Initialize(RPG.db, RPG.character)
    equal(RPG.FormatPhrases(RPG.character.books.Greetings.phrases), expected)
    equal(RPG.character.books.Greetings.cooldownSeconds, 12)
    equal(RPG.FormatPhrases(assert(RPG.BuildBook("Copy", 25, expected)).phrases), expected)
    assert(RPG.SaveBook(nil, "Global copy", 25, expected))
    equal(RPG.FormatPhrases(RPG.db.books["Global copy"].phrases), expected)
end)

test("social validation reports line numbers and rejects duplicate or unknown conditions atomically", function()
    empty()
    assert(RPG.SaveBook(nil, "Original", 25, "Keep me", 12))
    local original = RPG.db.books.Original
    for _, line in ipairs({
        "[social=friend] Hello", "[social=recent-allies] Hello", "[social=] Hello",
        "[social=guild,] Hello", "[social=,guild] Hello", "[social=guild,,recent-group] Hello",
        "[social=guild] [social=recent-group] Hello", "[social=guild] [SOCIAL=guild] Hello",
        "[social=guild", "[social=guild]", "[social=guild] [zone=mulgore] Hello",
    }) do
        local name, err = RPG.SaveBook("Original", "Renamed", 100, "Valid\n\n" .. line)
        equal(name, nil)
        assert(err:find("Line 3:", 1, true), err)
        equal(RPG.db.books.Original, original)
        equal(RPG.db.books.Renamed, nil)
    end
    local _, err = RPG.ParsePhrases("[social=stranger] Hello")
    assert(err:find('Unknown social relationship "stranger"', 1, true), err)
end)

test("old social-looking phrases stay literal and invalid saved social fields never lose restrictions", function()
    local literal = "[social=guild] Existing literal text"
    RPG.Initialize({ books = { Legacy = { chance = 100, phrases = { literal, { text = "Old record" } } } } })
    local book = RPG.db.books.Legacy
    equal(book.phrases[1].social, nil)
    equal(table.concat(RPG.EligiblePhrases(book), "\n"), literal .. "\nOld record")
    equal(RPG.FormatPhrases(book.phrases), "\\" .. literal .. "\nOld record")
    for _, bad in ipairs({ "guild", {}, { "friend" }, { true } }) do
        local invalid = { chance = 100, phrases = { { text = "Private greeting", social = bad } } }
        local phrase, result = RPG.PickPhrase(invalid, function() error("invalid social data must not select") end,
            nil, nil, nil, { guild = true })
        equal(phrase, nil)
        equal(result, "invalid")
        equal(RPG.FormatPhrases(invalid.phrases), nil)
    end
end)

test("social alternatives select each matching line once and combine with type, reaction and name requirements", function()
    local book = assert(RPG.BuildBook("Social", 100, table.concat({
        "General", "[social=guild] Guild", "[social=recent-group] Recent",
        "[social=guild,recent-group,guild] Either",
        "[social=guild] [reaction=friendly] [target=humanoid] Hello, {target}!",
    }, "\n")))
    local both = { guild = true, ["recent-group"] = true }
    local expected = { "General", "Guild", "Recent", "Either", "Hello, Mr Corpse!" }
    for _, alwaysActive in ipairs({ false, true }) do
        book.alwaysActive, book.chance = alwaysActive, alwaysActive and 0 or 100
        for index, phrase in ipairs(expected) do
            equal(RPG.Roll(book, function(size)
                if not size then assert(not alwaysActive); return 0 end
                equal(size, #expected)
                return index
            end, "humanoid", "Mr Corpse", "friendly", both), phrase)
        end
    end
    equal(table.concat(RPG.EligiblePhrases(book, "humanoid", "Mr Corpse", "hostile", both), ","),
        "General,Guild,Recent,Either")
    equal(table.concat(RPG.EligiblePhrases(book, "undead", "Mr Corpse", "friendly", both), ","),
        "General,Guild,Recent,Either")
    equal(table.concat(RPG.EligiblePhrases(book, "humanoid", nil, "friendly", both), ","),
        "General,Guild,Recent,Either")
    equal(table.concat(RPG.EligiblePhrases(book, nil, nil, nil, { guild = true }), ","), "General,Guild,Either")
    equal(table.concat(RPG.EligiblePhrases(book, nil, nil, nil, { ["recent-group"] = true }), ","), "General,Recent,Either")
    equal(table.concat(RPG.EligiblePhrases(book), ","), "General")
    equal(table.concat(RPG.EligiblePhrases(book, nil, nil, nil, { guild = false, ["recent-group"] = false }), ","), "General")
    local secret = setmetatable({}, { __index = function() error("do not inspect secret relationships") end })
    issecretvalue = function(value) return rawequal(value, secret) end
    equal(table.concat(RPG.EligiblePhrases(book, nil, nil, nil, secret), ","), "General")
    equal(table.concat(RPG.EligiblePhrases(book, nil, nil, nil, { guild = secret }), ","), "General")
    issecretvalue = nil
end)

local function withSocialAPI(run)
    local oldPlayer, oldGuild, oldGUID, oldRecent, oldSecret = UnitIsPlayer, UnitIsInMyGuild, UnitGUID, C_RecentAllies, issecretvalue
    local state = { player = true, guild = false, supported = true, enabled = true, ready = true,
        guid = "Player-Social", recent = {}, guidReads = 0, lookups = 0 }
    UnitIsPlayer = function(unit) equal(unit, "target"); return state.player end
    UnitIsInMyGuild = function(unit) equal(unit, "target"); return state.guild end
    UnitGUID = function(unit)
        if unit == "player" then return "Player-Test" end
        equal(unit, "target")
        state.guidReads = state.guidReads + 1
        return state.guid
    end
    C_RecentAllies = {
        IsSystemSupported = function() return state.supported end,
        IsSystemEnabled = function() return state.enabled end,
        IsRecentAllyDataReady = function() return state.ready end,
        IsRecentAllyByGUID = function(guid)
            equal(guid, state.guid)
            state.lookups = state.lookups + 1
            return state.recent[guid] == true
        end,
        TryRequestRecentAlliesData = function() error("must not request restricted recent allies data") end,
    }
    local ok, err = pcall(run, state)
    UnitIsPlayer, UnitIsInMyGuild, UnitGUID, C_RecentAllies, issecretvalue = oldPlayer, oldGuild, oldGUID, oldRecent, oldSecret
    if not ok then error(err, 0) end
end

test("social lookup uses the current player's guild and recent allies GUID without caching or requesting data", function()
    withSocialAPI(function(state)
        state.guild, state.recent[state.guid] = true, true
        local social = RPG.TargetSocial()
        equal(social.guild, true)
        equal(social["recent-group"], true)
        equal(state.guidReads, 1)
        equal(state.lookups, 1)
        state.guid, state.guild = "Player-Stranger", false
        social = RPG.TargetSocial()
        equal(social.guild, false)
        equal(social["recent-group"], false)
        state.guild, state.ready = true, false
        social = RPG.TargetSocial()
        equal(social.guild, true)
        equal(social["recent-group"], nil)
        equal(state.lookups, 2)
        state.ready, state.recent[state.guid] = true, true
        equal(RPG.TargetSocial()["recent-group"], true)
        state.player = false
        equal(next(RPG.TargetSocial()), nil)
        equal(state.lookups, 3)
    end)
end)

test("unavailable, restricted and malformed social API results cannot create matches or hide independent guild data", function()
    withSocialAPI(function(state)
        state.guild, state.recent[state.guid] = true, true
        local secret = setmetatable({}, { __tostring = function() error("do not inspect secret social data") end })
        issecretvalue = function(value) return rawequal(value, secret) end
        local recent = C_RecentAllies
        for _, method in ipairs({ "IsSystemSupported", "IsSystemEnabled", "IsRecentAllyDataReady", "IsRecentAllyByGUID" }) do
            local original = recent[method]
            local failures = {
                function() return false end, function() return nil end, function() return secret end,
                function() return "true" end, function() error("social data restricted") end,
            }
            for _, failure in ipairs(failures) do
                recent[method] = failure
                local social = RPG.TargetSocial()
                equal(social.guild, true)
                assert(social["recent-group"] ~= true)
            end
            recent[method] = nil
            assert(RPG.TargetSocial()["recent-group"] ~= true)
            recent[method] = original
        end
        for _, missing in ipairs({ {}, false }) do
            C_RecentAllies = missing
            equal(RPG.TargetSocial().guild, true)
            equal(RPG.TargetSocial()["recent-group"], nil)
        end
        C_RecentAllies = nil
        equal(RPG.TargetSocial().guild, true)
        C_RecentAllies = recent
        for _, guid in ipairs({ "", false, 1, {}, secret }) do
            state.guid = guid
            equal(RPG.TargetSocial()["recent-group"], nil)
        end
        state.guid = nil
        equal(RPG.TargetSocial()["recent-group"], nil)
        state.guid = "Player-Social"
        local playerAPI, guildAPI, guidAPI = UnitIsPlayer, UnitIsInMyGuild, UnitGUID
        UnitGUID = function() error("identity restricted") end
        equal(RPG.TargetSocial().guild, true)
        equal(RPG.TargetSocial()["recent-group"], nil)
        UnitGUID = guidAPI
        UnitIsInMyGuild = function() return secret end
        local social = RPG.TargetSocial()
        equal(social.guild, false)
        equal(social["recent-group"], true)
        UnitIsInMyGuild = function() error("guild data unavailable") end
        equal(RPG.TargetSocial()["recent-group"], true)
        UnitIsInMyGuild = nil
        equal(RPG.TargetSocial()["recent-group"], true)
        UnitIsInMyGuild = guildAPI
        UnitIsPlayer = function() return secret end
        equal(next(RPG.TargetSocial()), nil)
        UnitIsPlayer = function() error("target data unavailable") end
        equal(next(RPG.TargetSocial()), nil)
        UnitIsPlayer = nil
        equal(next(RPG.TargetSocial()), nil)
        UnitIsPlayer = playerAPI
    end)
end)

test("social announcements and slash previews react to target and cache changes while retaining expanded history", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook(nil, "Social", 100, table.concat({
        "[target=humanoid] [reaction=friendly] [social=guild] Guildmate, {target}!",
        "[social=recent-group] Together again, {target}!",
    }, "\n")))
    local oldName, oldType, oldReaction = UnitName, UnitCreatureType, UnitReaction
    UnitName = function() return "Mr", "Corpse" end
    UnitCreatureType = function() return "Humanoid", 7 end
    UnitReaction = function() return 5 end
    withSocialAPI(function(state)
        local sendCount = #sends
        state.guild = true
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Social") end)
        equal(sends[#sends][1], "Guildmate, Mr Corpse!")
        state.guid, state.guild = "Player-Recent", false
        state.recent[state.guid] = true
        echoSay("Guildmate, Mr Corpse!", "Player-Test")
        equal(RPG.character.lastSay.phrase, "Guildmate, Mr Corpse!")
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("say Social") end)
        equal(sends[#sends][1], "Together again, Mr Corpse!")
        equal(#sends, sendCount + 2)
        local last, attempt = RPG.character.lastSay, RPG.character.lastAttemptAt
        RPG.db.books.Social.chance = 0
        withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("preview Social") end)
        assert(messages[#messages]:find("Preview (chance ignored): Together again, Mr Corpse!", 1, true))
        state.ready = false
        withRandom(function() error("unavailable social data must not select a preview") end,
            function() RPG.HandleCommand("preview Social") end)
        assert(messages[#messages]:find("No phrases match the current target", 1, true))
        RPG.db.books.Social.chance = 100
        withRandom(function(size) assert(not size); return 0 end, function() RPG.HandleCommand("say Social") end)
        equal(#sends, sendCount + 2)
        equal(RPG.character.lastSay, last)
        equal(RPG.character.lastAttemptAt, attempt)
        state.ready, state.guild = true, true
        withRandom(function(size) equal(size, 2); return 1 end, function() RPG.HandleCommand("preview Social") end)
        assert(messages[#messages]:find("Guildmate, Mr Corpse!", 1, true))
    end)
    UnitName, UnitCreatureType, UnitReaction = oldName, oldType, oldReaction
end)

test("social mismatches in always active character books never send or fall back and still respect location suppression", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Social", 0, "[social=recent-group] Welcome back", 30, "character", true))
    assert(RPG.SaveBook(nil, "Social", 100, "Global fallback", 0, "global"))
    withSocialAPI(function(state)
        local sendCount = #sends
        withRandom(function() error("always active social mismatches must not draw") end,
            function() RPG.HandleCommand("say Social") end)
        equal(#sends, sendCount)
        equal(RPG.character.lastAttemptAt, nil)
        equal(RPG.character.lastSay, nil)
        equal(RPG.CooldownRemaining("Social", GetServerTime(), now, "character"), 0)
        state.recent[state.guid] = true
        echoOnSend = true
        withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("say Social") end)
        equal(sends[#sends][1], "Welcome back")
        equal(RPG.character.lastSay.phrase, "Welcome back")
        local last, attempt = RPG.character.lastSay, RPG.character.lastAttemptAt
        state.ready = false
        withRandom(function() error("always active still requires loaded recent allies") end,
            function() RPG.HandleCommand("say Social") end)
        equal(RPG.character.lastSay, last)
        equal(RPG.character.lastAttemptAt, attempt)
        state.ready = true
        RPG.db.disableInPvP, instanceType = true, "pvp"
        local lookups = state.lookups
        withRandom(function() error("PvP suppression must not draw") end, function() RPG.HandleCommand("say Social") end)
        equal(state.lookups, lookups)
        equal(#sends, sendCount + 1)
    end)
    instanceType, echoOnSend = "none", false
end)

test("weather tags normalize, reject invalid restrictions and preserve legacy literals", function()
    local text = "[ INTENSITY = Medium,HEAVY,medium ][weather=Rain,Snow,rain] [reaction=Friendly] Hello"
    local phrases = assert(RPG.ParsePhrases(text))
    equal(RPG.FormatPhrases(phrases), "[reaction=friendly] [weather=rain,snow] [intensity=medium,heavy] Hello")
    local literal = { "[weather=rain] Original" }
    RPG.MigratePhrases(literal)
    equal(RPG.FormatPhrases(literal), "\\[weather=rain] Original")
    for _, tags in ipairs({
        "[weather=]", "[weather=fog]", "[weather=snow,]", "[weather=rain][Weather=snow]",
        "[intensity=]", "[intensity=high]", "[intensity=light,,heavy]", "[intensity=medium][INTENSITY=heavy]",
    }) do
        local invalid, err = RPG.ParsePhrases("Good\n\n" .. tags .. " Bad")
        equal(invalid, nil)
        assert(err:find("Line 3:", 1, true), err)
    end
    for _, bad in ipairs({ { weatherTypes = { "fog" } }, { intensities = {} }, { intensities = "heavy" } }) do
        bad.text = "Restricted"
        equal(RPG.FormatPhrases({ bad }), nil)
        equal(RPG.EligiblePhrases({ phrases = { bad } }), nil)
    end
end)

local function withWeather(run)
    local oldEnum, oldWeather, oldSecret = Enum, C_Weather, issecretvalue
    local types = { Clear = 0, Rain = 11, Snow = 12, Sandstorm = 13, Miscellaneous = 14 }
    local state = { calls = 0, info = { type = types.Rain, intensity = 0.5 } }
    Enum = { WeatherType = types }
    C_Weather = { GetCurrentWeather = function()
        state.calls = state.calls + 1
        return state.info
    end }
    local ok, err = pcall(run, state, types)
    Enum, C_Weather, issecretvalue = oldEnum, oldWeather, oldSecret
    if not ok then error(err, 0) end
end

test("weather types work without a target and a single live reading covers the whole pool", function()
    withWeather(function(state, types)
        local book = assert(RPG.BuildBook("Travel", 100, table.concat({
            "[weather=clear] Clear", "[weather=rain] Rain", "[weather=snow] Snow",
            "[weather=sandstorm] Sandstorm", "[weather=miscellaneous] Miscellaneous",
            "[intensity=medium] Medium",
        }, "\n")))
        equal(RPG.EligiblePhrases({ phrases = { "Old" } })[1], "Old")
        equal(state.calls, 0)
        local count = 0
        for name, value in pairs(types) do
            state.info.type = value
            local choices = RPG.EligiblePhrases(book)
            count = count + 1
            equal(state.calls, count)
            equal(table.concat(choices, ","), name == "Clear" and name or name .. ",Medium")
        end
    end)
end)

test("weather intensity uses thirds and excludes clear skies even at zero", function()
    withWeather(function(state, types)
        local book = assert(RPG.BuildBook("Weather", 100,
            "[intensity=light] Light\n[intensity=medium] Medium\n[intensity=heavy] Heavy"))
        for _, case in ipairs({
            { 0, "Light" }, { 0.333, "Light" }, { 1 / 3, "Medium" }, { 0.666, "Medium" },
            { 2 / 3, "Heavy" }, { 1, "Heavy" },
        }) do
            state.info.intensity = case[1]
            equal(table.concat(RPG.EligiblePhrases(book)), case[2])
        end
        state.info = { type = types.Clear, intensity = 0 }
        equal(#RPG.EligiblePhrases(book), 0)
    end)
end)

test("weather alternatives combine with target groups, name expansion and ordinary lines", function()
    withWeather(function(state, types)
        local book = assert(RPG.BuildBook("Weather", 100, "General\n"
            .. "[target=humanoid] [reaction=friendly] [social=guild] [weather=rain,snow] [intensity=medium,heavy] Hi {target}"))
        local function choices(name, guild)
            return table.concat(RPG.EligiblePhrases(book, "humanoid", name, "friendly", { guild = guild }), ",")
        end
        equal(choices("Ada", true), "General,Hi Ada")
        equal(choices(nil, true), "General")
        equal(choices("Ada", false), "General")
        state.info = { type = types.Snow, intensity = 1 }
        equal(choices("Ada", true), "General,Hi Ada")
        state.info.intensity = 0.1
        equal(choices("Ada", true), "General")
        state.info = { type = types.Sandstorm, intensity = 1 }
        equal(choices("Ada", true), "General")
    end)
end)

test("missing, secret and invalid weather data exclude only lines that need it", function()
    withWeather(function(state, types)
        local secret = {}
        issecretvalue = function(value) return rawequal(value, secret) end
        local book = assert(RPG.BuildBook("Travel", 100,
            "Plain\n[weather=clear] Clear\n[weather=rain] Rain\n[intensity=medium] Medium"))
        local function pool() return table.concat(RPG.EligiblePhrases(book), ",") end
        for _, value in ipairs({ secret, "0.5", -1, 1.1, 0/0, math.huge }) do
            state.info.intensity = value
            equal(pool(), "Plain,Rain")
        end
        state.info.intensity = nil
        equal(pool(), "Plain,Rain")
        for _, value in ipairs({ secret, false, {}, { type = secret, intensity = 0.5 }, { type = 99, intensity = 0.5 } }) do
            state.info = value
            equal(pool(), "Plain")
        end
        state.info, state.calls = nil, 0
        equal(pool(), "Plain")
        equal(state.calls, 1)
        C_Weather.GetCurrentWeather = function() error("unavailable") end
        equal(pool(), "Plain")
        C_Weather = nil
        equal(pool(), "Plain")
        C_Weather = { GetCurrentWeather = function() return { type = types.Rain, intensity = 0.5 } end }
        Enum = nil
        equal(pool(), "Plain")
    end)
end)

local function withWhisperTarget(run)
    local oldName, oldGUID, oldPlayer, oldSecret = UnitName, UnitGUID, UnitIsPlayer, issecretvalue
    local state = { first = "Traveler", surname = "Dawnfield", guid = "Player-WhisperTarget", player = true, nameReads = 0 }
    UnitName = function(unit)
        equal(unit, "target")
        state.nameReads = state.nameReads + 1
        return state.first, state.surname
    end
    UnitGUID = function(unit) return unit == "player" and "Player-Test" or state.guid end
    UnitIsPlayer = function(unit) equal(unit, "target"); return state.player end
    local ok, err = pcall(run, state)
    UnitName, UnitGUID, UnitIsPlayer, issecretvalue = oldName, oldGUID, oldPlayer, oldSecret
    if not ok then error(err, 0) end
end

test("whisper target captures a full player address independently of the spoken name", function()
    withWhisperTarget(function(state)
        local target = RPG.WhisperTarget()
        equal(target.name, "Traveler")
        equal(target.recipient, "Traveler Dawnfield")
        equal(target.guid, state.guid)
        equal(state.nameReads, 1)
        state.first, state.surname = "Mr", "Corpse"
        target = RPG.WhisperTarget()
        equal(target.name, "Mr Corpse")
        equal(target.recipient, "Mr Corpse")
    end)
end)

test("unreadable, secret and non-player whisper targets cannot send or reserve cooldowns", function()
    cooldownFixture()
    withWhisperTarget(function(state)
        local count = #sends
        local secret = setmetatable({}, {
            __tostring = function() error("do not inspect secret target identity") end,
            __concat = function() error("do not join secret target identity") end,
        })
        issecretvalue = function(value) return rawequal(value, secret) end
        local function skipped()
            withRandom(function() error("invalid recipients must skip before rolling") end, function() RPG.HandleCommand("whisper A") end)
            equal(#sends, count)
            equal(RPG.character.lastSay, nil)
            equal(RPG.character.lastAttemptAt, nil)
        end
        for _, player in ipairs({ false, 1, secret }) do state.player = player; skipped() end
        state.player = true
        for _, guid in ipairs({ "", "Creature-123", false, secret }) do state.guid = guid; skipped() end
        state.guid = "Player-WhisperTarget"
        for _, surname in ipairs({ "", "   ", "Bad\nName", false, secret }) do state.surname = surname; skipped() end
        state.surname = nil; skipped()
        state.surname = "Dawnfield"
        for _, first in ipairs({ "", "   ", "Bad\nName", false, secret }) do state.first = first; skipped() end
        state.first = "Traveler"
        UnitName = function() error("identity unavailable") end; skipped()
        UnitIsPlayer = nil; skipped()
    end)
end)

test("whisper captures the recipient before rolling and confirms its channel, text and original recipient", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook(nil, "Greetings", 100, "Hello, {target}!"))
    withWhisperTarget(function(state)
        local count = #sends
        withRandom(function(size)
            if not size then state.surname = "Someoneelse"; return 0 end
            equal(size, 1); return 1
        end, function() RPG.HandleCommand('whisper "Greetings"') end)
        equal(#sends, count + 1)
        equal(sends[#sends][1], "Hello, Traveler!")
        equal(sends[#sends][2], "WHISPER")
        equal(sends[#sends][3], "Traveler Dawnfield")
        equal(sends[#sends][4], nil)
        equal(state.nameReads, 1)
        equal(RPG.character.lastSay, nil)
        echoSay("Hello, Traveler!", "Player-Test")
        echoWhisper("Hello, Traveler!", "Traveler Someoneelse")
        eventFrame.callback(eventFrame, "CHAT_MSG_WHISPER", "Hello, Traveler!", "Traveler Dawnfield")
        equal(RPG.character.lastSay, nil)
        echoWhisper("Hello, Traveler!", "traveler dawnfield")
        local last = RPG.character.lastSay
        equal(last.channel, "WHISPER")
        equal(last.recipient, "Traveler Dawnfield")
        equal(last.phrase, "Hello, Traveler!")
        echoWhisper("Hello, Traveler!", "Traveler Dawnfield")
        equal(RPG.character.lastSay, last)
        RPG.Initialize(RPG.db, RPG.character)
        equal(RPG.character.lastSay.channel, "WHISPER")
        RPG.HandleCommand("status")
        assert(messages[#messages]:find('Last confirmed /whisper to Traveler Dawnfield: "Greetings"', 1, true))
    end)
end)

test("say and whisper pending echoes with identical text cannot confirm each other's sends", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook(nil, "Same", 100, "Same text"))
    withWhisperTarget(function()
        withRandom(function(size) return size and 1 or 0 end, function()
            RPG.HandleCommand("say Same")
            RPG.HandleCommand("whisper Same")
        end)
        echoWhisper("Same text", "Traveler Dawnfield")
        equal(RPG.character.lastSay.channel, "WHISPER")
        echoSay("Same text", "Player-Test")
        equal(RPG.character.lastSay.channel, nil) -- Legacy SAY record format stays compatible.
    end)
end)

test("synchronous whispers share cooldowns with say and scoped lookups retain character priority", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Greeting", 100, "Character hello", 30, "character"))
    assert(RPG.SaveBook(nil, "Greeting", 100, "Global hello", 0, "global"))
    withWhisperTarget(function()
        echoOnSend = true
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("whisper Greeting") end)
        equal(sends[#sends][1], "Character hello")
        equal(RPG.character.lastSay.scope, "character")
        equal(RPG.CooldownRemaining("Greeting", GetServerTime(), now, "character"), 30)
        withRandom(function() error("whispers reserve the shared wait for say too") end, function() RPG.HandleCommand("say B") end)
        now = now + 11
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand('whisper global "Greeting"') end)
        equal(sends[#sends][1], "Global hello")
        equal(RPG.character.lastSay.scope, "global")
    end)
    echoOnSend = false
end)

test("missing whisper confirmations retain the full reservation and rename or move keeps the recipient match", function()
    cooldownFixture()
    withWhisperTarget(function()
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("whisper A") end)
        now = now + 1
        assert(RPG.SaveBook("A", "Renamed", 100, "A phrase", 30))
        assert(RPG.MoveBook("Renamed", "global", "character"))
        echoWhisper("A phrase", "Traveler Dawnfield")
        equal(RPG.character.lastSay.book, "Renamed")
        equal(RPG.character.lastSay.scope, "character")
        equal(RPG.character.lastSay.recipient, "Traveler Dawnfield")
        now = now + 11
        local count = #sends
        withRandom(function() error("book cooldown continues after the shared wait") end,
            function() RPG.HandleCommand("whisper Renamed") end)
        equal(#sends, count)
        now = now + 20
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("whisper Renamed") end)
        local last = RPG.character.lastSay
        now = now + 11
        withRandom(function() error("no echo still reserves the entire book cooldown") end,
            function() RPG.HandleCommand("whisper Renamed") end)
        equal(RPG.character.lastSay, last)
    end)
end)

test("whispers apply chance and target conditions and keep previews private", function()
    cooldownFixture()
    RPG.SetGlobalCooldown(0)
    assert(RPG.SaveBook(nil, "Guild", 100, "[social=guild] Guildmate, {target}!"))
    local oldGuild = UnitIsInMyGuild
    withWhisperTarget(function()
        local count = #sends
        withRandom(function() error("zero chance must not roll") end, function() RPG.HandleCommand("whisper Never") end)
        UnitIsInMyGuild = function() return false end
        withRandom(function(size) assert(not size); return 0 end, function() RPG.HandleCommand("whisper Guild") end)
        equal(#sends, count)
        equal(RPG.character.lastAttemptAt, nil)
        UnitIsInMyGuild = function() return true end
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("whisper Guild") end)
        equal(sends[#sends][1], "Guildmate, Traveler!")
        equal(sends[#sends][2], "WHISPER")
        withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("preview Guild") end)
        equal(#sends, count + 1)
    end)
    UnitIsInMyGuild = oldGuild
end)

test("always active whispers bypass chance and timers but retain location and chat restrictions", function()
    cooldownFixture()
    assert(RPG.SaveBook(nil, "Always", 0, "Hello", 30, "global", true))
    withWhisperTarget(function(state)
        local count = #sends
        RPG.db.disableInPvP, RPG.db.disableInDungeons = true, true
        for _, location in ipairs({ "pvp", "arena", "party" }) do
            instanceType = location
            withRandom(function() error("location suppression must not roll") end, function() RPG.HandleCommand("whisper Always") end)
        end
        equal(#sends, count)
        equal(state.nameReads, 0)
        instanceType, echoOnSend = "none", true
        withRandom(function(size) equal(size, 1); return 1 end, function()
            RPG.HandleCommand("whisper Always")
            RPG.HandleCommand("whisper Always")
        end)
        equal(#sends, count + 2)
        equal(RPG.character.lastSay.channel, "WHISPER")
        withRandom(function() error("whisper success restarts the shared wait for ordinary books") end, function() RPG.HandleCommand("say B") end)
        for _, failure in ipairs({ "lockdown", "rejection" }) do
            now = now + 11
            locked, reject = failure == "lockdown", failure == "rejection"
            withRandom(function(size) equal(size, 1); return 1 end, function() RPG.HandleCommand("whisper Always") end)
            equal(#sends, count + 2)
        end
    end)
    locked, reject, echoOnSend, instanceType = false, false, false, "none"
end)

test("secret whisper confirmations do not inspect payloads or invent successful history", function()
    cooldownFixture()
    withWhisperTarget(function()
        withRandom(function(size) return size and 1 or 0 end, function() RPG.HandleCommand("whisper A") end)
        local secret = setmetatable({}, { __tostring = function() error("do not inspect secret whisper data") end })
        issecretvalue = function(value) return rawequal(value, secret) end
        echoWhisper(secret, "Traveler Dawnfield")
        echoWhisper("A phrase", secret)
        equal(RPG.character.lastSay, nil)
        echoWhisper("A phrase", "Traveler Dawnfield")
        equal(RPG.character.lastSay.channel, "WHISPER")
    end)
end)

print(passed .. " tests passed.")
