#!/usr/bin/env bash
set -euo pipefail

if ! cd /workspaces/youtube-schedule 2>/dev/null || [[ ! -f .devcontainer/start-app.sh ]]; then
  printf 'Codespace 内に配信日和の作業フォルダが見つかりませんでした。\n' >&2
  exit 1
fi

if ! started_at=$(node -p 'Date.now()' 2>/dev/null); then
  printf 'Codespace 内で Node.js を実行できませんでした。\n' >&2
  exit 1
fi

if ! PORT=3000 bash .devcontainer/start-app.sh >/dev/null 2>&1; then
  printf 'Codespace のポート 3000 で配信日和を起動できませんでした。\n' >&2
  exit 1
fi

if ! response=$(mktemp 2>/dev/null); then
  printf '配信一覧の確認に使う一時ファイルを作成できませんでした。\n' >&2
  exit 1
fi
trap 'rm -f -- "$response" 2>/dev/null' EXIT

if ! curl --disable --fail --silent --noproxy '*' --connect-timeout 5 --max-time 180 \
    --output "$response" 'http://127.0.0.1:3000/api/schedule?refresh=1&special=0'; then
  printf 'Codespace 内の配信一覧の更新が正常に完了したことを確認できませんでした。\n' >&2
  exit 1
fi

node --input-type=module - "$response" "$started_at" <<'NODE'
import { readFileSync } from 'node:fs';

const [, , file, startedAt] = process.argv;
let schedule;
try {
  schedule = JSON.parse(readFileSync(file, 'utf8'));
} catch {
  console.error('配信一覧の応答を読み取れませんでした。');
  process.exit(1);
}
if (!Array.isArray(schedule?.streams) || !Array.isArray(schedule?.warnings)) {
  console.error('配信一覧の応答形式を確認できませんでした。');
  process.exit(1);
}

const counts = { past: 0, live: 0, upcoming: 0 };
for (const stream of schedule.streams) {
  if (Object.hasOwn(counts, stream?.status)) counts[stream.status]++;
}
const summary = `一覧の内訳は過去 ${counts.past} 件、配信中 ${counts.live} 件、今後 ${counts.upcoming} 件です。取得元の警告は ${schedule.warnings.length} 件です。`;
const lastSaved = typeof schedule.updatedAt === 'string' ? Date.parse(schedule.updatedAt) : NaN;
const refreshCooldownMs = 15_000;

// The API may reuse a recent save within its forced refresh cooldown.
if (!Number.isFinite(lastSaved) || lastSaved < Number(startedAt) - refreshCooldownMs || lastSaved > Date.now()) {
  console.error('新しい保存時刻を確認できませんでした。');
  process.exit(1);
}

const timestamp = new Intl.DateTimeFormat('ja-JP', {
  timeZone: 'Asia/Tokyo', dateStyle: 'short', timeStyle: 'medium',
}).format(lastSaved);
console.log(`取得できた配信情報の保存時刻は ${timestamp}（日本時間）です。${summary}`);
NODE
