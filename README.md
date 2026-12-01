# Latin Maxims

A bar widget for the Omarchy shell. Click the icon, type a Latin maxim or a few English words, and read what it says.

Latin Maxims is a historical and linguistic reference. It is not legal advice.

> **Status: pre-release.** The dictionary file `MaximsData.js` is not in this repository yet. Until it lands, the panel opens and shows "The dictionary file (MaximsData.js) is missing from this install."

## What it does

- Search as you type. Latin matches the start of a maxim, a known variant spelling, or any word in it. English words match the literal translation and the meaning, so `burden of proof` finds the Latin for it.
- Long marks and ligatures make no difference: `aequitas`, `æquitas`, and `nisi` without macrons all work. Where a source records another spelling, such as `equitas`, that spelling is searchable too.
- Small typos are forgiven when nothing else matches.
- Open a result to see the Latin, a literal translation, the meaning, related and contrary maxims where the sources support them, examples, and the source.

## Offline

The dictionary ships inside the plugin. The plugin makes no network requests, starts no processes, and opens no browser. The data loads the first time you open the panel and stays in memory until the shell restarts.

## Keys

| Key | Action |
|---|---|
| Type | Search |
| Down / Up | Move through the results |
| Enter | Open the selected result (from the search line, the first result) |
| Left, Backspace, or Esc | Back from a result to the list |
| Esc | Clear the search; on an empty search, close the panel |

## Install

```
omarchy plugin add https://github.com/advocu/omarchy-latin-maxims.git --enable
```

`omarchy plugin add` shows the URL and asks you to confirm before it installs. Plugins run as unsandboxed code inside the shell, so read the source before you enable it. This one is three QML files and two JavaScript files.

## Remove

```
omarchy plugin remove io.github.advocu.latin-maxims
```

This disables the plugin and deletes its folder under `~/.config/omarchy/plugins/`. The plugin writes no other files.

## Sources and license

The plugin code is MIT licensed; see [LICENSE](LICENSE). The dictionary data is licensed separately, and its sources and license are listed in [DATA-CREDITS.md](DATA-CREDITS.md). The data license is still pending.
