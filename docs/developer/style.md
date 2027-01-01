# Style

How the app's pages are put together, so that a new page looks like the others. The rules are few, and each one is a modifier or a view in `App/Theme.swift`. A page uses those and does not style a control itself.

## Looks

The app has the game's look, which is the default, and the system's look. Every page is made for both. `tools/preview_pages.sh local/preview` draws each page in both looks, and `APP_LANGUAGE=sv` in front of it draws them in Swedish. `PREVIEW_MAC=375` draws them on the Mac as wide as the narrowest phone, without a simulator, and `PREVIEW_ARGS` sets the settings.

## Buttons

A button has one of five roles. The role decides how it looks, and the text of a button is centred in all of them except the row action.

| Role | When | In code |
|---|---|---|
| Main button | The one thing most visits to the page are for. One on a page at most. Filled, with centred text. | `.prominentButton()` |
| Second button | Another action of the page, beside or under the main button. Same shape and centred text, outlined and not filled. | `.secondaryButton()` |
| Row action | An action that belongs to a list of settings, such as Import data. A row of the list, with the text at the leading edge in the tint colour, as in iOS Settings. | a plain `Button` in a `ThemedForm` |
| Chip | One choice among several in a row, such as the presets of the chart. | `.chipButton()` |
| Destructive | Something that removes or replaces what the player has. A second button in red. In a dialog or a menu it is the system's own. | `DestructiveButton`, in a dialog `Button(role: .destructive)` |

A button that only tries something out, as the test of a signal, follows the same rules: it is a second button, and a row says that the trial is under way and when it is over.

Every button shows that it is pressed. What the press led to is told where the player is looking, and felt as well when it can go more than one way: one haptic for done, another for failed. A failure is written out in red.

A second text inside a button, such as the value at the end of a row that copies it, takes `.buttonAside()` and not `.secondary`: inside a button, secondary is the tint dimmed once more and cannot be read.

`tools/check_style.sh` fails when a page under `App/` sets a button style itself, or opens a confirmation from a red row instead of a `DestructiveButton`.

## Type

The heading typeface, Cinzel Decorative, is for short headings in the game's look: the name of the app, the title of a page and the heading of a section. It is not used for a line with digits or with mixed upper and lower case, which it makes hard to read. The one exception is “of Minor Insight” under Goggles on Start and About, the rest of the app’s name, which is never translated. Everything else is set in Merriweather Sans, and names of variables in the system's monospaced face. In code these are `Heading`, `.themedTitle()`, `.lookFont()` and `.footerFont()`.

## Lists

A page is a `ThemedForm`, or a list with `.themedPage()`; both leave 20 points of air under the last row. A section that has parts heads each with a `SubHeading`, not with a section of its own. A section has a heading when it has more than one row or when a row would not explain itself, and a footer for what the player needs to know before using the rows. A row has its caption at the leading edge and its value or control at the trailing edge.

A row that tells the state of something, as those on Start, is a `ScanRow`: the name, when it was at the trailing edge in the secondary footnote, a chevron, and the state under the name. An orange mark goes with a text that says what is left to do, never alone. The whole row opens the page. `tools/start_rows.swift` draws the rows at the standard and the largest text size without a simulator.

## Settings

Every setting is behind the gear, in the section of the page it belongs to. A setting is what the player chooses once and the app keeps to: a part turned on or off, what a new entry is taken to be, how something is shared. A page itself holds what it shows and what can be done with it. A choice of what is in view, such as which list or which week, is part of the page and not a setting. The text under a switch says shortly what it does when off and when on.

## Words

The game's own words stay as the game writes them, in every language: Slots, DETAILS, Player Record, the names of the stats and the quality words. The app's own words are translated, one word for one thing. The texts are in the String Catalogs, and `tools/check_strings.py` fails when one lacks a translation.
