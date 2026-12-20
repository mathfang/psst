#!/bin/zsh
set -eu
cd "${0:A:h}"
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
    node Mail.mjs
    ;;
  2) open "$PWD/Voice.html" ;;
  3)
    read -rs "OPENAI_API_KEY?OpenAI project API key (hidden): "
    echo
    [[ -n "$OPENAI_API_KEY" ]] || exit 1
    export OPENAI_API_KEY
    echo "Open http://127.0.0.1:47631/ once the server starts. Control-C stops the server."
    exec node Voice.mjs
    ;;
  *) echo "No test selected." ;;
esac
