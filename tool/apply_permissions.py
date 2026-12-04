#!/usr/bin/env python3
"""يضيف أذونات المرحلة 4 (الإنترنت، الميكروفون، الموقع) إلى مشروعَي أندرويد وiOS المُولَّدين.
آمن للتكرار. يُشغَّل من جذر المشروع بعد flutter create."""
import re
from pathlib import Path

ANDROID_MANIFEST = Path("android/app/src/main/AndroidManifest.xml")
IOS_PLIST = Path("ios/Runner/Info.plist")

ANDROID_PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.RECORD_AUDIO",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.ACCESS_FINE_LOCATION",
]

IOS_KEYS = {
    "NSMicrophoneUsageDescription": "لتسجيل الرسائل الصوتية.",
    "NSLocationWhenInUseUsageDescription": "لمشاركة موقعك في المحادثة.",
    "NSPhotoLibraryUsageDescription": "لإرسال الصور والفيديو من معرضك.",
}


def patch_android() -> None:
    if not ANDROID_MANIFEST.exists():
        print("لا يوجد AndroidManifest.xml: تخطّي أندرويد")
        return
    text = ANDROID_MANIFEST.read_text(encoding="utf-8")
    missing = [p for p in ANDROID_PERMISSIONS if f'android:name="{p}"' not in text]
    if not missing:
        print("أذونات أندرويد موجودة")
        return
    lines = "".join(f'    <uses-permission android:name="{p}"/>\n' for p in missing)
    # بعد وسم <manifest ...> مباشرة.
    new_text, n = re.subn(r"(<manifest\b[^>]*>\s*\n)", lambda m: m.group(1) + lines, text, count=1)
    if n != 1:
        raise SystemExit("تعذّر العثور على وسم <manifest> في AndroidManifest.xml")
    ANDROID_MANIFEST.write_text(new_text, encoding="utf-8")
    print("أُضيفت أذونات أندرويد:", ", ".join(missing))


def patch_ios() -> None:
    if not IOS_PLIST.exists():
        print("لا يوجد Info.plist: تخطّي iOS")
        return
    text = IOS_PLIST.read_text(encoding="utf-8")
    missing = {k: v for k, v in IOS_KEYS.items() if f"<key>{k}</key>" not in text}
    if not missing:
        print("مفاتيح iOS موجودة")
        return
    block = "".join(f"\t<key>{k}</key>\n\t<string>{v}</string>\n" for k, v in missing.items())
    idx = text.rfind("</dict>")
    if idx < 0:
        raise SystemExit("تعذّر العثور على </dict> في Info.plist")
    IOS_PLIST.write_text(text[:idx] + block + text[idx:], encoding="utf-8")
    print("أُضيفت مفاتيح iOS:", ", ".join(missing))


if __name__ == "__main__":
    patch_android()
    patch_ios()
