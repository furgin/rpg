# RPG Phrasebooks

A small, dependency-free World of Warcraft Forever add-on. Create named
phrasebooks, choose how often they speak, and invoke them from a macro. Phrases
can use your target's name and depend on creature type, attitude, social
relationship, or local weather. Supports public speech and whispers to a selected player.
Categorized books can also notify another RPG user and offer or automatically
speak a response from that player's own phrasebooks.

Targets **Forever 1.60.1** (interface **16001**).

## Install

Install from CurseForge.

Copy the repository's `RPG` folder into your Forever client's `Interface/AddOns`
directory. The resulting path should be:

```text
_forever_/Interface/AddOns/RPG/RPG.toc
```

Restart WoW after the first installation and enable **RPG Phrasebooks** in the
AddOns list. After updating an existing installation, use `/reload`. Only the
`RPG` folder belongs in the game's AddOns directory.

## Quick start

1. Type `/rpg` to open the editor. Choose **Global** to share books across
   characters on this account and installation, or **Character** for this
   character only.
2. Click **New phrasebook**, enter a name, and click **Apply**. RPG creates and
   selects the empty book immediately. Chance defaults to 5% and can be set from 0 to 100.
3. Choose **Add phrase**, enter a line, select any conditions, and click **Apply**.
   Repeat to add more lines. For a generated book, use the import steps below.
4. Click **Preview** to try a matching phrase privately. Preview
   ignores chance and cooldowns and sends nothing to other players.
5. Copy the scoped command shown in the editor into your macro. Choose **Say**
   or **Whisper** beside that field to select delivery.

On login or `/reload`, RPG prints its installed version privately. The first
startup of each version also includes a one-line summary of what's new, shown
once per account across characters and client restarts. It exchanges
version numbers through hidden guild and group messages and shows one private
notice when a newer version is reported. Repository installs also log those
messages for development; release ZIPs keep that comms logging off by default.
The debug option enables hidden-message diagnostics in either build. See
[startup and version notices](docs/USER_GUIDE.md#startup-and-version-notices).

The first launch also includes a Global **Shadow Bolt** example at **5%**. To
invoke it alongside the spell:

```text
#showtooltip Shadow Bolt
/cast Shadow Bolt
/rpg say global "Shadow Bolt"
```

RPG attempts the announcement when you press the macro, even if the cast fails
or never finishes. It does not automatically detect casts or typed greetings. WoW can
restrict add-on chat, so combat announcements are not guaranteed even when a
built-in `/say` macro works.

## Macro conditionals

Put WoW conditions immediately after `/rpg` to choose a phrasebook or delivery
method. A hunter can use one macro for two pet families.

```text
/petattack
/rpg [pet:bear] say character "Bear Attack"; [pet:boar] say character "Boar Attack"
```

WoW chooses the first matching branch from left to right. With neither pet,
`/petattack` still runs and RPG stays silent. For a fallback, end with a plain
command or prefix it with `[]`. Here Shift whispers to the selected player and
the default speaks aloud.

```text
/rpg [mod:shift] whisper character "Greetings"; say character "Greetings"
```

Each branch accepts the usual RPG commands, including `preview`, and optional
`character` or `global` scope. A warrior can test stance selection privately.

```text
/rpg [stance:1] preview "Charge"; [stance:3] preview "Intercept"
```

Phrase conditions still filter lines inside the chosen book. A unit such as
`@mouseover` can affect the match while RPG keeps using your selected target
for phrases, `{target}`, and whispers. A failed roll or cooldown never causes
RPG to try another branch.

Keep the entire macro within 255 characters. Available conditions depend on
WoW Forever. See the [macro examples](docs/USER_GUIDE.md#macro-conditionals)
for pet names, warrior stances, combat, modifiers, and target checks.

## Generate a book with an agent

Give your agent the [phrasebook generation guide](PHRASEBOOK_AGENT_GUIDE.md), or
its raw text URL, with a prompt such as:

```text
Read github.com/furgin/rpg/blob/master/PHRASEBOOK_AGENT_GUIDE.md and generate a phrase
book for my <character details>. I will trigger this phrasebook when I <cast spell X / say hello / other action>.
```

The guide contains the complete import format and supported conditions.
**Agents should use it directly without downloading the repository, inspecting
code, installing dependencies, or running verification code or tests.**

To import the result:

1. Copy one complete phrasebook block directly from the agent's chat reply,
   excluding any Markdown fences or explanation. Select the intended scope,
   open **Import**, and paste the text.
2. Click **Import**. The name and settings come from the text. Invalid input
   shows an error; duplicate names receive a number such as **Hello (1)**.
3. The new book is saved immediately and selected in the editor. You can preview
   it or copy its macro command straight away.

Import always creates a new phrasebook and leaves existing saved books unchanged.
Imports require the whole-book format, including its name and settings.
**Delete phrasebook**
removes the selected saved book after confirmation. **Export** copies either
phrases or the whole book for sharing or further editing.
See the [user guide](docs/USER_GUIDE.md#import-and-export) for details.

## Essential settings

| Setting | Behavior |
| --- | --- |
| **Chance** | Independent percentage per eligible invocation; 0 never passes and 100 always passes the chance check. |
| **Book cooldown** | Minimum wait for this book; 0 turns it off. |
| **Say when weather changes** | Optionally try a public `/say` when the local weather type or intensity level changes. Off by default. |
| **Shared cooldown** | Account-wide setting in Options that limits ordinary books across both scopes; timing is tracked per character. |
| **Always active** | Bypasses chance and both cooldown waits. Phrase conditions, location suppression, and chat restrictions still apply. Its sends restart the shared cooldown for ordinary books. |
| **Location suppression** | Options can silence all books in battlegrounds/arenas or dungeon instances. Private previews remain available. |
| **Category** | None, Greeting, Goodbye, Thanks, or Congratulations. A confirmed line can send a hidden notification to your selected player. |
| **Responds to / Reply mode** | Match an incoming category and choose Auto (random reply), Prompt (choose a line), or Ignore (do nothing; the default). |

For a simple exchange, give your **Greetings** book the **Greeting** category.
The other player creates their own **Greeting replies** book, sets **Responds
to: Greeting** and **Reply mode: Prompt**, then clicks **Apply**. Target them and invoke
your Greetings book. They receive a private notice and can choose a reply from
their book. Both players need this feature. Replies end the exchange, preventing
greeting loops. If WoW rejects an Auto reply, RPG offers a prompt instead.
See [categories and replies](docs/USER_GUIDE.md#categories-and-replies).

Each usable phrase entry has equal selection odds. **Creature type**,
**Attitude**, and **Relationship** selectors restrict which targets qualify.
Use **Weather** and **Weather intensity** for lines about local conditions.
For example, `[weather=rain,snow] [intensity=heavy] We'd best find shelter.`
in an import matches heavy rain or snow. To speak automatically, enable
**Book settings → Say when weather changes** and click **Apply**. The
[weather trigger](docs/USER_GUIDE.md#say-when-weather-changes) works without
a macro. Weather tags alone only filter the available lines.

`{target}` inserts the selected target's readable name; include name-free lines
if the book should work without a target. Spoken text must fit within **255 UTF-8
bytes**, including expanded names. Book names allow up to **64 bytes**.

Names are case-insensitive and unique within each scope. An unqualified command
prefers a Character book over a same-named Global book. Copying the editor's
scoped command avoids ambiguity. Update macros after renaming or moving a book.
**Apply** saves edits immediately. Deleting the last phrase leaves the book in
place. WoW writes changes to disk on logout or `/reload`.

## Commands

| Command | Action |
| --- | --- |
| `/rpg` or `/rpg ui` | Open or close the editor |
| `/rpg say "Name"` | Attempt to speak a matching phrase publicly |
| `/rpg whisper "Name"` | Attempt to whisper a matching phrase to the selected player |
| `/rpg preview "Name"` | Preview privately, ignoring chance and cooldowns |
| `/rpg say global "Name"` or `/rpg say character "Name"` | Choose a scope explicitly; also works with `whisper` and `preview` |
| `/rpg list` | List books in both scopes with their settings |
| `/rpg status` | Show cooldowns and the last confirmed RPG message |
| `/rpg help` | Show command help |

## Troubleshooting

- **Nothing is spoken:** try **Preview**, then enable **Show debug rolls and addon
  messages (only you)** under Options. Check chance, cooldowns, phrase conditions, and
  location suppression. A debug `PASS` confirms the roll, not chat delivery.
- **Whisper is skipped:** select a player with a readable full name and identity.
  NPCs and missing targets cannot receive these whispers; there is no public-chat
  fallback.
- **Import fails:** the import dialog shows the error and identifies the input
  line for invalid phrases. Check the
  [format guide](PHRASEBOOK_AGENT_GUIDE.md). Invalid input leaves your books unchanged.

## More documentation

- [User guide](docs/USER_GUIDE.md): editing, scopes, conditions, cooldowns, and advanced macros.
- [Agent guide](PHRASEBOOK_AGENT_GUIDE.md): self-contained phrasebook generation and import format.
- [Development and verification](docs/DEVELOPMENT.md): contributor setup, implementation notes, in-game checks, and release packaging.
