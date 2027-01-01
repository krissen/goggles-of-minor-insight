# Style

These rules keep the app's pages alike. Most of them have a modifier or a view in `App/Theme.swift`. Use those, and do not style a control in the page itself.

## Looks

The app has two looks: the game's, which is the default, and the system's. Every page has to work in both. `tools/preview_pages.sh local/preview` draws each page in both looks, and `APP_LANGUAGE=sv` in front of it draws them in Swedish. `PREVIEW_MAC=375` draws them on the Mac, without a simulator, at the width of the narrowest phone. `PREVIEW_ARGS` starts the app with the settings you give.

## Buttons

A button has one of five roles. The text is centred in all of them except the row action.

| Role | When | In code |
|---|---|---|
| Main button | The page's most used action. At most one on a page. Filled, with centred text. | `.prominentButton()` |
| Second button | Another action of the page, beside or under the main button. Same shape and centred text, outlined and not filled. | `.secondaryButton()` |
| Row action | An action that belongs to a list of settings, such as Import data. A row of the list, with the text at the leading edge in the tint colour, as in iOS Settings. | a plain `Button` in a `ThemedForm` |
| Chip | One choice among several in a row, such as the presets of the chart. | `.chipButton()` |
| Destructive | Removes or replaces the player's data. A second button in red. In a dialog or a menu it is the system's own. | `DestructiveButton`, in a dialog `Button(role: .destructive)` |

A button that only tests something, such as a signal, is a second button. A row says that the test is running, and then that it is over.

Every button shows that it is pressed. Show the result where the player is looking. If the action can fail, add a haptic: one for done, another for failed. Write a failure in red.

A second text inside a button, such as the value at the end of a row that copies it, takes `.buttonAside()` and not `.secondary`. Inside a button, `.secondary` dims the tint so much that the text cannot be read.

`tools/check_style.sh` fails when a page under `App/` sets a button style itself, or opens a confirmation from a red row instead of a `DestructiveButton`.

## Type

The heading typeface, Cinzel Decorative, is for short headings in the game's look: the name of the app, the title of a page and the heading of a section. Do not use it for a line with digits or mixed upper and lower case, which is hard to read in it. The one exception is the rest of the app’s name, “of Minor Insight”, under “Goggles” on Start and About. The name is never translated. Everything else is set in Merriweather Sans, and names of variables in the system's monospaced face. In code these are `Heading`, `.themedTitle()`, `.lookFont()` and `.footerFont()`.

## Lists

A page is a `ThemedForm`, or a list with `.themedPage()`; both leave 20 points of space under the last row. If a section has parts, give each part a `SubHeading` and not a section of its own. Give a section a heading if it has more than one row, or if its row is unclear without one. Write what the player needs to know before using the rows in a footer. A row has its caption at the leading edge and its value or control at the trailing edge.

A row that shows a state, like the rows on Start, is a `ScanRow`. It has the name with the state under it. The time is at the trailing edge, in a secondary footnote, followed by a chevron. An orange mark is never alone: a text says what is left to do. The whole row opens the page. `tools/start_rows.swift` draws the rows at the standard and the largest text size without a simulator.

## Settings

Every setting is behind the gear, in the section of the page it belongs to. A setting is a choice the player makes once, such as turning a part off, counting new raids as Duo or sharing a table as a file. Actions stay on the page. So do choices of what to show, such as a list or a week. The text under a switch says briefly what happens when it is off and when it is on.

## Words

The game's own words stay as the game writes them, in every language: “Slots”, “DETAILS”, “Player Record”, the names of the stats and the quality words. The app's own words are translated, always with the same word for the same thing. The texts are in the String Catalogs, and `tools/check_strings.py` fails when one lacks a translation.
