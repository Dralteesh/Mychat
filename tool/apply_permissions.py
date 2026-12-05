#!/usr/bin/env python3
"""يضيف أذونات المراحل 4 و5 و6 (الإنترنت، الميكروفون، الموقع، الإشعارات، Nearby) إلى مشروعَي أندرويد وiOS المُولَّدين.
آمن للتكرار. يُشغَّل من جذر المشروع بعد flutter create."""
import re
from pathlib import Path

ANDROID_MANIFEST = Path("android/app/src/main/AndroidManifest.xml")
IOS_PLIST = Path("ios/Runner/Info.plist")

# (الاسم، سمات إضافية). أذونات Nearby لأندرويد 12+ (و13+) مع الحد الأقصى للقديمة.
_NEVER_LOC = ' android:usesPermissionFlags="neverForLocation"'
ANDROID_PERMISSIONS = [
    ("android.permission.INTERNET", ""),
    ("android.permission.RECORD_AUDIO", ""),
    ("android.permission.CAMERA", ""),
    ("android.permission.ACCESS_COARSE_LOCATION", ""),
    ("android.permission.ACCESS_FINE_LOCATION", ""),
    ("android.permission.POST_NOTIFICATIONS", ""),
    ("android.permission.BLUETOOTH", ' android:maxSdkVersion="30"'),
    ("android.permission.BLUETOOTH_ADMIN", ' android:maxSdkVersion="30"'),
    ("android.permission.ACCESS_WIFI_STATE", ""),
    ("android.permission.CHANGE_WIFI_STATE", ""),
    ("android.permission.BLUETOOTH_SCAN", _NEVER_LOC),
    ("android.permission.BLUETOOTH_ADVERTISE", ""),
    ("android.permission.BLUETOOTH_CONNECT", ""),
    ("android.permission.NEARBY_WIFI_DEVICES", _NEVER_LOC),
    # الخدمة الأمامية للاتصال القريب (flutter_foreground_task).
    ("android.permission.FOREGROUND_SERVICE", ""),
    ("android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE", ""),
    ("android.permission.WAKE_LOCK", ""),
]

FOREGROUND_SERVICE_NAME = "com.pravera.flutter_foreground_task.service.ForegroundService"
FOREGROUND_SERVICE_XML = (
    "        <service\n"
    f'            android:name="{FOREGROUND_SERVICE_NAME}"\n'
    '            android:foregroundServiceType="connectedDevice"\n'
    '            android:exported="false"/>\n'
)

IOS_KEYS = {
    "NSMicrophoneUsageDescription": "لتسجيل الرسائل الصوتية وإجراء المكالمات.",
    "NSCameraUsageDescription": "لمكالمات الفيديو.",
    "NSLocationWhenInUseUsageDescription": "لمشاركة موقعك في المحادثة.",
    "NSPhotoLibraryUsageDescription": "لإرسال الصور والفيديو من معرضك.",
}


def patch_android() -> None:
    if not ANDROID_MANIFEST.exists():
        print("لا يوجد AndroidManifest.xml: تخطّي أندرويد")
        return
    text = ANDROID_MANIFEST.read_text(encoding="utf-8")
    changed = []

    missing = [(p, extra) for p, extra in ANDROID_PERMISSIONS if f'android:name="{p}"' not in text]
    if missing:
        lines = "".join(f'    <uses-permission android:name="{p}"{extra}/>\n' for p, extra in missing)
        # بعد وسم <manifest ...> مباشرة.
        text, n = re.subn(r"(<manifest\b[^>]*>\s*\n)", lambda m: m.group(1) + lines, text, count=1)
        if n != 1:
            raise SystemExit("تعذّر العثور على وسم <manifest> في AndroidManifest.xml")
        changed.append("أذونات: " + ", ".join(p for p, _ in missing))

    if FOREGROUND_SERVICE_NAME not in text:
        idx = text.rfind("</application>")
        if idx < 0:
            raise SystemExit("تعذّر العثور على </application> في AndroidManifest.xml")
        line_start = text.rfind("\n", 0, idx) + 1
        text = text[:line_start] + FOREGROUND_SERVICE_XML + text[line_start:]
        changed.append("الخدمة الأمامية connectedDevice")

    if not changed:
        print("أذونات أندرويد والخدمة الأمامية موجودة")
        return
    ANDROID_MANIFEST.write_text(text, encoding="utf-8")
    print("أُضيف لأندرويد:", " | ".join(changed))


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
