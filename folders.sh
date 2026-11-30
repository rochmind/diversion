# Filename: folders.sh
# Usage: source folders.sh

export DIVERSION_DIR="$(cd "$(dirname "${BASH_SOURCE:-$0}")" && pwd)"
alias diversion='cd "$DIVERSION_DIR"'
