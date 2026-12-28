# Śruti · श्रुति

**Local-first macOS voice assistant, Typeless dictation polisher, multimodal CLI toolkit, and Finder Quick Actions — powered by Apple on-device Speech Recognition and Ollama Google Gemma 4 (`gemma4:e2b-it-q4_K_M`).**

**Śruti**（梵文 *śruti*，「聽聞／所聞之言」）是一款為人文學者與開發者打造的 **100% 本機離線、零 API 費用** macOS 語音副駕與命令列工具箱：按一個快捷鍵直接開口說話，即可完成 **Typeless 去口癖學術潤飾、語音對話、截圖轉 Markdown / LaTeX、離線德英中翻譯、書目轉 BibTeX、口述直存 Obsidian 讀書卡片**，所有資料全程留在你的 Mac 本機。

---

## Highlights · 核心特性

- **Native macOS Menu-Bar App (`Śruti.app`, ~157 KB Apple Silicon binary)**
  - Written in zero-dependency Objective-C (ARC) with AppKit, Apple Speech Framework, AVFoundation, and Carbon global hotkeys.
  - Non-activating obsidian-and-gold floating HUD (`NSPanel`) that never steals cursor focus from Word, Obsidian, or browsers.
  - **Apple on-device Speech Recognition** (`zh-TW`, `zh-CN`, `de-DE`, `en-US`) + **AVSpeechSynthesizer** spoken replies.
  - **Smart Voice Intent Router**: understands natural voice commands (clipboard translation/polishing/BibTeX, clipboard screenshot vision OCR/LaTeX, saving voice notes to Obsidian `Inbox/`, launching local apps) as well as multi-turn local chat.
  - **Typeless Dictation Mode (`⌥⇧ Space`)**: strips spoken filler words, adds clean academic punctuation, copies to clipboard, and optionally auto-pastes (`⌘V`) into the active window.
- **Zero-Dependency CLI Toolkit (`cli/sruti`, symlinked as `sruti` & `gemma`)**
  - `sruti "question"` / `sruti chat` — offline Q&A & multi-turn chat (with `/img <path>` vision support)
  - `sruti ocr [image] [--latex|--table] [-c]` — multimodal vision OCR (auto-reads clipboard screenshots!)
  - `sruti tr [zh|de|en|auto] [text|file] [-c]` — offline academic translation
  - `sruti polish [text|file] [--lang zh|de|en] [-c]` — private manuscript & dictation polishing
  - `sruti bib [text|file] [-c]` — messy citations → clean BibTeX
  - `sruti note <file> [--save]` — PDF / Markdown / TXT → structured Obsidian reading card
  - `sruti batch <dir> [-o index.md]` — batch-classify & summarize folders with zero rate limits
- **6 Native macOS Quick Actions (`scripts/install_quick_actions.py`)**
  - Right-click selected text in any app → **Offline Translate / Academic Polish / BibTeX**.
  - Right-click images or PDFs in Finder → **Image to Markdown / Image to LaTeX / Obsidian Reading Card**.

---

## Global Hotkeys · 全域快捷鍵

| Shortcut | Action |
| :--- | :--- |
| **`⌥ Space`** | Start / stop voice conversation & voice commands (auto-submits after 2s pause) |
| **`⌥ ⇧ Space`** | Typeless dictation mode: speak → clean academic prose → auto-copy / auto-paste |
| **`⌥ ⌘ Space`** | Toggle floating HUD panel (supports typing in quiet libraries) |

---

## Quick Start · 快速安裝

### 1. Prerequisites
- macOS 13+ (Apple Silicon recommended) with Xcode Command Line Tools (`clang`)
- [Ollama](https://ollama.com/) with Google Gemma 4 pulled locally:
  ```bash
  ollama pull gemma4:e2b-it-q4_K_M
  ```

### 2. Build & Launch `Śruti.app`
```bash
git clone https://github.com/LeonieGUO/sruti.git
cd sruti
./scripts/build_app.sh
open Śruti.app
```

### 3. Install CLI (`sruti` / `gemma`) & macOS Quick Actions
```bash
python3 scripts/install_quick_actions.py
```
Ensure `~/.local/bin` is on your `PATH` (e.g. `export PATH="$HOME/.local/bin:$PATH"` in `~/.zshrc`).

---

## Project Structure · 專案結構

```text
sruti/
├── Sources/
│   └── SrutiApp.m                 # Native macOS menu-bar app, HUD, Speech & Ollama client
├── cli/
│   └── sruti                      # Zero-dependency Python 3 offline multimodal CLI
├── scripts/
│   ├── build_app.sh               # Compiles arm64 binary, generates AppIcon.icns, signs Śruti.app
│   └── install_quick_actions.py   # Installs CLI symlinks & 6 macOS Services/Quick Actions
├── LICENSE                        # MIT License
└── README.md
```

---

## Part of the Vyutpatti Philology Ecosystem

- **[Vyutpatti](https://github.com/LeonieGUO/vyutpatti)** — Bilingual academic reader & philological workbench for Sanskrit, Classical Tibetan, and Tangut
- **[Prakriyā](https://github.com/LeonieGUO/prakriya)** — Interactive Sanskrit & Classical Tibetan philology learning platform
- **[LipiTeX](https://github.com/LeonieGUO/LipiTeX)** — Multilingual academic LaTeX workbench for Indic, Tibetan, Tangut, and CJK scripts
- **[Śruti](https://github.com/LeonieGUO/sruti)** — Offline macOS voice assistant & Gemma 4 philological toolkit

---

## License

MIT © 2026 Leonie Xiajie Guo
