-- Exercise the real callbacks. Native layout and clipboard shortcuts still need WoW.
local RPG = {}
for _, file in ipairs({ "Core", "Phrases", "Editor" }) do assert(loadfile("RPG/" .. file .. ".lua"))("RPG", RPG) end
local widgets, popup, frame, printed = {}, nil, nil, {}
local Widget = {}
Widget.__index = Widget
local function widget(kind, name, parent)
    local control = setmetatable({ kind = kind, name = name, parent = parent,
        scripts = {}, shown = true, enabled = true, text = "", width = 1, height = 1 }, Widget)
    widgets[#widgets + 1] = control
    return control
end
function Widget:SetText(value)
    self.text = tostring(value)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
end
function Widget:GetText() return self.text end
function Widget:SetScript(event, callback) self.scripts[event] = callback end
function Widget:HookScript(event, callback)
    local old = self.scripts[event]
    self.scripts[event] = function(...) if old then old(...) end; callback(...) end
end
function Widget:SetSize(width, height) self.width, self.height = width, height end
function Widget:SetWidth(width) self.width = width end
function Widget:SetHeight(height) self.height = height end
function Widget:GetWidth() return self.width end
function Widget:GetHeight() return self.height end
function Widget:SetPoint(point, x, y, offsetX, offsetY)
    self.point, self.x, self.y = point, x, y
    if offsetX then
        self.relativeTo, self.relativePoint, self.x, self.y = x, y, offsetX, offsetY
    end
end
function Widget:SetScale(scale) self.scale = scale end
function Widget:GetFrameLevel() return self.level or 1 end
function Widget:SetFrameLevel(level) self.level = level end
function Widget:SetPropagateKeyboardInput(value) self.propagate = value end
function Widget:CreateTexture() return widget("Texture", nil, self) end
function Widget:SetHighlightTexture(path) self.highlightTexture = self:CreateTexture(); self.highlightTexture.path = path end
function Widget:GetHighlightTexture() return self.highlightTexture end
function Widget:SetAlpha(value) self.alpha = value end
function Widget:SetTexture(path) self.path = path end
function Widget:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function Widget:SetEnabled(enabled) self.enabled = enabled end
function Widget:SetChecked(checked) self.checked = checked end
function Widget:GetChecked() return self.checked end
function Widget:SetMultiLine(value) self.multiline = value end
function Widget:SetMaxLetters(value) self.maxLetters = value end
function Widget:SetScrollChild(child) self.child = child end
function Widget:SetVerticalScroll(value)
    local limit = math.max(0, (self.child and self.child.height or 0) - self.height)
    value = math.max(0, math.min(value, limit))
    local old = self.scroll or 0
    self.scroll = value
    if old ~= value and self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self, value) end
end
function Widget:GetVerticalScroll() return self.scroll or 0 end
function Widget:UpdateScrollChildRect()
    if self.scroll and self.scroll > math.max(0, (self.child and self.child.height or 0) - self.height) then
        self:SetVerticalScroll(self.scroll)
    end
end
function Widget:SetFocus()
    self.focused = true
    if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
end
function Widget:ClearFocus() self.focused = false end
function Widget:HighlightText() self.allSelected = true end
function Widget:LockHighlight() self.highlighted = true end
function Widget:UnlockHighlight() self.highlighted = false end
function Widget:IsShown() return self.shown end
function Widget:Show() self.shown = true end
function Widget:Hide()
    local wasShown = self.shown
    self.shown = false
    if wasShown and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Widget:SetShown(value) if value then self:Show() else self:Hide() end end
function Widget:CreateFontString() return widget("FontString", nil, self) end
function Widget:GetFontString()
    if not self.font then self.font = self:CreateFontString() end
    return self.font
end
function Widget:EnterText(value)
    self:SetText(value)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, true) end
end
function Widget:Insert(value)
    local cursor = self.cursor or #self.text
    self:SetText(self.text:sub(1, cursor) .. value .. self.text:sub(cursor + 1))
    self.cursor = cursor + #value
end
for _, method in ipairs({ "SetAutoFocus", "SetFrameStrata", "SetClampedToScreen", "SetMovable",
    "EnableMouse", "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetJustifyH",
    "SetTextColor", "SetBackdrop", "SetBackdropColor", "SetFontObject", "SetTextInsets",
    "SetWordWrap", "SetAllPoints", "ClearAllPoints", "EnableKeyboard" }) do Widget[method] = function() end end
CreateFrame = function(kind, name, parent, template)
    local control = widget(kind, name, parent)
    control.template = template
    if template == "BasicFrameTemplateWithInset" then control.TitleText = control:CreateFontString() end
    if name == "RPGPhrasebooksFrame" then frame = control end
    if kind == "CheckButton" then control.Text = control:CreateFontString() end
    return control
end
UIParent = widget("Frame")
UIParent:SetSize(1024, 768)
UISpecialFrames, StaticPopupDialogs = {}, {}
YES, CANCEL = "Yes", "Cancel"
StaticPopup_Show = function(key, text, _, action) popup = { key = key, text = text, action = action } end
GameTooltip = { SetOwner = function() end, SetText = function(self, text) self.text = text end,
    AddLine = function(self, text) self.line = text end, Show = function() end, Hide = function() end }
RPG.Print = function(text) printed[#printed + 1] = text end
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function visible(control)
    while control do if not control.shown then return false end; control = control.parent end
    return true
end
local function control(text)
    for _, item in ipairs(widgets) do
        if item.kind == "Button" and item.text == text and visible(item) then return item end
    end
    error("Missing button: " .. text)
end
local function click(text)
    local item = control(text)
    assert(item.enabled, "Disabled button: " .. text)
    item.scripts.OnClick(item)
end
local function setCheck(item, value)
    assert(item.enabled, "Disabled checkbox")
    item:SetChecked(value)
    if item.scripts.OnClick then item.scripts.OnClick(item) end
end
local function edit(index)
    frame.phraseScroll:SetVerticalScroll((index - 1) * frame.phraseRowHeight)
    for _, row in ipairs(frame.phraseRows) do
        if row.phraseIndex == index and row.shown then row.scripts.OnClick(row); return row end
    end
    error("Missing phrase row: " .. index)
end
local function openConditions(group)
    local selector = frame.phraseDialog.selectors[group]
    selector.scripts.OnClick(selector)
end
local function toggle(group, value, checked)
    openConditions(group)
    for _, item in ipairs(frame.phraseDialog.flyout.controls) do
        if item.optionValue == value and item.shown then setCheck(item, checked); click("Done"); return end
    end
    error("Missing condition choice: " .. value)
end
local function addPhrase(text)
    click("Add phrase")
    frame.phraseDialog.textInput:EnterText(text)
    click("Apply")
end
local function bookSettings(values)
    click("Book settings")
    for key, value in pairs(values) do
        if key ~= "alwaysActive" then frame.fields[key]:EnterText(value) end
    end
    if values.alwaysActive ~= nil then setCheck(frame.fields.alwaysActive, values.alwaysActive) end
    click("Apply")
end
local function bookTransfer(name, phrases)
    return "# RPG Phrasebook 1\nname: " .. name .. "\nchance: 5\ncooldown: 0\nalways-active: false\n\n" .. phrases
end
local function importText(text)
    click("Import")
    frame.transfer.textInput:EnterText(text)
    click("Import")
end
local function accept()
    assert(popup, "Expected confirmation")
    local pending = popup
    popup = nil
    StaticPopupDialogs[pending.key].OnAccept(nil, pending.action)
end
local function fixture(saved)
    widgets, popup, frame, printed = {}, nil, nil, {}
    RPG.Initialize(saved or { books = { Greeting = { chance = 100, phrases = { "Global hello" } } } }, {})
    assert(loadfile("RPG/UI.lua"))("RPG", RPG)
    RPG.ToggleUI()
end
local passed = 0
local function test(name, run)
    local ok, err = pcall(run)
    if not ok then io.stderr:write(name .. ": " .. tostring(err) .. "\n"); os.exit(1) end
    passed = passed + 1
    print("PASS " .. name)
end

test("main window is a compact phrase list with separate editors", function()
    fixture()
    equal(frame.width, 900)
    equal(frame.height, 650)
    equal(frame.scale, 1)
    equal(frame.phraseDialog:IsShown(), false)
    equal(frame.bookDialog:IsShown(), false)
    equal(frame.optionsDialog:IsShown(), false)
    equal(frame.transfer:IsShown(), false)
    equal(frame.phraseRows[1].textLabel:GetText(), "Global hello")
    equal(frame.phraseRows[1].summaryLabel:GetText(), "No conditions")
    equal(frame.fields.macro:GetText(), '/rpg say global "Greeting"')
    equal(frame.book, RPG.db.books.Greeting)
    for _, item in ipairs(widgets) do
        assert(item.kind ~= "Button" or item:GetText() ~= "Save", "Unexpected Save button")
    end
end)

test("clicking a row opens an isolated editor with readable condition selectors", function()
    fixture({ books = { Greeting = { chance = 100, phrases = {
        { text = "Hello, {target}!", targetTypes = { "undead", "humanoid" }, reactions = { "friendly" }, social = { "guild", "recent-group" } },
        "Anyone", } } } })
    edit(1)
    local dialog = frame.phraseDialog
    equal(dialog:IsShown(), true)
    equal(dialog.textInput:GetText(), "Hello, {target}!")
    equal(dialog.selectors.target:GetText(), "Undead or Humanoid")
    equal(dialog.selectors.reaction:GetText(), "Friendly")
    equal(dialog.selectors.social:GetText(), "Guildmate or Recent ally")
    assert(dialog.working.social ~= frame.phrases[1].social)
    equal(dialog.flyout:IsShown(), false)
    openConditions("target")
    equal(#dialog.flyout.controls, 15)
    equal(dialog.flyout.controls[15].Text:GetText(), "Aberration")
    click("Done")
    click("Cancel")
end)

test("Cancel leaves stored text and conditions unchanged", function()
    fixture()
    edit(1)
    frame.phraseDialog.textInput:EnterText("Cancelled text")
    toggle("target", "undead", true)
    toggle("social", "guild", true)
    equal(frame.phrases[1].text, "Global hello")
    equal(frame.phrases[1].social, nil)
    click("Cancel")
    equal(frame.phrases[1].text, "Global hello")
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    edit(1)
    equal(frame.phraseDialog.textInput:GetText(), "Global hello")
    equal(frame.phraseDialog.selectors.social:GetText(), "Any")
    click("Cancel")
end)

test("Apply immediately stores text, conditions and cursor insertion", function()
    fixture()
    edit(1)
    frame.phraseDialog.textInput:EnterText("Hello, !")
    frame.phraseDialog.textInput.cursor = 7
    click("Insert target name")
    toggle("target", "undead", true)
    toggle("target", "demon", true)
    toggle("reaction", "friendly", true)
    toggle("social", "guild", true)
    toggle("social", "recent-group", true)
    click("Apply")
    equal(frame.phraseDialog:IsShown(), false)
    equal(frame.phrases[1].text, "Hello, {target}!")
    equal(frame.phrases[1].social[2], "recent-group")
    equal(RPG.db.books.Greeting.phrases[1].social[2], "recent-group")
    assert(frame.phraseRows[1].summaryLabel:GetText():find("Undead", 1, true))
    equal(RPG.db.books.Greeting.phrases[1].text, "Hello, {target}!")
end)

test("adding a phrase is cancellable and literal spoken text stays literal", function()
    fixture()
    click("Add phrase")
    equal(#frame.phrases, 1)
    click("Cancel")
    equal(#frame.phrases, 1)
    click("Add phrase")
    click("Apply")
    equal(frame.phraseDialog:IsShown(), true)
    assert(frame.phraseDialog.status:GetText():find("enter some spoken text", 1, true))
    frame.phraseDialog.textInput:EnterText("[social=guild] Literal text")
    click("Apply")
    equal(#frame.phrases, 2)
    equal(frame.phrases[2].social, nil)
    equal(frame.phraseIndex, 2)
    equal(RPG.db.books.Greeting.phrases[2].text, "[social=guild] Literal text")
end)

test("condition menus expose every supported value and Any clears only that group", function()
    fixture()
    edit(1)
    for _, group in ipairs(RPG.ConditionGroups) do
        for _, option in ipairs(group.options) do toggle(group.key, option.value, true) end
    end
    openConditions("reaction")
    click("Any")
    equal(frame.phraseDialog.selectors.reaction:GetText(), "Any")
    equal(#frame.phraseDialog.working.social, 2)
    click("Done")
    click("Apply")
    local phrase = RPG.db.books.Greeting.phrases[1]
    equal(#phrase.targetTypes, 15)
    equal(phrase.reactions, nil)
    equal(#phrase.social, 2)
    equal(#phrase.weatherTypes, 5)
    equal(#phrase.intensities, 3)
end)

test("weather selectors apply, cancel and clear independently, and preview uses the current reading", function()
    fixture()
    importText(bookTransfer("Travel", "[weather=rain] Drops"))
    edit(1)
    local dialog = frame.phraseDialog
    equal(dialog.selectors.weather:GetText(), "Rain")
    equal(dialog.selectors.intensity:GetText(), "Any")
    toggle("weather", "snow", true)
    toggle("intensity", "heavy", true)
    click("Cancel")
    equal(RPG.FormatPhrases(frame.book.phrases), "[weather=rain] Drops")
    edit(1)
    toggle("weather", "snow", true)
    toggle("intensity", "medium", true)
    toggle("intensity", "heavy", true)
    click("Apply")
    equal(RPG.FormatPhrases(RPG.db.books.Travel.phrases), "[weather=rain,snow] [intensity=medium,heavy] Drops")
    equal(frame.phraseRows[1].summaryLabel:GetText(), "Weather: Rain or Snow / Weather intensity: Medium or Heavy")
    local oldEnum, oldWeather = Enum, C_Weather
    Enum = { WeatherType = { Snow = 2 } }
    local info = { type = 2, intensity = 0.9 }
    C_Weather = { GetCurrentWeather = function() return info end }
    click("Preview")
    equal(printed[#printed], "Preview (chance ignored): Drops")
    info.intensity = 0.1
    click("Preview")
    assert(printed[#printed]:find("weather", 1, true))
    edit(1)
    openConditions("intensity"); click("Any"); click("Done"); click("Apply")
    equal(RPG.FormatPhrases(frame.book.phrases), "[weather=rain,snow] Drops")
    click("Preview")
    equal(printed[#printed], "Preview (chance ignored): Drops")
    Enum, C_Weather = oldEnum, oldWeather
end)

test("invalid phrase text and Cancel leave the previous phrase intact", function()
    fixture()
    edit(1)
    for _, text in ipairs({ "", "Two\nlines", string.rep("é", 128) }) do
        frame.phraseDialog.textInput:EnterText(text)
        click("Apply")
        equal(frame.phraseDialog:IsShown(), true)
        assert(frame.phraseDialog.status:GetText():find("Phrase 1:", 1, true))
        equal(frame.phrases[1].text, "Global hello")
    end
    frame.phraseDialog.textInput:EnterText(string.rep("é", 127) .. "!")
    click("Apply")
    equal(#frame.phrases[1].text, 255)
    edit(1)
    frame.phraseDialog.textInput:EnterText("Cancelled")
    click("Cancel")
    equal(#frame.phrases[1].text, 255)
end)

test("Escape closes the condition menu first and then cancels the phrase editor", function()
    fixture()
    edit(1)
    frame.phraseDialog.textInput:EnterText("Cancelled")
    openConditions("social")
    local dialog = frame.phraseDialog
    dialog.scripts.OnKeyDown(dialog, "ESCAPE")
    equal(dialog.propagate, false)
    dialog.scripts.OnKeyUp(dialog, "ESCAPE")
    equal(dialog.flyout:IsShown(), false)
    equal(dialog:IsShown(), true)
    dialog.scripts.OnKeyUp(dialog, "ESCAPE")
    equal(dialog:IsShown(), false)
    equal(frame:IsShown(), true)
    equal(frame.phrases[1].text, "Global hello")
end)

test("closing the book preserves applied changes and cancels unapplied dialog buffers", function()
    fixture()
    edit(1); frame.phraseDialog.textInput:EnterText("Applied"); click("Apply")
    edit(1); frame.phraseDialog.textInput:EnterText("Unapplied")
    RPG.ToggleUI(); RPG.ToggleUI()
    equal(frame.phraseDialog:IsShown(), false)
    equal(frame.phrases[1].text, "Applied")
    equal(RPG.db.books.Greeting.phrases[1].text, "Applied")
end)

test("deleting the last phrase immediately stores an empty book that can be reopened", function()
    fixture()
    addPhrase("Second")
    edit(2); click("Delete phrase")
    equal(frame.phraseIndex, 1)
    edit(1); click("Delete phrase")
    equal(#frame.phrases, 0)
    equal(frame.phraseIndex, nil)
    equal(#RPG.db.books.Greeting.phrases, 0)
    equal(control("Preview").enabled, false)
    equal(control("Export").enabled, false)
    fixture(RPG.db)
    equal(frame.selected, "Greeting")
    equal(#frame.phrases, 0)
    addPhrase("Restored")
    equal(RPG.db.books.Greeting.phrases[1].text, "Restored")
    equal(control("Preview").enabled, true)
    equal(control("Export").enabled, true)
end)

test("Say when weather changes is opt-in, persists with the book and warns on import", function()
    fixture()
    click("Book settings")
    equal(frame.fields.weatherChange:GetChecked(), false)
    setCheck(frame.fields.weatherChange, true)
    click("Cancel")
    equal(frame.book.weatherChange, false)
    click("Book settings")
    setCheck(frame.fields.weatherChange, true)
    frame.fields.name:EnterText("Weather")
    click("Apply")
    equal(RPG.db.books.Weather.weatherChange, true)
    addPhrase("Clouds")
    click("Move to Character")
    equal(RPG.character.books.Weather.weatherChange, true)
    click("Export")
    local exported = frame.transfer.textInput:GetText()
    assert(exported:find("weather-change: true", 1, true))
    frame.transfer:Hide()
    click("Import")
    frame.transfer.textInput:EnterText(bookTransfer("Literal", "weather-change: true"))
    assert(not frame.transfer.status:GetText():find("automatically", 1, true))
    frame.transfer.textInput:EnterText("\239\187\191\r\n\r\n" .. exported:gsub("\n", "\r\n"))
    assert(frame.transfer.status:GetText():find("automatically", 1, true))
    click("Import")
    equal(RPG.character.books["Weather (1)"].weatherChange, true)
    equal(frame.book.weatherChange, true)
    click("Book settings")
    equal(frame.fields.weatherChange:GetChecked(), true)
    setCheck(frame.fields.weatherChange, false)
    click("Apply")
    equal(RPG.character.books["Weather (1)"].weatherChange, false)
    equal(RPG.character.books.Weather.weatherChange, true)
    click("New phrasebook")
    equal(frame.fields.weatherChange:GetChecked(), false)
    click("Cancel")
end)

test("book settings have isolated Apply and Cancel semantics and validate atomically", function()
    fixture()
    click("Book settings")
    equal(frame.fields.chance.enabled, true)
    equal(frame.fields.cooldown.enabled, true)
    frame.fields.name:EnterText("Cancelled name")
    setCheck(frame.fields.alwaysActive, true)
    equal(frame.fields.chance.enabled, false)
    equal(frame.fields.cooldown.enabled, false)
    click("Cancel")
    equal(frame.selected, "Greeting")
    equal(frame.book.alwaysActive, false)
    click("Book settings")
    equal(frame.fields.chance.enabled, true)
    equal(frame.fields.cooldown.enabled, true)
    frame.fields.chance:EnterText("101")
    click("Apply")
    equal(frame.bookDialog:IsShown(), true)
    equal(frame.book.chance, 100)
    click("Cancel")
    bookSettings({ name = "Renamed", chance = "25", cooldown = "12", alwaysActive = true })
    equal(frame.selected, "Renamed")
    equal(frame.book.chance, 25)
    equal(frame.book.cooldownSeconds, 12)
    equal(frame.book.alwaysActive, true)
    equal(RPG.db.books.Renamed.phrases[1].text, "Global hello")
    equal(RPG.db.books.Greeting, nil)
    equal(RPG.db.books.Renamed.alwaysActive, true)
    equal(frame.fields.macro:GetText(), '/rpg say global "Renamed"')
    click("Book settings")
    equal(frame.fields.chance.enabled, false)
    equal(frame.fields.cooldown.enabled, false)
    equal(frame.fields.chance:GetText(), "25")
    equal(frame.fields.cooldown:GetText(), "12")
    setCheck(frame.fields.alwaysActive, false)
    equal(frame.fields.chance.enabled, true)
    equal(frame.fields.cooldown.enabled, true)
    click("Apply")
    equal(RPG.db.books.Renamed.alwaysActive, false)
    equal(RPG.db.books.Renamed.chance, 25)
    equal(RPG.db.books.Renamed.cooldownSeconds, 12)
end)

test("applying a name creates and selects a persisted empty book", function()
    fixture()
    click("New phrasebook")
    frame.fields.name:EnterText("  New  ")
    click("Apply")
    equal(frame.bookDialog:IsShown(), false)
    equal(frame.selected, "New")
    equal(frame.phraseIndex, nil)
    equal(#frame.phrases, 0)
    equal(#RPG.db.books.New.phrases, 0)
    equal(RPG.db.books.New.chance, 5)
    equal(frame.fields.macro:GetText(), '/rpg say global "New"')
    equal(control("New").highlighted, true)
    equal(control("Delete phrasebook").enabled, true)
    equal(control("Move to Character").enabled, true)
    click("Greeting")
    equal(popup, nil)
    equal(frame.phrases[1].text, "Global hello")
    fixture(RPG.db)
    click("New")
    bookSettings({ name = "Renamed", chance = "25", cooldown = "14" })
    equal(RPG.db.books.New, nil)
    equal(#RPG.db.books.Renamed.phrases, 0)
    equal(RPG.db.books.Renamed.cooldownSeconds, 14)
    addPhrase("New phrase")
    equal(RPG.db.books.Renamed.phrases[1].text, "New phrase")
    equal(RPG.db.books.Renamed.chance, 25)
end)

test("new books and phrases scroll into view when the lists grow", function()
    local saved = { books = {} }
    for i = 1, 15 do saved.books["Book " .. i] = { chance = 5, phrases = {} } end
    fixture(saved)
    click("New phrasebook")
    frame.fields.name:EnterText("Zebra")
    click("Apply")
    local bookScroll = control("Zebra").parent.parent
    equal(bookScroll:GetVerticalScroll(), bookScroll.child.height - bookScroll.height)
    for i = 1, 8 do addPhrase("Line " .. i) end
    equal(frame.phraseIndex, 8)
    equal(frame.phraseScroll:GetVerticalScroll(), 8 * frame.phraseRowHeight - frame.phraseScroll.height)
    equal(RPG.db.books.Zebra.phrases[8].text, "Line 8")
end)

test("cancelled, invalid and duplicate new books leave the selection and data intact", function()
    fixture()
    local original = RPG.db.books.Greeting
    click("New phrasebook")
    for _, name in ipairs({ "   ", "Bad|Name", " GREETING " }) do
        frame.fields.name:EnterText(name)
        click("Apply")
        equal(frame.bookDialog:IsShown(), true)
        equal(frame.selected, "Greeting")
        equal(#RPG.BookNames("global"), 1)
        equal(RPG.db.books.Greeting, original)
    end
    frame.fields.name:EnterText("Cancelled")
    click("Cancel")
    equal(RPG.db.books.Cancelled, nil)
    equal(frame.selected, "Greeting")
end)

test("scope switches keep applied edits and allow same-named books without discard prompts", function()
    fixture()
    edit(1); frame.phraseDialog.textInput:EnterText("Updated"); click("Apply")
    click("Character")
    equal(popup, nil)
    equal(frame.scope, "character")
    equal(control("Add phrase").enabled, false)
    equal(control("Book settings").enabled, false)
    click("New phrasebook")
    frame.fields.name:EnterText("Greeting")
    frame.fields.chance:EnterText("25")
    setCheck(frame.fields.alwaysActive, true)
    frame.fields.category:SetValue("thanks")
    click("Apply")
    equal(#RPG.character.books.Greeting.phrases, 0)
    equal(RPG.character.books.Greeting.chance, 25)
    equal(RPG.character.books.Greeting.alwaysActive, true)
    equal(RPG.character.books.Greeting.category, "thanks")
    addPhrase("Character hello")
    equal(RPG.character.books.Greeting.phrases[1].text, "Character hello")
    equal(RPG.db.books.Greeting.phrases[1].text, "Updated")
    equal(frame.fields.macro:GetText(), '/rpg say character "Greeting"')
    click("Global")
    equal(popup, nil)
    equal(frame.phrases[1].text, "Updated")
end)

test("moves preserve current phrases, conditions and cooldown history", function()
    fixture()
    edit(1); toggle("social", "guild", true); click("Apply")
    bookSettings({ cooldown = "30" })
    RPG.RecordAttempt("Greeting", 1000, 100, "global")
    click("Move to Character")
    equal(frame.scope, "character")
    equal(RPG.character.books.Greeting.phrases[1].social[1], "guild")
    equal(RPG.CooldownRemaining("Greeting", 1005, 105, "character"), 25)
    assert(RPG.SaveBook(nil, "Greeting", 100, "Other", 0, "global"))
    click("Move to Global")
    equal(frame.scope, "character")
    RPG.DeleteBook("Greeting", "global")
    edit(1); frame.phraseDialog.textInput:EnterText("Updated"); click("Apply")
    click("Move to Global")
    equal(popup, nil)
    equal(frame.scope, "global")
    equal(frame.phrases[1].text, "Updated")
    equal(RPG.db.books.Greeting.phrases[1].text, "Updated")
end)

test("book deletion keeps its captured scope across a changed selection", function()
    fixture()
    assert(RPG.SaveBook(nil, "Greeting", 25, "Character hello", 0, "character"))
    click("Character"); click("Book settings"); click("Delete book")
    click("Global"); accept()
    equal(RPG.character.books.Greeting, nil)
    equal(frame.phrases[1].text, "Global hello")
end)

test("Delete phrasebook is visible and requires confirmation before deleting the selected book", function()
    fixture()
    equal(control("Delete phrasebook").enabled, true)
    click("Delete phrasebook")
    assert(popup.text:find('Global phrasebook "Greeting"', 1, true))
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    popup = nil
    equal(frame.selected, "Greeting")
    click("Delete phrasebook"); accept()
    equal(RPG.db.books.Greeting, nil)
    equal(frame.selected, nil)
    equal(#frame.phrases, 0)
    equal(control("Delete phrasebook").enabled, false)
end)

test("Delete phrasebook removes only the selected scope and selects a remaining book", function()
    fixture()
    assert(RPG.SaveBook(nil, "Greeting", 25, "Character hello", 0, "character"))
    assert(RPG.SaveBook(nil, "Other", 50, "Keep this", 0, "character"))
    click("Character")
    equal(frame.selected, "Greeting")
    click("Delete phrasebook"); accept()
    equal(RPG.character.books.Greeting, nil)
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    equal(frame.selected, "Other")
    equal(frame.phrases[1].text, "Keep this")
    equal(control("Delete phrasebook").enabled, true)
end)

test("import form has one text field and one Import action", function()
    fixture()
    click("Import")
    local fields, actions = 0, 0
    for _, item in ipairs(widgets) do
        local parent = item.parent
        while parent and parent ~= frame.transfer do parent = parent.parent end
        if parent == frame.transfer and visible(item) then
            if item.kind == "EditBox" then fields = fields + 1 end
            if item.kind == "Button" and item.text == "Import" then actions = actions + 1 end
            assert(item.text ~= "Review import" and item.text ~= "Import as new")
        end
    end
    equal(fields, 1)
    equal(actions, 1)
end)

test("Import is emphasized at bottom right with Cancel beside it, separate from Export", function()
    fixture()
    click("Import")
    local confirm, cancel = control("Import"), control("Cancel")
    equal(confirm.template, "SharedGoldRedButtonSmallTemplate")
    equal(confirm.point, "BOTTOMRIGHT")
    equal(cancel.template, "SharedButtonSmallTemplate")
    equal(cancel.point, "RIGHT")
    equal(cancel.relativeTo, confirm)
    equal(cancel.relativePoint, "LEFT")
    assert(cancel.x < 0 and cancel.y == 0)
    frame.transfer.textInput:EnterText(bookTransfer("Cancelled", "Hello"))
    click("Cancel")
    equal(frame.transfer:IsShown(), false)
    equal(frame.selected, "Greeting")
    equal(RPG.db.books.Cancelled, nil)
    click("Export")
    equal(visible(confirm), false)
    equal(visible(cancel), false)
    local close = control("Close")
    click("Close")
    click("Import")
    equal(visible(close), false)
    equal(visible(confirm), true)
    equal(visible(cancel), true)
    equal(frame.transfer.textInput:GetText(), "")
end)

test("failed import reports the input line without changing the edited book", function()
    fixture()
    edit(1); frame.phraseDialog.textInput:EnterText("Existing edit"); click("Apply")
    click("Import")
    frame.transfer.textInput:EnterText(bookTransfer("Conditions", "General\n\n[social=typo] Bad"))
    click("Import")
    equal(frame.transfer:IsShown(), true)
    assert(frame.transfer.status:GetText():find("Import failed:", 1, true))
    assert(frame.transfer.status:GetText():find("Line 9:", 1, true))
    equal(frame.phrases[1].text, "Existing edit")
    equal(frame.selected, "Greeting")
    equal(popup, nil)
    equal(RPG.db.books.Greeting.phrases[1].text, "Existing edit")
    click("Cancel")
    equal(frame.phrases[1].text, "Existing edit")
end)

test("Import parses the current paste on each click and a corrected paste succeeds", function()
    fixture()
    click("Import")
    frame.transfer.textInput:EnterText(bookTransfer("Earlier", "Old paste"))
    frame.transfer.textInput:EnterText(bookTransfer("Bad", "[social=typo] Invalid paste"))
    click("Import")
    equal(frame.transfer:IsShown(), true)
    equal(frame.selected, "Greeting")
    frame.transfer.textInput:EnterText(bookTransfer("Current", "Corrected paste"))
    assert(not frame.transfer.status:GetText():find("Import failed:", 1, true))
    click("Import")
    equal(frame.transfer:IsShown(), false)
    equal(frame.selected, "Current")
    equal(frame.phrases[1].text, "Corrected paste")
    equal(RPG.db.books.Current.phrases[1].text, "Corrected paste")
    equal(RPG.db.books.Earlier, nil)
    equal(RPG.db.books.Bad, nil)
end)

test("import saves a new book immediately and selects it with usable macros and editable conditions", function()
    fixture()
    bookSettings({ chance = "0", cooldown = "30", alwaysActive = true })
    importText(bookTransfer("Conditions", "[ SOCIAL = Guild, Recent-Group ][reaction=Friendly][target=Humanoid] Hello, {target}!\nGeneral"))
    equal(frame.selected, "Conditions")
    equal(frame.book.chance, 5)
    equal(frame.book.cooldownSeconds, 0)
    equal(frame.book.alwaysActive, false)
    equal(#frame.phrases, 2)
    equal(frame.phraseIndex, 1)
    equal(frame.fields.macro:GetText(), '/rpg say global "Conditions"')
    equal(control("Delete phrasebook").enabled, true)
    equal(control("Move to Character").enabled, true)
    equal(control("Conditions").highlighted, true)
    equal(#RPG.db.books.Conditions.phrases, 2)
    equal(RPG.db.books.Conditions.chance, 5)
    equal(RPG.db.books.Conditions.cooldownSeconds, 0)
    equal(RPG.db.books.Conditions.alwaysActive, false)
    equal(frame.book, RPG.db.books.Conditions)
    edit(1)
    equal(frame.phraseDialog.selectors.target:GetText(), "Humanoid")
    equal(frame.phraseDialog.selectors.social:GetText(), "Guildmate or Recent ally")
    click("Cancel")
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    equal(#RPG.db.books.Greeting.phrases, 1)
    click("Greeting"); click("Conditions")
    equal(popup, nil)
    equal(frame.phrases[2].text, "General")
    equal(frame.fields.macro:GetText(), '/rpg say global "Conditions"')
end)

test("import requires a name in the whole-book text and preserves the current book on missing metadata", function()
    fixture()
    click("Import")
    for _, text in ipairs({ "[social=guild] Hello", bookTransfer("", "Hello"), (bookTransfer("Missing", "Hello"):gsub("name: Missing\n", "")) }) do
        frame.transfer.textInput:EnterText(text); click("Import")
        equal(frame.transfer:IsShown(), true)
        assert(frame.transfer.status:GetText():lower():find("name", 1, true))
        equal(frame.selected, "Greeting")
        equal(frame.phrases[1].text, "Global hello")
        equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    end
end)

local wholeBook = "# RPG Phrasebook 1\nname: Imported\nchance: 1.25\ncooldown: 12\nalways-active: true\n\n[social=recent-group] Together again, {target}!"
test("whole-book import saves every setting and survives reinitialization", function()
    fixture()
    importText(wholeBook)
    equal(frame.selected, "Imported")
    equal(frame.book.chance, 1.25)
    equal(frame.book.cooldownSeconds, 12)
    equal(frame.book.alwaysActive, true)
    equal(RPG.db.books.Imported.chance, 1.25)
    equal(RPG.db.books.Imported.cooldownSeconds, 12)
    equal(RPG.db.books.Imported.alwaysActive, true)
    equal(RPG.db.books.Imported.phrases[1].social[1], "recent-group")
    click("Book settings")
    frame.fields.name:EnterText("Unapplied form")
    click("Cancel")
    click("Export")
    local exported = assert(RPG.ImportPhrasebook(frame.transfer.textInput:GetText()))
    equal(exported.name, "Imported")
    equal(exported.chance, 1.25)
    click("Close")
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    fixture(RPG.db)
    click("Imported")
    equal(frame.book.chance, 1.25)
    equal(frame.book.cooldownSeconds, 12)
    equal(RPG.db.books.Imported.alwaysActive, true)
end)

test("repeated imports qualify duplicate names without overwriting existing books", function()
    fixture()
    assert(RPG.SaveBook(nil, "Hello", 50, "Existing other"))
    local original = RPG.db.books.Hello
    for number = 1, 2 do
        importText(bookTransfer("Hello", "Imported greeting"))
        local expected = "Hello (" .. number .. ")"
        equal(frame.selected, expected)
        assert(frame.status:GetText():find(expected, 1, true))
        equal(RPG.db.books[expected].phrases[1].text, "Imported greeting")
    end
    importText(bookTransfer("hELLO", "Different casing"))
    equal(RPG.db.books["hELLO (3)"].phrases[1].text, "Different casing")
    equal(RPG.db.books.Hello, original)
    equal(original.phrases[1].text, "Existing other")
    equal(original.chance, 50)
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
end)

test("invalid imported names fail without creating or changing a book", function()
    fixture()
    click("Import")
    for _, name in ipairs({ "", string.rep("é", 33), "Bad|Name", 'Bad"Name', "Bad\tName" }) do
        frame.transfer.textInput:EnterText(bookTransfer(name, "Hello")); click("Import")
        equal(frame.transfer:IsShown(), true)
        assert(frame.transfer.status:GetText():find("Import failed:", 1, true))
        equal(frame.selected, "Greeting")
        equal(#RPG.BookNames("global"), 1)
    end
end)

test("import creates books and resolves duplicate names only in the chosen scope", function()
    fixture()
    assert(RPG.SaveBook(nil, "Imported", 50, "Global original"))
    assert(RPG.SaveBook(nil, "Imported (1)", 50, "Global copy"))
    click("Character")
    importText(wholeBook)
    equal(RPG.character.books.Imported.chance, 1.25)
    importText(wholeBook)
    equal(RPG.character.books["Imported (1)"].chance, 1.25)
    equal(RPG.character.books["Imported (1)"].alwaysActive, true)
    equal(RPG.db.books.Imported.phrases[1].text, "Global original")
    equal(RPG.db.books["Imported (1)"].phrases[1].text, "Global copy")
end)

test("import keeps applied edits and switches to the new book immediately", function()
    fixture()
    addPhrase("Applied edit")
    importText(wholeBook)
    equal(popup, nil)
    equal(frame.transfer:IsShown(), false)
    equal(frame.selected, "Imported")
    equal(RPG.db.books.Greeting.phrases[2].text, "Applied edit")
    equal(RPG.db.books.Imported.phrases[1].text, "Together again, {target}!")
end)

test("a failed import save keeps the dialog open and the current book unchanged", function()
    fixture()
    local original, saveBook = RPG.db.books.Greeting, RPG.SaveBook
    RPG.SaveBook = function() return nil, "Could not save the new book." end
    importText(wholeBook)
    RPG.SaveBook = saveBook
    equal(frame.transfer:IsShown(), true)
    assert(frame.transfer.status:GetText():find("Import failed: Could not save the new book.", 1, true))
    equal(frame.transfer.textInput:GetText(), wholeBook)
    equal(frame.selected, "Greeting")
    equal(RPG.db.books.Greeting, original)
    equal(RPG.db.books.Imported, nil)
    click("Import")
    equal(frame.transfer:IsShown(), false)
    equal(RPG.db.books.Imported.chance, 1.25)
end)

test("export includes the latest literal text and condition tags and its copy field is read only", function()
    fixture()
    edit(1); frame.phraseDialog.textInput:EnterText("[quiet] Hello, {target}!")
    toggle("social", "guild", true); click("Apply")
    bookSettings({ chance = "0", alwaysActive = true })
    click("Export")
    local exported = frame.transfer.textInput:GetText()
    equal(assert(RPG.ImportPhrasebook(exported)).alwaysActive, true)
    frame.transfer.textInput:EnterText("Accidental typing")
    equal(frame.transfer.textInput:GetText(), exported)
    equal(frame.transfer.textInput.allSelected, true)
    click("Phrases only")
    equal(frame.transfer.textInput:GetText(), "[social=guild] \\[quiet] Hello, {target}!")
    click("Close")
    equal(RPG.db.books.Greeting.phrases[1].text, "[quiet] Hello, {target}!")
end)

test("large phrase lists reuse rows and store edits without losing the selection", function()
    fixture()
    local lines = {}
    for index = 1, 1000 do lines[index] = "[social=guild] Phrase " .. index end
    importText(bookTransfer("Large book", table.concat(lines, "\n")))
    equal(#RPG.db.books["Large book"].phrases, 1000)
    assert(#frame.phraseRows <= 8)
    edit(900); frame.phraseDialog.textInput:EnterText("Edited 900"); toggle("social", "recent-group", true); click("Apply")
    edit(1000)
    equal(frame.phraseDialog.textInput:GetText(), "Phrase 1000")
    click("Cancel")
    equal(frame.phraseIndex, 1000)
    equal(#RPG.db.books["Large book"].phrases, 1000)
    equal(RPG.db.books["Large book"].phrases[900].text, "Edited 900")
    equal(RPG.db.books["Large book"].phrases[900].social[2], "recent-group")
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    assert(#frame.phraseRows <= 8)
end)

test("private previews use stored text and conditions even with Always active", function()
    fixture()
    importText(bookTransfer("Preview book", "[target=humanoid] [reaction=friendly] [social=guild] Hello, {target}!"))
    bookSettings({ chance = "0", alwaysActive = true })
    local oldName, oldType, oldReaction, oldPlayer, oldGuild = UnitName, UnitCreatureType, UnitReaction, UnitIsPlayer, UnitIsInMyGuild
    local guild = true
    UnitName = function() return "Mr", "Corpse" end
    UnitCreatureType = function() return "Humanoid", 7 end
    UnitReaction = function() return 5 end
    UnitIsPlayer = function() return true end
    UnitIsInMyGuild = function() return guild end
    local oldRandom = math.random
    math.random = function(size) equal(size, 1); return 1 end
    click("Preview")
    equal(printed[#printed], "Preview (chance ignored): Hello, Mr Corpse!")
    guild = false
    math.random = function() error("social mismatch must not select even with Always active") end
    click("Preview")
    assert(printed[#printed]:find("No phrases match", 1, true))
    equal(RPG.db.books.Greeting.phrases[1].text, "Global hello")
    math.random = oldRandom
    UnitName, UnitCreatureType, UnitReaction, UnitIsPlayer, UnitIsInMyGuild = oldName, oldType, oldReaction, oldPlayer, oldGuild
end)

test("announcement options apply immediately without altering book edits", function()
    fixture()
    addPhrase("New line")
    click("Options")
    for _, item in ipairs(widgets) do
        if item.kind == "CheckButton" and visible(item) and item.Text:GetText():find("Disable announcements", 1, true) then setCheck(item, true) end
    end
    equal(RPG.db.disableInPvP, true)
    equal(RPG.db.disableInDungeons, true)
    frame.fields.sharedCooldown:EnterText("-1"); click("Set")
    equal(RPG.db.cooldownSeconds, 0)
    frame.fields.sharedCooldown:EnterText("12"); click("Set")
    equal(RPG.db.cooldownSeconds, 12)
    click("Close")
    equal(RPG.db.books.Greeting.phrases[2].text, "New line")
end)

test("malformed saved conditions are reported and importing a new book leaves the original intact", function()
    fixture({ books = { Broken = { chance = 100, phrases = { { text = "Restricted", social = { "unknown" } } } } } })
    equal(#frame.phrases, 0)
    assert(frame.status:GetText():find("invalid", 1, true))
    equal(control("Add phrase").enabled, false)
    equal(control("Book settings").enabled, false)
    equal(RPG.db.books.Broken.phrases[1].social[1], "unknown")
    importText(bookTransfer("Repaired", "[social=guild] Repaired"))
    equal(RPG.db.books.Broken.phrases[1].social[1], "unknown")
    equal(RPG.db.books.Repaired.phrases[1].social[1], "guild")
end)

test("Say and Whisper macro choices survive scoped moves and renames without changing book data", function()
    fixture()
    local saved = RPG.db.books.Greeting
    click("Whisper")
    equal(frame.fields.macro:GetText(), '/rpg whisper global "Greeting"')
    equal(control("Whisper").highlighted, true)
    equal(control("Say").highlighted, false)
    equal(RPG.db.books.Greeting, saved)
    frame.fields.macro:EnterText("Accidental typing")
    equal(frame.fields.macro:GetText(), '/rpg whisper global "Greeting"')
    click("Move to Character")
    equal(frame.fields.macro:GetText(), '/rpg whisper character "Greeting"')
    bookSettings({ name = "Renamed" })
    equal(frame.fields.macro:GetText(), '/rpg whisper character "Renamed"')
    RPG.ToggleUI(); RPG.ToggleUI()
    equal(frame.delivery, "whisper")
    click("Say")
    equal(frame.fields.macro:GetText(), '/rpg say character "Renamed"')
    equal(RPG.character.books.Renamed.delivery, nil)
end)

test("category and reply selectors respect Cancel, apply immediately and round trip through transfer", function()
    fixture()
    local function choose(key, caption)
        frame.fields[key].scripts.OnClick(frame.fields[key]); click(caption)
    end
    click("Book settings")
    equal(frame.fields.category:GetValue(), "none")
    equal(frame.fields.respondsTo:GetValue(), "none")
    equal(frame.fields.replyMode:GetValue(), "ignore")
    choose("category", "Greeting"); choose("respondsTo", "Greeting"); choose("replyMode", "Prompt")
    click("Cancel")
    equal(frame.book.category, "none")
    click("Book settings")
    equal(frame.fields.category:GetValue(), "none")
    choose("category", "Thanks"); choose("respondsTo", "Greeting"); choose("replyMode", "Prompt")
    click("Apply")
    equal(frame.book.category, "thanks"); equal(frame.book.replyMode, "prompt")
    equal(RPG.db.books.Greeting.replyMode, "prompt")
    click("Export")
    local exported = frame.transfer.textInput:GetText()
    assert(exported:find("category: thanks\nresponds-to: greeting\nreply-mode: prompt", 1, true))
    frame.transfer:Hide()
    equal(RPG.db.books.Greeting.replyMode, "prompt")
    importText(exported)
    equal(frame.selected, "Greeting (1)")
    equal(RPG.db.books["Greeting (1)"].category, "thanks")
    equal(RPG.db.books["Greeting (1)"].respondsTo, "greeting")
    equal(RPG.db.books["Greeting (1)"].replyMode, "prompt")
    fixture(RPG.db)
    equal(frame.book.category, "thanks"); equal(frame.book.replyMode, "prompt")
end)

test("reply prompt shows exact choices, scrolls large books and dismisses without speaking", function()
    fixture()
    local request = { sender = "Borin Stone", name = "Responses", category = "greeting", channel = "SAY", choices = {} }
    for index = 1, 1000 do request.choices[index] = "Reply " .. index end
    local chosen, dismissed
    RPG.interactions = {
        Reply = function(_, active, phrase) equal(active, request); chosen = phrase; RPG.ShowReplyPrompt(nil) end,
        Finish = function(_, active) dismissed = active end,
    }
    RPG.ShowReplyPrompt(request)
    local reply
    for _, item in ipairs(widgets) do if item.name == "RPGReplyFrame" then reply = item end end
    assert(reply and reply:IsShown())
    equal(reply.heading:GetText(), "Borin Stone sent you a greeting.")
    assert(reply.help:GetText():find("say aloud", 1, true))
    equal(#reply.rows, 5)
    reply.scroll:SetVerticalScroll(999 * 60)
    click("Reply 1000"); equal(chosen, "Reply 1000"); equal(reply:IsShown(), false)
    equal(dismissed, nil)
    RPG.ShowReplyPrompt(request)
    click("Dismiss"); equal(dismissed, request)
    equal(reply:IsShown(), false)
    equal(#reply.rows, 5)
    RPG.interactions = nil
end)

print(passed .. " UI tests passed.")
