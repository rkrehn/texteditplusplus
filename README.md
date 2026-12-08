<div align="center">

<img src="Resources/AppIcon.png" width="160" alt="TextEdit++ icon">

# TextEdit++

**A fast, native macOS text editor in the spirit of Notepad++.**
Tabs, line numbers, syntax highlighting for 18 languages, JSON tools, and a session that remembers everything (unsaved work included).

![macOS](https://img.shields.io/badge/macOS-12%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![AppKit](https://img.shields.io/badge/UI-AppKit-blue)
![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)

</div>

<!--
  Screenshot: save one as docs/screenshot.png and uncomment the line below.
  <p align="center"><img src="docs/screenshot.png" width="860" alt="TextEdit++ screenshot"></p>
-->

---

## Why

macOS ships with TextEdit, which is great for notes and not much else. Notepad++ doesn't run on the Mac.
TextEdit++ fills the gap: a lightweight editor that opens instantly, highlights the files you actually work with
(JSON, JS, HTML, SQL, YAML…), keeps many files open in tabs, and never loses a scratch note.

It's about 3,500 lines of Swift on AppKit, with no Electron, no web views and no third-party packages.

## Features

### Tabs that behave like Notepad++
- Every tab has a close button, including a lone tab. Closing the last tab leaves an empty window.
- An unsaved tab shows a **●** before its name.
- Drag tabs to reorder them, middle-click to close, and right-click for **Close Others**, **Close Tabs to the Right**, **Copy Path** and **Reveal in Finder**.
- **+** or a double-click on empty tab-bar space opens a new tab.
- Opening a file from Finder or Terminal while the app is running adds a tab to the existing window. It never starts a second copy.

### A session that remembers everything
- Quitting (⌘Q or the red close button) **never asks about saving**. Every tab comes back on the next launch, in order, with the cursor where you left it.
- Untitled scratch tabs and unsaved edits to files are restored too.
- Unsaved text is backed up a couple of seconds after you stop typing, so it survives a crash or a restart.
- Closing an individual tab still asks whether to save that document. That's the deliberate difference between closing a tab and quitting.

### Syntax highlighting

| Language | Extensions / detection |
|---|---|
| JSON | `.json` `.jsonc` `.json5` `.geojson` `.jsonl` `.har` · auto-detected in untitled / `.txt` tabs |
| JavaScript / TypeScript | `.js` `.mjs` `.cjs` `.jsx` `.ts` `.tsx` |
| HTML | `.html` `.htm` `.vue` `.svelte` `.cshtml` `.razor` `.ejs` … (embedded `<script>` / `<style>` highlighted as JS / CSS) |
| CSS / SCSS / LESS | `.css` `.scss` `.sass` `.less` |
| PHP | `.php` `.phtml` (HTML outside `<?php ?>`, PHP inside) |
| XML | `.xml` `.svg` `.plist` `.csproj` `.config` `.xaml` `.resx` … |
| Markdown | `.md` `.markdown` `.mdx` |
| Python | `.py` `.pyi` · `#!/usr/bin/env python` |
| SQL | `.sql` (T-SQL, MySQL and PostgreSQL keywords, `@variables`) |
| YAML | `.yaml` `.yml` |
| Shell | `.sh` `.bash` `.zsh` · `.zshrc` `Makefile` `Dockerfile` · `#!` shebangs |
| C# | `.cs` `.csx` |
| Java / Kotlin | `.java` `.kt` `.gradle` `.groovy` |
| C / C++ / Obj-C | `.c` `.h` `.cpp` `.hpp` `.m` `.mm` |
| Go · Rust · Swift | `.go` · `.rs` · `.swift` |
| INI / TOML / .env | `.ini` `.toml` `.conf` `.env` `.properties` · `.gitignore` `.editorconfig` |

The language is picked from the file name or extension, or from the content (`<?xml`, `<!DOCTYPE html>`, `<?php`, `#!` lines, valid JSON). You can override it from the **Language** menu or the status bar. Colors follow Light and Dark mode, and brackets are colored by nesting depth.

### JSON tools
- **Format** (⇧⌘J) and **Minify** (⌥⇧⌘J) keep the original key order and number formatting, unlike most "pretty print" tools.
- **Validate** (⌥⌘J) shows the parser error with a **Go to Error** button, and recognizes JSON5/JSONC (comments, trailing commas).
- All three work on the selection if you have one, or the whole document otherwise.

### Editor
- Line-number gutter (click a number to select the line) and a highlight on the current line
- Auto-indent, smart indent after `{ [ (` and after `:` in Python
- Tab / ⇧Tab indent and outdent whole blocks; a choice of spaces or tabs, width 2/4/8
- Toggle comment in each language's style (`//`, `#`, `--`, `/* */`, `<!-- -->`)
- Duplicate line, go to line (`42` or `42:7`), find and replace, word wrap, zoom
- Status bar: line/column, selection size, line and character counts, encoding, line endings, language picker
- Keeps each file's encoding (UTF-8, UTF-8 with BOM, UTF-16, Windows-1252) and line endings
- Drop files on the window to open them

## Screenshot

<img width="1099" height="780" alt="image" src="https://github.com/user-attachments/assets/73d4fbaa-47b5-495f-9501-ae9bf2ca552c" />


## Install

There's no prebuilt download yet. You build it from source, which takes about a minute.

**Requirements:** macOS 12 Monterey or later, plus Apple's command-line tools:

```bash
xcode-select --install   # only if you don't already have them
```

**Build and install:**

```bash
git clone https://github.com/<your-username>/TextEditPlusPlus.git
cd TextEditPlusPlus
./build.sh --install
```

| Command | Result |
|---|---|
| `./build.sh` | Builds `build/TextEdit++.app` |
| `./build.sh --install` | Quits any running copy (its tabs are saved first), installs to `/Applications` (or `~/Applications`), and registers the app with Finder |

The app is ad-hoc signed during the build. Because you built it on your own Mac, Gatekeeper doesn't block it.

### Opening files
- Finder: right-click → **Open With → TextEdit++**, or set it as the default app for a file type in **Get Info**.
- Terminal: `open -a "TextEdit++" file.json`

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| New tab | ⌘N / ⌘T |
| Open… | ⌘O |
| Save / Save As… / Save All | ⌘S / ⇧⌘S / ⌥⌘S |
| Close tab | ⌘W |
| Close window (quit, keeping all tabs) | ⇧⌘W |
| Next / previous tab | ⌃Tab / ⌃⇧Tab, or ⇧⌘] / ⇧⌘[ |
| Go to tab 1–8 / last tab | ⌘1 … ⌘8 / ⌘9 |
| Find / Find and Replace | ⌘F / ⌥⌘F |
| Find next / previous | ⌘G / ⇧⌘G |
| Go to line | ⌘L |
| Duplicate line | ⌘D |
| Toggle comment | ⌘/ |
| Indent / outdent | ⌘] / ⌘[ (or Tab / ⇧Tab on a selection) |
| Format / Minify / Validate JSON | ⇧⌘J / ⌥⇧⌘J / ⌥⌘J |
| Set language (first nine) | ⌥⌘1 … ⌥⌘9 |
| Word wrap | ⌥Z |
| Zoom in / out / reset | ⌘= / ⌘- / ⌘0 |

## Where your data lives

| What | Location |
|---|---|
| Open tabs, plus backups of unsaved text | `~/Library/Application Support/TextEdit++/` |
| Preferences (font size, wrap, tab width, recent files) | `~/Library/Preferences/local.texteditplusplus.editor.plist` |

Each backup is deleted once its tab is saved or closed. Nothing leaves your Mac.

> **Upgrading from TabPad:** TextEdit++ was previously called TabPad. On first launch it copies over TabPad's settings, recent files and open tabs (unsaved ones included), and `./build.sh --install` removes the old `TabPad.app`.

## How it works

A few design choices behind the speed:

- **TextKit 1 on purpose.** The editor builds its own `NSTextStorage → NSLayoutManager → NSTextContainer` stack. That gives a reliable line-number ruler and allows non-contiguous layout for large files.
- **Highlighting without relayout.** Token colors are applied as layout-manager *temporary attributes*, so recoloring a multi-megabyte JSON file never forces the text to be laid out again. Only Markdown changes fonts (bold and italic headings).
- **Hand-written tokenizers.** JSON, HTML/XML/PHP, CSS and a generic C-style scanner (covering JS, Python, SQL, Shell, C#, Java, C/C++, Go, Rust and Swift) run over a single UTF-16 buffer. Regex rules are only used for the line-oriented formats: Markdown, YAML and INI/TOML.
- **A debounced highlighter.** It runs 50 ms after typing stops for normal files, and 350 ms for files over 200 KB. Files over 5 MB open without highlighting.
- **One instance only.** If macOS launches a second copy, that copy hands its files to the running one through a distributed notification and quits.

### Project layout

```
TextEditPlusPlus/
├── build.sh                    # one-command build / install
├── Info.plist                  # bundle metadata, document types
├── Resources/
│   ├── AppIcon.png             # 1024×1024 app icon
│   └── make_icon.py            # regenerates the icon (Python + Pillow)
└── Sources/
    ├── main.swift              # entry point
    ├── AppDelegate.swift       # menus, file opening, session save/restore, single instance
    ├── MainWindowController.swift  # the window: tab bar + active editor, tab actions
    ├── TabBarView.swift        # custom tab strip (close buttons, drag-reorder, context menu)
    ├── EditorTab.swift         # one document: editor, status bar, save/load, JSON tools
    ├── EditorTextView.swift    # NSTextView subclass: auto-indent, comments, line ops
    ├── LineNumberRulerView.swift
    ├── SyntaxHighlighter.swift # tokenizers for every language
    ├── Language.swift          # language list, file-type and content detection
    ├── JSONTools.swift         # validate / format / minify
    ├── SessionStore.swift      # session file + unsaved-text backups
    ├── FileIO.swift            # encoding-aware read/write
    ├── Settings.swift          # preferences
    └── Theme.swift             # light/dark color palette
```

To regenerate the icon after editing `make_icon.py`:

```bash
pip install pillow
python3 Resources/make_icon.py
```

## Known limitations

- Builds from source only; there's no notarized release download.
- Highlighting is lexical (token-based), not a full parser, so unusual syntax can occasionally be colored wrong.
- Find and replace works within the current tab, not across files.
- One window. You can't split the view or show two tabs side by side.
- Files changed by another app aren't reloaded automatically; use **File → Reload from Disk**.

## Contributing

Issues and pull requests are welcome. The code has no dependencies, so `./build.sh` is the whole toolchain. A good first contribution is adding a language: give `CodeSyntax` a keyword set in `SyntaxHighlighter.swift`, then add a case and its extensions in `Language.swift`.

## License

No license has been chosen yet. Add a `LICENSE` file (MIT is a common choice for small tools like this) before publishing.

## Donations

[Donate](https://www.paypal.com/donate/?hosted_button_id=E67KQM3NRZE6W)
