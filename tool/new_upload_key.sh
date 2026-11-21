#!/usr/bin/env bash
# Yangi Play "upload key" yaratadi (eski yuklash kaliti yo'qolganda):
#   1) ~/ikki_buyuk_alloma_upload.jks  — yangi kalit (git'dan tashqarida)
#   2) ~/Desktop/upload_certificate.pem — Play Console "Request a key reset" ga yuboriladi
#   3) android/key.properties            — build shu kalit bilan imzolaydi
# Parol ekranda ko'rinmaydi va chatga yozilmaydi.
set -euo pipefail
cd "$(dirname "$0")/.."

KEYSTORE="$HOME/ikki_buyuk_alloma_upload.jks"
PEM="$HOME/Desktop/upload_certificate.pem"
ALIAS="upload"
PROPS="android/key.properties"

KEYTOOL="$(command -v keytool || echo "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool")"

if [ -f "$KEYSTORE" ]; then
  echo "⚠️ $KEYSTORE allaqachon mavjud — ustidan yozmayman."
  echo "   Uni ishlatish uchun: bash tool/setup_signing.sh \"$KEYSTORE\""
  read -r -p "Oynani yopish uchun Enter bosing..." _
  exit 1
fi

echo "Yangi yuklash kaliti yaratiladi: $KEYSTORE"
echo "Parol kamida 8 belgi bo'lsin. Uni albatta yozib, xavfsiz joyda saqlang!"
echo

while true; do
  read -r -s -p "Yangi parol: " PW1; echo
  if [ "${#PW1}" -lt 8 ]; then echo "❌ Kamida 8 belgi bo'lsin"; continue; fi
  read -r -s -p "Parolni qayta kiriting: " PW2; echo
  if [ "$PW1" != "$PW2" ]; then echo "❌ Parollar mos kelmadi, qaytadan"; continue; fi
  break
done

"$KEYTOOL" -genkeypair -v \
  -keystore "$KEYSTORE" -storetype PKCS12 \
  -storepass "$PW1" -keypass "$PW1" \
  -alias "$ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
  -dname "CN=Ikki buyuk alloma, O=uz.shaxzodbek, C=UZ" >/dev/null 2>&1
chmod 600 "$KEYSTORE"

mkdir -p "$(dirname "$PEM")"
"$KEYTOOL" -export -rfc -keystore "$KEYSTORE" -storepass "$PW1" \
  -alias "$ALIAS" -file "$PEM" >/dev/null 2>&1

# Eski (noto'g'ri) key.properties bo'lsa, zaxiraga olamiz
[ -f "$PROPS" ] && mv "$PROPS" "$PROPS.old"
umask 077
{
  echo "storePassword=$PW1"
  echo "keyPassword=$PW1"
  echo "keyAlias=$ALIAS"
  echo "storeFile=$KEYSTORE"
} > "$PROPS"
chmod 600 "$PROPS"
unset PW1 PW2

echo
echo "✅ Kalit yaratildi:        $KEYSTORE"
echo "✅ Sertifikat (Play uchun): $PEM"
echo "✅ $PROPS yangilandi"
echo
"$KEYTOOL" -printcert -file "$PEM" | grep -E "SHA1:|SHA256:" | sed 's/^\s*/   /'
echo
echo "Keyingi qadam: Play Console → Application signatures → \"Request a key reset\""
echo "va $PEM faylini yuklang."
echo
read -r -p "Oynani yopish uchun Enter bosing..." _
