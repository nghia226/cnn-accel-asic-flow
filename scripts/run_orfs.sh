#!/usr/bin/env bash
# Run this design inside an existing OpenROAD-flow-scripts checkout.
#   ORFS=~/OpenROAD-flow-scripts ./scripts/run_orfs.sh
# Everything after the script name is forwarded to make, e.g. "finish".
set -euo pipefail

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ORFS=${ORFS:-$HOME/OpenROAD-flow-scripts}
DESIGN=cnn_accel
DEST="$ORFS/flow/designs/nangate45/$DESIGN"

if [[ ! -f "$ORFS/flow/Makefile" ]]; then
    echo "OpenROAD-flow-scripts not found at: $ORFS" >&2
    echo "Clone it and/or set ORFS=/path/to/OpenROAD-flow-scripts" >&2
    exit 1
fi

mkdir -p "$DEST"
cp -r "$REPO_DIR/rtl" "$REPO_DIR/constraints" "$DEST/"
cp "$REPO_DIR/config/config.mk" "$DEST/config.mk"

cd "$ORFS/flow"
make DESIGN_CONFIG="./designs/nangate45/$DESIGN/config.mk" "$@"
