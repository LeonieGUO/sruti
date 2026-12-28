#!/usr/bin/env python3
"""
Install Śruti CLI symlinks (~/.local/bin/sruti, ~/.local/bin/gemma)
and 6 native macOS Quick Actions in ~/Library/Services/.
"""

from __future__ import annotations

import os
import plistlib
import subprocess
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLI_SRC = ROOT / "cli" / "sruti"
LOCAL_BIN = Path.home() / ".local" / "bin"
SERVICES_DIR = Path.home() / "Library" / "Services"


def install_cli() -> Path:
    LOCAL_BIN.mkdir(parents=True, exist_ok=True)
    CLI_SRC.chmod(0o755)
    for name in ("sruti", "gemma"):
        dst = LOCAL_BIN / name
        if dst.exists() or dst.is_symlink():
            dst.unlink()
        dst.symlink_to(CLI_SRC)
    return LOCAL_BIN / "sruti"


def make_workflow(filename: str, menu_title: str, kind: str, cmd_str: str) -> None:
    wf_dir = SERVICES_DIR / filename / "Contents"
    wf_dir.mkdir(parents=True, exist_ok=True)

    if kind == "text":
        ns_service = {
            "NSBackgroundColorName": "background",
            "NSIconName": "NSActionTemplate",
            "NSMenuItem": {"default": menu_title},
            "NSMessage": "runWorkflowAsService",
            "NSSendTypes": ["public.utf8-plain-text"],
        }
        input_method = 0
        accept_types = ["com.apple.cocoa.string"]
        in_type_id = "com.apple.Automator.text"
    elif kind == "image":
        ns_service = {
            "NSBackgroundColorName": "background",
            "NSIconName": "NSActionTemplate",
            "NSMenuItem": {"default": menu_title},
            "NSMessage": "runWorkflowAsService",
            "NSSendFileTypes": ["public.image"],
        }
        input_method = 1
        accept_types = ["com.apple.cocoa.path"]
        in_type_id = "com.apple.Automator.fileSystemObject.image"
    else:
        ns_service = {
            "NSBackgroundColorName": "background",
            "NSIconName": "NSActionTemplate",
            "NSMenuItem": {"default": menu_title},
            "NSMessage": "runWorkflowAsService",
            "NSSendFileTypes": ["com.adobe.pdf", "public.plain-text", "net.daringfireball.markdown"],
        }
        input_method = 1
        accept_types = ["com.apple.cocoa.path"]
        in_type_id = "com.apple.Automator.fileSystemObject"

    with open(wf_dir / "Info.plist", "wb") as f:
        plistlib.dump({"NSServices": [ns_service]}, f, fmt=plistlib.FMT_XML)

    doc_wflow = {
        "AMApplicationBuild": "534",
        "AMApplicationVersion": "2.10",
        "AMDocumentVersion": "2",
        "actions": [
            {
                "action": {
                    "AMAccepts": {"Container": "List", "Optional": True, "Types": accept_types},
                    "AMActionVersion": "2.0.3",
                    "AMApplication": ["Automator"],
                    "AMParameterProperties": {
                        "COMMAND_STRING": {},
                        "CheckedForUserDefaultShell": {},
                        "inputMethod": {},
                        "shell": {},
                        "source": {},
                    },
                    "AMProvides": {"Container": "List", "Types": ["com.apple.cocoa.string"]},
                    "ActionBundlePath": "/System/Library/Automator/Run Shell Script.action",
                    "ActionName": "Run Shell Script",
                    "ActionParameters": {
                        "COMMAND_STRING": cmd_str,
                        "CheckedForUserDefaultShell": True,
                        "inputMethod": input_method,
                        "shell": "/bin/zsh",
                        "source": "",
                    },
                    "BundleIdentifier": "com.apple.RunShellScript",
                    "CFBundleVersion": "2.0.3",
                    "CanShowSelectedItemsWhenRun": False,
                    "CanShowWhenRun": True,
                    "Category": ["AMCategoryUtilities"],
                    "Class Name": "RunShellScriptAction",
                    "InputUUID": str(uuid.uuid4()).upper(),
                    "Keywords": ["Shell", "Script", "Command", "Run", "Unix"],
                    "OutputUUID": str(uuid.uuid4()).upper(),
                    "UUID": str(uuid.uuid4()).upper(),
                    "UnlocalizedApplications": ["Automator"],
                    "arguments": {
                        "0": {"default value": 0, "name": "inputMethod", "required": "0", "type": "0", "uuid": "0"},
                        "1": {"default value": False, "name": "CheckedForUserDefaultShell", "required": "0", "type": "0", "uuid": "1"},
                        "2": {"default value": "", "name": "source", "required": "0", "type": "0", "uuid": "2"},
                        "3": {"default value": "", "name": "COMMAND_STRING", "required": "0", "type": "0", "uuid": "3"},
                        "4": {"default value": "/bin/sh", "name": "shell", "required": "0", "type": "0", "uuid": "4"},
                    },
                    "conversionLabel": 0,
                    "isViewVisible": 1,
                    "location": "309.000000:305.000000",
                    "nibPath": "/System/Library/Automator/Run Shell Script.action/Contents/Resources/Base.lproj/main.nib",
                },
                "isViewVisible": 1,
            }
        ],
        "connectors": {},
        "workflowMetaData": {
            "applicationBundleIDsByPath": {},
            "applicationPaths": [],
            "inputTypeIdentifier": in_type_id,
            "outputTypeIdentifier": "com.apple.Automator.nothing",
            "presentationMode": 15 if kind != "text" else 11,
            "processesInput": False,
            "serviceInputTypeIdentifier": in_type_id,
            "serviceOutputTypeIdentifier": "com.apple.Automator.nothing",
            "serviceProcessesInput": False,
            "systemImageName": "NSActionTemplate",
            "useAutomaticInputType": False,
            "workflowTypeIdentifier": "com.apple.Automator.servicesMenu",
        },
    }
    with open(wf_dir / "document.wflow", "wb") as f:
        plistlib.dump(doc_wflow, f, fmt=plistlib.FMT_XML)


def main() -> None:
    sruti_bin = install_cli()
    SERVICES_DIR.mkdir(parents=True, exist_ok=True)
    env_prefix = 'export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$HOME/.local/bin"; '

    workflows = [
        (
            "Gemma 4 - 離線翻譯.workflow",
            "Śruti — 離線翻譯（複製到剪貼簿）",
            "text",
            env_prefix + f'if "{sruti_bin}" tr auto --copy --quiet; then osascript -e \'display notification "譯文已複製到剪貼簿（按 ⌘V 貼上）" with title "Śruti 離線翻譯"\'; else osascript -e \'display notification "翻譯失敗，請確認本機 Ollama 已啟動" with title "Śruti"\'; fi',
        ),
        (
            "Gemma 4 - 學術潤飾.workflow",
            "Śruti — 本機學術潤飾（複製到剪貼簿）",
            "text",
            env_prefix + f'if "{sruti_bin}" polish --copy --quiet; then osascript -e \'display notification "潤飾結果已複製到剪貼簿（按 ⌘V 貼上）" with title "Śruti 學術潤飾"\'; else osascript -e \'display notification "潤飾失敗，請確認本機 Ollama 已啟動" with title "Śruti"\'; fi',
        ),
        (
            "Gemma 4 - 轉標準 BibTeX.workflow",
            "Śruti — 轉標準 BibTeX（複製到剪貼簿）",
            "text",
            env_prefix + f'if "{sruti_bin}" bib --copy --quiet; then osascript -e \'display notification "BibTeX 已複製到剪貼簿" with title "Śruti BibTeX"\'; else osascript -e \'display notification "轉換失敗，請確認本機 Ollama 已啟動" with title "Śruti"\'; fi',
        ),
        (
            "Gemma 4 - 看圖轉 Markdown.workflow",
            "Śruti — 看圖轉 Markdown",
            "image",
            env_prefix + f'if "{sruti_bin}" ocr "$1" --copy --quiet; then osascript -e \'display notification "圖片已辨識為 Markdown 並複製到剪貼簿" with title "Śruti 看圖"\'; else osascript -e \'display notification "辨識失敗，請確認本機 Ollama 已啟動" with title "Śruti"\'; fi',
        ),
        (
            "Gemma 4 - 看圖轉 LaTeX.workflow",
            "Śruti — 看圖轉 LaTeX",
            "image",
            env_prefix + f'if "{sruti_bin}" ocr "$1" --latex --copy --quiet; then osascript -e \'display notification "圖片已轉為 LaTeX 並複製到剪貼簿" with title "Śruti 看圖轉 LaTeX"\'; else osascript -e \'display notification "辨識失敗，請確認本機 Ollama 已啟動" with title "Śruti"\'; fi',
        ),
        (
            "Gemma 4 - 生成 Obsidian 讀書卡片.workflow",
            "Śruti — 生成 Obsidian 讀書卡片",
            "doc",
            env_prefix + f'if "{sruti_bin}" note "$1" --save --copy --quiet; then osascript -e \'display notification "已存入 Obsidian Inbox/ 並複製到剪貼簿" with title "Śruti 讀書卡片"\'; else osascript -e \'display notification "生成失敗，請確認檔案格式與 Ollama 服務" with title "Śruti"\'; fi',
        ),
    ]

    for fname, title, kind, cmd in workflows:
        make_workflow(fname, title, kind, cmd)

    subprocess.run(["/System/Library/CoreServices/pbs", "-update"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(f"Installed CLI symlinks (sruti, gemma) -> {CLI_SRC}")
    print(f"Installed {len(workflows)} macOS Quick Actions in {SERVICES_DIR}")


if __name__ == "__main__":
    main()
