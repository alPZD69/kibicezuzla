#!/usr/bin/env bash
# Dopisuje uprawnienia (internet, lokalizacja) i nazwę aplikacji
# do wygenerowanego folderu android/. Bezpieczne przy wielokrotnym uruchomieniu.
set -euo pipefail

MANIFEST=android/app/src/main/AndroidManifest.xml

if ! grep -q 'android.permission.INTERNET' "$MANIFEST"; then
  sed -i 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\n    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\n    <application|' "$MANIFEST"
fi

sed -i 's|android:label="[^"]*"|android:label="Kibice Żużla"|' "$MANIFEST"

echo "AndroidManifest.xml:"
cat "$MANIFEST"
