#!/bin/bash
set -eu
cd "$(dirname "$0")"
export JAVA_HOME="${JAVA_HOME:-$PWD/tools/jdk/Contents/Home}"
export PATH="$JAVA_HOME/bin:$PATH"
bt="${HELIUM_BUILD_TOOLS:-tools/android-14}"
api="${HELIUM_ANDROID_JAR:-tools/android-9/android.jar}"
if [[ ! -x "$JAVA_HOME/bin/javac" || ! -x "$bt/aapt2" || ! -f "$api" ]]; then
  echo 'Missing JDK 17 or Android SDK. See README.md for build paths.' >&2
  exit 1
fi
mkdir -p stage/classes stage/dex
javac --release 8 -classpath "$api" -d stage/classes app/*.java
java -cp "$bt/lib/d8.jar" com.android.tools.r8.D8 --min-api 26 --lib "$api" --output stage/dex stage/classes/local/cppeng/helium/*.class
"$bt/aapt2" link -I "$api" --manifest app/AndroidManifest.xml -A app/assets -o stage/unsigned.apk
(cd stage/dex && zip -q ../unsigned.apk classes.dex)
"$bt/zipalign" -f 4 stage/unsigned.apk stage/aligned.apk
umask 077
if ! test -f stage/helium.p12; then
  openssl rand -base64 20 >stage/local-secret
  keytool -genkeypair -alias helium -keyalg RSA -keysize 2048 -validity 3650 -keystore stage/helium.p12 -storepass:file stage/local-secret -dname "CN=Helium Local"
fi
java -jar "$bt/lib/apksigner.jar" sign --ks stage/helium.p12 --ks-pass file:stage/local-secret --out stage/Helium.apk stage/aligned.apk
ls -lh stage/Helium.apk
