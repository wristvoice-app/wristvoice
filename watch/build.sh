#!/bin/bash
# Build the WristVoice watch app.
# Usage: build.sh [--auto] [--local] [--server URL] [device|export]   (default fr970)
#
# Environment:
#   JAVA_HOME          Java 17+ to use; otherwise `java` on PATH.
#   GARMIN_DEV_KEY     developer key (default ~/garmin_developer_key.der).
#   CIQ_SDK            Connect IQ SDK folder (default: the newest one installed
#                      by the SDK Manager).
#   TMPDIR             if set, the build runs entirely inside it (see below).
#
# When TMPDIR is set, the build happens in a copy under $TMPDIR: an SDK mirror
# (symlinks plus a copied compiler jar) and a copy of this project. The
# compiler writes bin/default.jungle next to itself and a gen/ folder next to
# the output, so this keeps every write inside TMPDIR, which matters in
# sandboxed or read-only setups. Java's own temp folder is pointed there too.
# The finished .prg / .iq is copied back to ./bin.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

if [ -n "${JAVA_HOME:-}" ]; then
  export PATH="$JAVA_HOME/bin:$PATH"
fi
if ! java -version >/dev/null 2>&1; then
  echo "No working Java found. Install Java 17+ and put it on PATH, or set JAVA_HOME." >&2
  exit 2
fi
JAVA_OPTS="-Djava.awt.headless=true"
[ -n "${TMPDIR:-}" ] && JAVA_OPTS="$JAVA_OPTS -Djava.io.tmpdir=$TMPDIR"
export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} $JAVA_OPTS"

KEY="${GARMIN_DEV_KEY:-$HOME/garmin_developer_key.der}"
[ -f "$KEY" ] || { echo "Developer key not found: $KEY (set GARMIN_DEV_KEY)" >&2; exit 2; }

if [ -n "${CIQ_SDK:-}" ]; then
  SDK="${CIQ_SDK%/}"
else
  SDK_ROOT="$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks"
  [ -d "$SDK_ROOT" ] || SDK_ROOT="$HOME/.Garmin/ConnectIQ/Sdks"
  SDK="$SDK_ROOT/$(ls "$SDK_ROOT" | tail -1)"
fi
[ -x "$SDK/bin/monkeyc" ] || { echo "Connect IQ SDK not found at $SDK (set CIQ_SDK)" >&2; exit 2; }
SDK_NAME="$(basename "$SDK")"

if [ -n "${TMPDIR:-}" ]; then
  WORK="${TMPDIR%/}/wristvoice-build"
  MIRROR="$WORK/sdk/$SDK_NAME"
else
  WORK="$HERE/.build"
  MIRROR="$SDK"
fi

if [ "$MIRROR" != "$SDK" ] && [ ! -f "$MIRROR/bin/monkeybrains.jar" ]; then
  echo "Creating SDK mirror in $MIRROR"
  mkdir -p "$MIRROR/bin"
  for item in "$SDK"/*; do
    name="$(basename "$item")"
    [ "$name" = "bin" ] || ln -sfn "$item" "$MIRROR/$name"
  done
  for item in "$SDK/bin"/*; do
    name="$(basename "$item")"
    [ "$name" = "default.jungle" ] || ln -sfn "$item" "$MIRROR/bin/$name"
  done
  # Launchers and the compiler jar resolve their own real folder: copy them.
  for s in monkeyc monkeydo connectiq monkeybrains.jar; do
    [ -f "$SDK/bin/$s" ] && rm -f "$MIRROR/bin/$s" && cp "$SDK/bin/$s" "$MIRROR/bin/$s"
  done
fi

# Edit the copied properties.xml (works with both BSD and GNU sed).
sedprops() { sed "$@" "$PROPS" > "$PROPS.tmp" && mv "$PROPS.tmp" "$PROPS"; }

# Fresh copy of the project sources.
rm -rf "$WORK/project" && mkdir -p "$WORK/project"
cp -R "$HERE/manifest.xml" "$HERE/monkey.jungle" "$HERE/source" "$HERE"/resources* "$WORK/project/"

# Flags:
#   --auto   developer self-test: record 10 s and send on launch
#   --local  simulator settings: http://localhost:8787, token "devtoken00000000"
#   --server URL  wrist-test build: that https URL and the token from ../.test-token
#                 written in (sideloaded apps can't use phone settings)
PROPS="$WORK/project/resources/settings/properties.xml"
while [ $# -gt 0 ]; do
  case "$1" in
    --server)
      URL="${2:-}"; shift
      [[ "$URL" =~ ^https://[A-Za-z0-9.-]+/?$ ]] || { echo "--server needs a bare https:// address"; exit 2; }
      TOKEN_FILE="$HERE/../.test-token"
      [ -f "$TOKEN_FILE" ] || { echo "no .test-token next to watch/"; exit 2; }
      TOKEN="$(tr -d '\n' < "$TOKEN_FILE")"
      [[ "$TOKEN" =~ ^[A-Za-z0-9]+$ ]] || { echo ".test-token must be letters and digits"; exit 2; }
      sedprops -e "s#<property id=\"serverUrl\" type=\"string\">#&${URL%/}#" -e "s#<property id=\"token\" type=\"string\">#&${TOKEN}#"
      echo "wrist-test build for ${URL%/} (token from .test-token)" ;;
    --auto) sedprops -e 's#<property id="autoTest" type="boolean">false#<property id="autoTest" type="boolean">true#'; echo "self-test build" ;;
    --local) sedprops -e 's#<property id="serverUrl" type="string">#&http://localhost:8787#' -e 's#<property id="token" type="string">#&devtoken00000000#'; echo "local simulator settings" ;;
    *) break ;;
  esac
  shift
done
DEVICE="${1:-fr970}"
[ $# -gt 0 ] && shift

mkdir -p "$HERE/bin" "$WORK/project/bin"
# "build.sh export": the store package (.iq) for every device in the manifest.
if [ "$DEVICE" = "export" ]; then
  (cd "$WORK/project" && "$MIRROR/bin/monkeyc" -e -r -f monkey.jungle \
    -y "$KEY" -o bin/voice.iq -w) > "$HERE/bin/export.log" 2>&1 && code=0 || code=$?
  grep -E "ERROR|BUILD" "$HERE/bin/export.log" | sed "s#$WORK/project/##g" || true
  [ $code -eq 0 ] && cp "$WORK/project/bin/voice.iq" "$HERE/bin/voice.iq" && echo "exported: bin/voice.iq ($(wc -c < "$HERE/bin/voice.iq" | tr -d ' ') bytes)"
  echo "exit: $code"; exit $code
fi
set +e
(cd "$WORK/project" && "$MIRROR/bin/monkeyc" -f monkey.jungle -d "$DEVICE" \
  -y "$KEY" -o bin/voice-$DEVICE.prg -w "$@") > "$HERE/bin/build.log" 2>&1
code=$?
set -e
grep -v -E "^ {3,}|^usage:|^-[a-zA-Z],|^   --" "$HERE/bin/build.log" | sed "s#$WORK/project/##g" || true
if [ $code -eq 0 ] && [ -f "$WORK/project/bin/voice-$DEVICE.prg" ]; then
  cp "$WORK/project/bin/voice-$DEVICE.prg" "$HERE/bin/voice-$DEVICE.prg"
  [ -f "$WORK/project/bin/voice-$DEVICE.prg.debug.xml" ] && cp "$WORK/project/bin/voice-$DEVICE.prg.debug.xml" "$HERE/bin/"
  echo "built: bin/voice-$DEVICE.prg ($(wc -c < "$HERE/bin/voice-$DEVICE.prg" | tr -d ' ') bytes)"
fi
echo "exit: $code"
exit $code
