#!/bin/zsh
set -eu
# Finder or a download may put the launcher outside the checkout.
base="${0:A:h}"
if [[ ! -f "$base/Voice.mjs" ]]; then
  base="$HOME/Documents/GitHub/psst/Checkpoint00"
fi
for file in Voice.mjs Voice.html Mail.mjs; do
  if [[ ! -r "$base/$file" ]]; then
    echo "Missing $base/$file. Run Providers.command inside the complete Checkpoint00 folder." >&2
    exit 1
  fi
done
base="${base:A}"
echo "Using $base"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
echo "psst / 00"
echo "1   Outlook metadata"
echo "2   Local voice loopback (free)"
echo "3   OpenAI Live (paid, microphone)"
read "choice?Select 1, 2 or 3: "
case "$choice" in
  1)
    read "MS_CLIENT_ID?Public application ID for your own Entra registration: "
    export MS_CLIENT_ID
    node "$base/Mail.mjs"
    ;;
  2) open "$base/Voice.html" ;;
  3)
    read -rs "OPENAI_API_KEY?OpenAI project API key (hidden): "
    echo
    [[ -n "$OPENAI_API_KEY" ]] || exit 1
    export OPENAI_API_KEY
    exec node "$base/Voice.mjs"
    ;;
  *) echo "No test selected." ;;
esac
