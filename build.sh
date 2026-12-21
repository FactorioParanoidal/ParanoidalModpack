#!/usr/bin/env bash

bash --version 2>&1 | head -n 1

set -eo pipefail
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd -- "$SCRIPT_DIR"

###########################################################################
# CONFIGURATION
###########################################################################

BUILD_PROJECT_FILE="$SCRIPT_DIR/.fallout/_build.csproj"
TEMP_DIRECTORY="$SCRIPT_DIR/.fallout/temp"
DOTNET_DIRECTORY="$TEMP_DIRECTORY/dotnet-unix"
DOTNET_GLOBAL_FILE="$SCRIPT_DIR/global.json"
DOTNET_INSTALL_URL="https://dot.net/v1/dotnet-install.sh"
DOTNET_CHANNEL="10.0"

export DOTNET_NOLOGO=1

###########################################################################
# EXECUTION
###########################################################################

function FirstJsonValue {
    perl -MJSON::PP -0777 -ne 'print decode_json($_)->{sdk}{version} // ""' "$1"
}

compatible_sdk() {
    local sdk
    [[ -x "$1" ]] && sdk=$("$1" --version 2>/dev/null) && [[ "$sdk" == "$DOTNET_CHANNEL."* ]]
}

DOTNET_EXE=$(command -v dotnet || true)
if ! compatible_sdk "$DOTNET_EXE"; then
    DOTNET_EXE="$DOTNET_DIRECTORY/dotnet"
    export PATH="$DOTNET_DIRECTORY:$PATH"
fi
if ! compatible_sdk "$DOTNET_EXE"; then
    # Download install script
    DOTNET_INSTALL_FILE="$TEMP_DIRECTORY/dotnet-install.sh"
    mkdir -p "$TEMP_DIRECTORY"
    curl -Lsfo "$DOTNET_INSTALL_FILE" "$DOTNET_INSTALL_URL"
    chmod +x "$DOTNET_INSTALL_FILE"

    DOTNET_VERSION=''
    if [[ -f "$DOTNET_GLOBAL_FILE" ]]; then
        DOTNET_VERSION=$(FirstJsonValue "$DOTNET_GLOBAL_FILE")
    fi
    if [[ -z "$DOTNET_VERSION" ]]; then
        "$DOTNET_INSTALL_FILE" --install-dir "$DOTNET_DIRECTORY" --channel "$DOTNET_CHANNEL" --no-path
    else
        "$DOTNET_INSTALL_FILE" --install-dir "$DOTNET_DIRECTORY" --version "$DOTNET_VERSION" --no-path
    fi
    compatible_sdk "$DOTNET_EXE" || { echo "No compatible .NET $DOTNET_CHANNEL SDK" >&2; exit 1; }
fi
export DOTNET_EXE

echo "Microsoft (R) .NET SDK version $("$DOTNET_EXE" --version)"

"$DOTNET_EXE" build "$BUILD_PROJECT_FILE" /nodeReuse:false /p:UseSharedCompilation=false -nologo -clp:NoSummary --verbosity quiet
"$DOTNET_EXE" run --project "$BUILD_PROJECT_FILE" --no-build -- "$@"
