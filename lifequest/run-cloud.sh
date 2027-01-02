#!/bin/bash
set -eu
cd "$(dirname "$0")"
config=${1:-}
if [[ -z "$config" ]]; then
  for path in ./lifequest.json ../lifequest.json "$HOME/Downloads/lifequest.json"; do
    if [[ -f "$path" ]]; then config="$path"; break; fi
  done
fi
if [[ -z "$config" ]]; then
  config=$(osascript -e 'POSIX path of (choose file with prompt "Select your LifeQuest JSON configuration")')
fi
python3 - "$config" <<'PY'
import sys,json,urllib.parse
try:
 with open(sys.argv[1],encoding='utf-8-sig') as f: v=json.load(f)
except (ValueError,OSError):
 sys.exit("Could not read the selected file. Check the path and JSON syntax.")
if not isinstance(v,dict): sys.exit('Expected a JSON object.')
for k in ['SUPABASE_URL','SUPABASE_PUBLISHABLE_KEY']:
 if not isinstance(v.get(k),str) or not v[k].strip(): sys.exit("Missing or empty "+k)
u=urllib.parse.urlsplit(v['SUPABASE_URL'].strip())
if u.scheme!='https' or not u.hostname or u.path not in ('','/') or u.query or u.fragment or u.username or '_' in u.hostname: sys.exit('Use the HTTPS Project URL from Supabase.')
key=v['SUPABASE_PUBLISHABLE_KEY'].strip()
if not key.startswith('sb_publishable_') or 'REPLACE' in key: sys.exit('Use a publishable key starting with sb_publishable_ from Project Settings > API Keys.')
print('Configuration format checked. Credentials will be verified during sign-in.')
PY
flutter pub get
exec flutter run --dart-define-from-file="$config"
