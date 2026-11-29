"""Настраивает Android-проект: интернет (рекорды друзей), http к своему серверу, название, альбомный экран."""
import pathlib
import re

m = pathlib.Path("android/app/src/main/AndroidManifest.xml")
t = m.read_text(encoding="utf-8")
for p in ["android.permission.INTERNET"]:
    if p not in t:
        t = re.sub(r"(<manifest[^>]*>)", rf'\1\n    <uses-permission android:name="{p}"/>', t, count=1)
t = re.sub(r'android:label="[^"]*"', 'android:label="Зимний раннер"', t, count=1)
# Сервер Winter Chat у друзей — по обычному http.
if "usesCleartextTraffic" not in t:
    t = t.replace("<application", '<application android:usesCleartextTraffic="true"', 1)
# Игра — в альбомной ориентации.
if "screenOrientation" not in t:
    t = re.sub(r'(<activity\b)', r'\1 android:screenOrientation="sensorLandscape"', t, count=1)
m.write_text(t, encoding="utf-8")
print("patched")
