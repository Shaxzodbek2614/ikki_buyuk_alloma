#!/usr/bin/env bash
# Play Market uchun release imzosini sozlaydi: android/key.properties ni yaratadi.
# Parol ekranda ko'rinmaydi va faqat shu faylga yoziladi (fayl git'ga tushmaydi).
#
# Ishlatish:  bash tool/setup_signing.sh [keystore_yo'li]
set -euo pipefail

cd "$(dirname "$0")/.."

KEYSTORE="${1:-$HOME/upload-keystore.jks}"
ALIAS="upload"
OUT="android/key.properties"

KEYTOOL="$(command -v keytool || true)"
if [ -z "$KEYTOOL" ]; then
  KEYTOOL="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"
fi

if [ ! -f "$KEYSTORE" ]; then
  echo "❌ Keystore topilmadi: $KEYSTORE"
  exit 1
fi

echo "Keystore: $KEYSTORE  (kalit nomi: $ALIAS)"
echo

for attempt in 1 2 3; do
  read -r -s -p "Keystore paroli (storePassword): " STORE_PW
  echo
  if "$KEYTOOL" -list -keystore "$KEYSTORE" -storepass "$STORE_PW" -alias "$ALIAS" >/dev/null 2>&1; then
    echo "✅ Keystore paroli to'g'ri"
    break
  fi
  # Sababini aniq ko'rsatamiz (parolning o'zi chiqmaydi)
  ERR="$("$KEYTOOL" -list -keystore "$KEYSTORE" -storepass "$STORE_PW" -alias "$ALIAS" 2>&1 | grep -iE "error|exception" | head -1 || true)"
  echo "❌ Bu parol $(basename "$KEYSTORE") ni ochmadi${ERR:+: $ERR}"
  echo "   (kiritilgan parol uzunligi: ${#STORE_PW} belgi)"
  # Parol boshqa keystore'ga tegishli emasmi?
  for other in "$HOME"/*.jks "$HOME"/*.keystore; do
    [ -f "$other" ] && [ "$other" != "$KEYSTORE" ] || continue
    if "$KEYTOOL" -list -keystore "$other" -storepass "$STORE_PW" >/dev/null 2>&1; then
      echo "   ⚠️ Bu parol $(basename "$other") ga to'g'ri keldi — boshqa ilovaning kaliti bo'lishi mumkin."
    fi
  done
  if [ "$attempt" = 3 ]; then
    echo
    read -r -p "Oynani yopish uchun Enter bosing..." _
    exit 1
  fi
  echo "Qayta urinib ko'ring ($attempt/3)"
done

echo
for attempt in 1 2 3; do
  read -r -s -p "Kalit paroli (keyPassword) — bir xil bo'lsa shunchaki Enter bosing: " KEY_PW
  echo
  KEY_PW="${KEY_PW:-$STORE_PW}"
  # Shaxsiy kalitga kirish mumkinligini tekshiramiz (kalit paroli to'g'riligini bildiradi)
  if "$KEYTOOL" -certreq -keystore "$KEYSTORE" -storepass "$STORE_PW" \
      -alias "$ALIAS" -keypass "$KEY_PW" -file /dev/null >/dev/null 2>&1; then
    echo "✅ Kalit paroli to'g'ri"
    break
  fi
  echo "❌ Kalit paroli noto'g'ri ($attempt/3)"
  [ "$attempt" = 3 ] && exit 1
done

umask 077
{
  echo "storePassword=$STORE_PW"
  echo "keyPassword=$KEY_PW"
  echo "keyAlias=$ALIAS"
  echo "storeFile=$KEYSTORE"
} > "$OUT"
chmod 600 "$OUT"
unset STORE_PW KEY_PW

echo
echo "✅ $OUT yaratildi. Endi AAB yig'ish mumkin:"
echo "   flutter build appbundle --release"
