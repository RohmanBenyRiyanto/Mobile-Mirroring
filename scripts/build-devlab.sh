#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h:h}"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
SRC="$ROOT/Tools/DevLab"
OUT="$ROOT/build.noindex/devlab"

PLATFORM=""
for candidate in "$SDK"/platforms/android-33 $(ls -d "$SDK"/platforms/android-* | sort -V); do
    [[ -f "$candidate/android.jar" ]] && { PLATFORM="$candidate"; break; }
done
[[ -n "$PLATFORM" ]] || { echo "No Android platform with android.jar found in $SDK"; exit 1; }

TOOLS=""
for candidate in "$SDK/build-tools/${BUILD_TOOLS_VERSION:-35.0.1}" $(ls -d "$SDK"/build-tools/* | grep -v -- '-rc' | sort -V -r); do
    if [[ -x "$candidate/aapt2" && -x "$candidate/d8" && -x "$candidate/apksigner" && -x "$candidate/zipalign" ]]; then
        TOOLS="$candidate"
        break
    fi
done
[[ -n "$TOOLS" ]] || { echo "No complete build-tools found in $SDK/build-tools"; exit 1; }

mkdir -p "$OUT"
KEYSTORE="$HOME/.android/debug.keystore"
if [[ ! -f "$KEYSTORE" ]]; then
    KEYSTORE="$OUT/debug.keystore"
    [[ -f "$KEYSTORE" ]] || keytool -genkeypair -keystore "$KEYSTORE" -storepass android -keypass android -alias androiddebugkey \
        -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi

build_flavor() {
    local flavor="$1" package label debuggable
    case "$flavor" in
        debug) package="dev.benz.devlab.debug"; label="Dev Lab (debug)"; debuggable="true" ;;
        locked) package="dev.benz.devlab.locked"; label="Dev Lab (locked)"; debuggable="false" ;;
        *) echo "Unknown flavor: $flavor (use debug or locked)"; exit 1 ;;
    esac
    local work="$OUT/$flavor"
    rm -rf "$work"
    mkdir -p "$work/classes"
    sed -e "s|@PACKAGE@|$package|" -e "s|@LABEL@|$label|" -e "s|@DEBUGGABLE@|$debuggable|" "$SRC/AndroidManifest.template.xml" > "$work/AndroidManifest.xml"
    javac -Xlint:-options -source 8 -target 8 -cp "$PLATFORM/android.jar" -d "$work/classes" $(find "$SRC/src" -name '*.java')
    "$TOOLS/d8" --min-api 26 --lib "$PLATFORM/android.jar" --output "$work" $(find "$work/classes" -name '*.class')
    "$TOOLS/aapt2" link -o "$work/base.apk" --manifest "$work/AndroidManifest.xml" -I "$PLATFORM/android.jar" \
        --min-sdk-version 26 --target-sdk-version 33 --version-code 1 --version-name 1.0
    (cd "$work" && zip -q -j base.apk classes.dex)
    "$TOOLS/zipalign" -f -p 4 "$work/base.apk" "$work/aligned.apk"
    [[ -f "$work/aligned.apk" ]] || { echo "zipalign in $TOOLS produced no output; set BUILD_TOOLS_VERSION to another version"; exit 1; }
    "$TOOLS/apksigner" sign --ks "$KEYSTORE" --ks-pass pass:android --key-pass pass:android --ks-key-alias androiddebugkey \
        --out "$OUT/BenzDevLab-$flavor.apk" "$work/aligned.apk"
    "$TOOLS/apksigner" verify "$OUT/BenzDevLab-$flavor.apk"
    echo "Built $OUT/BenzDevLab-$flavor.apk ($package, debuggable=$debuggable, $(wc -c < "$OUT/BenzDevLab-$flavor.apk") bytes)"
}

flavors=(debug locked)
[[ $# -gt 0 ]] && flavors=("$@")
for flavor in $flavors; do build_flavor "$flavor"; done
