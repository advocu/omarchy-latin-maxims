# Latin Maxims

A bar widget for the Omarchy shell. Click the icon, type a Latin maxim or a few English words, and read what it says.

Latin Maxims is a historical and linguistic reference, not legal advice.

![Latin Maxims panel: the English words "from the beginning" find Ab initio and related maxims](screenshots/search.png)

## Install

```sh
omarchy plugin add https://github.com/advocu/omarchy-latin-maxims.git --enable
```

The widget goes to the right side of the bar.

## Behaviour

- Search as you type. Latin matches the start of a maxim, a known variant spelling, or any word in it. English words match a word or phrase in the literal translation or the meaning, so `burden of proof` finds the Latin for it.
- Long marks and ligatures make no difference: `aequitas`, `æquitas`, and `nisi` without macrons all work. Where a source records another spelling, such as `equitas`, that spelling is searchable too.

  ![Typing aequitas lists the maxims that begin with it](screenshots/aequitas.png)

- Small typo forgiveness when nothing else matches.
- The search box stays at the top. Under it, tabs: Home, A-Z, and Quiz, and, when the dictionary includes them, Themes and Famous.
- Home shows a short how-to, a short note that this covers only the Latin maxims, several maxims of the day (from the local date, consecutive entries starting at that day's maxim; the same set stays all day), a Shuffle button for another maxim at random, and a short credit to the three dictionaries.
- Themes opens on a grid of every topic (click one to list its maxims, Back or Esc returns to the grid); A-Z lists by first letter; Famous is a shelf of well-known maxims. Those three only appear when the dictionary carries the matching fields.
- Quiz is a short offline quiz: the maxim is shown, and you pick the right meaning from three choices taken from other entries in the dictionary. Next goes to another question. The score lasts only for the session. Quiz is hidden if the dictionary has too few distinct meanings to make a question.
- Open a result to see the Latin and its meaning. Tap a Latin word in the maxim to list other entries that contain it. Copy puts the maxim on the clipboard.
- Ctrl+Left or Ctrl+Right moves between tabs. Plain Tab still moves to the next bar panel.

| Key | Action |
| --- | --- |
| Type | Search |
| Down / Up | Move through a list |
| Enter | Open the selected result (from the search line, the first result, or the maxim of the day on Home) |
| Left, Backspace, or Esc | Back from a result, or from a word list, to the previous view |
| Esc | Clear the search; on an empty search, close the panel |
| Ctrl+Left / Ctrl+Right | Previous or next tab |

## Privacy

The dictionary ships inside the plugin. The plugin makes no network requests, starts no processes, and writes no files. The data loads the first time you open the panel and stays in memory until the shell restarts.

## Remove

```sh
omarchy plugin remove io.github.advocu.latin-maxims
```

The plugin writes no files of its own, so removing it leaves nothing behind.

## Check a local copy

```sh
omarchy plugin validate ./omarchy-latin-maxims
qmllint -I "$OMARCHY_PATH/shell" BarWidget.qml Panel.qml
```

## License

The plugin code and the compiled dictionary are MIT licensed. See [LICENSE](LICENSE). The sources of the dictionary are listed in [DATA-CREDITS.md](DATA-CREDITS.md).
