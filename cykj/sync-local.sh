#!/usr/bin/env bash
# 本地手动同步：用法
#   bash sync-local.sh <GitHub用户名> <仓库名> [main]
#   bash sync-local.sh <GitHub用户名> <仓库名> pages   # 使用 GitHub Pages 的 spider 地址
set -euo pipefail

cd "$(dirname "$0")"
USER="${1:-gom6}"
REPO="${2:-RR}"
MODE="${3:-main}"

API_URL='https://www.gitlink.org.cn/attachments/entries/get_file?download_url=https://www.gitlink.org.cn/api/cykj/cy/raw/api.json?ref=master'
JAR_URL='https://gitea.com/cycy/tvbox/raw/branch/main/spider.jar'

echo '[1/3] Downloading api.json ...'
curl -fsSL --ssl-no-revoke -m 120 "$API_URL" -o api.orig.json

echo '[2/3] Downloading spider.jar (8-way parallel) ...'
SIZE=$(curl -fsSL -I --ssl-no-revoke -m 20 "$JAR_URL" | tr -d '\r' | awk 'tolower($1)=="content-length:"{print $2}' | tail -1)
: "${SIZE:=4780302}"
PARTS=8
STEP=$(( (SIZE + PARTS - 1) / PARTS ))
TMP=$(mktemp -d)
ARGS='--ssl-no-revoke -L -m 300 --parallel --parallel-max 8'
for i in $(seq 0 $((PARTS - 1))); do
  S=$(( i * STEP ))
  E=$(( S + STEP - 1 ))
  [ "$E" -ge "$SIZE" ] && E=$(( SIZE - 1 ))
  ARGS="$ARGS --next -r $S-$E -o $TMP/part_$i $JAR_URL"
done
curl -fsSL ${ARGS/--next/} -s
cat "$TMP"/part_* > spider.jar
rm -rf "$TMP"

echo '[3/3] Verifying MD5 and building api.json ...'
MD5=$(python -c "
import json, re, hashlib
orig = json.load(open('api.orig.json', encoding='utf-8'))
m = re.search(r';md5;([0-9a-fA-F]{32})', orig.get('spider', ''))
expected = m.group(1) if m else ''
actual = hashlib.md5(open('spider.jar','rb').read()).hexdigest()
print('expected=' + expected + ' actual=' + actual)
assert not expected or expected == actual, 'MD5 mismatch'
")

if [ "$MODE" = "pages" ]; then
  SPIDER="https://${USER}.github.io/${REPO}/cykj/spider.jar"
else
  SPIDER="https://ghproxy.net/https://raw.githubusercontent.com/${USER}/${REPO}/${MODE}/cykj/spider.jar"
fi

python -c "
import json, re
orig = json.load(open('api.orig.json', encoding='utf-8'))
m = re.search(r';md5;([0-9a-fA-F]{32})', orig.get('spider', ''))
orig['spider'] = '$SPIDER' + (';md5;' + m.group(1) if m else '')
with open('api.json', 'w', encoding='utf-8') as f:
    json.dump(orig, f, ensure_ascii=False, indent=1)
print('spider =', orig['spider'])
"
echo "$MD5"
echo 'Done.'
