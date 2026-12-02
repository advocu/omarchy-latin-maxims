# Latin Maxims

A bar widget for the Omarchy shell. Click the icon, type a Latin maxim or a few English words, and read what it says.

Latin Maxims is a historical and linguistic reference, not legal advice.

## Install

```sh
omarchy plugin add https://github.com/advocu/omarchy-latin-maxims.git --enable
```

The widget goes to the right side of the bar.

## Behaviour

- Search as you type. Latin matches the start of a maxim, a known variant spelling, or any word in it. English words match the literal translation and the meaning, so `burden of proof` finds the Latin for it.
- Long marks and ligatures make no difference: `aequitas`, `æquitas`, and `nisi` without macrons all work. Where a source records another spelling, such as `equitas`, that spelling is searchable too.
- Small typo forgiveness when nothing else matches.
- Open a result to see the Latin and its meaning.
- When the search is empty, the panel shows one maxim of the day and its meaning, chosen from the local date. The same maxim stays all day; it is taken in dictionary order, not hand-picked. Click it or press Enter to open it.

| Key | Action |
| --- | --- |
| Type | Search |
| Down / Up | Move through the results |
| Enter | Open the selected result (from the search line, the first result, or the maxim of the day when the search is empty) |
| Left, Backspace, or Esc | Back from a result to the list |
| Esc | Clear the search; on an empty search, close the panel |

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
