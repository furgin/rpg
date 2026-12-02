# RPG Phrasebooks

A small, dependency-free World of Warcraft Forever addon. Create named phrasebooks, set their chance to trigger, and call them from a macro.

Targets Forever 1.60.1 (interface 16001). The local client version checked during development was 1.60.1.70862.

## Install

Copy the `RPG` folder into your Forever client's `Interface\AddOns` directory:

```text
World of Warcraft/
  _forever_/
    Interface/
      AddOns/
        RPG/
          RPG.toc
          Core.lua
          Phrases.lua
          Editor.lua
          UI.lua
          RPG.lua
```

Restart WoW after the first installation and enable **RPG Phrasebooks** in the AddOns list. Type `/rpg` to open the editor.

## Phrasebooks

The first launch creates a Global example: **Shadow Bolt**, **5%**, with **Burn!**, **Die!**, and **Begone!**. Existing phrasebooks remain in Global when upgrading.

Choose **Global** or **Character**, like the macro window. Global books are shared across characters on the same WoW account and installation; Character books are saved only for the character you are playing. Use **New phrasebook**, enter a name unique within that tab and a chance from 0 to 100, and click **Apply**. Then use **Add phrase** or **Import** to fill its list. Click **Save** to keep the book. Decimal percentages are accepted. Each phrase's spoken text can contain up to 255 UTF-8 bytes, excluding conditions, and book names up to 64 bytes. Each eligible list entry has equal selection odds.

Names are matched without regard to capitalization. The same name can exist in both tabs. An unqualified `/rpg say "Name"`, `/rpg whisper "Name"`, or `/rpg preview "Name"` command uses the Character book first, then Global if no Character book has that name. A chance miss or cooldown on the Character book does not fall back to Global. The editor's copyable macro command explicitly targets its selected tab:

```text
/rpg say global "Shadow Bolt"
/rpg say character "Shadow Bolt"
```

Explicit scopes require a quoted name and also work with `/rpg whisper` and `/rpg preview`. They only search the specified scope. `/rpg list` and `/rpg status` show both scopes with labels. Choose **Say** or **Whisper** beside the copyable macro command to change its delivery. This choice lasts for the editor session and is separate from the saved book and its import/export format.

Use **Move to Character** or **Move to Global** to move a saved book, including its chance, phrases, cooldown, and **Always active** flag. A move refuses a duplicate name in the destination. Its cooldown history is preserved on the current character. Update any macro that explicitly named the old scope; renaming also requires updating macros that use the old name. All saved changes are written to disk by WoW on logout or `/reload`. Closing the editor retains an unsaved draft for the current session; selecting another book, switching tabs, or moving a book asks before discarding unsaved edits.

**Preview** prints a random phrase that matches your current target privately in your chat window, ignoring the chance and cooldowns. It does not send anything to other players. If no phrases qualify, it prints an explanation instead.

## Editing phrases

The main window shows your phrasebooks on the left and a wide phrase table on the right. Each row has its spoken text and a readable **Conditions** column, such as **Creature type: Humanoid / Attitude: Friendly / Relationship: Guildmate**. Hover a row to read its full text and all conditions. Click it to open a separate **Edit phrase** dialog. No tag syntax is needed in this editor.

Use **Add phrase** to open a new phrase dialog. Existing phrases also have **Delete phrase** inside their editor. **Insert target name** inserts `{target}` at the text cursor. The byte count helps keep the spoken text within the 255-byte limit. Text typed in this field is literal: typing `[social=guild]` does not add a condition; choose **Guildmate** from the Relationship selector instead.

The phrase dialog has three labelled selectors: **Creature type**, **Attitude**, and **Relationship**. Click a selector to open its choices, check any values that may match, then click **Done**. Choose **Any** to remove that group's restriction. A phrase can match any selected value in a group, and must match every restricted group. Creature type offers all supported types, Attitude offers Friendly/Neutral/Hostile, and Relationship offers Guildmate/Recent ally. **Any target** in a row means no conditions are selected; `{target}` still needs a readable name when used.

**Apply** validates the phrase and updates the book draft. **Cancel** discards the phrase dialog's text and condition edits, including a new phrase that has not been applied. Escape closes an open choice menu first, then cancels the dialog. The main **Save** button validates and saves the complete book draft; **Preview** uses that draft privately. Closing and reopening `/rpg` keeps applied draft edits and cancels open dialogs. Unsaved drafts are not retained across `/reload`. The list reuses visible rows so large generated books do not create a button for every phrase.

Use **Book settings** to change the name, chance, cooldown, or Always active flag in a separate Apply/Cancel dialog. **Delete book** is also there and asks for confirmation. **Options** contains the account-wide announcement suppression, debug, and shared cooldown settings; these apply immediately. Import and Export have their own dialogs.

## Import and export

Use **Import** for lists generated outside WoW. Paste one phrase per line, optionally using the existing condition tags documented below, then click **Review import**. Invalid input shows a line-numbered error and leaves both the current draft and the saved book untouched. Reviewing valid input shows the phrase count and replacement or append behavior. Changing the paste invalidates the review.

By default, **Import to draft** replaces the current phrase list. Check **Append to current phrases** to add entries at the end, keeping existing order, duplicate entries, and current book settings. Imported conditions populate the phrase's named selectors automatically. Click **Save** in the main editor to keep the result. Close the import dialog to cancel without changing the draft.

**Export** opens a copy field with the entire draft, including unsaved edits, selected for **Ctrl+C**. Choose **Phrases only** for the familiar tagged list, or **Whole book** to include its name, chance, cooldown, and Always active flag. Editing the copy field does not change the book. The add-on does not access the clipboard directly.

Whole-book transfers use this human-readable format:

```text
# RPG Phrasebook 1
name: Greetings
chance: 5
cooldown: 10
always-active: false

[social=guild] Good to see you, guildmate!
[social=recent-group] Together again, {target}!
[target=humanoid] [reaction=friendly] Hello, {target}!
```

All four settings are required after the version header, followed by a blank line and the phrases. Existing generated lists without a header remain accepted. Whole-book import offers **Use imported name and settings** and shows those values during review; uncheck it to import just the phrases. Append always keeps the current settings. Scope is chosen in the editor, and transfers do not include account settings, cooldown history, or recent chat history.

To create a separate book from an export, choose the intended scope and **New phrasebook** before importing. Importing settings into a selected book changes that book's draft name and settings; Save then renames or updates it. A name collision leaves existing books intact and asks you to choose another name.

For an external generator, ask for one phrase per line with optional `[target=...]`, `[reaction=...]`, and `[social=...]` tags, or provide the whole-book example above. Do not include Markdown fences, bullets, or explanations in the paste. Text beginning with a literal `[` or `\` needs the escape described below in the transfer format; the structured spoken-text field handles these characters directly.

## Always active

Select a book, open **Book settings**, enable **Always active**, click **Apply**, then **Save**. Every `/rpg say` or `/rpg whisper` invocation bypasses chance (even at 0%) and shared and book cooldowns. Creature-type, reaction, and social conditions always apply, along with the options that disable announcements in battlegrounds, arenas, and dungeon instances. Selection remains uniform among matching, usable phrases. Editor and slash-command previews always respect target conditions, including when Always active has been applied to an unsaved book draft.

In Book settings, **Always active** appears below the name. Checking it immediately grays out and disables the chance and book cooldown fields. Their values are preserved and become editable again when it is unchecked.

**These sends still start or restart the shared cooldown for ordinary books.** For example, a greeting during a 10-second shared wait makes other books wait a fresh 10 seconds, while the always active book can speak again immediately. Book timing is also recorded, so turning the flag off restores the normal cooldown rules using the latest history. See [cooldowns](#cooldowns-and-the-last-confirmed-message) for send and confirmation timing.

The flag does not create automatic announcements: you still invoke the book through its macro or slash command. `{target}` still requires a readable target name, expanded messages must fit within 255 UTF-8 bytes, and WoW chat restrictions still apply. Lines without usable text cannot be sent. Chance and cooldown settings stay saved for when the flag is turned off.

New books default to off. The old **Ignore shared cooldown** checkmark migrates to **Always active** in both Global and Character books; checked books bypass chance and both cooldown waits. Explicit new settings, including off, survive subsequent loads. The flag follows renames and moves and has the same Save and unsaved-draft behavior as other book fields.

## Target conditions and tagged paste

Paste generated phrases through **Import**. Untagged lines have no creature-type, reaction, or social restriction. An optional tag at the start of a line limits that phrase to the listed creature types, including in **Always active** books:

```text
Burn!
Your suffering has only begun.
[target=undead] Back to the grave!
[target=demon] Your own fire won't save you!
[target=undead,demon] I've dealt with your kind before.
```

Commas mean **either** type. Each matching line participates once in the random selection, alongside general lines. Repeating a type within one tag does not increase that line's odds. Tags are metadata and are never spoken. The existing chance and cooldown rules still apply; if a passing roll has no eligible phrases, RPG stays silent without reserving a cooldown or changing successful-send history. Debug mode reports the passing roll and a separate explanation of the condition skip.

Supported type names are `beast`, `dragonkin`, `demon`, `elemental`, `giant`, `undead`, `humanoid`, `critter`, `mechanical`, `not-specified`, `totem`, `non-combat-pet`, `gas-cloud`, `wild-pet`, and `aberration`. Tags accept capitalization and spaces around names, then normalize to lowercase when saved. Use the exact creature type WoW reports; this is not a character's race or a family such as Wolf. `not-specified` means WoW's explicit creature type, rather than a missing target.

Click **Review import** to validate the whole paste, then **Import to draft** and **Save**. Invalid input identifies the first bad line, counting blank lines: for example, `Line 12: Unknown target type "undeadd".` Empty lists, unknown conditions, missing brackets, and tags without phrase text are rejected. Use each condition once per line and commas for alternatives; different condition tags can be combined as described below. Existing ordinary text lists still import normally.

To generate more phrases with an agent, ask for one phrase per line, no Markdown fences or bullets, with optional `[target=undead,demon]`, `[reaction=friendly,neutral]`, and `[social=guild,recent-group]` tags and `{target}` wherever the target's name belongs. Choose **Export**, then **Phrases only**, and press **Ctrl+C** to copy the entire list, including tags, placeholders, and unsaved edits, back into the conversation. Choose **Whole book** to share the book settings too. Reopening or moving a saved book preserves its conditions.

For literal text beginning with `[` or `\`, prefix that character with a backslash, such as `\[whispers] Hello` or `\\path`. Brackets within a phrase need no escaping. Existing saved strings in both scopes automatically migrate to unrestricted phrase records on load, preserving their text even if it resembles a tag. The editor escapes such literal prefixes for copying and saving; it never interprets an old string as a new condition. The saved schema is version 5.

Target matching uses the numeric ID from [Forever's `UnitCreatureType("target")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua), so English tag names work on other client languages too. The type IDs follow the [CreatureType definitions](https://github.com/TrinityCore/TrinityCore/blob/master/src/server/game/Miscellaneous/SharedDefines.h). When there is no target, an unknown type, or restricted/unreadable type information, only lines without creature-type conditions qualify, subject to any reaction and name requirements. Both editor and slash-command previews use the current target. Actual identity availability and chat permissions still need verification in the running Forever client.

## Friendly, hostile, and neutral targets

Add `[reaction=friendly]`, `[reaction=hostile]`, or `[reaction=neutral]` to limit a phrase by the target's attitude toward your character. These conditions always apply. Combine it with a creature-type tag to customize greetings:

```text
[reaction=friendly] Earthmother watch over you, {target}.
[target=humanoid] [reaction=friendly] Well met, {target}!
[target=undead] [reaction=friendly] May your spirit find peace, {target}.
[target=beast] [reaction=friendly,neutral] Easy there, {target}.
[reaction=neutral] Peace, {target}. I mean you no harm.
[reaction=hostile] Keep your distance, {target}!
```

Different tags mean **all** conditions must match. Commas within a tag mean **either** listed value. Tags may appear in any order; saving writes creature types first, followed by reactions and social relationships. For example, `[target=humanoid,undead] [reaction=friendly,neutral] Hello, {target}!` needs a humanoid or undead target who is friendly or neutral, plus a readable name. Repeated tags for the same condition are rejected; put alternatives in one comma-separated list.

RPG reads [Forever's `UnitReaction("target", "player")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L2818) on each announcement or preview. Ranks 1-3 count as hostile/unfriendly, 4 as neutral, and 5-8 as friendly. This uses attitude rather than whether you can attack the target: a neutral, attackable creature remains neutral. It is not a Horde/Alliance, player/NPC, race, or creature-type test.

If the reaction is missing, unreadable, or restricted, only lines without reaction conditions can qualify, subject to their other conditions. If no lines qualify, announcements stay silent without reserving cooldowns or altering last-success history. Preview explains the skip privately. A book containing only `[reaction=friendly]` lines will therefore stay silent for hostile targets, neutral targets, and unavailable reaction data. Add `neutral` explicitly if you want to greet those targets too.

Existing phrases have no reaction restriction unless you add one. The optional saved field needs no further migration; global and character books, copy/paste, renames, moves, cooldowns, and target-name expansion retain the same behavior.

## Guildmates and recent allies

Add `[social=guild]` for players in your guild or `[social=recent-group]` for players the client recognizes as Recent Allies. Use `[social=guild,recent-group]` to accept either relationship. A player who matches both still gives each eligible line only one place in the random selection.

```text
[social=guild] Good to see you, guildmate!
[social=recent-group] Together again, {target}!
[social=guild,recent-group] Always good to see a familiar face, {target}.
[target=humanoid] [reaction=friendly] [social=guild] Well met, {target}!
```

`guild` uses [Forever's `UnitIsInMyGuild("target")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L1971). `recent-group` uses [`C_RecentAllies.IsRecentAllyByGUID`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/RecentAlliesDocumentation.lua#L94), with the game's Recent Allies definition and retention period. RPG checks the selected player's GUID on each announcement or preview, so matching is independent of how their name is displayed.

Recent Allies must be supported, enabled, and have loaded data. If its data is unavailable, restricted, or not ready, recent-ally lines do not qualify. Guild matching works independently, so a known guildmate can still match `[social=guild,recent-group]`. NPCs, pets, and targets that cannot be identified as players do not match social conditions. A missing or unreadable GUID prevents Recent Allies matching. Untagged lines remain eligible subject to their other conditions. RPG only reads the client's available Recent Allies data; it does not request restricted data or keep a separate group history.

Social conditions apply to ordinary and **Always active** books, editor draft previews, and slash-command previews. Combine them with type and reaction tags to require every condition. Names expand after matching, and the 255-byte message limit still applies. A mismatch does not start a cooldown or change successful-send history. Tags stay in saved books and copied text, and stay out of spoken text. Existing phrase records need no migration; social conditions use an optional `social` list and the saved schema remains version 5.

## Target names

Use the exact, case-sensitive placeholder `{target}` anywhere in a phrase to insert the selected target's name:

```text
Charge!
{target}, face me!
Thundersteak is coming for you, {target}!
[target=undead] Back to the grave, {target}!
[target=demon] Your horns don't impress me, {target}!
```

RPG reads the current name once per announcement or preview using [Forever's `UnitName("target")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L2354). Every `{target}` in a line uses that same name. All creature-type, reaction, and name requirements on a line must be satisfied. Their availability is checked independently, so an untagged name phrase can still qualify when the name is readable but the creature type or reaction is not.

On Forever, the API returns a player's first name and surname separately. RPG normally uses the first name, but includes the surname for first names such as **Sir**, **The**, **Mr**, and other titles or articles in the list in [RPG/Phrases.lua](RPG/Phrases.lua). For example, **Mr Corpse** becomes `Mr Corpse` rather than `Mr`. Matching ignores capitalization and an optional trailing period, preserving the original spelling in chat. Complete NPC names stay intact. If the surname is missing or unreadable, RPG keeps the readable first name.

If there is no readable, nonempty name, RPG excludes name-dependent lines and keeps other eligible lines available. It also excludes any line whose expanded message exceeds 255 UTF-8 bytes; text is never truncated. Selection remains uniform among the remaining lines. If none qualify, the announcement stays silent without reserving a cooldown, and Preview prints an explanation. Keep ordinary lines such as `Charge!` in a book to provide a fallback.

Saved books, the editor, and **Export** retain the original `{target}` templates. Only previewed and spoken text is expanded. Confirmation and last-success history record the actual expanded message, even if you change targets before the chat echo arrives. RPG expands only `{target}`; other brace text is unchanged by this feature. Existing phrases without this placeholder keep their behavior, and no further saved-data migration is needed.

## PvP announcements

Open `/rpg` and check **Disable announcements in battlegrounds and arenas** to silence all phrasebooks in those locations, including **Always active** books. The setting applies immediately, is shared across your account, and is saved on logout or `/reload`. It defaults to off, preserving your existing behavior and phrasebooks.

When enabled, `/rpg say` and `/rpg whisper` silently skip all books throughout a battleground or arena, including preparation time. With debug rolls enabled, a private message explains the skip instead. Nothing is queued for later. Announcements resume on subsequent macro presses after you leave. Your spell casts, editor, and private previews remain available. This setting does not suppress announcements during outdoor PvP or duels.

Location checks use `C_PvP.IsBattleground()` and `C_PvP.IsArena()`, both exposed in [Forever's PvP API definitions](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/PvpInfoDocumentation.lua). Actual location reporting still needs verification in the running client.

## Dungeon announcements

Open `/rpg` and enable **Disable announcements in dungeon instances** to suppress all phrasebooks inside a dungeon, including **Always active** books. The option applies immediately, defaults to off, is shared across your account, and persists on logout or `/reload`. It is independent of the PvP option and does not suppress raids, outdoor groups, or other instance types.

The add-on checks the current location with [Forever's `IsInInstance()` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/InstanceDocumentation.lua) on every `/rpg say` or `/rpg whisper` attempt. Dungeon suppression skips the roll and chat send, leaves cooldown reservations and last-success history untouched, and reports a private skip reason when debugging is enabled. Your spell macros, private previews, and editor continue working. Leaving the dungeon allows subsequent macro presses to use the book's chance and cooldown rules; nothing is queued for later. Actual location reporting still needs an in-game check.

## Debug rolls

Open `/rpg` and enable **Show debug rolls in chat (only you)**. Each `/rpg say` or `/rpg whisper` attempt reports the phrasebook, its actual random roll on a 0-to-100 scale, the saved chance, and whether the comparison passed:

```text
RPG: Debug ["Shadow Bolt"]: roll 3.125% < chance 5% -> PASS.
RPG: Debug ["Corruption"]: roll 62.5% >= chance 10% -> MISS.
```

The roll must be strictly less than the configured chance; equality is a miss. Values use full precision to make comparisons at the boundary unambiguous. Debugging uses the existing roll, adds no random draws, and never sends debug messages to `/say`. **PASS** means the chance check passed; the client's chat restrictions can still block the announcement.

For ordinary books, a 0% chance reports a miss without rolling. PvP and dungeon suppression report a skip without rolling for every book. **Always active** books report `ALWAYS ACTIVE` when not suppressed and skip the chance draw; they only draw randomly to choose a matching phrase. Previews continue to ignore chance. Changes to a phrasebook's chance apply after clicking **Save**. The debug toggle applies immediately, defaults to off, is shared across your account, and persists on logout or `/reload`.

## Cooldowns and the last confirmed message

Time controls when another roll is allowed; the configured random chance stays the same. In `/rpg`, set **Shared cooldown (sec)** and click **Set** for a minimum wait before another book that obeys the shared cooldown can roll. Set **Book cooldown (seconds; 0 off)** and click **Save** for a separate limit on the selected book. For example, a shared cooldown of 10 seconds and a Shadow Bolt cooldown of 30 seconds allow another ordinary book after 10 seconds, while Shadow Bolt must wait 30 seconds. Both limits default to 0 (off); decimal seconds are accepted up to 86400 seconds.

**Always active** bypasses both cooldown waits and chance. Target conditions and location suppression still apply. Its accepted sends and confirmations still restart the shared cooldown for ordinary books and record book timing. Turning it off restores chance and cooldown checks without erasing those timestamps.

Say and whisper share the same book and shared cooldowns. When a chat API call returns without an error, the add-on immediately reserves the full book and shared cooldowns, including for always active books. A missing chat echo cannot shorten those limits for ordinary books. Chance misses, invalid whisper targets, private previews, PvP or dungeon skips, known chat lockdowns, and calls that raise an error do not reserve a cooldown. A silently rejected call can still consume an applicable cooldown because the API provides no delivery result.

Successful delivery is tracked separately: the add-on matches a recent RPG send attempt to your own `CHAT_MSG_SAY` echo or an outgoing `CHAT_MSG_WHISPER_INFORM` echo with the same full recipient name. It records the phrasebook, phrase, server timestamp, and, for whispers, the recipient. Confirmation may extend applicable cooldowns to cover the full interval from that message. An unconfirmed attempt never overwrites the last-success record. `/rpg status` shows the configured shared and book cooldowns, current waits, and the last confirmed message; `/rpg list` includes each book's cooldown. Both commands label always active books and clarify that their sends still restart the shared cooldown. Their own remaining wait is shown as zero. A confirmed message from such a book updates both shared timing and last-success history.

Changing the flag, renaming, or moving the book while waiting for an echo does not prevent that send or confirmation from counting toward the shared cooldown. Enabling the option does not cancel shared time already reserved. Existing shared history is retained on upgrade, and both shared and book reservations survive reloads. Older messages that did not count under the previous implementation are not retroactively added to the shared history.

The shared cooldown setting applies across both scopes and is shared across the account. Each book's cooldown setting follows its scope: Global books share their settings across characters, while Character books keep their own. Same-named books in different scopes have separate book cooldowns. Last-success history and cooldown reservations are saved separately for each character, including across `/reload` and logout. Timing uses the client clock during a session and the saved server timestamp after reloading; restored cooldowns may wait up to an extra second to avoid expiring early. Editing, renaming, or moving a book preserves its active cooldown on the current character. Deleting a book does not cancel an active shared cooldown.

Echo matching expires after 10 seconds, but cooldown reservations last for the full configured interval. A pending-send guard also enforces applicable book and shared limits while the API call is still running. Every pending send contributes to the shared guard for ordinary books. Always active books bypass pending-confirmation waits and may send again as soon as their previous API call returns, without an echo. Recursive entry into a book's running send is blocked. If no readable matching echo arrives, success is not recorded. The add-on never retries or sends a phrase from a timer: once a cooldown expires, your next macro press can roll again. Spell casts and private previews continue normally.

Debug mode reports the limiting cooldown and remaining seconds, or that it is waiting for confirmation, without rolling. A confirmation also prints a private message when debugging is enabled. `PASS` continues to mean that the chance check passed; it does not itself confirm delivery. The relevant APIs and echo event are documented in [Forever's chat API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua) and [time API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemTimeDocumentation.lua).

## Whispering a phrase

Target a player and invoke a book with:

```text
/rpg whisper "Greetings"
/rpg whisper global "Greetings"
/rpg whisper character "Greetings"
```

The recipient is your selected player, using their full first name and surname. `{target}` still follows the usual display-name rules, so a whisper to **Traveler Dawnfield** can say **Hello, Traveler!**, while **Mr Corpse** remains **Hello, Mr Corpse!**. The name and recipient are captured together before rolling, so a later target change cannot redirect that attempt.

No target, an NPC, or unreadable player identity skips the whisper before rolling or reserving a cooldown and prints a private explanation. The recipient needs a readable player GUID and both name parts. There is no public-chat fallback. The usual phrase conditions, chance, Always active behavior, location suppression, chat restrictions, and cooldowns apply. `/rpg preview` continues to print privately without sending a whisper. Choose **Whisper** beside the editor's macro field to copy the scoped command; the same book can be used with both commands.

## Macro

```text
#showtooltip Shadow Bolt
/cast Shadow Bolt
/rpg say "Shadow Bolt"
```

The PvP option works with this existing macro; no macro changes are needed. A macro can also check the location directly, independently of the checkbox:

```text
#showtooltip Shadow Bolt
/cast Shadow Bolt
/run if not (C_PvP.IsBattleground() or C_PvP.IsArena()) then SlashCmdList.RPGPHRASEBOOKS('say "Shadow Bolt"') end
```

Only the announcement is conditional; `/cast` still runs in PvP.

Each eligible execution of an ordinary book rolls its trigger chance. PvP or dungeon suppression and active cooldowns skip the roll. A failed roll does nothing. A successful roll selects one matching entry uniformly and immediately attempts to send its text to `SAY`. If no phrases match the current target, it stays silent without reserving a cooldown. **Always active** books bypass chance and cooldown checks while retaining target conditions and location suppression. The addon does not cast spells or execute phrase text as commands.

This rolls when you press the macro, whether or not the spell starts or finishes. WoW macros have no condition for “the previous cast succeeded.” They also do not wait for cast completion.

You can exclude some invalid targets with standard macro conditions:

```text
#showtooltip Shadow Bolt
/stopmacro [noexists][dead][noharm]
/cast Shadow Bolt
/rpg say "Shadow Bolt"
```

These checks do not prove that the cast worked: range, line of sight, mana, cooldowns, interruptions, and other failures still apply.

## Important: built-in /say and addon Lua have different permissions

A built-in `/say Hello` macro can work even when Lua's `C_ChatInfo.SendChatMessage` is restricted. Calling an addon from a macro does not grant it all the permissions of Blizzard's built-in commands.

Forever's exported API marks `SendChatMessage` with `HasRestrictions` and `RestrictedForMacroChatMessages`. RPG checks `C_ChatInfo.InChatMessagingLockdown()` before sending and skips a hit while that flag is set. Warnings are limited to one every ten seconds. Nothing is queued for later. Additional client restrictions may still block a send even when the flag is false; Lua errors are handled, but a protected-action notification may still be shown by WoW.

The exact chat behavior must be verified in-game. This implementation does **not** promise random combat announcements on Forever. It does not try to bypass protected commands or reactively send SAY from spell-success events.

Sources: [Forever's Blizzard chat API definitions](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua), [Blizzard's macro commands](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua), [Forever source version](https://github.com/Gethe/wow-ui-source/blob/forever/version.txt).

## Commands

| Command | Action |
| --- | --- |
| `/rpg` or `/rpg ui` | Open or close the editor |
| `/rpg say "Name"` | Attempt to say a matching phrase; Always active bypasses chance and cooldowns |
| `/rpg whisper "Name"` | Attempt to whisper a matching phrase to your targeted player |
| `/rpg preview "Name"` | Preview privately without rolling the chance |
| `/rpg say global "Name"` or `/rpg say character "Name"` | Use only the named scope (also works with `whisper` and `preview`) |
| `/rpg list` | List both scopes, their chances, and cooldowns |
| `/rpg status` | Show shared/book cooldowns, remaining waits, and the last confirmed RPG say or whisper |
| `/rpg help` | Show command help |

Double quotes are recommended for names containing spaces. Unquoted names also work.

## In-game verification

1. Open `/rpg`, create a book named **Test** with chance **100**, **Always active** off, and one phrase: **Testing RPG.** Save it. Keep the override off for checks 2-20.
2. Run `/rpg preview "Test"`. Only you should see the preview.
3. Outside combat, run `/rpg say "Test"` directly in chat.
4. Make a macro containing only `/rpg say "Test"` and press it. This checks the actual addon-from-macro path.
5. Try that macro in combat and in an instance. Record any RPG warning or Blizzard protected-action notification. A working built-in `/say` is not proof that this Lua path is permitted.
6. Set Test to **0%**, save, and run it again: it must never speak.
7. Restore the Shadow Bolt book to **5%** and try the spell macro. A 5% chance is independent on each press, not a guarantee of one message every twenty presses.
8. `/reload` and check that saved edits and deletions persist.
9. Enable **Disable announcements in battlegrounds and arenas**, use a 100% Test book, and enter a battleground (or arena, if available). Press the spell macro: it should still cast, with no RPG announcement or chat-restriction warning. `/rpg preview "Test"` should still print privately. Check during preparation as well as during the match.
10. Leave the PvP instance and press the macro again: announcements should resume where the client permits addon chat, without any queued phrases. `/reload` and confirm that the checkbox and your phrasebooks are preserved. Unchecking the option should restore the usual announcement behavior in PvP, subject to the client's chat restrictions.
11. Enable **Show debug rolls in chat (only you)** and use macros for books with different chances. Check the private output names the correct book and saved chance, and shows PASS only when the roll is below that chance. A 0% book should report no roll, a 100% book should pass, and PvP suppression should report a skip without rolling. Turn debugging off to stop the diagnostics. `/reload` and check that the toggle is preserved.
12. With two 100% books and debugging enabled, set the shared cooldown to 10 seconds and the first book's cooldown to 30 seconds. Confirm a phrase appears in your own SAY, then press both macros repeatedly. Debugging should report cooldown skips, the other book should become eligible after 10 seconds, and the first should remain blocked until 30 seconds after its last confirmed message. Spell casts should continue throughout. Private previews should not reset either timer.
13. Use `/rpg status` to check the last confirmed message, then `/reload` while a cooldown is active and verify that it is retained. Test a blocked send: it must not overwrite the last-success record. Set both cooldowns back to 0 to restore unrestricted rolling. Confirm all echo tracking in the actual client; automated mocks cannot establish chat delivery.
14. Enable **Disable announcements in dungeon instances** and enter a dungeon with a 100% Test book. Press the spell macro: it should still cast while RPG skips announcements and rolls. Debugging should explain the dungeon skip; with debugging off the skip should be silent. Verify that private previews and editing still work, cooldown history is unchanged by skipped attempts, `/reload` preserves the checkbox, and announcements resume on subsequent macro presses after leaving. Raids should retain the usual behavior.
15. Verify existing books appear under **Global**. Create a same-named **Character** book with a different phrase. Preview the unqualified name and each explicit scope: the unqualified name should prefer Character. Switch tabs with unsaved edits and cancel the discard prompt to check the draft is retained. Check tab labels, selected rows, and the copyable macro command in the actual client.
16. `/reload` and check both scopes persist. Log into another character: Global books should be available and the first character's books absent. Create a Character book there and log back to confirm neither character sees the other's private books. Move a saved book between tabs, confirm its fields and active cooldown are retained, and update any macro with an explicit scope. A move into a duplicate name must leave both books unchanged. Deleting a Character override should expose the Global book to unqualified commands again.
17. Use **Import** to paste the tagged example above into a 100% Test book, review it, import to the draft, and Save. Target an undead NPC and preview repeatedly: only the general, undead, and combined lines should appear. Repeat against a demon and a beast, then clear your target; only general lines should qualify without a target. Check `/rpg preview "Test"` and `/rpg say "Test"` as well as the editor, including contexts where the client restricts identity or chat. No metadata should appear in SAY. With only conditional lines and no matching target, verify there is no send or new cooldown reservation.
18. In **Import**, put an invalid target type on line 3, with line 2 blank. **Review import** must identify line 3 and leave both the current draft and saved book intact. Correct it, review, import, and save; close/reopen, move scopes, and `/reload` to check the conditions persist. Use **Export > Phrases only** and Ctrl+C to paste tagged lines into another book or external editor, including a long generated list. Check that existing literal bracket-prefixed phrases still display and speak their original text after migration.
19. Paste the target-name example into a 100% Test book. Preview with different targets, then try `/rpg preview "Test"` and `/rpg say "Test"` where chat is permitted: `{target}` should become the selected target's name, with type conditions still respected. Clear the target and verify that only `Charge!` qualifies. Check that copied and reopened text still contains placeholders. With only name-dependent lines and no readable target name, verify no send or new cooldown reservation occurs. Test a long line near the 255-byte limit against a long-named target: an oversized expansion should be skipped while shorter eligible lines remain usable.
20. Create a 100% Greetings book using the reaction-tagged example. Check editor Preview, `/rpg preview "Greetings"`, and `/rpg say "Greetings"` against friendly, hostile, and neutral targets, including neutral creatures you can attack. Confirm combined creature-type/reaction tags require both conditions, tags never appear in chat, `{target}` still expands, and no target produces no greeting for this fully conditional book. Check that changes in attitude apply on the next use and that reaction mismatches create no new cooldown reservation or last-success entry. Copy, move, and `/reload` to verify the tags persist; a typo such as `[reaction=friendy]` must identify its line without changing the saved book.
21. Give two ordinary 100% test books a shared cooldown of 30 seconds. Enable **Always active** for Greetings and click **Save**. With a matching target, confirm Greetings speaks during an ordinary book's shared wait and restarts that wait: the second ordinary book must wait a fresh 30 seconds after each greeting. Give Greetings its own 5-second cooldown and a 0% chance; repeated uses should still attempt messages immediately for matching targets. With only type/reaction-tagged lines, verify mismatched targets produce no send or new cooldown reservation, hostile lines never match neutral targets, and wild-pet/non-combat-pet lines never match players. Check editor and slash previews too. Tags stay out of chat, and `{target}` still expands. Enable both location suppression options and verify Greetings stays silent in battlegrounds, arenas, and dungeons while private previews remain available. Verify checkbox drafts, `/rpg list` and `/rpg status` labels, scope moves, and persistence across `/reload`; ordinary books should retain the shared wait a greeting started. Turn Always active off and save to restore chance and both cooldown checks. An old checked Ignore shared cooldown flag should become checked Always active on upgrade.

22. Click individual phrases to open Edit phrase. Change text and each condition selector, then Cancel; the list and draft must stay unchanged. Repeat and Apply; the row must update while the saved book stays unchanged until Save. Try cancelling Add phrase, Delete phrase, Any within one selector, invalid empty/Unicode text, and Escape with an open choice menu. Check Book settings also uses Apply/Cancel and Options remains separate. Close and reopen the window to check applied drafts survive and open dialogs are cancelled. Confirm the window, dialogs, menus, scrollbars and tooltips fit your screen.
23. Export a whole book with nondefault settings and unsaved edits, copy with Ctrl+C, select New phrasebook in the intended scope, and import it. Review the phrase count and settings, import to the draft, then choose a unique name and Save. Confirm text, conditions and settings survive. Try **Append to current phrases**, importing without settings, closing import without applying, and editing a reviewed paste; none should unexpectedly replace saved data. Scroll a large generated book and edit entries near the end. Verify clipboard shortcuts and export-field selection in the actual client.
24. With a consenting player, use `/rpg whisper "Greetings"` on a 100% book containing `Hello, {target}!`. Confirm delivery to the target's full first name and surname, including players sharing a first name, while the phrase uses the usual display name. Verify `/rpg status` records the outgoing whisper and recipient, then `/reload` to check history. Clear the target or select an NPC: no whisper, roll, or new cooldown should occur. Check shared cooldowns in both directions with `/rpg say`, scoped commands, Always active, target conditions, location suppression, and rejected sends. In the editor, choose Say and Whisper beside the macro field and confirm the copied command follows the selected scope without changing the book. Incoming whispers and unrelated recipients must not confirm pending sends. Actual outgoing recipient-name formatting and delivery require this client check.

For Lua diagnostics, use `/console scriptErrors 1`, then `/reload`. Disable that setting afterward with `/console scriptErrors 0` if desired.

For social tags, create a 100% test book using the guild/recent-ally examples above. Check editor Preview, `/rpg preview`, and `/rpg say` against a guildmate, a player listed in Recent Allies, an unfamiliar player, an NPC, and no target. Confirm `[social=guild,recent-group]` accepts either relationship, combined type/reaction tags still apply, and Always active does not bypass social conditions. Copy, move between scopes, and `/reload` to check that tags survive. Check that unavailable Recent Allies data skips its lines while guild and plain lines still work. Verify these API results in the running client; automated mocks cannot establish its data availability.

## Release packaging

Use the repository's [release-addon skill](skills/release-addon/SKILL.md) to
prepare a CurseForge release and create a local annotated Git tag. Request a
specific version, such as "release 0.2.0", or just ask to "release the addon".
Without an explicit version, the skill inspects reachable release tags and the
changes since the last release, then chooses a major, minor, or patch bump. It
updates the TOC and npm version metadata, runs the checks, commits the intended
release files, builds the ZIP, and tags the release commit as `v<version>`. With no
previous release tags, it uses the TOC version for the first release. A tagged
release requires a Git repository with at least one commit.

For ZIP-only packaging, run `npm test`, then:

```powershell
pwsh -NoProfile -File skills/release-addon/scripts/New-Release.ps1
```

The helper reads the version from `RPG/RPG.toc` and creates
`dist/RPG-Phrasebooks-<version>.zip`. The archive contains only the `RPG/` folder,
with `RPG.toc` directly inside it. It verifies the archived file paths and bytes
and reports the ZIP's SHA-256. Rebuilding replaces the local ZIP for that version;
this helper does not change versions, commit, tag, or modify the installed add-on.
Uploading to CurseForge and pushing Git commits or tags are separate steps.
Packaging checks run with `npm run test:release`.

## Development

The addon itself needs no libraries. The Node dependencies are development tools only: Fengari runs Lua logic tests, and luaparse checks Lua 5.1 syntax.

Editor checks cover draft isolation, named condition controls, phrase selection and removal, scope and cooldown preservation, discard prompts, literal spoken text, placeholder insertion, Unicode validation, previews, and bounded row reuse for a 1,000-phrase book. Transfer checks cover plain tagged lists, whole-book settings, round trips, review invalidation, replace/append behavior, name collisions, malformed headers, physical line numbers, and read-only export fields.

Whisper checks cover full recipient addresses independent of display names, invalid or secret identities before rolling, stable recipient capture, channel/text/recipient echo matching, synchronous confirmations, shared cooldowns with say, scoped lookups, renames and moves, missing echoes, history persistence, conditions and chance, location/chat restrictions, and the editor's macro delivery selector.

```text
npm install
npm test
```

Automated checks cover saved data upgrades, scope isolation across characters, scoped edits, renames and moves, name precedence, validation, chance boundaries, phrase selection, command parsing, private debug output and random draw counts, cooldown limits and persistence, matching SAY confirmations, PvP and dungeon suppression and setting persistence, chat API handling, and editor callbacks including tab changes and unsaved drafts with a mocked WoW environment. Tagged-phrase checks include literal-preserving migration, line-numbered validation, Unicode byte limits, a 1,000-line save/export/import, equal selection odds among matching lines, localized and restricted target IDs, mismatch behavior without cooldown reservations, conditional previews, and selecting a full draft for copying. Target-name checks cover repeated placeholders, Unicode and percent signs in names, unavailable or secret names, expanded-message byte limits, combined type/name filtering, unchanged saved templates, editor and slash previews, and confirmation after a target change. Reaction checks cover all eight ranks, separate neutral handling, missing and secret data, multi-tag validation and round trips, combined type/reaction/name filtering, immediate changes between uses, unchanged legacy phrases, and scope/cooldown behavior on mismatches. Always active checks cover legacy-flag migration in both scopes, chance and shared/book cooldown bypass, continued target filtering and location suppression, hostile phrases excluded for neutral targets, pet phrases excluded for players, uniform selection among matching lines, continued shared reservations and confirmations, missing echoes and reloads, restoring cooldowns when disabled, scope precedence, pending-send guards, setting changes before confirmation, name and chat restrictions, and editor drafts/previews. They cannot verify Blizzard's protected execution rules, actual chat delivery, identity/reaction availability, location reporting, clipboard shortcuts, or visual layout in the running client.
