#!/usr/bin/env python3
"""يطبّق Gradle plugin الخاص بـ google-services على مشروع أندرويد المُولَّد.
آمن للتكرار. يدعم Kotlin DSL وGroovy. يُشغَّل من جذر المشروع."""
import re
import sys
from pathlib import Path

PLUGIN = "com.google.gms.google-services"
VERSION = "4.4.2"


def first_existing(*names):
    for n in names:
        p = Path(n)
        if p.exists():
            return p
    return None


def insert_in_plugins_block(path: Path, kotlin: bool, line_body: str, after: str = "") -> bool:
    text = path.read_text()
    if PLUGIN in text:
        return True
    lines = text.splitlines(keepends=True)
    if after:
        # بعد سطر المكوّن المذكور (مثل com.android.application) إن وُجد.
        for i, line in enumerate(lines):
            if after in line:
                indent = re.match(r"^(\s*)", line).group(1)
                lines.insert(i + 1, f"{indent}{line_body}\n")
                path.write_text("".join(lines))
                return True
    for i, line in enumerate(lines):
        if re.match(r"^\s*plugins\s*\{\s*$", line):
            indent = re.match(r"^(\s*)", line).group(1) + "    "
            lines.insert(i + 1, f"{indent}{line_body}\n")
            path.write_text("".join(lines))
            return True
    return False


def main() -> int:
    settings = first_existing("android/settings.gradle.kts", "android/settings.gradle")
    app = first_existing("android/app/build.gradle.kts", "android/app/build.gradle")
    if not settings or not app:
        print("لم أجد ملفات Gradle في android/", file=sys.stderr)
        return 1

    s_kotlin = settings.suffix == ".kts"
    a_kotlin = app.suffix == ".kts"
    s_line = (f'id("{PLUGIN}") version "{VERSION}" apply false' if s_kotlin
              else f'id "{PLUGIN}" version "{VERSION}" apply false')
    a_line = f'id("{PLUGIN}")' if a_kotlin else f'id "{PLUGIN}"'

    ok = insert_in_plugins_block(settings, s_kotlin, s_line) and insert_in_plugins_block(app, a_kotlin, a_line, after="com.android.application")
    if not ok:
        print("لم أجد كتلة plugins { } (قالب Flutter قديم؟). طبّق الإضافة يدويًا.", file=sys.stderr)
        return 1
    print("طُبّقت إضافة google-services.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
