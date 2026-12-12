#!/bin/sh
# Ustawia ten sam numer wersji w apce i w version.json (zawsze oba naraz!).
V=$(date +%Y%m%d%H%M)
cd "$(dirname "$0")/../docs" || exit 1
sed -i "s/const APP_V='[0-9]*';/const APP_V='$V';/" index.html
printf '{"v":"%s"}\n' "$V" > version.json
grep -q "const APP_V='$V';" index.html && grep -q "\"$V\"" version.json && echo "Wersja $V" || { echo "BŁĄD: wersje się nie zgadzają"; exit 1; }
