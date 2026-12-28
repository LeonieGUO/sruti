# Śruti · श्रुति

**Local-first macOS voice assistant, context-aware Typeless dictation & Speak-to-Edit engine, voice cloning sidecar, multimodal CLI toolkit, and Finder Quick Actions — powered by Apple on-device Speech Recognition and Ollama Google Gemma 4 (`gemma4:e2b-it-q4_K_M`).**

**Śruti**（梵文 *śruti*，「聽聞／所聞之言」）是一款為人文學者與開發者打造的 **100% 本機離線、零 API 費用** macOS 語音副駕與命令列工具箱：按一個快捷鍵直接開口說話，即可完成 **Typeless 情境聽寫潤飾、選中文字語音改寫（Speak-to-Edit）、語音對話、截圖轉 Markdown / LaTeX、離線德英中翻譯、書目轉 BibTeX、口述直存 Obsidian 讀書卡片**，並支援 **macOS 高音質音色／Apple 個人聲音／本機 MLX 零樣本音色克隆**，所有資料全程留在你的 Mac 本機。

---

## Highlights · 核心特性 (v1.1)

- **Native macOS Menu-Bar App (`Śruti.app`, Apple Silicon native binary)**
  - Written in zero-dependency Objective-C (ARC) with AppKit, Apple Speech Framework, AVFoundation, Accessibility API, and Carbon global hotkeys.
  - Non-activating obsidian-and-gold floating HUD (`NSPanel`) with a **live 12-bar audio waveform visualizer** and active app context pill — never steals cursor focus from Word, Obsidian, or browsers.
  - **Context-Aware Typeless Dictation (`⌥⇧ Space`)**:
    - Automatically detects the active app (**Email / Chat / Academic Writing / Code & Terminal**) and adapts tone & formatting dynamically.
    - Strips spoken filler words, handles **mid-sentence self-corrections** (e.g. *"三點…不對改四點"* → keeps only *"四點"*), and formats spoken lists into clean bullet points.
    - **Clipboard Preservation**: snapshots and restores your previous clipboard automatically after auto-pasting (`⌘V`), plus keeps the **last 15 dictations** in the menu bar history for instant 1-click re-copy.
  - **Speak-to-Edit Selected Text (`⌥ E`)**:
    - Select text in any app, press `⌥ E`, and speak an instruction (*"縮短一點"*, *"改正式一點"*, *"翻成德文"*, *"解釋這段"*) to rewrite in-place or query directly.
  - **Personal Dictionary & Instant Voice Snippets (`~/.config/sruti/dictionary.json`)**:
    - Custom vocabulary terms are injected into both Apple Speech `contextualStrings` and Gemma 4 prompts for accurate philological/technical spelling, alongside exact `replacements` and zero-latency `snippets` expansion.
  - **Flexible Voice Timbres & Local Voice Cloning**:
    - **macOS Native Voice Picker**: choose among installed `zh-TW` / `zh-CN` / `de-DE` / `en-US` voices (auto-preferring **Premium / Enhanced / Siri** neural voices) with adjustable speech rate.
    - **Apple Personal Voice**: built-in authorization & support for macOS native on-device Personal Voice cloning.
    - **Local Open-Source MLX Voice Cloning (`scripts/voice_server.py`)**: built-in **8-second in-app voice sample recorder** (`~/.config/sruti/voice_clone/ref.wav`) paired with an Apple Silicon MLX sidecar server (`mlx-audio` + **Qwen3-TTS 0.6B-Base** zero-shot cloning or **CustomVoice** presets), with **streaming playback (first audio in ~0.9 s)**, model warm-up at service start, and seamless fallback to system speech.
  - **Smart Voice Intent Router**: understands natural voice commands (clipboard translation/polishing/BibTeX, clipboard screenshot vision OCR/LaTeX, saving voice notes to Obsidian `Inbox/`, launching local apps) as well as multi-turn local chat.
- **Zero-Dependency CLI Toolkit (`cli/sruti`, symlinked as `sruti` & `gemma`)**
  - `sruti "question"` / `sruti chat` — offline Q&A & multi-turn chat (with `/img <path>` vision support)
  - `sruti ocr [image] [--latex|--table] [-c]` — multimodal vision OCR (auto-reads clipboard screenshots!)
  - `sruti tr [zh|de|en|auto] [text|file] [-c]` — offline academic translation
  - `sruti polish [text|file] [--lang zh|de|en] [-c]` — private manuscript & dictation polishing
  - `sruti bib [text|file] [-c]` — messy citations → clean BibTeX
  - `sruti note <file> [--save]` — PDF / Markdown / TXT → structured Obsidian reading card
  - `sruti batch <dir> [-o index.md]` — batch-classify & summarize folders with zero rate limits
  - `sruti speak [text] [--voice NAME] [--speed 1.0]` — synthesize & play speech via local MLX voice server (fallback: `say`)
- **6 Native macOS Quick Actions (`scripts/install_quick_actions.py`)**
  - Right-click selected text in any app → **Offline Translate / Academic Polish / BibTeX**.
  - Right-click images or PDFs in Finder → **Image to Markdown / Image to LaTeX / Obsidian Reading Card**.

---

## Global Hotkeys · 全域快捷鍵

| Shortcut | Action |
| :--- | :--- |
| **`⌥ Space`** | Start / stop voice conversation & voice commands (configurable silence auto-submit) |
| **`⌥ ⇧ Space`** | Context-aware Typeless dictation: speak → auto-edit & format → auto-paste (restores clipboard) |
| **`⌥ E`** | **Speak-to-Edit**: voice-rewrite, translate, or query currently selected text in any app |
| **`⌥ ⌘ Space`** | Toggle floating HUD panel (supports typing in quiet libraries) |

---

## Quick Start · 快速安裝

### 1. Prerequisites
- macOS 13+ (Apple Silicon recommended; macOS 14+ for Apple Personal Voice) with Xcode Command Line Tools (`clang`)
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

### 4. Optional: Local Zero-Shot Voice Cloning (Apple Silicon MLX)
Clone your own voice locally from an **8-second recording** (supports Chinese, English, German, Japanese, etc.):
```bash
# 1. Install mlx-audio in an isolated virtualenv
python3.14 -m venv ~/.local/venvs/sruti-voice   # mlx-audio >= 0.6 requires Python >= 3.11
~/.local/venvs/sruti-voice/bin/pip install -U mlx-audio soundfile numpy

# 2. Record your 8-second sample from Śruti menu:
#    Śruti Menu → 語音音色 → 錄製我的聲音樣本（8 秒克隆用）

# 3. Install as an auto-start background service (Qwen3-TTS 0.6B-Base, ~1.9 GB model)
./scripts/install_voice_service.sh          # uninstall: ./scripts/install_voice_service.sh uninstall

# Or use natural built-in neural presets without recording (Vivian / Serena / Ryan / Aiden):
~/.local/venvs/sruti-voice/bin/python scripts/voice_server.py --mode preset --voice Vivian
```
Then toggle **Śruti Menu → 語音音色 → 使用本機開源音色克隆**!

---

## Personal Dictionary & Snippets · 個人詞典與語音片段

Open via **Śruti Menu → 編輯個人詞典與語音片段 (`~/.config/sruti/dictionary.json`)**:
```json
{
  "vocabulary": ["Śruti", "Vyutpatti", "Prakriyā", "LipiTeX", "西夏文", "梵文"],
  "replacements": {
    "比布泰克斯": "BibTeX"
  },
  "snippets": {
    "插入讀書筆記模板": "## 一句話總結\n\n## 核心論點\n- \n\n## 延伸問題\n- "
  }
}
```
Edits take effect immediately without restarting `Śruti.app`.

---

## Project Structure · 專案結構

```text
sruti/
├── Sources/
│   └── SrutiApp.m                 # Native macOS menu-bar app, HUD, Speech, Context & TTS client
├── cli/
│   └── sruti                      # Zero-dependency Python 3 offline multimodal CLI
├── scripts/
│   ├── build_app.sh               # Compiles arm64 binary, generates AppIcon.icns, signs Śruti.app
│   ├── install_quick_actions.py   # Installs CLI symlinks & 6 macOS Services/Quick Actions
│   ├── voice_server.py            # Optional local Apple Silicon MLX voice cloning & TTS server
│   └── install_voice_service.sh   # Installs voice_server.py as a LaunchAgent (auto-start)
├── LICENSE                        # MIT License
└── README.md
```

---

## Inspirations & Open-Source Acknowledgements

- Dictation workflow design inspired by open-source local-first voice tools including [VoiceInk](https://github.com/Beingpax/VoiceInk), [Amical](https://github.com/amicalhq/amical), and [OpenWhispr](https://github.com/OpenWhispr/openwhispr).
- Local Apple Silicon voice cloning powered optionally by [mlx-audio](https://github.com/Blaizzy/mlx-audio) and [Qwen3-TTS](https://github.com/QwenLM/Qwen3-TTS).

---

## Part of the Vyutpatti Philology Ecosystem

- **[Vyutpatti](https://github.com/LeonieGUO/vyutpatti)** — Bilingual academic reader & philological workbench for Sanskrit, Classical Tibetan, and Tangut
- **[Prakriyā](https://github.com/LeonieGUO/prakriya)** — Interactive Sanskrit & Classical Tibetan philology learning platform
- **[LipiTeX](https://github.com/LeonieGUO/LipiTeX)** — Multilingual academic LaTeX workbench for Indic, Tibetan, Tangut, and CJK scripts
- **[Śruti](https://github.com/LeonieGUO/sruti)** — Offline macOS voice assistant & Gemma 4 philological toolkit

---

## License

MIT © 2026 Leonie Xiajie Guo
