#!/usr/bin/env python3
"""Static hygiene checks for TinyRecorder Swift sources.

Catches recurring low-level pitfalls that Xcode compilation alone does not flag:
  1. Wall-clock `CFAbsoluteTimeGetCurrent()` (use monotonic `CACurrentMediaTime()`).
  2. `NSApp.windows.first(where: ...)` closing reusable windows (use `for w in NSApp.windows where ...`).
  3. `NSPanel`/`EscPanel` creation without explicit `hidesOnDeactivate` configuration.
  4. Direct `SCContext.getFilePath(` calls outside `SCContext.swift` / `AppleScript.swift`
     (use collision-safe `SCContext.uniqueFilePath(extensions:)`).
  5. Conflicting `@AppStorage("key")` default values across different Swift views.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
SRC = ROOT / "TinyRecorder"


def strip_comments(line: str) -> str:
    idx = line.find("//")
    return line[:idx] if idx != -1 else line


def check_files() -> list[str]:
    errors: list[str] = []
    swift_files = sorted(SRC.rglob("*.swift"))
    if not swift_files:
        return [f"No Swift files found under {SRC}"]

    # Track @AppStorage("key") defaults: key -> {normalized_default: [(rel_path, line_no)]}
    appstorage_defaults: dict[str, dict[str, list[tuple[str, int]]]] = {}

    panel_ctor_re = re.compile(r"\b(?:let|var)\s+(\w+)\s*=\s*(?:NS|Esc)Panel\s*\(")
    appstorage_re = re.compile(
        r'@AppStorage\("([^"]+)"\)\s+(?:private\s+|internal\s+|public\s+)?var\s+\w+\s*:\s*([^=]+?)\s*=\s*([^\n/]+)'
    )

    for path in swift_files:
        rel = str(path.relative_to(ROOT))
        lines = path.read_text(encoding="utf-8").splitlines()

        for i, raw in enumerate(lines, start=1):
            code = strip_comments(raw)

            # 1. Wall-clock CFAbsoluteTimeGetCurrent()
            if "CFAbsoluteTimeGetCurrent(" in code:
                errors.append(
                    f"{rel}:{i}: use monotonic CACurrentMediaTime() instead of wall-clock CFAbsoluteTimeGetCurrent()"
                )

            # 2. NSApp.windows.first(where: ...) paired with .close()
            if "NSApp.windows.first(" in code:
                window_slice = " ".join(strip_comments(l) for l in lines[i - 1 : min(len(lines), i + 3)])
                if ".close()" in window_slice:
                    errors.append(
                        f"{rel}:{i}: do not close reusable windows via NSApp.windows.first(where:); iterate all matching windows"
                    )

            # 3. NSPanel/EscPanel must configure hidesOnDeactivate
            m_panel = panel_ctor_re.search(code)
            if m_panel:
                var_name = m_panel.group(1)
                # Global panels declared at file scope are configured in applicationDidFinishLaunching / setup
                window_text = "\n".join(lines[i - 1 : min(len(lines), i + 30)])
                whole_file = "\n".join(lines)
                has_local = f"{var_name}.hidesOnDeactivate" in window_text
                has_allow = "hygiene: allow-default-hides-on-deactivate" in window_text
                is_global_configured = (not raw.startswith(" ")) and (f"{var_name}.hidesOnDeactivate" in whole_file)
                if not (has_local or has_allow or is_global_configured):
                    errors.append(
                        f"{rel}:{i}: panel `{var_name}` omits explicit `hidesOnDeactivate` (set `= false` or add `// hygiene: allow-default-hides-on-deactivate`)"
                    )

            # 4. Direct SCContext.getFilePath( outside SCContext.swift / AppleScript.swift
            if "SCContext.getFilePath(" in code and path.name not in ("SCContext.swift", "AppleScript.swift"):
                errors.append(
                    f"{rel}:{i}: use collision-safe SCContext.uniqueFilePath(extensions:) instead of SCContext.getFilePath("
                )

            # 5. Collect @AppStorage defaults
            m_as = appstorage_re.search(code)
            if m_as:
                key = m_as.group(1)
                val = m_as.group(3).strip()
                # Ignore optional nil defaults (e.g. String? = nil)
                if val != "nil":
                    appstorage_defaults.setdefault(key, {}).setdefault(val, []).append((rel, i))

        # Also check `class Foo: NSPanel` init blocks configure hidesOnDeactivate
        for i, raw in enumerate(lines, start=1):
            if re.search(r"\bclass\s+\w+\s*:\s*NSPanel\b", strip_comments(raw)):
                class_slice = "\n".join(lines[i - 1 : min(len(lines), i + 50)])
                if "override func cancelOperation" in class_slice and "super.init(" not in class_slice:
                    continue  # Lightweight subclass (e.g. EscPanel) configured at instantiation sites
                if "hidesOnDeactivate" not in class_slice and "hygiene: allow-default-hides-on-deactivate" not in class_slice:
                    errors.append(
                        f"{rel}:{i}: NSPanel subclass does not set `hidesOnDeactivate` in init"
                    )

    for key, values in sorted(appstorage_defaults.items()):
        if len(values) > 1:
            locs = ", ".join(
                f"{val} ({', '.join(f'{p}:{ln}' for p, ln in places)})"
                for val, places in sorted(values.items())
            )
            errors.append(f'@AppStorage("{key}") has conflicting defaults across views: {locs}')

    return errors


def main() -> int:
    errs = check_files()
    if errs:
        for e in errs:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1
    print("OK: Swift hygiene checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
