import { readFile } from 'node:fs/promises';
import { findCodespace, parseOptions, runGh, waitForCodespace } from './open-codespace.mjs';

try {
  if (!process.env.GH_TOKEN) throw new Error('Actions のシークレット HAISHIN_CODESPACES_TOKEN を登録してください。');
  const { codespace } = parseOptions([], { HAISHIN_CODESPACE: process.env.HAISHIN_CODESPACE });
  if (!codespace) throw new Error('Actions の変数 HAISHIN_CODESPACE に既存の Codespace の名前を登録してください。');

  const script = await readFile(new URL('./refresh-codespace-schedule.sh', import.meta.url), 'utf8');
  const signal = AbortSignal.timeout(7 * 60 * 1000);
  const selected = await findCodespace(codespace, { signal });
  await waitForCodespace(selected, { signal });

  // Preserve the launcher identity even when SSH omits Codespaces environment variables.
  const command = `CODESPACES=true CODESPACE_NAME=${selected.name} bash -c '${script.replaceAll("'", "'\\''")}'`;
  console.log('Codespace 内で配信日和を起動し、ホロジュールと登録チャンネルを更新しています。');
  const report = await runGh([
    'codespace', 'ssh', '-c', selected.name, '--', '-T', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=20',
    '-o', 'StrictHostKeyChecking=accept-new', command,
  ], {
    action: 'Codespace 内での配信URLの取得確認', signal, timeout: 220000,
  });
  console.log(report.trim());
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
