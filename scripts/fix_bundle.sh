#!/bin/sh
# Rewrite every non-system dylib reference in the bundle to point inside it,
# then ad-hoc sign. Run after macdeployqt and after copying Python.
# Usage: fix_bundle.sh path/to/PulseView.app
set -e
APP="$1"; F="$APP/Contents/Frameworks"
PYREL="Python.framework/Versions/3.15/Python"
EXT='^(/opt/homebrew|/usr/local|/Users|@rpath)'

newpath() {  # dependency path -> in-bundle path
	case "$1" in
	*Python.framework*) echo "@executable_path/../Frameworks/$PYREL" ;;
	*) echo "@executable_path/../Frameworks/$(basename "$1")" ;;
	esac
}

find "$APP/Contents" -type f | while read -r f; do
	file "$f" | grep -q Mach-O || continue
	chmod u+w "$f"
	id=$(otool -D "$f" | sed -n 2p)
	if [ -n "$id" ] && echo "$id" | grep -Eq "$EXT" && ! echo "$id" | grep -q '@rpath/Qt'; then
		install_name_tool -id "$(newpath "$id")" "$f" 2>/dev/null
	fi
	for dep in $(otool -L "$f" | tail -n +2 | awk '{print $1}' | grep -E "$EXT"); do
		case "$dep" in @rpath/Qt*) continue ;; esac   # macdeployqt handles Qt rpaths
		[ "$dep" = "$id" ] && continue
		case "$dep" in *Python.framework*) ;; *)
			[ -e "$F/$(basename "$dep")" ] || { echo "MISSING $(basename "$dep") (from $f)"; continue; } ;;
		esac
		install_name_tool -change "$dep" "$(newpath "$dep")" "$f" 2>/dev/null
	done
	for rp in $(otool -l "$f" | awk '/LC_RPATH/{getline;getline;print $2}' | grep -E '^(/opt/homebrew|/Users)'); do
		install_name_tool -delete_rpath "$rp" "$f" 2>/dev/null || true
	done
done
# Sign every Mach-O itself: --deep skips loose files such as Python's lib-dynload/*.so,
# and an unsigned/invalid one gets the process SIGKILLed when dlopen()ed.
find "$APP/Contents" -type f | while read -r f; do
	if file "$f" | grep -q Mach-O; then codesign --force --sign - "$f" 2>/dev/null; fi
done
for fw in "$APP"/Contents/Frameworks/*.framework; do codesign --force --sign - "$fw"; done
# Helper scripts in MacOS/ (e.g. the sigrok-cli launcher) count as nested code too.
MAIN=$(defaults read "$APP/Contents/Info" CFBundleExecutable)
for f in "$APP"/Contents/MacOS/*; do
	if [ "$(basename "$f")" != "$MAIN" ] && ! file "$f" | grep -q Mach-O; then
		codesign --force --sign - "$f"
	fi
done
codesign --force --sign - "$APP"
echo "fixed + signed: $APP"
