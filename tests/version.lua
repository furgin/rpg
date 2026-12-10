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
    local state = { now = 0, sent = {}, messages = {}, timers = {}, group = options.group,
        guild = options.guild or "Guild", version = options.version or "2.0.0", registered = {} }
    if options.guild == false then state.guild = nil end
    local RPG = {}
    for _, name in ipairs({ "Build", "Core", "Phrases", "Version" }) do assert(loadfile("RPG/" .. name .. ".lua"))("RPG", RPG) end
    if options.debug ~= nil then RPG.CommsDebug = options.debug end
    if options.summary ~= nil then RPG.ReleaseSummary = options.summary end
    RPGPhrasebooksDB, RPGPhrasebooksCharacterDB, SlashCmdList = options.saved, options.character, {}
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) state.messages[#state.messages + 1] = text end }
    GetTime = function() return state.now end
    GetServerTime = function() return 1000000 + state.now end
    IsInGuild = function() return state.guild ~= nil end
    GetGuildInfo = function() return state.guild end
    IsInGroup = function(category)
        if category == 2 then return state.group == "INSTANCE_CHAT" end
        return state.group ~= nil
    end
    IsInRaid = function() return state.group == "RAID" end
    issecretvalue = function(value) return value == state.secret end
    math.random = function() return 0.5 end
    C_AddOns = { GetAddOnMetadata = function(addon, key) equal(addon, "RPG"); equal(key, "Version"); return state.version end }
    Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, AddOnMessageLockdown = 11 } }
    C_Timer = { NewTimer = function(delay, callback)
        local timer = { due = state.now + delay, callback = callback }
        function timer:Cancel() self.cancelled = true end
        state.timers[#state.timers + 1] = timer
        return timer
    end }
    C_ChatInfo = {
        RegisterAddonMessagePrefix = function(value)
            state.registered[#state.registered + 1] = value
            return options.registration or 0
        end,
        InChatMessagingLockdown = function() return state.locked end,
        AreOutgoingAddonChatMessagesRestricted = function() return state.restricted end,
        SendChatMessage = function() error("Version checks must not send public speech or whispers.") end,
        SendAddonMessage = function(prefix, message, channel)
            state.sent[#state.sent + 1] = { prefix = prefix, message = message, channel = channel, at = state.now }
            if state.reject then error("Rejected") end
            if state.echo then state:receive(message, channel, "Self-Realm", prefix) end
            return state.sendResult or 0
        end,
    }
    CreateFrame = function()
        local frame = { events = {} }
        function frame:RegisterEvent(name) self.events[name] = true end
        function frame:UnregisterEvent(name) self.events[name] = nil end
        function frame:SetScript(_, callback) self.callback = callback end
        state.frame = frame
        return frame
    end
    function state:emit(event, ...)
        if self.frame.events[event] then self.frame.callback(self.frame, event, ...) end
    end
    function state:receive(message, channel, sender, receivedPrefix)
        self:emit("CHAT_MSG_ADDON", receivedPrefix or "RPGVersion", message, channel or "GUILD", sender or "Peer-Realm")
    end
    function state:advance(seconds)
        local target = self.now + seconds
        while true do
            local nextTimer
            for _, timer in ipairs(self.timers) do
                if not timer.cancelled and not timer.done and timer.due <= target
                    and (not nextTimer or timer.due < nextTimer.due) then nextTimer = timer end
            end
            if not nextTimer then break end
            self.now, nextTimer.done = nextTimer.due, true
            nextTimer.callback()
        end
        self.now = target
    end
    function state:count(text)
        local count = 0
        for _, message in ipairs(self.messages) do if message:find(text, 1, true) then count = count + 1 end end
        return count
    end
    function state:world()
        self:emit("PLAYER_ENTERING_WORLD", true, false)
        self:advance(31)
    end
    assert(loadfile("RPG/RPG.lua"))("RPG", RPG)
    state:emit("ADDON_LOADED", "Other")
    equal(#state.registered, 0)
    state:emit("ADDON_LOADED", "RPG")
    state.RPG = RPG
    return state
end

test("startup summary appears once per version across reloads, restarts and characters", function()
    local first = fixture({ debug = false })
    equal(#first.messages, 1)
    assert(first.messages[1]:find("2.0.0|r - " .. first.RPG.ReleaseSummary, 1, true))
    equal(#first.sent, 0)
    local saved, character = first.RPG.db, first.RPG.character
    equal(saved.seenReleaseSummaries["2.0.0"], true)

    local reload = fixture({ saved = saved, character = character, debug = false })
    equal(#reload.messages, 1)
    equal(reload.messages[1], "|cff3399ffRPG Phrasebooks:|r |cffffffff2.0.0|r")
    local restart = fixture({ saved = saved, character = character, debug = false })
    equal(restart.messages[1], reload.messages[1])
    local alt = fixture({ saved = saved, character = {}, debug = false })
    equal(alt.messages[1], reload.messages[1])

    local upgrade = fixture({ saved = saved, version = "2.1.0", summary = "New: updated features.", debug = false })
    equal(#upgrade.messages, 1)
    assert(upgrade.messages[1]:find("2.1.0|r - New: updated features.", 1, true))
    local previous = fixture({ saved = saved, debug = false })
    equal(previous.messages[1], reload.messages[1])
    local anotherAccount = fixture({ debug = false })
    assert(anotherAccount.messages[1]:find(anotherAccount.RPG.ReleaseSummary, 1, true))
end)

test("empty summaries and unknown versions do not consume the first-run summary", function()
    for _, summary in ipairs({ "", false }) do
        local state = fixture({ summary = summary, debug = false })
        equal(state.messages[1], "|cff3399ffRPG Phrasebooks:|r |cffffffff2.0.0|r")
        equal(next(state.RPG.db.seenReleaseSummaries), nil)
        local restored = fixture({ saved = state.RPG.db, debug = false })
        assert(restored.messages[1]:find(restored.RPG.ReleaseSummary, 1, true))
    end
    local unknown = fixture({ version = "unknown", debug = false })
    equal(unknown.messages[1], "|cff3399ffRPG Phrasebooks:|r |cffffffffunknown|r")
    equal(next(unknown.RPG.db.seenReleaseSummaries), nil)
end)

test("existing saves preserve summary history and repair an invalid history field", function()
    local saved = { books = {}, seenReleaseSummaries = { ["1.0.0"] = true } }
    local state = fixture({ saved = saved, debug = false })
    equal(state.RPG.db, saved)
    equal(saved.seenReleaseSummaries["1.0.0"], true)
    equal(saved.seenReleaseSummaries["2.0.0"], true)
    for _, invalid in ipairs({ false, 42, "old" }) do
        local repaired = fixture({ saved = { books = {}, seenReleaseSummaries = invalid }, debug = false })
        assert(repaired.messages[1]:find(repaired.RPG.ReleaseSummary, 1, true))
        equal(repaired.RPG.db.seenReleaseSummaries["2.0.0"], true)
    end
end)

test("login registers one prefix and announces once to guild and the current group after entering the world", function()
    local state = fixture({ group = "PARTY" })
    equal(state.registered[1], "RPGVersion")
    equal(#state.sent, 0)
    state:emit("GROUP_ROSTER_UPDATE"); state:advance(10)
    equal(#state.sent, 0)
    state:world()
    equal(#state.sent, 2)
    local channels = {}
    for _, sent in ipairs(state.sent) do
        equal(sent.prefix, "RPGVersion"); equal(sent.message, "Q1|2.0.0")
        channels[sent.channel] = true
    end
    assert(channels.GUILD and channels.PARTY)
    state:emit("PLAYER_ENTERING_WORLD", false, false)
    for _ = 1, 20 do state:emit("GROUP_ROSTER_UPDATE") end
    state:advance(120)
    equal(#state.sent, 2)
    equal(state:count("A newer RPG Phrasebooks"), 0)
    equal(next(state.RPG.character.lastByBook), nil)
end)

test("solo clients stay quiet and party, raid and instance groups use their respective channels", function()
    local solo = fixture({ guild = false }); solo:world(); equal(#solo.sent, 0)
    for _, channel in ipairs({ "PARTY", "RAID", "INSTANCE_CHAT" }) do
        local state = fixture({ guild = false, group = channel }); state:world()
        equal(#state.sent, 1); equal(state.sent[1].channel, channel)
    end
end)

test("only a lower-version query receives a reply and repeated queries are coalesced and rate limited", function()
    local state = fixture(); state:world()
    state:receive("Q1|2.0.0"); state:receive("V1|1.0.0"); state:advance(5)
    equal(#state.sent, 1)
    for _ = 1, 100 do state:receive("Q1|1.0.0") end
    state:advance(4)
    equal(#state.sent, 2); equal(state.sent[2].message, "V1|2.0.0")
    for _ = 1, 100 do state:receive("Q1|1.1.0") end
    state:advance(27); equal(#state.sent, 2)
    state:advance(5); equal(#state.sent, 3)
    assert(state.sent[3].at - state.sent[2].at >= 30)
    state:advance(300); equal(#state.sent, 3)
end)

test("equal or newer replies cancel pending responses while older replies do not", function()
    for _, reply in ipairs({ "2.0.0", "2.1.0" }) do
        local state = fixture(); state:world()
        state:receive("Q1|1.0.0"); state:advance(1)
        state:receive("V1|" .. reply); state:advance(40)
        equal(#state.sent, 1)
        equal(state:count("CANCEL [GUILD]"), 1)
    end
    local state = fixture(); state:world()
    state:receive("Q1|1.0.0"); state:receive("V1|1.9.0"); state:advance(4)
    equal(#state.sent, 2); equal(state.sent[2].message, "V1|2.0.0")
end)

test("suppression applies only to the audience that heard the answer", function()
    local state = fixture({ group = "PARTY" }); state:world()
    state:receive("Q1|1.0.0", "GUILD"); state:receive("Q1|1.0.0", "PARTY")
    state:receive("V1|2.0.0", "GUILD"); state:advance(4)
    equal(#state.sent, 3)
    equal(state.sent[3].channel, "PARTY"); equal(state.sent[3].message, "V1|2.0.0")
end)

test("a queued login announcement can answer older queries without a second packet or an echo loop", function()
    local state = fixture(); state.echo = true
    state:emit("PLAYER_ENTERING_WORLD", true, false)
    state:receive("Q1|1.0.0"); state:advance(120)
    equal(#state.sent, 1); equal(state.sent[1].message, "Q1|2.0.0")
    equal(state:count("A newer RPG Phrasebooks"), 0)
end)

test("leaving or changing groups cancels stale sends and joining a new guild announces there", function()
    local state = fixture({ guild = false, group = "PARTY" })
    state:emit("PLAYER_ENTERING_WORLD", true, false)
    state.group = nil; state:emit("GROUP_LEFT"); state:advance(5)
    equal(#state.sent, 0)
    state.group = "RAID"; state:emit("GROUP_JOINED"); state:advance(5)
    equal(#state.sent, 1); equal(state.sent[1].channel, "RAID")
    state:receive("Q1|1.0.0", "RAID")
    state.group = "PARTY"; state:emit("GROUP_JOINED"); state:advance(40)
    equal(#state.sent, 2); equal(state.sent[2].channel, "PARTY")
    state.guild = "New guild"; state:emit("PLAYER_GUILD_UPDATE", "target"); state:advance(5)
    equal(#state.sent, 2)
    state:emit("PLAYER_GUILD_UPDATE", "player"); state:advance(5)
    equal(#state.sent, 3); equal(state.sent[3].channel, "GUILD")
end)

test("the private update notice collects the highest SemVer and appears once per login", function()
    local state = fixture({ version = "1.2.0", debug = false }); state:world()
    for _, version in ipairs({ "1.10.0", "2.0.0-beta.2", "2.0.0-beta.10", "2.0.0" }) do
        state:receive("V1|" .. version); state:advance(1)
    end
    equal(state:count("A newer RPG Phrasebooks"), 0)
    state:advance(2)
    equal(state:count("A newer RPG Phrasebooks"), 1)
    assert(state.messages[#state.messages]:find("reported: 2.0.0 (installed: 1.2.0)", 1, true))
    state:receive("V1|3.0.0"); state:advance(10)
    equal(state:count("A newer RPG Phrasebooks"), 1)
    equal(#state.sent, 1)
end)

test("version precedence handles numeric identifiers, stable releases and build metadata", function()
    for _, example in ipairs({
        { "1.10.0", "1.2.0", 0 }, { "1.2.0", "1.10.0", 1 },
        { "1.0.0", "1.0.0-beta.9", 0 }, { "1.0.0-beta.9", "1.0.0-beta.10", 1 },
        { "1.0.0-beta.10", "1.0.0", 1 }, { "1.0.0+dev", "1.0.0+other", 0 },
        { "1.0.0-9", "1.0.0-alpha", 1 }, { "1.0.0-beta", "1.0.0-alpha", 0 },
    }) do
        local state = fixture({ version = example[1], debug = false }); state:world()
        state:receive("V1|" .. example[2]); state:advance(6)
        equal(state:count("A newer RPG Phrasebooks"), example[3])
    end
end)

test("unrelated, malformed, restricted and unsupported-channel messages are ignored", function()
    local state = fixture(); state:world()
    local count = #state.messages
    for _, message in ipairs({ "Q2|3.0.0", "Q1|01.0.0", "V1|3.0", "V1|3.0.0-", "V1|3.0.0+",
        "V1|3.0.0-alpha..1", "V1|3.0.0-01", "V1|3.0.0|extra", "V1|" .. string.rep("9", 100) }) do state:receive(message) end
    state:receive("V1|9.0.0", "GUILD", "Peer", "OtherAddon")
    state:receive("V1|9.0.0", "WHISPER"); state:receive("V1|9.0.0", "CHANNEL")
    state:receive("V1|9.0.0", "GUILD", "Bad|Name")
    state.secret = "V1|9.0.0"; state:receive(state.secret)
    state:advance(120)
    equal(#state.messages, count); equal(#state.sent, 1)
end)

test("dev builds log announcements and replies in both directions and release builds do not", function()
    for _, debug in ipairs({ true, false }) do
        local state = fixture({ debug = debug }); state:world()
        state:receive("Q1|1.0.0"); state:advance(4); state:receive("V1|2.0.0")
        equal(#state.sent, 2)
        if debug then
            equal(state:count("Comms OUT [GUILD]: Q1|2.0.0"), 1)
            equal(state:count("Comms OUT [GUILD]: V1|2.0.0"), 1)
            equal(state:count("Comms IN [GUILD] Peer-Realm: announced version 1.0.0 (Q1|1.0.0)"), 1)
            equal(state:count("Comms IN [GUILD] Peer-Realm: replied with version 2.0.0 (V1|2.0.0)"), 1)
        else equal(state:count("Comms "), 0) end
    end
end)

test("dev logs each peer's equal or newer announcement even when no reply is needed", function()
    for _, channel in ipairs({ "GUILD", "PARTY", "RAID", "INSTANCE_CHAT" }) do
        for _, debug in ipairs({ true, false }) do
            local state = fixture({ group = channel ~= "GUILD" and channel or nil, debug = debug })
            state:world()
            local sent = #state.sent
            state:receive("Q1|2.0.0", channel, "Same-Realm")
            state:receive("Q1|3.0.0", channel, "Newer-Realm")
            state:advance(120)
            equal(#state.sent, sent)
            equal(state:count("Comms IN [" .. channel .. "] Same-Realm: announced version 2.0.0 (Q1|2.0.0)"), debug and 1 or 0)
            equal(state:count("Comms IN [" .. channel .. "] Newer-Realm: announced version 3.0.0 (Q1|3.0.0)"), debug and 1 or 0)
            if not debug then equal(state:count("Comms "), 0) end
        end
    end
end)

test("Forever's broad restriction flag does not block guild and group announcements or replies", function()
    local state = fixture({ group = "PARTY" })
    state.restricted = true
    state:world()
    equal(#state.sent, 2)
    equal(state:count("queued, result: Success (0)"), 2)
    state:receive("Q1|1.0.0", "GUILD"); state:receive("Q1|1.0.0", "PARTY")
    state:advance(4)
    equal(#state.sent, 4)
    equal(state.sent[3].message, "V1|2.0.0")
    equal(state.sent[4].message, "V1|2.0.0")
    equal(state:count("Comms SKIP"), 0)
end)

test("restricted and rejected sends are skipped without retry loops or public chat", function()
    for _, restriction in ipairs({ "locked", "reject", "sendResult" }) do
        local state = fixture()
        state[restriction] = restriction == "sendResult" and 3 or true
        state:world(); state:advance(300)
        equal(#state.sent, restriction == "locked" and 0 or 1)
        equal(state:count("Comms SKIP"), 1)
        if restriction == "locked" then equal(state:count("chat messaging is locked down"), 1)
        elseif restriction == "sendResult" then equal(state:count("AddonMessageThrottle (3)"), 1)
        else equal(state:count("the send API raised an error"), 1) end
    end
    local locked = fixture()
    locked.sendResult = 11; locked:world(); locked:advance(300)
    equal(#locked.sent, 1)
    equal(locked:count("send result AddOnMessageLockdown (11)"), 1)
    local state = fixture({ registration = 2 }); state:world()
    equal(#state.sent, 0)
    equal(state.frame.events.CHAT_MSG_ADDON, nil)
    assert(SlashCmdList.RPGPHRASEBOOKS)
end)

test("the saved debug checkbox enables version packet logging in a release build", function()
    local state = fixture({ debug = false })
    state.RPG.db.debugRolls = true
    state:world()
    assert(state:count("Comms OUT") > 0)
    state:receive("Q1|2.0.0")
    assert(state:count("Comms IN") > 0)
    state.RPG.db.debugRolls = false
    local count = state:count("Comms IN")
    state:receive("Q1|2.0.0")
    equal(state:count("Comms IN"), count)
end)

print(passed .. " version communication tests passed.")
