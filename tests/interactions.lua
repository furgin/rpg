local passed = 0
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function test(name, run)
    local ok, err = pcall(run)
    if not ok then io.stderr:write(name .. ": " .. tostring(err) .. "\n"); os.exit(1) end
    passed = passed + 1
    print("PASS " .. name)
end

local function fixture(options)
    options = options or {}
    local state = { now = 100, sent = {}, speech = {}, messages = {}, timers = {}, prompts = {},
        target = { first = "Borin", surname = "Stone", guid = "Player-Borin", player = true }, draws = 0 }
    local RPG = {}
    for _, file in ipairs({ "Core", "Phrases", "Editor", "Version", "Interactions" }) do
        assert(loadfile("RPG/" .. file .. ".lua"))("RPG", RPG)
    end
    state.RPG = RPG
    RPG.CommsDebug = options.debug == true
    GetTime = function() return state.now end
    GetServerTime = function() return 1000000 + math.floor(state.now) end
    UnitGUID = function(unit) return unit == "player" and "Player-Self" or state.target.guid end
    UnitName = function(unit)
        if unit == "player" then return "My", "Character" end
        return state.target.first, state.target.surname
    end
    UnitIsPlayer = function() return state.target.player end
    UnitCreatureType = function() return "Humanoid", 7 end
    UnitReaction = function() return 5 end
    UnitIsInMyGuild = function() return true end
    issecretvalue = function(value) return value == state.secret end
    IsInInstance = function() return state.instance ~= nil, state.instance end
    C_PvP = { IsBattleground = function() return state.instance == "pvp" end, IsArena = function() return false end }
    C_RecentAllies = nil
    math.random = function(limit)
        state.draws = state.draws + 1
        if limit then return state.pick or 1 end
        return state.roll or 0.5
    end
    C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return options.registration or 0 end,
        InChatMessagingLockdown = function() return state.locked end,
        SendAddonMessage = function(prefix, text, channel, recipient)
            if state.rejectAddon then error("Addon chat blocked") end
            state.sent[#state.sent + 1] = { prefix = prefix, text = text, channel = channel, recipient = recipient }
            if state.loopbackAddon and recipient == "My Character" and (state.addonResult or 0) == 0 then
                state:emit("CHAT_MSG_ADDON", prefix, text, channel, "My Character-Realm")
            end
            return state.addonResult or 0
        end,
        SendChatMessage = function(text, channel, _, recipient)
            if state.rejectSpeech then error("Speech blocked") end
            state.speech[#state.speech + 1] = { text = text, channel = channel, recipient = recipient }
            if state.echoOnSend then state:echo(text, channel, recipient) end
        end,
    }
    Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3 } }
    Enum.WeatherType = { Clear = 0, Rain = 1, Snow = 2 }
    state.weatherReads = 0
    C_Weather = { GetCurrentWeather = function()
        state.weatherReads = state.weatherReads + 1
        return state.weather
    end }
    C_Timer = { NewTimer = function(delay, callback)
        local timer = { at = state.now + delay, callback = callback }
        state.timers[#state.timers + 1] = timer
        return timer
    end }
    C_AddOns = { GetAddOnMetadata = function() return "test-version" end }
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) state.messages[#state.messages + 1] = text end }
    SlashCmdList = {}
    state.macroCalls = 0
    SecureCmdOptionParse = function()
        state.macroCalls = state.macroCalls + 1
        return state.resolved, state.unit
    end
    RPGPhrasebooksDB, RPGPhrasebooksCharacterDB = { books = {} }, {}
    CreateFrame = function()
        local frame = { events = {} }
        function frame:RegisterEvent(event)
            if event == "WEATHER_CHANGED" and options.noWeatherEvent then error("Unknown event") end
            self.events[event] = true
        end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:SetScript(_, callback) self.callback = callback end
        state.frame = frame
        return frame
    end
    RPG.ShowReplyPrompt = function(request)
        state.prompt = request
        state.prompts[#state.prompts + 1] = request or false
    end
    function state:emit(event, ...)
        self.frame.callback(self.frame, event, ...)
    end
    function state:changeWeather(kind, intensity)
        self.weather = kind and { type = kind, intensity = intensity } or nil
        assert(self.frame.events.WEATHER_CHANGED)
        self:emit("WEATHER_CHANGED")
    end
    function state:echo(text, channel, recipient, guid)
        if channel == "WHISPER" then self:emit("CHAT_MSG_WHISPER_INFORM", text, recipient)
        else
            local unpackValues = unpack or table.unpack
            self:emit("CHAT_MSG_SAY", unpackValues({ [1] = text, [12] = guid or "Player-Self" }, 1, 12))
        end
    end
    function state:receive(id, category, delivery, sender)
        self:emit("CHAT_MSG_ADDON", "RPGSocial", "I1|1000-" .. (id or 1) .. "|" .. (category or "greeting")
            .. "|" .. (delivery or "SAY"), "WHISPER", sender or "Borin Stone-Realm")
    end
    function state:advance(seconds)
        self.now = self.now + seconds
        for _, timer in ipairs(self.timers) do
            if not timer.done and timer.at <= self.now then timer.done = true; timer.callback() end
        end
    end
    function state:save(name, text, settings)
        settings = settings or {}
        return assert(RPG.SaveBook(nil, name, settings.chance or 100, text or "Hello, {target}!",
            settings.cooldown or 0, settings.scope or "global", settings.alwaysActive or false, settings))
    end
    function state:responder(mode, settings)
        settings = settings or {}
        settings.replyMode, settings.respondsTo = mode or "prompt", "greeting"
        return self:save("Response", "Hello, {target}!\nWell met, {target}!", settings)
    end
    function state:logged(fragment)
        for _, message in ipairs(self.messages) do if message:find(fragment, 1, true) then return true end end
        return false
    end
    assert(loadfile("RPG/RPG.lua"))("RPG", RPG)
    state:emit("ADDON_LOADED", "RPG")
    return state
end

test("old books default to no category and Ignore while social settings survive edits, moves and reload", function()
    local state = fixture()
    local RPG = state.RPG
    RPG.Initialize({ books = { Old = { chance = 100, phrases = { "Hello" } } } }, {})
    equal(RPG.db.books.Old.category, "none"); equal(RPG.db.books.Old.replyMode, "ignore")
    equal(RPG.db.version, 6)
    state:save("Social", "Hello", { category = "greeting", respondsTo = "greeting", replyMode = "auto" })
    assert(RPG.SaveBook("Social", "Renamed", 50, "Updated", nil, "global"))
    equal(RPG.db.books.Renamed.replyMode, "auto")
    assert(RPG.MoveBook("Renamed", "global", "character"))
    RPG.Initialize(RPG.db, RPG.character)
    equal(RPG.character.books.Renamed.category, "greeting")
    equal(RPG.character.books.Renamed.respondsTo, "greeting")
    equal(RPG.character.books.Renamed.replyMode, "auto")
    for _, settings in ipairs({ { category = "unknown" }, { respondsTo = "greetings" }, { replyMode = "yes" }, { category = false } }) do
        equal(RPG.SaveBook("Renamed", "Invalid", 100, "Bad", 0, "character", false, settings), nil)
        assert(RPG.character.books.Renamed)
    end
end)

test("unmatched and blank macro results have no effects even with debug and social replies enabled", function()
    local state = fixture({ debug = true })
    local RPG = state.RPG
    RPG.db.debugRolls = true
    RPG.SetGlobalCooldown(10)
    state:save("Greeting", "Hello", { category = "greeting", cooldown = 30 })
    state:responder("auto")
    state.echoOnSend, state.loopbackAddon = true, true
    local messages, timers = #state.messages, #state.timers
    RPG.HandleCommand = function() error("no command should reach the handler") end
    RPG.ToggleUI = function() error("no editor should open") end
    local function unmatched(result)
        state.resolved, state.unit = result, "mouseover"
        equal(SlashCmdList.RPGPHRASEBOOKS('[combat,pet:bear] say "Greeting"'), nil)
    end
    unmatched(nil)
    unmatched("")
    unmatched("   \t ")
    equal(state.macroCalls, 3)
    equal(#state.messages, messages); equal(#state.timers, timers)
    equal(state.draws, 0); equal(#state.speech, 0); equal(#state.sent, 0); equal(#state.prompts, 0)
    equal(RPG.character.lastSay, nil); equal(RPG.character.lastAttemptAt, nil)
    equal(RPG.character.lastAttemptByBook.Greeting, nil); equal(RPG.session.lastAttemptAt, nil)

    RPG.RecordAttempt("Greeting", GetServerTime(), GetTime(), "global")
    state:advance(2)
    unmatched(nil)
    equal(RPG.CooldownRemaining(nil, GetServerTime(), GetTime()), 8)
    equal(RPG.CooldownRemaining("Greeting", GetServerTime(), GetTime(), "global"), 28)
end)

test("conditional say, whisper and preview use the chosen scope and the selected target", function()
    local state = fixture()
    state:save("My Greeting", "Global hello")
    state:save("My Greeting", "[reaction=friendly] Hello, {target}!", { scope = "character", category = "greeting" })
    state.echoOnSend = true
    local whisper, say = 'whisper character "My Greeting"', 'say global "My Greeting"'
    local macro = '[@mouseover,help,mod:shift] ' .. whisper .. '; ' .. say
    state.resolved, state.unit = whisper, "mouseover"
    equal(SlashCmdList.RPGPHRASEBOOKS(macro), "sent")
    equal(state.speech[1].channel, "WHISPER"); equal(state.speech[1].recipient, "Borin Stone")
    equal(state.speech[1].text, "Hello, Borin!")
    equal(#state.sent, 1); equal(state.sent[1].recipient, "Borin Stone")
    state.resolved, state.unit = say, nil
    equal(SlashCmdList.RPGPHRASEBOOKS(macro), "sent")
    equal(state.speech[2].channel, "SAY"); equal(state.speech[2].text, "Global hello")
    state.resolved = 'preview "My Greeting"'
    SlashCmdList.RPGPHRASEBOOKS('[help] preview "My Greeting"')
    assert(state:logged("Preview (chance ignored): Hello, Borin!"))
    state.resolved, state.unit = whisper, "mouseover"
    UnitReaction = function() return 2 end
    equal(SlashCmdList.RPGPHRASEBOOKS(macro), "nomatch")
    equal(#state.speech, 2); equal(#state.sent, 1)
end)

test("a matched command keeps chance, cooldowns, Always active and suppression without retrying a fallback", function()
    local state = fixture()
    state:save("Battle", "Charge!", { chance = 25, cooldown = 30 })
    state:save("Normal", "Fallback")
    state:save("Always", "Now!", { chance = 0, alwaysActive = true })
    state.RPG.SetGlobalCooldown(10)
    state.echoOnSend = true
    local macro = '[combat] say "Battle"; say "Normal"'
    state.resolved, state.roll = 'say "Battle"', 0.25
    equal(SlashCmdList.RPGPHRASEBOOKS(macro), "miss")
    equal(state.draws, 1); equal(#state.speech, 0); equal(state.RPG.character.lastAttemptAt, nil)
    state.roll = 0.1
    equal(SlashCmdList.RPGPHRASEBOOKS(macro), "sent")
    equal(state.speech[1].text, "Charge!")
    state.resolved = 'say "Normal"'
    equal(SlashCmdList.RPGPHRASEBOOKS(macro), "cooldown")
    state:advance(11)
    state.resolved = 'say "Battle"'
    equal(SlashCmdList.RPGPHRASEBOOKS(macro), "cooldown")
    equal(state.draws, 3); equal(#state.speech, 1)
    state.resolved = 'say "Always"'
    local active = '[mod:shift] say "Always"'
    equal(SlashCmdList.RPGPHRASEBOOKS(active), "sent")
    state.instance, state.RPG.db.disableInPvP = "pvp", true
    equal(SlashCmdList.RPGPHRASEBOOKS(active), "suppressed")
    equal(state.draws, 4); equal(#state.speech, 2)
end)

test("a confirmed greeting sends one hidden notification to the originally selected player", function()
    local state = fixture()
    state:save("Greeting", "Hello, {target}!", { category = "greeting" })
    state.RPG.HandleCommand('say "Greeting"')
    equal(state.speech[1].text, "Hello, Borin!"); equal(#state.sent, 0)
    state.target.first, state.target.surname = "Other", "Person"
    state:echo("Hello, Borin!", "SAY", nil, "Player-Stranger")
    equal(#state.sent, 0)
    state:echo("Hello, Borin!", "SAY")
    equal(#state.sent, 1)
    equal(state.sent[1].recipient, "Borin Stone")
    equal(state.sent[1].prefix, "RPGSocial"); equal(state.sent[1].channel, "WHISPER")
    assert(state.sent[1].text:match("^I1|%d+%-%d+|greeting|SAY$"))
    state:echo("Hello, Borin!", "SAY"); equal(#state.sent, 1)
end)

test("whisper greetings keep their original address and use delivery confirmation", function()
    local state = fixture()
    state:save("Greeting", nil, { category = "goodbye" })
    state.RPG.HandleCommand('whisper "Greeting"')
    equal(state.speech[1].recipient, "Borin Stone")
    state:echo(state.speech[1].text, "WHISPER", "Wrong Person"); equal(#state.sent, 0)
    state:echo(state.speech[1].text, "WHISPER", "Borin Stone")
    equal(#state.sent, 1); assert(state.sent[1].text:match("|goodbye|WHISPER$"))
end)

test("outgoing notifications are limited independently of speech and addon failures are not retried", function()
    local state = fixture()
    state:save("Greeting", "Hello", { category = "greeting", alwaysActive = true })
    state.echoOnSend = true
    for _ = 1, 10 do state.RPG.HandleCommand('say "Greeting"') end
    equal(#state.speech, 10); equal(#state.sent, 1)
    state:advance(5); state.RPG.HandleCommand('say "Greeting"'); equal(#state.sent, 2)
    state.target.first, state.target.surname, state.target.guid = "Other", "Person", "Player-Other"
    state.RPG.HandleCommand('say "Greeting"'); equal(#state.sent, 2)
    state:advance(1); state.RPG.HandleCommand('say "Greeting"'); equal(#state.sent, 3)
    state:advance(5); state.rejectAddon = true
    equal(state.RPG.HandleCommand('say "Greeting"'), "sent")
    state:advance(30); equal(#state.sent, 3)
end)

test("previews, missed rolls, NPCs and rejected or unconfirmed chat never notify another player", function()
    local state = fixture()
    state:save("Greeting", "Hello", { category = "greeting" })
    state.RPG.HandleCommand('preview "Greeting"'); equal(#state.sent, 0)
    state.RPG.db.books.Greeting.chance = 0
    state.RPG.HandleCommand('say "Greeting"'); equal(#state.speech, 0)
    state.RPG.db.books.Greeting.chance = 100
    state.target.player = false; state.echoOnSend = true
    state.RPG.HandleCommand('say "Greeting"'); equal(#state.sent, 0)
    state.target.player = true; state.rejectSpeech = true
    state.RPG.HandleCommand('say "Greeting"'); equal(#state.sent, 0)
    state.rejectSpeech, state.echoOnSend = false, false
    state.RPG.HandleCommand('say "Greeting"'); equal(#state.sent, 0)
end)

test("Prompt presents all eligible lines and sends the selected reply to the captured sender", function()
    local state = fixture()
    state:responder("prompt")
    state:receive(1, "greeting", "WHISPER")
    local request = assert(state.prompt)
    equal(#state.speech, 0); equal(#request.choices, 2)
    equal(request.choices[2], "Well met, Borin!")
    equal(state.RPG.character.lastSay, nil)
    local draws = state.draws
    state.target.first, state.target.surname = "Different", "Player"
    state.echoOnSend = true
    equal(state.RPG.interactions:Reply(request, request.choices[2]), "sent")
    equal(state.draws, draws)
    equal(state.speech[1].text, "Well met, Borin!")
    equal(state.speech[1].channel, "WHISPER")
    equal(state.speech[1].recipient, "Borin Stone-Realm")
    equal(state.RPG.character.lastSay.recipient, "Borin Stone-Realm")
    equal(state.prompt, nil); equal(#state.sent, 0)
    state.RPG.interactions:Reply(request, request.choices[1]); equal(#state.speech, 1)
end)

test("Auto picks one line, records cooldowns and never triggers another category notification", function()
    local state = fixture()
    state:responder("auto", { category = "greeting", cooldown = 30 })
    state.pick, state.echoOnSend = 2, true
    state:receive()
    equal(#state.speech, 1); equal(state.speech[1].text, "Well met, Borin!")
    equal(state.speech[1].channel, "SAY")
    equal(state.RPG.character.lastSay.book, "Response")
    equal(state.RPG.CooldownRemaining("Response", GetServerTime(), GetTime()), 30)
    equal(state.prompt, nil); equal(#state.sent, 0)
end)

test("blocked Auto replies fall back to a prompt without an automatic retry or cooldown reservation", function()
    for _, failure in ipairs({ "rejectSpeech", "locked" }) do
        local state = fixture()
        state:responder("auto", { cooldown = 30 })
        state[failure] = true
        state:receive()
        local request = assert(state.prompt)
        equal(#state.speech, 0); equal(state.RPG.character.lastAttemptAt, nil)
        state:advance(10); equal(#state.speech, 0)
        state[failure], state.echoOnSend = false, true
        state.RPG.interactions:Reply(request, request.choices[1])
        equal(#state.speech, 1); equal(state.RPG.character.lastSay.book, "Response")
    end
end)

test("an accepted Auto send without a chat echo reserves cooldown and never retries or opens a prompt", function()
    local state = fixture()
    state:responder("auto", { cooldown = 30 })
    state:receive()
    equal(#state.speech, 1); equal(state.RPG.character.lastSay, nil)
    assert(state.RPG.character.lastAttemptAt)
    state:advance(60)
    equal(#state.speech, 1); equal(state.prompt, nil)
end)

test("Ignore and unmatched categories do nothing", function()
    local state = fixture()
    state:responder("ignore")
    local notices = #state.messages
    state:receive(); equal(#state.messages, notices); equal(state.prompt, nil); equal(#state.speech, 0)
    state.RPG.db.books.Response.replyMode = "auto"
    state:advance(6); state:receive(2, "thanks")
    equal(#state.messages, notices); equal(#state.speech, 0)
end)

test("each supported category matches its response book and has a readable private notice", function()
    for _, category in ipairs({ "greeting", "goodbye", "thanks", "congratulations" }) do
        local state = fixture()
        state:save("Response", "A reply", { respondsTo = category, replyMode = "prompt" })
        state:receive(1, category)
        equal(assert(state.prompt).category, category)
        local article = (category == "thanks" or category == "congratulations") and "" or "a "
        equal(state.messages[#state.messages], "|cffbb88ffRPG:|r Borin Stone-Realm sent you " .. article .. category .. ".")
    end
end)

test("malformed, secret and unrelated messages are ignored safely", function()
    local state = fixture()
    state:responder("auto")
    local cases = {
        { "Other", "I1|1000-1|greeting|SAY", "WHISPER", "Peer Name" },
        { "RPGSocial", "I1|1000-1|greeting|SAY", "GUILD", "Peer Name" },
        { "RPGSocial", "I2|1000-1|greeting|SAY", "WHISPER", "Peer Name" },
        { "RPGSocial", "I1|1000-1|unknown|SAY", "WHISPER", "Peer Name" },
        { "RPGSocial", "I1|1000-1|greeting|YELL", "WHISPER", "Peer Name" },
        { "RPGSocial", "I1|1000-1|greeting|SAY", "WHISPER", "|Hbad" },
    }
    local unpackValues = unpack or table.unpack
    for _, values in ipairs(cases) do state:emit("CHAT_MSG_ADDON", unpackValues(values)) end
    state.secret = {}
    for position = 1, 4 do
        local values = { "RPGSocial", "I1|1000-1|greeting|SAY", "WHISPER", "Peer Name" }
        values[position] = state.secret
        state:emit("CHAT_MSG_ADDON", unpackValues(values))
    end
    equal(#state.speech, 0); equal(#state.prompts, 0)
end)

test("a conditional self greeting produces one automatic reply without re-evaluating the macro", function()
    local state = fixture()
    state:save("Greeting", "Greetings!", { category = "greeting" })
    state:responder("auto", { category = "greeting" })
    state.target = { first = "My", surname = "Character", guid = "Player-Self", player = true }
    state.echoOnSend, state.loopbackAddon = true, true
    state.resolved = 'say "Greeting"'
    SlashCmdList.RPGPHRASEBOOKS('[help] say "Greeting"')
    equal(state.macroCalls, 1)
    equal(#state.sent, 1); equal(state.sent[1].recipient, "My Character")
    equal(#state.speech, 2); equal(state.speech[2].text, "Hello, My!")
    equal(state.RPG.character.lastSay.book, "Response")
    state:advance(60); equal(#state.sent, 1); equal(#state.speech, 2)
end)

test("the saved debug checkbox logs hidden packets in both directions and response decisions", function()
    local state = fixture({ debug = false })
    state.RPG.db.debugRolls = true
    state:save("Greeting", "Greetings!", { category = "greeting" })
    state:responder("prompt")
    state.echoOnSend = true
    state.RPG.HandleCommand('say "Greeting"')
    assert(state:logged("Social OUT [WHISPER to Borin Stone]: I1||"))
    assert(state:logged("queued; result: Success (0)"))
    state:receive()
    assert(state:logged("Social IN [WHISPER from Borin Stone-Realm]: I1||1000-1||greeting||SAY"))
    assert(state:logged('greeting -> [Global] "Response" (Reply mode: prompt)'))
    assert(state:logged("Social PROMPT [Borin Stone-Realm]: 2 choices"))
    local request = assert(state.prompt)
    state.RPG.interactions:Reply(request, request.choices[1])
    assert(state:logged("Social REPLY CONFIRMED"))
    assert(state:logged('selected line from "Response" -> sent'))
end)

test("development logging works independently and disabled logging stays quiet", function()
    for _, enabled in ipairs({ false, true }) do
        local state = fixture({ debug = enabled })
        state:responder("prompt")
        state:receive()
        equal(state:logged("Social IN"), enabled)
        equal(state:logged("Social PROMPT"), enabled)
    end
    local state = fixture()
    state:responder("prompt")
    state.RPG.db.debugRolls = true; state:receive()
    assert(state:logged("Social IN"))
    state.messages = {}; state.RPG.db.debugRolls = false
    state:advance(6); state:receive(2)
    equal(state:logged("Social IN"), false)
end)

test("debugging explains absent replies and redacts restricted or unsafe packet content", function()
    local state = fixture({ debug = true })
    state:receive(); assert(state:logged("no response book matches this category"))
    state:responder("ignore"); state:advance(6); state:receive(2)
    assert(state:logged("matching response books use Ignore"))
    state.RPG.db.books.Response.replyMode = "auto"
    state.RPG.SetGlobalCooldown(30)
    state.RPG.RecordAttempt("Other", GetServerTime(), GetTime(), "global")
    state:advance(6); state:receive(3); assert(state:logged("shared cooldown has 24.00 seconds remaining"))
    state.RPG.SetGlobalCooldown(0); state.RPG.db.books.Response.chance = 0
    state:advance(6); state:receive(4); assert(state:logged("reply miss"))
    state:receive(4); assert(state:logged("duplicate interaction"))
    state.secret = {}
    state:emit("CHAT_MSG_ADDON", "RPGSocial", state.secret, "WHISPER", state.secret)
    assert(state:logged("Social IN [WHISPER from <restricted>]: <restricted>"))
    state:emit("CHAT_MSG_ADDON", "RPGSocial", "|Hunsafe\n", "WHISPER", "Peer Name")
    assert(state:logged("||Hunsafe ")); assert(state:logged("malformed, restricted, or unsupported addon message"))
end)

test("debugging distinguishes waiting for chat confirmation, API rejection and missing delivery", function()
    local state = fixture({ debug = true })
    state:save("Greeting", "Greetings!", { category = "greeting" })
    state.RPG.HandleCommand('say "Greeting"')
    assert(state:logged('Social WAIT [Greeting]: /say awaiting chat confirmation'))
    equal(#state.sent, 0)
    state:advance(10)
    assert(state:logged("hidden notification was not sent"))
    state.echoOnSend, state.addonResult = true, 3
    state.RPG.HandleCommand('say "Greeting"')
    assert(state:logged("rejected; result: AddonMessageThrottle (3)"))
    state:advance(6); state.rejectAddon = true
    state.RPG.HandleCommand('say "Greeting"')
    assert(state:logged("addon send API raised an error"))
end)

test("duplicates and bursts are limited even for Always active response books", function()
    local state = fixture()
    state:responder("auto", { alwaysActive = true, chance = 0 })
    state:receive(); state:receive(); equal(#state.speech, 1)
    state:advance(2); state:receive(2); equal(#state.speech, 1)
    state:advance(4); state:receive(1); equal(#state.speech, 1)
    state:receive(3); equal(#state.speech, 2)
    state:receive(4, "greeting", "SAY", "Other Person"); equal(#state.speech, 2)
    state:advance(1); state:receive(4, "greeting", "SAY", "Other Person"); equal(#state.speech, 3)
end)

test("chance, cooldown and location settings control both offers and selected replies", function()
    local state = fixture()
    state:responder("prompt", { chance = 0 })
    state:receive(); equal(state.prompt, nil); equal(state.draws, 0)
    state:advance(6); state.RPG.db.books.Response.chance = 50; state.roll = 0.9
    state:receive(2); equal(state.prompt, nil)
    state:advance(6); state.roll = 0.1; state.RPG.db.disableInDungeons = true; state.instance = "party"
    state:receive(3); equal(state.prompt, nil)
    state:advance(6); state.instance = nil; state:receive(4)
    local request = assert(state.prompt)
    state.RPG.SetGlobalCooldown(30)
    state.RPG.RecordAttempt("Other", GetServerTime(), GetTime(), "global")
    equal(state.RPG.interactions:Reply(request, request.choices[1]), "cooldown")
    equal(#state.speech, 0)
    state:advance(6); state:receive(5); equal(state.prompt, nil)
end)

test("weather events skip login, loading screens, duplicates, unavailable data and changes inside a bucket", function()
    local state = fixture()
    state:save("Road", "[weather=clear] Sun\n[weather=rain] [intensity=light] Drizzle\n"
        .. "[weather=rain] [intensity=medium] Rain\n[weather=snow] Snow", { weatherChange = true })
    assert(state.frame.events.PLAYER_ENTERING_WORLD and state.frame.events.PLAYER_LEAVING_WORLD)
    state:changeWeather(0)
    state:emit("PLAYER_ENTERING_WORLD", true, false)
    state:changeWeather(0, 0.9)
    equal(#state.speech, 0); equal(state.draws, 0)
    local reads = state.weatherReads
    state:changeWeather(1, 0.1)
    equal(state.weatherReads, reads + 1)
    equal(state.speech[1].text, "Drizzle"); equal(state.speech[1].channel, "SAY")
    state:changeWeather(1, 0.1)
    state:changeWeather(1, 0.3)
    state:changeWeather(nil)
    state:changeWeather(1, nil)
    state:changeWeather(1, 0.3)
    equal(#state.speech, 1); equal(state.draws, 2)
    state:changeWeather(1, 1 / 3)
    equal(state.speech[2].text, "Rain")
    state:changeWeather(2, 0.4)
    equal(state.speech[3].text, "Snow")
    state:changeWeather(0, 0)
    equal(state.speech[4].text, "Sun")
    state:emit("PLAYER_LEAVING_WORLD")
    state:changeWeather(2, 0.6)
    state:emit("PLAYER_ENTERING_WORLD", false, true)
    state:changeWeather(2, 0.6)
    equal(#state.speech, 4)
end)

test("first readable type and first known intensity establish a quiet weather baseline", function()
    local state = fixture()
    state:save("Road", "Outside", { weatherChange = true })
    state:emit("PLAYER_ENTERING_WORLD")
    state:changeWeather(nil)
    state:changeWeather(99, 0.5)
    state:changeWeather(1)
    state:changeWeather(1, 0.5)
    equal(state.draws, 0)
    state:changeWeather(1, 1)
    equal(#state.speech, 1)
end)

test("weather triggers are opt-in and choose one eligible book with Character precedence and name overrides", function()
    local state = fixture()
    local RPG = state.RPG
    state:save("Road", "[weather=rain] Manual")
    state:emit("PLAYER_ENTERING_WORLD")
    state:changeWeather(0)
    state:changeWeather(1, 0.3)
    equal(state.draws, 0)
    state:save("ROAD", "Disabled override", { scope = "character" })
    state:save("A", "[weather=snow] Snow", { scope = "character", weatherChange = true })
    state:save("B", "[weather=rain] [reaction=friendly] Rain, {target}!", { scope = "character",
        weatherChange = true, category = "greeting", alwaysActive = true, chance = 0 })
    state:save("C", "[weather=rain] Second", { scope = "character", weatherChange = true })
    state:save("Global", "Global", { weatherChange = true })
    state.echoOnSend = true
    state:changeWeather(1, 0.75)
    equal(#state.speech, 1); equal(state.speech[1].text, "Rain, Borin!")
    equal(#state.sent, 0); equal(RPG.character.lastSay.book, "B")
    state:changeWeather(2, 0.2)
    equal(state.speech[2].text, "Snow")
    state:changeWeather(0)
    equal(state.speech[3].text, "Global")
    RPG.DeleteBook("Global", "global")
    RPG.db.books.Road.weatherChange = true
    state:changeWeather(1, 0.2)
    RPG.DeleteBook("B", "character"); RPG.DeleteBook("C", "character")
    local draws = state.draws
    state:changeWeather(1, 0.9)
    equal(state.draws, draws)
    RPG.DeleteBook("ROAD", "character")
    state:changeWeather(1, 0.2)
    equal(state.speech[#state.speech].text, "Manual")
end)

test("weather triggers respect chance, cooldowns, suppression and chat rejection without retrying", function()
    local state = fixture()
    local RPG = state.RPG
    state:save("A", "First", { weatherChange = true, chance = 25, cooldown = 30 })
    state:save("B", "Second", { weatherChange = true, alwaysActive = true })
    state:emit("PLAYER_ENTERING_WORLD")
    state:changeWeather(0)
    state:changeWeather(1, 0.1)
    equal(state.draws, 1); equal(#state.speech, 0)
    state.roll, state.instance, RPG.db.disableInPvP = 0, "pvp", true
    state:changeWeather(2, 0.5)
    state.instance, RPG.db.disableInDungeons = "party", true
    state:changeWeather(1, 0.2)
    equal(state.draws, 1)
    state.instance, state.rejectSpeech = nil, true
    state:changeWeather(0)
    state.rejectSpeech = false
    state:changeWeather(0)
    equal(#state.speech, 0); equal(RPG.character.lastAttemptAt, nil)
    state.echoOnSend = true
    RPG.SetGlobalCooldown(5)
    state:changeWeather(1, 0.1)
    equal(#state.speech, 1); equal(state.speech[1].text, "First")
    equal(RPG.HandleCommand("say B"), "sent")
    local draws = state.draws
    state:changeWeather(1, 0.9)
    state:advance(10)
    state:changeWeather(2, 0.9)
    equal(state.draws, draws)
    state:advance(21)
    state:changeWeather(2, 0.9)
    equal(state.draws, draws)
    state:changeWeather(0)
    equal(#state.speech, 3)
end)

test("a client without the weather event still supports manual use", function()
    local state = fixture({ noWeatherEvent = true })
    equal(state.frame.events.WEATHER_CHANGED, nil)
    state:save("Road", "[weather=snow] Snow", { weatherChange = true })
    state.weather = { type = 2, intensity = 0.3 }
    equal(state.RPG.HandleCommand("say Road"), "sent")
    equal(state.speech[1].text, "Snow")
end)

test("weather respects chance, cooldowns and Always active across preview, say and whisper", function()
    local state = fixture()
    local RPG = state.RPG
    state:save("Road", "[weather=rain] [intensity=heavy] Cover, {target}!", { chance = 25, cooldown = 30 })
    state:save("Road", "[weather=snow] Snow!", { scope = "character", chance = 0, alwaysActive = true })
    state.weather = { type = Enum.WeatherType.Rain, intensity = 0.9 }
    equal(RPG.HandleCommand('say global "Road"'), "miss")
    equal(state.weatherReads, 0)
    RPG.HandleCommand('preview global "Road"')
    assert(state:logged("Preview (chance ignored): Cover, Borin!"))
    state.roll, state.weather.intensity = 0, 0.1
    equal(RPG.HandleCommand('say global "Road"'), "nomatch")
    equal(RPG.HandleCommand("say Road"), "nomatch")
    equal(#state.speech, 0); equal(#state.sent, 0)
    equal(RPG.character.lastAttemptAt, nil)
    equal(RPG.character.lastAttemptByBook.Road, nil)
    state.weather.intensity = 1
    equal(RPG.HandleCommand('whisper global "Road"'), "sent")
    equal(state.speech[1].text, "Cover, Borin!")
    equal(state.speech[1].recipient, "Borin Stone")
    equal(RPG.HandleCommand('say global "Road"'), "cooldown")
    state.weather.type = Enum.WeatherType.Snow
    equal(RPG.HandleCommand('say character "Road"'), "sent")
    equal(state.speech[2].text, "Snow!")
end)

test("replies use local weather and recheck a prompted phrase before sending", function()
    local state = fixture()
    state:save("Response", "[weather=rain] Rain, {target}!\n[weather=snow] Snow!",
        { respondsTo = "greeting", replyMode = "prompt" })
    state.weather = { type = Enum.WeatherType.Rain, intensity = 0.5 }
    state:receive()
    local request = assert(state.prompt)
    equal(#request.choices, 1); equal(request.choices[1], "Rain, Borin!")
    state.weather.type = Enum.WeatherType.Snow
    equal(state.RPG.interactions:Reply(request, request.choices[1]), "nomatch")
    equal(#state.speech, 0)
    state:advance(6)
    state:receive(2)
    equal(state.prompt.choices[1], "Snow!")
    equal(state.RPG.interactions:Reply(state.prompt, "Snow!"), "sent")
    equal(state.speech[1].text, "Snow!")
end)

test("reply conditions use the sender's readable target data and never another player's conditions", function()
    local state = fixture()
    state:save("Response", "[target=humanoid] [reaction=friendly] [social=guild] Known {target}\nPlain {target}",
        { respondsTo = "greeting", replyMode = "prompt" })
    state:receive()
    equal(#state.prompt.choices, 2); equal(state.prompt.choices[1], "Known Borin")
    state.RPG.interactions:Finish(state.prompt)
    state:advance(6)
    state.target.first, state.target.surname = "Unrelated", "Target"
    state:receive(2)
    equal(#state.prompt.choices, 1); equal(state.prompt.choices[1], "Plain Borin Stone")
end)

test("one response book is selected with Character precedence and alphabetical ordering", function()
    local state = fixture()
    state:save("A", "Global A", { respondsTo = "greeting", replyMode = "auto" })
    state:save("Z", "Character Z", { scope = "character", respondsTo = "greeting", replyMode = "auto" })
    state:receive(); equal(#state.speech, 1); equal(state.speech[1].text, "Character Z")
    state.RPG.DeleteBook("Z", "character")
    state:save("a", "Ignored override", { scope = "character", respondsTo = "greeting", replyMode = "ignore" })
    state:advance(6); state:receive(2); equal(#state.speech, 1)
    state:save("B", "Global B", { respondsTo = "greeting", replyMode = "auto" })
    state:advance(6); state:receive(3); equal(state.speech[2].text, "Global B")
end)

test("prompts expire, reject stale selections and maintain a bounded queue", function()
    local state = fixture()
    state:responder("prompt")
    state:receive()
    local old = state.prompt
    for index = 2, 9 do
        state:advance(1)
        state:receive(index, "greeting", "SAY", "Peer " .. index)
    end
    equal(#state.RPG.interactions.queue, 5)
    state.RPG.interactions:Finish(old)
    local nextRequest = state.prompt
    state.RPG.interactions:Reply(old, old.choices[1]); equal(#state.speech, 0)
    state.RPG.interactions:Finish(old); equal(state.prompt, nextRequest)
    state:advance(60)
    equal(#state.RPG.interactions.queue, 0); equal(state.prompt, nil)
    state.RPG.interactions:Reply(nextRequest, nextRequest.choices[1]); equal(#state.speech, 0)
end)

test("editing, deleting or moving a response book invalidates an existing prompt", function()
    for _, change in ipairs({ "edit", "phrase", "delete", "move", "ignore" }) do
        local state = fixture()
        state:responder("prompt"); state:receive()
        local request = assert(state.prompt)
        if change == "edit" then assert(state.RPG.SaveBook("Response", "Response", 100, "New line", 0, "global"))
        elseif change == "phrase" then assert(state.RPG.UpdatePhrase("Response", "global", 2, { text = "Updated" }))
        elseif change == "delete" then state.RPG.DeleteBook("Response", "global")
        elseif change == "move" then state.RPG.MoveBook("Response", "global", "character")
        else state.RPG.db.books.Response.replyMode = "ignore" end
        equal(state.RPG.interactions:Reply(request, request.choices[1]), "stale")
        equal(#state.speech, 0); equal(state.prompt, nil)
    end
end)

test("social registration failures leave ordinary phrasebooks usable", function()
    local state = fixture({ registration = 2 })
    equal(state.RPG.interactions, nil)
    state:save("Ordinary", "Hello")
    -- WoW supplies an edit box as the second slash callback argument.
    SlashCmdList.RPGPHRASEBOOKS('say "Ordinary"', {})
    equal(state.speech[1].text, "Hello")
end)

print(passed .. " interaction tests passed.")
