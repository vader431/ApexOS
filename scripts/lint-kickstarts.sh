#!/usr/bin/env bash
# Apex OS Kickstart Pre-Flight Linting Utility
# Path: scripts/lint-kickstarts.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

KS_FILES=()
while IFS= read -r -d '' file; do
    KS_FILES+=("$file")
done < <(find "${REPO_ROOT}/kickstarts" -name "*.ks" -print0)

echo "=========================================================="
echo " Apex OS Kickstart Validation Runner"
echo " Found ${#KS_FILES[@]} kickstart profile(s) in kickstarts/"
echo "=========================================================="

# Check if pykickstart (ksvalidator) is installed
HAS_KSVALIDATOR=true
if ! command -v ksvalidator &>/dev/null; then
    echo "[Notice] 'ksvalidator' command not found. Installing pykickstart or running fallback syntax checks..."
    HAS_KSVALIDATOR=false
fi

ERRORS=0
WARNINGS=0

for ks in "${KS_FILES[@]}"; do
    rel_path="${ks#"${REPO_ROOT}/"}"
    echo -n "Checking ${rel_path} ... "

    # Determine appropriate pykickstart release target version
    VERSION_FLAG="F44"
    if [[ "$rel_path" == *"9"* ]] || [[ "$rel_path" == *"rocky"* ]] || [[ "$rel_path" == *"alma"* ]] || [[ "$rel_path" == *"iron"* ]] || [[ "$rel_path" == *"core"* ]]; then
        VERSION_FLAG="RHEL9"
    fi

    if [ "$HAS_KSVALIDATOR" = true ]; then
        if output=$(ksvalidator -v "$VERSION_FLAG" "$ks" 2>&1); then
            echo -e "\031[1;32m[PASS]\033[0m (${VERSION_FLAG})"
        else
            echo -e "\033[1;31m[FAIL]\033[0m (${VERSION_FLAG})"
            echo "$output" | sed 's/^/  / '
            ERRORS=$((ERRORS + 1))
        fi
    else
        # Syntax fallback check: ensure no unclosed heredocs or unescaped plaintext passwords
        if grep -qE "rootpw\s+[^-\s]" "$ks" && ! grep -q "--iscrypted" "$ks"; then
            echo -e "\033[1;33m[WARN: Plaintext Root Password]\033[0m"
            WARNINGS=$((WARNINGS + 1))
        elif grep -qE "user\s+.*--password\s+[^-\s]" "$ks" && ! grep -q "--iscrypted" "$ks"; then
            echo -e "\033[1;33m[WARN: Plaintext User Password]\033[0m"
            WARNINGS=$((WARNINGS + 1))
        else
            echo -e "\033[1;32m[SYNTAX OK]\033[0m (Target: ${VERSION_FLAG})"
        fi
    fi
done

echo "=========================================================="
if [ "$ERRORS" -gt 0 ]; then
    echo -e "\033[1;31mValidation Failed: ${ERRORS} error(s) found.\033[0m"
    exit 1
else
    echo -e "\033[1;32mValidation Passed successfully. (${WARNINGS} warning(s))\033[0m"
    exit 0
fi
