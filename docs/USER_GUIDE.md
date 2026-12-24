# RPG Phrasebooks user guide

[Getting started](../README.md) · [Phrasebook instructions for agents](../PHRASEBOOK_AGENT_GUIDE.md)

This guide covers editing, settings, and everyday use. The
[agent guide](../PHRASEBOOK_AGENT_GUIDE.md) is the complete reference for generating
import text; no repository download or code verification is needed to create books.

- [Startup and version notices](#startup-and-version-notices)
- [Books and scopes](#books-and-scopes)
- [Editing and saving](#editing-and-saving)
- [Settings and announcement options](#settings-and-announcement-options)
- [Categories and replies](#categories-and-replies)
- [Import and export](#import-and-export)
- [Target conditions](#target-conditions)
- [Weather conditions](#weather-conditions)
  - [Say when weather changes](#say-when-weather-changes)
- [Macros](#macros)
  - [Macro conditionals](#macro-conditionals)

## Startup and version notices

On login or `/reload`, a private startup message shows **RPG Phrasebooks:** in
blue and the installed version in white. The first time your account runs each
version, the same line also includes a short summary of what's new. This is
remembered across `/reload`, client restarts, and characters, so later startups
show the version alone.

RPG announces its version through hidden addon messages to your guild and current
party, raid, or instance group. It also announces when joining a new group or
guild. Packets contain the installed version and a message type. Other copies
with a newer version wait briefly before answering; hearing an equal or newer
answer cancels a pending reply. Bursts of requests are combined, with at least
30 seconds between this client's sends on each channel.

If RPG hears a newer version, it collects replies briefly and prints one private
notice per login or UI reload. Check CurseForge for the reported version. The
other player must have a build that supports version checks; this is a report
from another player's installed copy.

Development installations log sent and received announcements and replies, plus
cancelled or skipped sends, in private chat. Incoming logs identify the player,
version, and whether it is an announcement or reply, even when no response is
needed. Release ZIPs disable these comms
diagnostics by default. **Show debug rolls and addon messages** in Options also
enables hidden-message diagnostics in either build, including incoming and
outgoing social packets, send results, and reasons a response was skipped.
Logs appear privately in your chat window.

## Books and scopes

The first launch creates a **Global** book named **Shadow Bolt**, with a **5%**
chance and the phrases **Burn!**, **Die!**, and **Begone!**. Existing phrasebooks
remain in Global when upgrading.

Choose **Global** to share books across characters on the same account and
installation, or **Character** to save them only for the character you are
playing. Names must be unique within each tab, ignoring capitalization. Book
names can contain up to 64 UTF-8 bytes.

An unqualified command such as `/rpg say "Greetings"` uses the Character book
first, then Global if no Character book has that name. A chance miss, cooldown,
or unmatched target on the Character book does not fall back to Global. To
choose explicitly, quote the name and include the scope:

```text
/rpg say global "Shadow Bolt"
/rpg say character "Greetings"
```

Explicit scopes also work with `whisper` and `preview`. The editor's copyable
command includes its selected scope. Choose **Say** or **Whisper** beside that
field to change delivery for the editor session; this choice is separate from
the saved book and its transfer format.

Use **Move to Character** or **Move to Global** to move a saved book with its
phrases, settings, and cooldown history on the current character. A duplicate
name in the destination prevents the move. Update macros after renaming a book
or moving one whose command specifies a scope.

## Editing and saving

Choose **New phrasebook**, enter a name, and click **Apply**. RPG saves and
selects the empty book in the current scope. You can change the default 5%
chance and other settings now or later in **Book settings**.

Use **Add phrase** to enter spoken text, or click an existing row to edit it.
Each row shows its text and conditions. Hover to read the full contents.

Use **Creature type**, **Attitude**, and **Relationship** for
[target conditions](#target-conditions). Use **Weather** and **Weather intensity**
for [local weather](#weather-conditions). Check the values you want and click
**Done**, or choose **Any** to remove that group's restriction.

**Insert target name** inserts `{target}` at the cursor. The byte count helps
keep spoken text within 255 UTF-8 bytes. This field accepts literal text: typing
`[social=guild]` does not create a condition. Use the selectors for conditions;
tag syntax is for imported text.

In a phrase dialog or **Book settings**, **Apply** saves changes immediately.
Macros, previews, and exports use those changes right away. **Cancel** or closing
the editor discards only the changes still open in the dialog. Escape closes an
open choice menu first, then cancels the dialog. WoW writes changes to disk on
logout or `/reload`.

**Delete phrase** removes that line immediately. Deleting the last line leaves
the book and its settings intact. To remove the whole book, click **Delete
phrasebook** and confirm.

Empty books stay silent. Once a book has a phrase, **Preview** and **Export**
become available. **Preview** prints one matching phrase privately, ignoring
chance and cooldowns. If nothing qualifies, it explains why.

## Settings and announcement options

### Chance and cooldowns

A book's chance accepts 0–100, including decimals. Each eligible invocation gets
an independent chance check: 5% does not guarantee one message every twenty
presses. A passing check selects uniformly among usable entries. Duplicate
entries each have their own place in that selection.

**Book cooldown** limits the selected book. **Shared cooldown** in **Options**
limits ordinary books across both scopes. Both default to 0 (off), accept
decimal seconds, and allow values up to 86400 seconds. For example, a shared
cooldown of 10 seconds and a Shadow Bolt cooldown of 30 seconds allow another
ordinary book after 10 seconds while Shadow Bolt waits 30 seconds.

Say and whisper share these limits. Chance misses, unmet phrase conditions, and
previews do not start a cooldown. A send attempt accepted by the chat API reserves
the cooldown even if no delivery confirmation arrives. Cooldowns survive reloads
and can still be active after editing, renaming, or moving a book. Their history
is separate for each character; the shared cooldown setting is account-wide.
See [cooldown accounting](DEVELOPMENT.md#cooldown-accounting) for implementation
and confirmation details.

### Always active

Enable **Always active** in **Book settings** and click **Apply** to
bypass chance and both cooldown waits, even with chance set to 0. The disabled
chance and book cooldown fields retain their values for when you turn it off.

Phrase conditions, readable-name requirements, location suppression, and WoW
chat restrictions still apply. Always active sends restart the shared cooldown
for ordinary books and record book timing. Turning the flag off restores the
usual checks using that history. The flag does not invoke the book automatically.

### Location suppression and debugging

These account-wide options apply immediately and persist across reloads:

| Option | Effect |
| --- | --- |
| **Disable announcements in battlegrounds and arenas** | Silences books throughout those instances, including preparation; outdoor PvP and duels are unaffected. |
| **Disable announcements in dungeon instances** | Silences books inside dungeons; raids and outdoor groups are unaffected. |
| **Show debug rolls and addon messages (only you)** | Reports chance results, hidden incoming/outgoing RPG messages, API send results, and reasons for skipped replies privately. |

Both suppression options apply to Always active books and leave spell casts,
editing, and private previews available. Skipped announcements are not queued
for later. All three options default to off.

Debug **PASS** means the chance check passed, not that chat was delivered.
**ALWAYS ACTIVE** indicates that chance was bypassed. A 0% ordinary book, active
cooldown, or suppressed location skips the roll. Use `/rpg status` to inspect
remaining waits and the last confirmed message; `/rpg list` shows saved books
and their settings.

## Categories and replies

In **Book settings**, choose a **Category** for a book you want to use to start
an interaction: **Greeting**, **Goodbye**, **Thanks**, or **Congratulations**.
**None** keeps ordinary speech. Click **Apply**.

When you invoke a categorized book while targeting a player, RPG speaks its
phrase normally. After your client receives the matching chat confirmation,
RPG sends a hidden category notification to that player. Both players need a
version supporting this feature and permission to exchange addon messages.
An NPC, no readable player target, failed roll, preview, or missing confirmation
produces no notification. This does not scan nearby players or interpret typed
chat.

The recipient writes their own response book and sets **Responds to** to the
incoming category. Its **Reply mode** controls what happens:

| Reply mode | Behavior |
| --- | --- |
| **Ignore** | Does nothing. This is the default for new and existing books. |
| **Prompt** | Shows a private notice and the eligible lines from this book. Click the exact line you want to speak, or dismiss the window. |
| **Auto** | Chooses one eligible line at random and attempts to speak it. If the chat API rejects the attempt, RPG offers the choices in a prompt instead. |

For example, one player's **Greetings** book has **Category: Greeting**. Your
**Greeting replies** book has **Responds to: Greeting**, **Reply mode: Prompt**,
and lines such as `Well met, {target}!` and `A pleasure to see you!`. When they
target you and invoke Greetings, you privately see **Player sent you a
greeting** and can choose either usable line. No book transfer or shared wording
is required.

Replies use the original delivery: a Say gets a Say reply; a whisper gets a
whisper back to its sender. `{target}` in a reply means that sender, even after
you change targets. Creature-type, attitude, and relationship conditions use
readable sender data only when you had that player selected as the notification
arrived. Otherwise those conditions are unavailable; plain lines and sender-name
lines can still qualify. Include some unrestricted lines for responses that
should work without targeting the sender. Weather conditions use your own
local weather, including when you click a prompted reply.

Only one response book is selected: Character books take precedence, then names
sort alphabetically within each scope. A same-named Character book overrides
Global even when set to Ignore. The selected book does not fall back to another
book when its chance, conditions, or cooldown prevent a response.

Chance is checked once before a prompt or automatic reply. Selecting a line
does not reroll it. Shared/book cooldowns and location suppression still apply,
and selecting a line checks them again. Always active bypasses chance and the
usual cooldowns. Prompts expire after 60 seconds, with up to five pending
interactions; duplicate messages and rapid repeated interactions are limited.
Changing or moving the response book invalidates its open prompts.

A reply ends that interaction, including when its book also has a category.
It cannot start an automatic greeting loop. You can still invoke that same book
manually to start a new interaction. Automatic speech remains subject to WoW's
chat restrictions; an accepted API call without a readable confirmation is not
retried or treated as proof of delivery.

You can target yourself to test an interaction. Your own response book still
needs **Responds to: Greeting** (or the chosen category) and **Auto** or
**Prompt**. Chance, book cooldowns and shared cooldowns still apply to a self-test.
Enable **Show debug rolls and addon messages** in Options to trace **Social OUT**,
**Social IN**, the matched book, and any **Social SKIP** reason. **OUT** means
the API queued the hidden message; **IN** means RPG actually received it.
**Social WAIT** means RPG is awaiting ordinary chat confirmation before sending
a notification; after ten seconds without confirmation, debugging reports that
the hidden notification was not sent. Self-tests use the game's actual addon
messaging route and do not create a local substitute for a missing packet.

## Import and export

Choose the intended scope before importing. Import always creates a new
phrasebook, even when an existing book is selected. Existing saved books remain
unchanged.

1. Open **Import** and paste plain text, with no surrounding Markdown fences,
   bullets, or explanations. Use the whole-book format, including its header,
   name, and settings; see the [complete format](../PHRASEBOOK_AGENT_GUIDE.md#whole-book-transfer-format).
2. Click **Import**. The add-on parses the text and reads the name, chance,
   cooldown, Always active, weather trigger, and any category/reply settings directly from it. If parsing fails, the
   dialog shows an error and leaves all books unchanged.
   Invalid phrases identify their input line; correct the text and try again.
3. A duplicate name in the chosen scope receives the first available numbered
   suffix: **Hello**, **Hello (1)**, **Hello (2)**, and so on. Matching ignores
   capitalization. Long names are shortened as needed to keep the suffix within
   the 64-byte limit, preserving complete Unicode characters.
4. A successful import creates and saves the new book immediately, then selects
   it in the editor. Its macro command is ready to copy. Imported tags populate
   the condition selectors.

**Export** opens a copy field containing the current book, selected for **Ctrl+C**.
**Phrases only** copies the tagged list for external editing. Use **Whole book**
to include its settings and import it again.
Editing the copy field does not edit the book,
and the add-on does not access the clipboard directly. Transfers omit scope,
delivery choice, account settings, and cooldown or chat history.

For agent-generated books, share the [agent guide](../PHRASEBOOK_AGENT_GUIDE.md)
and your character description and intended trigger. You can also provide an
export when asking an agent to revise or extend an existing book.

## Target conditions

Target conditions use the **current selected target**. Several values in one group
mean **OR**; different restricted groups mean **AND**. For imports, commas list
alternatives within a tag, and each tag may appear only once per line. Tags are
metadata and are never spoken.

General lines and matching conditional lines share the same random pool; more
specific lines have no priority. Missing or restricted target data cannot satisfy
the corresponding condition. If nothing is usable, RPG stays silent. These rules
apply to previews and Always active books as well as ordinary announcements.

The [agent guide](../PHRASEBOOK_AGENT_GUIDE.md#phrase-syntax) lists every accepted
tag value and the escaping rules for literal leading brackets and backslashes.

### Creature types

Use **Creature type** or `[target=...]` to restrict a phrase to the type WoW
reports. This is not a race, class, or pet family. `not-specified` is a reported
creature type, not the absence of a target.

```text
Burn!
Your suffering has only begun.
[target=undead] Back to the grave!
[target=demon] Your own fire won't save you!
[target=undead,demon] I've dealt with your kind before.
```

With no target, only the two unrestricted lines above can qualify. Repeating a
type within one tag does not increase the phrase's selection odds.

### Friendly, hostile, and neutral targets

Use **Attitude** or `[reaction=...]` for the target's attitude toward your
character. Neutral, attackable creatures remain neutral. Add `neutral` explicitly
if those targets should qualify too.

```text
[reaction=friendly] Earthmother watch over you, {target}.
[target=humanoid] [reaction=friendly] Well met, {target}!
[target=undead] [reaction=friendly] May your spirit find peace, {target}.
[target=beast] [reaction=friendly,neutral] Easy there, {target}.
[reaction=neutral] Peace, {target}. I mean you no harm.
[reaction=hostile] Keep your distance, {target}!
```

All these lines require reaction data and a readable name, so none qualify
without a target. Attitude changes take effect on the next use.

### Guildmates and recent allies

Use **Relationship** or `[social=...]` for players in your guild or recognized
by the client's Recent Allies data:

```text
[social=guild] Good to see you, guildmate!
[social=recent-group] Together again, {target}!
[social=guild,recent-group] Always good to see a familiar face, {target}.
[target=humanoid] [reaction=friendly] [social=guild] Well met, {target}!
```

Recent Allies must be supported, enabled, and loaded; this condition does not
mean every current group member. Guild matching works independently when recent
data is unavailable. NPCs and pets do not match either relationship. A player
matching both gives each eligible phrase only one place in the selection pool.

### Target names

Use the exact, case-sensitive `{target}` placeholder to insert the selected
target's readable name:

```text
Charge!
{target}, face me!
Thundersteak is coming for you, {target}!
[target=undead] Back to the grave, {target}!
[target=demon] Your horns don't impress me, {target}!
```

RPG normally uses a player's first name. Titles or articles such as **Sir**,
**The**, and **Mr** include the surname when available, so **Mr Corpse** stays
`Mr Corpse`. Complete NPC names stay intact. Every placeholder in one line uses
the same name.

Lines needing a name are excluded when none is readable. Expanded text must
also fit within 255 UTF-8 bytes; overlong lines are skipped, never truncated.
Leave room for names and keep a name-free fallback when the book should work
without a target. Only `Charge!` in this example qualifies without one. Saved
and exported text retains the templates; preview and chat show the expanded text.

## Weather conditions

In **Add phrase** or **Edit phrase**, select **Weather**, **Weather intensity**,
or both. For example, choose **Rain** and **Snow** under Weather and **Heavy**
under Weather intensity for a line about finding shelter. Leave **Any** selected
in a group to ignore it. Weather works without a target.

For imports, place the tags before the spoken text.

```text
[weather=clear] A fine day for the road.
[weather=rain] [intensity=light] A little drizzle never hurt anyone.
[weather=rain,snow] [intensity=medium,heavy] Let's get under cover.
[weather=sandstorm] Keep the sand out of your eyes.
[intensity=heavy] We should turn back.
[reaction=friendly] [weather=snow] Mind the ice, {target}.
```

The five weather values are `clear`, `rain`, `snow`, `sandstorm`, and
`miscellaneous`. The last is a distinct type reported by WoW. Clear skies have
no intensity. Leave **Weather intensity** set to **Any** for clear skies.

RPG divides a non-clear weather reading into three ranges.

| Intensity | Reading |
| --- | --- |
| `light` | 0 up to but excluding 1/3 |
| `medium` | 1/3 up to but excluding 2/3 |
| `heavy` | 2/3 through 1 |

Each phrase must match all its groups. The intensity-only example can match
any heavy non-clear weather. If WoW cannot report the weather, lines requiring
it are skipped. If only intensity is missing, type-only lines can still match.
Unrestricted lines share the same random pool as matching weather lines.

RPG checks your local weather when picking a phrase for Say, Whisper, Preview
or a reply. To check what WoW reports, run `/dump C_Weather.GetCurrentWeather()`
in chat.

### Say when weather changes

Select a phrasebook, open **Book settings**, check **Say when weather changes**,
and click **Apply**. The setting defaults to off. When enabled, RPG tries
one public `/say` when WoW reports a change in weather type or a move between
light, medium, and heavy. You can still use the book manually.

For example, light rain becoming heavy rain can trigger a line. Two readings
within light rain count as the same weather. Entering the world, including
after `/reload`, establishes the starting conditions silently. Missing data
doesn't count as a change.

- Phrases match the **new** weather. Include `[weather=clear]` to comment when
  the skies clear. Omit plain lines if the book should speak only in specific
  weather. A book without weather tags can react to any change.
- RPG looks for an enabled book with a matching phrase, checking **Character**
  before **Global**, then alphabetically within each scope. A same-named
  Character book overrides Global even if its trigger is off.
- Only the first matching book gets an attempt. Chance, cooldowns, Always
  active, target conditions, and location suppression work as for manual Say.
  A skipped or blocked attempt ends there. WoW may block automatic chat.
- This trigger never whispers or sends category notifications. The **Say** and
  **Whisper** buttons beside the macro field affect the copied macro only.
- Whole-book exports include `weather-change: true` when enabled. Importing
  that setting enables automatic speech. Clear the checkbox and click **Apply**
  to switch it off. Use `/rpg list` to see which books have the trigger enabled.

## Macros

The [README quick start](../README.md#quick-start) has a basic spell macro.
RPG invokes the book on the macro press, regardless of whether the spell starts,
succeeds, or finishes. Phrase text is never executed as commands.

To exclude missing, dead, or non-attackable targets before casting and invoking:

```text
#showtooltip Shadow Bolt
/stopmacro [noexists][dead][noharm]
/cast Shadow Bolt
/rpg say global "Shadow Bolt"
```

These checks do not prove that the cast worked; range, line of sight, mana,
cooldowns, and interruptions still matter. Target conditions and `{target}` use the
selected target even if a spell macro casts at a mouseover, focus, or the player.

The PvP and dungeon suppression options can silence announcements while
leaving the other lines of your macro available.

For greetings, invoke a book directly with `/rpg say character "Greetings"`.
Use `whisper` to send to the selected player, whose full first name, surname,
and player identity must be readable. An invalid whisper target is skipped with
a private explanation and no public-chat fallback. The recipient and phrase
are captured together, so changing targets cannot redirect a pending attempt.

WoW may restrict add-on chat even when a built-in `/say` macro works. RPG skips
known chat lockdowns, does not queue retries, and cannot guarantee combat
announcements. Use **Preview** for a private check and debug output to identify
chance, target, location, or cooldown skips.

### Macro conditionals

Start the arguments to `/rpg` with a bracketed WoW condition. Put a complete
RPG command after each condition and separate branches with semicolons. Write
`/rpg` once per line. For example, this macro privately previews the combat
book in combat and the ordinary greeting otherwise.

```text
/rpg [combat] preview character "Battle Greeting"; preview global "Greetings"
```

WoW checks the branches from left to right. **Only the first match runs.**
A final command without brackets or with `[]` is an optional fallback. If
nothing matches, RPG stays silent, even with debugging enabled. It opens no
editor, makes no roll, starts no cooldown, and sends no message or interaction.
Other lines in the macro run as usual.

Each branch uses normal RPG syntax. Quote names with spaces. Specify
`character` or `global` to select that scope, or omit it to prefer Character.
The chosen command follows the usual rules for chance, cooldowns, Always
active, location suppression, and phrase conditions. A failed roll, unavailable
book, or skipped whisper **never tries a later branch**. Use `preview` to test
the selection privately without chance or cooldowns.

#### Hunters

Choose by active pet family. The explicit fallback also covers having no pet.

```text
/petattack
/rpg [pet:bear] say character "Bear Attack"; [pet:boar] say character "Boar Attack"; [] say character "Pet Attack"
```

Choose by pet name instead. Replace the examples with your pets' names.

```text
/petattack
/rpg [pet:Mauljin] say character "Bear Attack"; [pet:Hambo] say character "Boar Attack"
```

Use commas inside one pair of brackets to require every condition. This
version only tries to speak in combat with one of the specified pets.

```text
/rpg [combat,pet:bear] say "Bear Attack"; [combat,pet:boar] say "Boar Attack"
```

#### Warriors and other classes

Warriors can choose by stance. Check the stance or form numbers on your
character. These commands invoke books named after abilities without casting them.

```text
/rpg [stance:1] say "Charge"; [stance:3] say "Intercept"
```

Any class can switch greetings in combat or prioritize Shift over Ctrl.

```text
/rpg [combat] say "Battle Greeting"; say "Greetings"
```

```text
/rpg [mod:shift] say "Insults"; [mod:ctrl] say "Compliments"; say "Greetings"
```

A healer can choose by whether the target can be attacked or helped. Neither
branch runs with no target.

```text
/rpg [harm] say "Threats"; [help] say "Greetings"
```

To change delivery while keeping the same book, hold Shift to whisper.

```text
/rpg [mod:shift] whisper character "Greetings"; say character "Greetings"
```

#### How macro conditions and phrase conditions work together

WoW chooses the **command**. RPG then filters **phrases within the chosen book**
using [target conditions](#target-conditions) and [weather conditions](#weather-conditions). For
example, `[pet:bear]` can choose **Bear Attack**, where a phrase tagged
`[target=undead]` only qualifies against undead. WoW's `[harm]` can match an
attackable neutral creature that RPG still classifies as neutral.

**Unit selectors do not retarget RPG.** In the example below, a friendly
mouseover can select the branch. The preview still checks your selected
target and uses that target's name for `{target}`. A `whisper` branch would
also address your selected player, even if you pointed at somebody else.

```text
/rpg [@mouseover,help] preview character "Greetings"
```

#### Client limits

- Keep the [whole WoW macro](https://warcraft.wiki.gg/wiki/Making_a_macro)
  within **255 characters**, including other lines, spaces, and line breaks.
  RPG's 255 UTF-8 byte limit for a spoken phrase is separate.
- The Forever client decides which [native conditions](https://warcraft.wiki.gg/wiki/Macro_conditionals)
  it recognizes. Check pet family names in your client language, stance and
  form numbers, and any modifier keybindings. Chat restrictions still apply.
- Ordinary commands such as `/rpg say "Hello; [friend]"` keep their literal
  names. In conditional lines, WoW interprets the punctuation. Prefer simple
  book names without semicolons in those macros.
