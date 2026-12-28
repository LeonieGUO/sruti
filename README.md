<p align="center">
  <img src="assets/sruti-icon.png" alt="Śruti App Icon" width="128" height="128" />
</p>

# Śruti · श्रुति

**Local-first macOS voice assistant, context-aware Typeless dictation & Speak-to-Edit engine, voice cloning sidecar, multimodal CLI toolkit, and Finder Quick Actions — powered by Apple on-device Speech Recognition and Ollama Google Gemma 4 (`gemma4:e2b-it-q4_K_M`).**

**Śruti**（梵文 *śruti*，「聽聞／所聞之言」）是一款為人文學者與開發者打造的 **100% 本機離線、零 API 費用** macOS 語音副駕與命令列工具箱：採用原生 **macOS Tahoe Apple Liquid Glass（液態玻璃）** 深淺自適應浮動介面，支援 **類 Siri 免鍵盤語音喚醒（「Hi Śruti」→ 語音詢問「我在，請問要做什麼？」自動接聽，亦支援一句話直達指令）**，或按一個快捷鍵直接開口說話，即可完成 **Typeless 情境聽寫潤飾、選中文字語音改寫（Speak-to-Edit）、個人詞典與語音片段展開、語音對話、截圖轉 Markdown / LaTeX、離線德英中翻譯、書目轉 BibTeX、口述直存 Obsidian 讀書卡片**，並支援 **零常駐記憶體句內中英德三語自動切換神經女聲（曉曉／Sonia／Seraphina）與可選本機 MLX 零樣本音色克隆**。

---

## Highlights · 核心特性 (v1.2)

- **Native macOS Tahoe Liquid Glass App (`Śruti.app`, Apple Silicon native binary)**
  - Written in zero-dependency Objective-C (ARC) with AppKit, Apple Speech Framework, AVFoundation, QuartzCore, Accessibility API, and Carbon global hotkeys.
  - **Authentic Apple Liquid Glass Design**: non-activating floating HUD (`NSPanel`) powered natively by macOS Tahoe's `NSGlassEffectView` & `NSGlassEffectContainerView` (with graceful `NSVisualEffectView` continuous-squircle fallback on macOS 13–15), full **adaptive Light & Dark system appearance**, concentric corner radii, interactive glass capsule toolbar buttons, segmented mode switcher, Spotlight-style capsule input field, live **acoustic waveform visualizer**, macOS Tahoe SF Symbol menu bar icons, and a custom obsidian-and-gold lotus-microphone Liquid Glass app icon — never steals cursor focus from Word, Obsidian, or browsers.
  - **Siri-Style Hands-Free Wake Word (`"Hi Śruti"`, 100% On-Device)**:
    - Toggle **語音喚醒** in the menu bar to listen locally via Apple on-device Speech Recognition (rolling 45s zero-stutter cycles, automatic pause while speaking to prevent echo/self-triggering).
    - **Two-step Siri flow**: say **"Hi Śruti"** → Śruti immediately pops up the Liquid Glass HUD, responds with a 0 ms cached neural voice greeting (*「我在，請問要做什麼？」* / *"I'm here. What can I do for you?"* / *"Ich bin da. Womit kann ich helfen?"*), and automatically opens the mic for your command.
    - **One-shot flow**: say **"Hi Śruti，把剪貼簿翻成德文"** in a single breath to execute immediately without waiting.
    - Supports preset (`Hi Śruti`, `Hey Śruti`, `嗨 Śruti`) or custom wake phrases, plus hands-free voice toggle (*「關閉喚醒」*).
  - **Context-Aware Typeless Dictation (`⌥⇧ Space`)**:
    - Automatically detects the active app (**Email / Chat / Academic Writing / Code & Terminal**) and adapts tone & formatting dynamically.
    - Strips spoken filler words, handles **mid-sentence self-corrections** (e.g. *"三點…不對改四點"* → keeps only *"四點"*), and formats spoken lists into clean bullet points.
    - **Clipboard Preservation**: snapshots and restores your previous clipboard automatically after auto-pasting (`⌘V`), plus keeps the **last 15 dictations** in the menu bar history for instant 1-click re-copy.
  - **Speak-to-Edit Selected Text (`⌥ E`)**:
    - Select text in any app, press `⌥ E`, and speak an instruction (*"縮短一點"*, *"改正式一點"*, *"翻成德文"*, *"解釋這段"*) to rewrite in-place or query directly.
  - **Personal Dictionary & Instant Voice Snippets (`~/.config/sruti/dictionary.json`)**:
    - Custom vocabulary terms are injected into both Apple Speech `contextualStrings` and Gemma 4 prompts for accurate philological/technical spelling, alongside exact `replacements` and zero-latency `snippets` expansion.
  - **Trilingual Mixed-Language Neural Female Voices (Zero Idle RAM)**:
    - Automatically splits mixed-language sentences into contiguous Chinese, English, and German spans and switches voices seamlessly mid-sentence with ordered parallel prefetch (~22 MB venv, **0 MB idle RAM**, zero background daemon, automatic offline fallback):
      - **Chinese**: **Xiaoxiao (`zh-CN-XiaoxiaoNeural`)**
      - **British English**: **Sonia (`en-GB-SoniaNeural`)**
      - **German**: **Seraphina (`de-DE-SeraphinaMultilingualNeural`)**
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
| **`"Hi Śruti"`** *(hands-free)* | On-device Siri-style wake word: instant greeting (*「我在，請問要做什麼？」*) → auto-listen, or speak a full command in one breath |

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

### 4. Optional: Crisp Natural Female Voice — Xiaoxiao (`zh-CN-XiaoxiaoNeural`, Zero Idle RAM)
Install the lightweight `edge-tts` helper (~22 MB total, zero background daemon, zero idle RAM, automatic offline fallback to macOS speech):
```bash
python3 -m venv ~/.local/venvs/sruti-tts
~/.local/venvs/sruti-tts/bin/pip install --no-cache-dir edge-tts
```
Śruti automatically detects `~/.local/venvs/sruti-tts/bin/edge-tts` and enables **曉曉 · 清晰明快神經女聲** in the **語音音色** menu.

*(Optional local MLX voice cloning via `scripts/voice_server.py` and `scripts/install_voice_service.sh` also remains supported for advanced offline cloning.)*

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
├── assets/
│   └── sruti-icon.png             # Obsidian-and-gold lotus-microphone macOS Tahoe Liquid Glass icon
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
