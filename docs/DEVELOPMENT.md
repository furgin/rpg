# Development and verification

[README](../README.md) · [User guide](USER_GUIDE.md)

This document is for add-on contributors. Run all commands from the repository root.
For generating phrasebooks, follow the self-contained
[agent guide](../PHRASEBOOK_AGENT_GUIDE.md); downloading code, installing tools,
and running tests are unnecessary for that task.

- [Automated checks](#automated-checks)
- [Implementation notes](#implementation-notes)
- [Cooldown accounting](#cooldown-accounting)
- [Chat restrictions](#chat-restrictions)
- [In-game verification](#in-game-verification)
- [Release packaging](#release-packaging)

## Automated checks

The addon itself needs no libraries. The Node dependencies are development tools only: Fengari runs Lua logic tests, and luaparse checks Lua 5.1 syntax.

Editor checks cover immediate creation of empty books, dialog cancellation, named condition controls, phrase selection and removal, confirmed phrasebook deletion, scope and cooldown preservation, literal spoken text, placeholder insertion, Unicode validation, previews, and bounded row reuse for a 1,000-phrase book. Transfer checks cover tagged-list parsing, whole-book settings, round trips, parsing the current paste on import, immediately saving and selecting a new book without changing existing books, persistence after reinitialization, save failures, numbered duplicate names within each scope, Unicode name shortening, malformed headers, physical line numbers, and read-only export fields.

Whisper checks cover full recipient addresses independent of display names, invalid or secret identities before rolling, stable recipient capture, channel/text/recipient echo matching, synchronous confirmations, shared cooldowns with say, scoped lookups, renames and moves, missing echoes, history persistence, conditions and chance, location/chat restrictions, and the editor's macro delivery selector.

Version communication checks cover login and group/guild changes, channel routing,
randomly delayed replies, suppression within each audience, burst coalescing,
30-second send limits, SemVer precedence, one private notice per session,
malformed or restricted input, API failures, and development/release logging.
Packaging checks verify that release ZIPs disable comms debugging without
changing the development source.

Interaction checks cover category migration and transfers, confirmed-chat-only
notifications to captured targets, all three reply modes, exact prompted line
selection, automatic-send rejection fallback, sender context and scope precedence,
cooldowns, location suppression, stale prompts, bounded queues, malformed/secret
packets, rate limits, and preventing reply loops. UI checks also cover applying and
cancelling category changes and scrolling a 1,000-line reply prompt with five rows.

```text
npm install
npm test
```

Automated checks cover saved data upgrades, scope isolation across characters, scoped edits, renames and moves, name precedence, validation, chance boundaries, phrase selection, command parsing, private debug output and random draw counts, cooldown limits and persistence, matching SAY confirmations, PvP and dungeon suppression and setting persistence, chat API handling, and editor callbacks including tab changes and immediate updates with a mocked WoW environment. Tagged-phrase checks include literal-preserving migration, line-numbered validation, Unicode byte limits, a 1,000-line save/export/import, equal selection odds among matching lines, localized and restricted target IDs, mismatch behavior without cooldown reservations, conditional previews, and selecting a full book for copying. Target-name checks cover repeated placeholders, Unicode and percent signs in names, unavailable or secret names, expanded-message byte limits, combined type/name filtering, unchanged saved templates, editor and slash previews, and confirmation after a target change. Reaction checks cover all eight ranks, separate neutral handling, missing and secret data, multi-tag validation and round trips, combined type/reaction/name filtering, immediate changes between uses, unchanged legacy phrases, and scope/cooldown behavior on mismatches. Always active checks cover legacy-flag migration in both scopes, chance and shared/book cooldown bypass, continued target filtering and location suppression, hostile phrases excluded for neutral targets, pet phrases excluded for players, uniform selection among matching lines, continued shared reservations and confirmations, missing echoes and reloads, restoring cooldowns when disabled, scope precedence, pending-send guards, setting changes before confirmation, name and chat restrictions, and editor changes and previews. They cannot verify Blizzard's protected execution rules, actual chat delivery, identity/reaction availability, location reporting, clipboard shortcuts, or visual layout in the running client.

## Implementation notes

### Supported client

Targets Forever 1.60.1 (interface 16001). The local client version checked during development was 1.60.1.70862.

### Slash command conditionals

The `/rpg` callback in `RPG/RPG.lua` passes the original arguments to
[`SecureCmdOptionParse`](https://warcraft.wiki.gg/wiki/API:SecureCmdOptionParse)
once when the first non-whitespace character is `[`. This is the native API
used by [Forever's slash commands](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua).
Use only the first return value. The optional unit would collide with
`RPG.HandleCommand`'s second parameter, which carries the social reply context.
Internal replies call that handler directly.

An absent or blank result stops at the slash callback. An ordinary empty
`/rpg` still reaches `RPG.ParseCommand` and opens the editor. Unconditional
commands bypass macro evaluation so punctuation in book names stays literal.

`tests/run.lua` checks argument forwarding and dispatch counts.
`tests/interactions.lua` exercises the resulting commands with mocked chat,
targets, cooldowns, and social replies. Both use fixed native API results.
Check actual conditional matching and unit behavior in the client.

### Version communication and development builds

`Version.lua` registers the `RPGVersion` addon-message prefix through
[Forever's chat API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua).
`Q1|<version>` announces the installed version and requests a newer version;
`V1|<version>` replies. Only guild and the current party, raid or instance-group
audiences are used. Replies go to the original audience so other responders can
cancel theirs. Version checks never send spoken phrasebook text.

Announcements wait 1–2 seconds after a destination becomes available. Replies
wait 1–4 seconds, extended as needed to keep at least 30 seconds between send
attempts on each channel. A pending announcement also answers older queries.
Equal or newer reports cancel queued replies only within the same audience.
Leaving a group or guild cancels its pending sends. Restricted or rejected sends
are skipped without automatic retries. Newer reports are collected for five
seconds before printing one private notice per UI session.

`InChatMessagingLockdown()` pauses sends. The broader
`AreOutgoingAddonChatMessagesRestricted()` flag is not a send gate: Forever can
report it as true while guild messaging works, as documented in
[Campkeeper's Forever findings](https://www.curseforge.com/wow/addons/campkeeper/files/9129067).
The send API's result determines whether the packet was accepted. Development
`OUT` logs include the result name and code and mean the packet was queued;
`IN` logs show packets actually received, identifying each player's version and
whether they announced or replied, regardless of whether a response is needed.
Rejected sends also include the result
code, while Lua API errors are identified separately.

The repository's `Build.lua` enables private comms diagnostics. The install
helper copies that development configuration into the local client. Release
packaging changes only `RPG.CommsDebug` to `false` inside the ZIP and verifies the
resulting bytes while preserving the development source. This flag is separate
from the saved `debugRolls` setting. **Show debug rolls and addon messages** also
enables packet diagnostics when the build flag is off. Both version and social
communications use this combined debug gate. No schema migration is needed.

### Categorized interactions

`Interactions.lua` registers a separate `RPGSocial` prefix. It sends
`I1|<server-time>-<sequence>|<category>|<SAY-or-WHISPER>` through addon WHISPER to
the captured player target only after a matching ordinary chat echo confirms
the initiating phrase. No phrase text or response books are transferred. The
sender's address comes from the addon event, not its payload. Sequence numbers
start from the session's monotonic milliseconds to avoid reusing IDs on reload.

The recipient selects one configured response book (Character first, then
alphabetical; same-name overrides apply). Ignore stays silent. Prompt lists its
eligible expanded lines; Auto randomly chooses one and falls back to Prompt on
a detected chat API rejection. Chance is checked on receipt only; selecting a
line revalidates the book, exact line, cooldowns and location. Responses pass
through the ordinary chat/confirmation pipeline with an `isReply` marker that
prevents further category notifications. There are no automatic send retries.

Sender names come from the addon event. Other target data is captured only when
the selected player's full address matches that sender. Unknown sender data
never inherits an unrelated target's conditions. A response retains its sender,
context and original delivery after target changes. Changing, deleting, renaming
or moving its book invalidates the prompt. Prompts last 60 seconds and queue at
most five interactions. Send and receive paths each enforce a one-second global
spacing and five seconds per peer, even for Always active books. Dedupe/rate
maps expire after 60 seconds and admit at most 100 entries each.

Self-addressed notifications are supported through the same addon WHISPER route.
The reply marker and dedupe still stop loops. Social diagnostics log received
`RPGSocial` packets before response filtering, outgoing payloads and API result
names/codes, matching books, prompts and reply outcomes. Skips identify malformed
or restricted input, cooldowns, chance misses, missing sender conditions, Ignore,
missing books and rate limits. Payloads escape chat markup and redact restricted
values. Unconfirmed categorized speech logs WAIT, then a diagnostic after ten
seconds without a readable echo; no notification is fabricated or retried.

### Target identity and conditions

Target matching uses the numeric ID from [Forever's `UnitCreatureType("target")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua), so English tag names work on other client languages too. The type IDs follow the [CreatureType definitions](https://github.com/TrinityCore/TrinityCore/blob/master/src/server/game/Miscellaneous/SharedDefines.h). When there is no target, an unknown type, or restricted/unreadable type information, only lines without creature-type conditions qualify, subject to any reaction and name requirements. Both editor and slash-command previews use the current target. Actual identity availability and chat permissions still need verification in the running Forever client.

RPG reads [Forever's `UnitReaction("target", "player")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L2818) on each announcement or preview. Ranks 1-3 count as hostile/unfriendly, 4 as neutral, and 5-8 as friendly. This uses attitude rather than whether you can attack the target: a neutral, attackable creature remains neutral. It is not a Horde/Alliance, player/NPC, race, or creature-type test.

`guild` uses [Forever's `UnitIsInMyGuild("target")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L1971). `recent-group` uses [`C_RecentAllies.IsRecentAllyByGUID`](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/RecentAlliesDocumentation.lua#L94), with the game's Recent Allies definition and retention period. RPG checks the selected player's GUID on each announcement or preview, so matching is independent of how their name is displayed.

Recent Allies matching reads the client's available cache only. It does not request restricted data or maintain a separate group history.

RPG reads the current name once per announcement or preview using [Forever's `UnitName("target")` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L2354). Every `{target}` in a line uses that same name. All creature-type, reaction, and name requirements on a line must be satisfied. Their availability is checked independently, so an untagged name phrase can still qualify when the name is readable but the creature type or reaction is not.

On Forever, the API returns a player's first name and surname separately. RPG normally uses the first name, but includes the surname for first names such as **Sir**, **The**, **Mr**, and other titles or articles in the list in [RPG/Phrases.lua](../RPG/Phrases.lua). For example, **Mr Corpse** becomes `Mr Corpse` rather than `Mr`. Matching ignores capitalization and an optional trailing period, preserving the original spelling in chat. Complete NPC names stay intact. If the surname is missing or unreadable, RPG keeps the readable first name.

### Location suppression

Location checks use `C_PvP.IsBattleground()` and `C_PvP.IsArena()`, both exposed in [Forever's PvP API definitions](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/PvpInfoDocumentation.lua). Actual location reporting still needs verification in the running client.

The add-on checks the current location with [Forever's `IsInInstance()` API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/InstanceDocumentation.lua) on every `/rpg say` or `/rpg whisper` attempt. Dungeon suppression skips the roll and chat send, leaves cooldown reservations and last-success history untouched, and reports a private skip reason when debugging is enabled. Your spell macros, private previews, and editor continue working. Leaving the dungeon allows subsequent macro presses to use the book's chance and cooldown rules; nothing is queued for later. Actual location reporting still needs an in-game check.

### Weather conditions

`RPG.EligiblePhrases` reads [`C_Weather.GetCurrentWeather()`](https://braden1996.github.io/wow-forever-luau-types/api/namespaces/C_Weather/)
once per scan if any line has a weather or intensity tag. It compares
[`WeatherInfo.type`](https://braden1996.github.io/wow-forever-luau-types/api/structures/WeatherInfo/)
against [`Enum.WeatherType`](https://braden1996.github.io/wow-forever-luau-types/api/enums/WeatherType/).
RPG assumes a normalized 0–1 intensity and assigns the three [buckets](USER_GUIDE.md#weather-conditions)
using cutoffs of 1/3 and 2/3. Clear skies and unknown types have no bucket.
Unreadable or out-of-range intensity leaves a known type usable. Prompted replies recheck local
weather at send time while retaining the original sender context.

The [`WEATHER_CHANGED` event](https://braden1996.github.io/wow-forever-luau-types/api/events/WEATHER_CHANGED/)
has no payload. `RPG.lua` samples `RPG.CurrentWeather()` once per event and
compares normalized types and buckets with the previous reading in this world.
The first readable type and first known bucket establish baselines. The
listener updates them before attempting speech so a duplicate event cannot
retry a failed send. Entering or leaving the world resets the comparison.

All candidate books use the same weather and target readings. The first
eligible pool goes through `RPG.HandleCommand` for Say and uses `RPG.RollChance`
once. Automatic weather lines never start social interactions. See the
[selection rules](USER_GUIDE.md#say-when-weather-changes).

The optional `weatherTypes` and `intensities` lists and book flag `weatherChange`
use the existing saved records and version 1 transfer format. Unset triggers
default to false. Older builds reject the new tags and `weather-change` header.

### Saved-data upgrades

The saved schema is version 6. Legacy phrase strings migrate to unrestricted phrase records without interpreting their text as tags, preserving literal leading brackets and backslashes. Reaction and social restrictions use optional fields. Version 6 adds book-level `category`, `respondsTo`, and `replyMode`, defaulting to `none`, `none`, and `ignore` in both scopes. Existing whole-book imports remain valid; optional `category`, `responds-to`, and `reply-mode` headers preserve these settings on export/import.

New books default to off. The old **Ignore shared cooldown** checkmark migrates to **Always active** in both Global and Character books; checked books bypass chance and both cooldown waits. Explicit new settings, including off, survive subsequent loads. The flag follows renames and moves and takes effect when the user clicks **Apply**.

## Cooldown accounting

Say and whisper share the same book and shared cooldowns. When a chat API call returns without an error, the add-on immediately reserves the full book and shared cooldowns, including for always active books. A missing chat echo cannot shorten those limits for ordinary books. Chance misses, invalid whisper targets, private previews, PvP or dungeon skips, known chat lockdowns, and calls that raise an error do not reserve a cooldown. A silently rejected call can still consume an applicable cooldown because the API provides no delivery result.

Successful delivery is tracked separately: the add-on matches a recent RPG send attempt to your own `CHAT_MSG_SAY` echo or an outgoing `CHAT_MSG_WHISPER_INFORM` echo with the same full recipient name. It records the phrasebook, phrase, server timestamp, and, for whispers, the recipient. Confirmation may extend applicable cooldowns to cover the full interval from that message. An unconfirmed attempt never overwrites the last-success record. `/rpg status` shows the configured shared and book cooldowns, current waits, and the last confirmed message; `/rpg list` includes each book's cooldown. Both commands label always active books and clarify that their sends still restart the shared cooldown. Their own remaining wait is shown as zero. A confirmed message from such a book updates both shared timing and last-success history.

Changing the flag, renaming, or moving the book while waiting for an echo does not prevent that send or confirmation from counting toward the shared cooldown. Enabling the option does not cancel shared time already reserved. Existing shared history is retained on upgrade, and both shared and book reservations survive reloads. Older messages that did not count under the previous implementation are not retroactively added to the shared history.

The shared cooldown setting applies across both scopes and is shared across the account. Each book's cooldown setting follows its scope: Global books share their settings across characters, while Character books keep their own. Same-named books in different scopes have separate book cooldowns. Last-success history and cooldown reservations are saved separately for each character, including across `/reload` and logout. Timing uses the client clock during a session and the saved server timestamp after reloading; restored cooldowns may wait up to an extra second to avoid expiring early. Editing, renaming, or moving a book preserves its active cooldown on the current character. Deleting a book does not cancel an active shared cooldown.

Echo matching expires after 10 seconds, but cooldown reservations last for the full configured interval. A pending-send guard also enforces applicable book and shared limits while the API call is still running. Every pending send contributes to the shared guard for ordinary books. Always active books bypass pending-confirmation waits and may send again as soon as their previous API call returns, without an echo. Recursive entry into a book's running send is blocked. If no readable matching echo arrives, success is not recorded. The add-on never retries or sends a phrase from a timer: once a cooldown expires, your next macro press can roll again. Spell casts and private previews continue normally.

Debug mode reports the limiting cooldown and remaining seconds, or that it is waiting for confirmation, without rolling. A confirmation also prints a private message when debugging is enabled. `PASS` continues to mean that the chance check passed; it does not itself confirm delivery. The relevant APIs and echo event are documented in [Forever's chat API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua) and [time API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemTimeDocumentation.lua).

## Chat restrictions

A built-in `/say Hello` macro can work even when Lua's `C_ChatInfo.SendChatMessage` is restricted. Calling an addon from a macro does not grant it all the permissions of Blizzard's built-in commands.

Forever's exported API marks `SendChatMessage` with `HasRestrictions` and `RestrictedForMacroChatMessages`. RPG checks `C_ChatInfo.InChatMessagingLockdown()` before sending and skips a hit while that flag is set. Warnings are limited to one every ten seconds. Nothing is queued for later. Additional client restrictions may still block a send even when the flag is false; Lua errors are handled, but a protected-action notification may still be shown by WoW.

The exact chat behavior must be verified in-game. This implementation does **not** promise random combat announcements on Forever. It does not try to bypass protected commands or reactively send SAY from spell-success events.

Sources: [Forever's Blizzard chat API definitions](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua), [Blizzard's macro commands](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua), [Forever source version](https://github.com/Gethe/wow-ui-source/blob/forever/version.txt).

## In-game verification

1. Log in or `/reload` and check the private startup message shows **RPG Phrasebooks:** in blue and the installed TOC version in white. Open `/rpg`, create a book named **Test** with chance **100** and **Always active** off, and click **Apply**. Verify that the empty book is selected and survives `/reload`. Add **Testing RPG.** and click **Apply**. Keep the override off for checks 2-20.
2. Run `/rpg preview "Test"`. Only you should see the preview.
3. Outside combat, run `/rpg say "Test"` directly in chat.
4. Make a macro containing only `/rpg say "Test"` and press it. This checks the actual addon-from-macro path.
5. Try that macro in combat and in an instance. Record any RPG warning or Blizzard protected-action notification. A working built-in `/say` is not proof that this Lua path is permitted.
6. Set Test to **0%**, click **Apply**, and run it again. It must never speak.
7. Restore the Shadow Bolt book to **5%** and try the spell macro. A 5% chance is independent on each press, not a guarantee of one message every twenty presses.
8. `/reload` and check that saved edits and deletions persist.
9. Enable **Disable announcements in battlegrounds and arenas**, use a 100% Test book, and enter a battleground (or arena, if available). Press the spell macro: it should still cast, with no RPG announcement or chat-restriction warning. `/rpg preview "Test"` should still print privately. Check during preparation as well as during the match.
10. Leave the PvP instance and press the macro again: announcements should resume where the client permits addon chat, without any queued phrases. `/reload` and confirm that the checkbox and your phrasebooks are preserved. Unchecking the option should restore the usual announcement behavior in PvP, subject to the client's chat restrictions.
11. Enable **Show debug rolls and addon messages (only you)** and use macros for books with different chances. Check the private output names the correct book and saved chance, and shows PASS only when the roll is below that chance. A 0% book should report no roll, a 100% book should pass, and PvP suppression should report a skip without rolling. Turn debugging off to stop roll diagnostics; development builds retain packet logs by default. `/reload` and check that the toggle is preserved.
12. With two 100% books and debugging enabled, set the shared cooldown to 10 seconds and the first book's cooldown to 30 seconds. Confirm a phrase appears in your own SAY, then press both macros repeatedly. Debugging should report cooldown skips, the other book should become eligible after 10 seconds, and the first should remain blocked until 30 seconds after its last confirmed message. Spell casts should continue throughout. Private previews should not reset either timer.
13. Use `/rpg status` to check the last confirmed message, then `/reload` while a cooldown is active and verify that it is retained. Test a blocked send: it must not overwrite the last-success record. Set both cooldowns back to 0 to restore unrestricted rolling. Confirm all echo tracking in the actual client; automated mocks cannot establish chat delivery.
14. Enable **Disable announcements in dungeon instances** and enter a dungeon with a 100% Test book. Press the spell macro: it should still cast while RPG skips announcements and rolls. Debugging should explain the dungeon skip; with debugging off the skip should be silent. Verify that private previews and editing still work, cooldown history is unchanged by skipped attempts, `/reload` preserves the checkbox, and announcements resume on subsequent macro presses after leaving. Raids should retain the usual behavior.
15. Verify existing books appear under **Global**. Create a same-named **Character** book with a different phrase. Preview the unqualified name and each explicit scope: the unqualified name should prefer Character. Apply a phrase edit, switch tabs and return. Verify the edit persists without a prompt. Check tab labels, selected rows, and the copyable macro command in the actual client.
16. `/reload` and check both scopes persist. Log into another character: Global books should be available and the first character's books absent. Create a Character book there and log back to confirm neither character sees the other's private books. Move a saved book between tabs, confirm its fields and active cooldown are retained, and update any macro with an explicit scope. A move into a duplicate name must leave both books unchanged. Deleting a Character override should expose the Global book to unqualified commands again.
17. Wrap the [creature-type example](USER_GUIDE.md#creature-types) in the whole-book format with name **Creature Test**, chance **100**, cooldown **0**, and Always active **false**. Open **Import**, paste it, and click **Import**. The new book should be saved and selected immediately. Target an undead NPC and preview repeatedly: only the general, undead, and combined lines should appear. Repeat against a demon and a beast, then clear your target; only general lines should qualify without a target. Check `/rpg preview "Creature Test"` and `/rpg say "Creature Test"` as well as the editor, including contexts where the client restricts identity or chat. No metadata should appear in SAY. With only conditional lines and no matching target, verify there is no send or new cooldown reservation.
18. In **Import**, paste a whole book with an invalid target type on line 9, with line 8 blank. Click **Import**: the error must identify line 9 and leave the selected book intact. Correct it and import as a new book; it should save automatically. Close/reopen, move scopes, and `/reload` to check the conditions persist. Use **Export > Phrases only** and Ctrl+C to copy tagged lines to an external editor, including a long generated list. Use **Whole book** when importing again. Check that existing literal bracket-prefixed phrases still display and speak their original text after migration.
19. Wrap the [target-name example](USER_GUIDE.md#target-names) in the whole-book format with name **Target Test**, chance **100**, cooldown **0**, and Always active **false**, then import it. Preview with different targets, then try `/rpg preview "Target Test"` and `/rpg say "Target Test"` where chat is permitted: `{target}` should become the selected target's name, with type conditions still respected. Clear the target and verify that only `Charge!` qualifies. Check that copied and reopened text still contains placeholders. With only name-dependent lines and no readable target name, verify no send or new cooldown reservation occurs. Test a long line near the 255-byte limit against a long-named target: an oversized expansion should be skipped while shorter eligible lines remain usable.
20. Create a 100% Greetings book using the [reaction-tagged example](USER_GUIDE.md#friendly-hostile-and-neutral-targets). Check editor Preview, `/rpg preview "Greetings"`, and `/rpg say "Greetings"` against friendly, hostile, and neutral targets, including neutral creatures you can attack. Confirm combined creature-type/reaction tags require both conditions, tags never appear in chat, `{target}` still expands, and no target produces no greeting for this fully conditional book. Check that changes in attitude apply on the next use and that reaction mismatches create no new cooldown reservation or last-success entry. Copy, move, and `/reload` to verify the tags persist; a typo such as `[reaction=friendy]` must identify its line without changing the saved book.
21. Give two ordinary 100% test books a shared cooldown of 30 seconds. Enable **Always active** for Greetings and click **Apply**. With a matching target, confirm Greetings speaks during an ordinary book's shared wait and restarts that wait: the second ordinary book must wait a fresh 30 seconds after each greeting. Give Greetings its own 5-second cooldown and a 0% chance; repeated uses should still attempt messages immediately for matching targets. With only type/reaction-tagged lines, verify mismatched targets produce no send or new cooldown reservation, hostile lines never match neutral targets, and wild-pet/non-combat-pet lines never match players. Check editor and slash previews too. Tags stay out of chat, and `{target}` still expands. Enable both location suppression options and verify Greetings stays silent in battlegrounds, arenas, and dungeons while private previews remain available. Verify checkbox changes, `/rpg list` and `/rpg status` labels, scope moves, and persistence across `/reload`; ordinary books should retain the shared wait a greeting started. Turn Always active off and click **Apply** to restore chance and both cooldown checks. An old checked Ignore shared cooldown flag should become checked Always active on upgrade.
22. Edit a phrase and each condition selector, then click **Cancel**. The original must remain intact. Repeat and click **Apply**. Verify the change immediately in the list, preview and export. Try cancelling Add phrase, choosing Any within one selector, entering invalid empty or Unicode text, and pressing Escape with an open choice menu. Check Book settings also uses Apply/Cancel and Options remains separate. Close and reopen the window to check applied changes survive and open dialogs are cancelled. Delete the last phrase and verify the book stays empty across `/reload`, skips macros, and accepts a new phrase. Confirm the window, dialogs, menus, scrollbars and tooltips fit your screen.
23. Export a whole book with nondefault settings and a recently edited phrase, copy with Ctrl+C, and open **Import** in the intended scope with an existing book selected. Paste the text and click **Import**. Confirm the name and settings come from the text, conditions survive, and the original book is unchanged. The new book must appear selected in the list, with its macro command available. Invoke its scoped command and `/reload` to confirm persistence. Repeat: duplicate names must receive **(1)**, **(2)**, and so on; check gaps, case differences, long Unicode names, and same-named books in the other scope. A phrases-only list must show an error because it lacks book metadata. Try closing import without applying and correcting a failed paste before trying again. Scroll a large generated book and edit entries near the end. Click **Delete phrasebook** for the new saved book: cancel once, then confirm and check that only that book is removed, including after `/reload`. Verify clipboard shortcuts, export-field selection, and the visible delete button in the actual client.
24. With a consenting player, use `/rpg whisper "Greetings"` on a 100% book containing `Hello, {target}!`. Confirm delivery to the target's full first name and surname, including players sharing a first name, while the phrase uses the usual display name. Verify `/rpg status` records the outgoing whisper and recipient, then `/reload` to check history. Clear the target or select an NPC: no whisper, roll, or new cooldown should occur. Check shared cooldowns in both directions with `/rpg say`, scoped commands, Always active, target conditions, location suppression, and rejected sends. In the editor, choose Say and Whisper beside the macro field and confirm the copied command follows the selected scope without changing the book. Incoming whispers and unrelated recipients must not confirm pending sends. Actual outgoing recipient-name formatting and delivery require this client check.

25. Try the [conditional macros](USER_GUIDE.md#macro-conditionals) with distinctive
    preview lines. Check a first match, a later match, and a fallback. Remove
    the fallback and use a nonmatching condition with debugging on. Verify
    there is no UI, roll, chat, social notification, or new cooldown. Try
    actual pet families, names, and stance indices where available.
26. Point at a different friendly player while keeping your target selected.
    Use `[@mouseover,help]` to choose a preview with `{target}`, then a whisper
    to a consenting target. Confirm the selected target supplies the name
    and receives the whisper. Check a chance miss and a cooldown skip never
    try the next branch. Verify `/rpg` alone and ordinary quoted names such as
    `"Hello; [friend]"` still work.

27. Run `/dump C_Weather.GetCurrentWeather()` and `/dump Enum.WeatherType`.
    Compare the local readings with editor and slash previews using the
    [weather examples](USER_GUIDE.md#weather-conditions). Check the intensity
    scale in different weather, including clear skies. Test with no target and
    a friendly target. Verify the five selectors fit, the tags survive export
    and import, and a book with the trigger off produces no automatic chat.
28. Enable **Say when weather changes** on one 100% book in a suitable
    location. Watch `WEATHER_CHANGED` in `/etrace`. Verify login and duplicate
    readings are quiet, and type or bucket changes attempt one matching Say.
    Check chat restrictions, cooldowns, and `/rpg status` after a confirmed
    line. Disable the trigger and check manual Say still works.

For Lua diagnostics, use `/console scriptErrors 1`, then `/reload`. Disable that setting afterward with `/console scriptErrors 0` if desired.

For social tags, create a 100% test book using the [guild/recent-ally examples](USER_GUIDE.md#guildmates-and-recent-allies). Check editor Preview, `/rpg preview`, and `/rpg say` against a guildmate, a player listed in Recent Allies, an unfamiliar player, an NPC, and no target. Confirm `[social=guild,recent-group]` accepts either relationship, combined type/reaction tags still apply, and Always active does not bypass social conditions. Copy, move between scopes, and `/reload` to check that tags survive. Check that unavailable Recent Allies data skips its lines while guild and plain lines still work. Verify these API results in the running client; automated mocks cannot establish its data availability.

To verify startup summaries in game, the first startup of each version should
append `RPG.ReleaseSummary` from `Build.lua` to the version line. `/reload`,
restart the client, and switch characters on the same account:
that version's summary should not repeat. A new TOC version should show its
summary once; returning to an already seen version should show only its version.
The account-wide `RPGPhrasebooksDB.seenReleaseSummaries` records this history.

To verify version communication in game, use several copies that support this
protocol, with different TOC versions, in a guild or group. Login or `/reload`
and inspect private `Comms OUT` and `Comms IN` diagnostics for announcements and
replies. Confirm equal-version copies stay quiet, newer responders cancel after
hearing an equal or newer reply, group changes discard pending sends, and only
one update notice appears privately. Test guild and group audiences separately,
including chat restrictions. For a candidate release ZIP, verify comms debugging
is off while the startup banner and update notice remain available.

To verify categorized interactions, use two copies of this development build.
Give the first player's book Category Greeting and the second player's book
Responds to Greeting, Reply mode Prompt, chance 100, and several plain or
`{target}` lines. Apply the changes to both books. Target the second player and invoke Say;
confirm the ordinary line arrives before the private greeting notice and reply
choices. Change the recipient's target before selecting a line; it must still
refer to the original sender. Repeat with Whisper and verify the reply's full
address. Test Auto, blocked-auto fallback, Ignore, suppression, chance/cooldown
settings, sender-only conditions, dismissal and expiry, and ensure categorized
response books cannot start loops. Actual addon WHISPER routing, chat echoes,
automatic chat restrictions and native prompt layout require this client check.
Also target yourself with an active matching response book to test the actual
WHISPER loopback. With debugging enabled, check Social OUT/IN, matching-book and
skip diagnostics. A self-reply must produce no second category packet. Repeat
with a release build and its debug option off/on to verify the log toggle.

## Release packaging

Use the repository's [release-addon skill](../skills/release-addon/SKILL.md) to
prepare a CurseForge release and create a local annotated Git tag. Request a
specific version, such as "release 0.2.0", or just ask to "release the addon".
Without an explicit version, the skill inspects reachable release tags and the
changes since the last release, then chooses a major, minor, or patch bump. It
updates the TOC and npm version metadata, runs the checks, commits the intended
release files, builds the ZIP, and tags the release commit as `v<version>`. With no
previous release tags, it uses the TOC version for the first release. A tagged
release requires a Git repository with at least one commit. It also returns a
versioned changelog message ready to paste into CurseForge. You can request a
changelog for an existing tagged version without creating another release.

For ZIP-only packaging, run `npm test`, then:

```powershell
pwsh -NoProfile -File skills/release-addon/scripts/New-Release.ps1
```

The helper reads the version from `RPG/RPG.toc` and creates
`dist/RPG-Phrasebooks-<version>.zip`. The archive contains only the `RPG/` folder,
with `RPG.toc` directly inside it. Comms debugging is disabled in the ZIP's
`Build.lua`, while the repository source keeps it enabled. All other source
bytes are preserved. It verifies the archived file paths and release bytes
and reports the ZIP's SHA-256. Rebuilding replaces the local ZIP for that version;
this helper does not change versions, commit, tag, or modify the installed add-on.
Uploading to CurseForge and pushing Git commits or tags are separate steps.
To upload a prepared release, request "upload the release to CurseForge" and
follow the skill's [upload workflow](../skills/release-addon/references/curseforge-upload.md).
The upload helper defaults to a dry run, project **1846480**, and game version
**1.60.1**. It reads `CURSEFORGE_API_KEY` from the environment or the ignored root
`.env` file when uploading. Its explicit **Upload** mode sends the validated ZIP
and generated changelog through CurseForge's author Upload API.

Packaging and upload checks run with `npm run test:release`. Upload tests use
fixture credentials and intercepted HTTP calls, without publishing files.
