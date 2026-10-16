# engage.sh: source in a customer repo's shell to get a working run
# environment: the repo's venv, plus its .env exported so fetchers and
# uploaders see the credentials. Used by the `customer` action in init.lua.
#   . ~/.config/rex/engage.sh
# Only this shell gets the secrets; the Claude pane beside it doesn't.

if [ -f .venv/bin/activate ]; then
  . .venv/bin/activate
fi

if [ -f .env ]; then
  set -a
  . ./.env
  set +a
  echo "engage: loaded $(grep -cE '^(export )?[A-Za-z_][A-Za-z0-9_]*=' .env) vars from .env${VIRTUAL_ENV:+, venv on}"
else
  echo "engage: no .env here${VIRTUAL_ENV:+ (venv on)}"
fi
