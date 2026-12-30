#!/usr/bin/env sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
INDEX_FILE="$SCRIPT_DIR/_DELETED_FILES.txt"

echo "============================================================"
echo " RVGL Split-Screen Championship - Cleanup Removed Cups"
echo "============================================================"
echo ""

if [ ! -f "$INDEX_FILE" ]; then
    echo "No _DELETED_FILES.txt found in:"
    echo "  $SCRIPT_DIR"
    echo "Nothing to clean up."
    exit 0
fi

REMOVED=0
MISSING=0

while IFS= read -r RAW_LINE || [ -n "$RAW_LINE" ]; do
    # Strip trailing CR (in case file has CRLF) and leading/trailing whitespace
    LINE=$(printf '%s' "$RAW_LINE" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -z "$LINE" ] && continue

    case "$LINE" in
        \;*|\#*) continue ;;
        */*|*\\*|*..*) continue ;;
    esac

    LOWER=$(printf '%s' "$LINE" | tr '[:upper:]' '[:lower:]')
    [ "$LOWER" = "_deleted_files.txt" ] && continue

    case "$LOWER" in
        *.txt|*.modcup) ;;
        *) continue ;;
    esac

    TARGET="$SCRIPT_DIR/$LINE"
    if [ -f "$TARGET" ]; then
        if rm -f -- "$TARGET"; then
            echo "[DEL]  $LINE"
            REMOVED=$((REMOVED + 1))
        else
            echo "[WARN] Failed to delete: $LINE"
        fi
    else
        MISSING=$((MISSING + 1))
    fi
done < "$INDEX_FILE"

if rm -f -- "$INDEX_FILE"; then
    echo "[OK] Removed _DELETED_FILES.txt"
else
    echo "[WARN] Could not remove _DELETED_FILES.txt"
fi

echo ""
echo "Cleanup complete: $REMOVED file(s) deleted, $MISSING already removed."
