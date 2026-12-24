local RPG = {}
for _, file in ipairs({ "Core", "Phrases", "Editor" }) do assert(loadfile("RPG/" .. file .. ".lua"))("RPG", RPG) end
local passed = 0
local function test(name, run)
    local ok, err = pcall(run)
    if not ok then io.stderr:write(name .. ": " .. tostring(err) .. "\n"); os.exit(1) end
    passed = passed + 1
    print("PASS " .. name)
end
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

test("external tagged lists import unchanged without requiring book settings", function()
    local source = "Hello, {target}!\n[target=undead,demon] [reaction=friendly,neutral] [social=guild,recent-group] Méchant 100%!\n\\[whispers] Hello\n\\\\path"
    local result = assert(RPG.ImportPhrasebook("\239\187\191" .. source:gsub("\n", "\r\n")))
    equal(result.name, nil)
    equal(RPG.ExportPhrasebook("", result, false), source)
    equal(result.phrases[3].text, "[whispers] Hello")
    equal(result.phrases[4].text, "\\path")
end)

test("whole-book transfer round trips every setting and all conditions", function()
    local text = "[target=humanoid] [reaction=friendly] [social=guild,recent-group] [weather=rain,snow] [intensity=light,medium] Good to see you, {target}!"
    local book = assert(RPG.BuildBook("Greetings: dawn", "1.25%", text, 12.5, true))
    local exported = assert(RPG.ExportPhrasebook(" Greetings: dawn ", book, true))
    equal(exported, "# RPG Phrasebook 1\nname: Greetings: dawn\nchance: 1.25\ncooldown: 12.5\nalways-active: true\n\n" .. text)
    local result = assert(RPG.ImportPhrasebook(exported))
    equal(result.name, "Greetings: dawn")
    equal(result.chance, 1.25)
    equal(result.cooldownSeconds, 12.5)
    equal(result.alwaysActive, true)
    equal(RPG.ExportPhrasebook(result.name, result, true), exported)
    equal(assert(RPG.ImportPhrasebook("\n \n" .. exported)).name, "Greetings: dawn")
    book.alwaysActive = false
    equal(assert(RPG.ImportPhrasebook(assert(RPG.ExportPhrasebook("Off", book, true)))).alwaysActive, false)
end)

test("duplicate names use the first free number in the chosen scope ignoring capitalization", function()
    RPG.Initialize({ books = {} }, {})
    for _, name in ipairs({ "Hello", "hello (1)", "Hello (3)" }) do
        assert(RPG.SaveBook(nil, name, 5, "Existing", 0, "global"))
    end
    equal(RPG.UniquePhrasebookName("Hello", "global"), "Hello (2)")
    assert(RPG.SaveBook(nil, "Hello (2)", 5, "Existing", 0, "global"))
    equal(RPG.UniquePhrasebookName("Hello", "global"), "Hello (4)")
    equal(RPG.UniquePhrasebookName("Hello", "character"), "Hello")
    equal(RPG.UniquePhrasebookName("New name", "global"), "New name")
    equal(RPG.UniquePhrasebookName("Hello (1)", "global"), "Hello (1) (1)")
end)

test("numbered names fit the byte limit without splitting Unicode as suffixes grow", function()
    for _, example in ipairs({
        { string.rep("A", 64), string.rep("A", 60), string.rep("A", 59) },
        { string.rep("é", 32), string.rep("é", 30), string.rep("é", 29) },
        { string.rep("界", 21) .. "x", string.rep("界", 20), string.rep("界", 19) },
        { string.rep("💫", 16), string.rep("💫", 15), string.rep("💫", 14) },
    }) do
        RPG.Initialize({ books = {} }, {})
        assert(RPG.SaveBook(nil, example[1], 5, "Existing", 0, "global"))
        equal(RPG.UniquePhrasebookName(example[1], "global"), example[2] .. " (1)")
        for number = 1, 9 do
            assert(RPG.SaveBook(nil, example[2] .. " (" .. number .. ")", 5, "Existing", 0, "global"))
        end
        local name = RPG.UniquePhrasebookName(example[1], "global")
        equal(name, example[3] .. " (10)")
        assert(#name <= 64)
        assert(RPG.SaveBook(nil, name, 5, "New import", 0, "global"))
    end
end)

test("invalid transfers reject unknown versions, malformed metadata and invalid phrases without evaluating text", function()
    local valid = "# RPG Phrasebook 1\nname: Test\nchance: 100\ncooldown: 0\nalways-active: false\n\nHello"
    for _, source in ipairs({
        valid:gsub("Phrasebook 1", "Phrasebook 2"), valid:gsub("\n\n", "\n"),
        valid:gsub("name: Test\n", ""), valid:gsub("name: Test", "name: Test\nname: Again"),
        valid:gsub("name: Test", "script: Test"), valid:gsub("chance: 100", "chance: 101"),
        valid:gsub("cooldown: 0", "cooldown: -1"), valid:gsub("false", "maybe"),
        valid:gsub("name: Test", "name: Bad|Name"), valid:gsub("Hello", "[social=unknown] Hello"),
        valid:gsub("Hello", ""),
    }) do
        local result, err = RPG.ImportPhrasebook(source)
        equal(result, nil)
        assert(type(err) == "string" and #err > 0)
    end
    local result = assert(RPG.ImportPhrasebook('os.execute("something")'))
    equal(result.phrases[1].text, 'os.execute("something")')
end)

test("weather trigger metadata is optional, strictly boolean and round trips through both scopes", function()
    local legacy = "# RPG Phrasebook 1\nname: Travel\nchance: 100\ncooldown: 30\nalways-active: false\n\n[weather=rain] Rain"
    local book = assert(RPG.ImportPhrasebook(legacy))
    equal(book.weatherChange, false)
    equal(RPG.ExportPhrasebook("Travel", book, true), legacy)
    local enabled = legacy:gsub("\n\n", "\nweather-change: true\n\n")
    book = assert(RPG.ImportPhrasebook(enabled))
    equal(book.weatherChange, true)
    equal(RPG.ExportPhrasebook("Travel", book, true), enabled)
    equal(RPG.ExportPhrasebook("Travel", book, false), "[weather=rain] Rain")
    for _, bad in ipairs({ "yes", "1", "", "true\nweather-change: false" }) do
        equal(RPG.ImportPhrasebook((enabled:gsub("true", bad))), nil)
    end
    equal(RPG.ImportPhrasebook((enabled:gsub("true", "false"))).weatherChange, false)
    equal(RPG.BuildBook("Bad", 100, "Hello", 0, false, { weatherChange = "true" }), nil)
    RPG.Initialize({ books = { Travel = book, Old = { phrases = {}, weatherChange = "true" } } }, {})
    equal(RPG.db.books.Old.weatherChange, false)
    assert(RPG.SaveBook("Travel", "Road", 50, nil, 60))
    assert(RPG.MoveBook("Road", "global", "character"))
    RPG.Initialize(RPG.db, RPG.character)
    equal(RPG.character.books.Road.weatherChange, true)
end)

test("whole-book validation reports physical input line numbers", function()
    local source = "# RPG Phrasebook 1\nname: Test\nchance: 100\ncooldown: 0\nalways-active: false\n\nGood\n\n[social=typo] Bad"
    local result, err = RPG.ImportPhrasebook(source)
    equal(result, nil)
    assert(err:find("Line 9:", 1, true), err)
    result, err = RPG.ImportPhrasebook("\n\n" .. source)
    equal(result, nil)
    assert(err:find("Line 11:", 1, true), err)
    result, err = RPG.ImportPhrasebook("Good\n\n[target=typo] Bad")
    equal(result, nil)
    assert(err:find("Line 3:", 1, true), err)
end)

test("phrase dialog copies isolate every condition and preserve literal text", function()
    local original = assert(RPG.ParsePhrases("[target=undead] [reaction=friendly] [social=guild] \\[quiet] Hello"))
    local copy = RPG.CopyPhrases(original)
    copy[1].text, copy[1].targetTypes[1], copy[1].reactions[1], copy[1].social[1] = "Changed", "demon", "hostile", "recent-group"
    equal(original[1].text, "[quiet] Hello")
    equal(original[1].targetTypes[1], "undead")
    equal(original[1].reactions[1], "friendly")
    equal(original[1].social[1], "guild")
    equal(RPG.CopyPhrases({ "Old literal" })[1].text, "Old literal")
end)

test("structured spoken text stays literal and validates before export", function()
    local phrases = { { text = "  [social=guild] literal text  " } }
    equal(RPG.EditorPhraseText(phrases), "\\[social=guild] literal text")
    equal(phrases[1].text, "  [social=guild] literal text  ")
    equal(RPG.EditorPhraseText({}), nil)
    equal(RPG.EditorPhraseText({ { text = " " } }), nil)
    equal(RPG.EditorPhraseText({ { text = "Two\nlines" } }), nil)
    equal(RPG.EditorPhraseText({ { text = "Bad conditions", social = "guild" } }), nil)
    equal(RPG.EditorPhraseText({ { text = string.rep("é", 128) } }), nil)
    equal(#assert(RPG.EditorPhraseText({ { text = string.rep("é", 127) .. "!" } })), 255)
    equal(RPG.ExportPhrasebook("", { phrases = { { text = "Hello" } } }, true), nil)
    equal(RPG.ExportPhrasebook("", { phrases = { { text = "Hello" } } }, false), "Hello")
end)

test("a thousand externally generated phrases survive whole-book and plain-list round trips", function()
    local lines = {}
    for index = 1, 1000 do lines[index] = "[social=guild,recent-group] Phrase " .. index .. ", {target}!" end
    local source = table.concat(lines, "\n")
    local book = assert(RPG.BuildBook("Generated", 5, source, 0, false))
    local result = assert(RPG.ImportPhrasebook(assert(RPG.ExportPhrasebook("Generated", book, true))))
    equal(#result.phrases, 1000)
    equal(RPG.ExportPhrasebook(result.name, result, false), source)
    equal(#assert(RPG.ImportPhrasebook(source)).phrases, 1000)
end)

test("social settings round trip without changing legacy whole-book exports", function()
    for _, mode in ipairs({ "auto", "prompt", "ignore" }) do
        local book = assert(RPG.BuildBook("Response", 100, "Hello, {target}!", 10, false,
            { category = "thanks", respondsTo = "greeting", replyMode = mode }))
        local exported = assert(RPG.ExportPhrasebook("Response", book, true))
        assert(exported:find("category: thanks\nresponds-to: greeting\nreply-mode: " .. mode, 1, true))
        local imported = assert(RPG.ImportPhrasebook(exported))
        equal(imported.category, "thanks"); equal(imported.respondsTo, "greeting"); equal(imported.replyMode, mode)
        equal(RPG.ExportPhrasebook(imported.name, imported, true), exported)
    end
    local legacy = "# RPG Phrasebook 1\nname: Old\nchance: 100\ncooldown: 0\nalways-active: false\n\nHello"
    local imported = assert(RPG.ImportPhrasebook(legacy))
    equal(imported.category, "none"); equal(imported.respondsTo, "none"); equal(imported.replyMode, "ignore")
    equal(RPG.ExportPhrasebook(imported.name, imported, true), legacy)
    for _, metadata in ipairs({ "category: unknown", "responds-to: greetings", "reply-mode: always",
        "category: greeting\ncategory: thanks" }) do
        equal(RPG.ImportPhrasebook(legacy:gsub("\n\n", "\n" .. metadata .. "\n\n")), nil)
    end
end)

print(passed .. " editor tests passed.")
