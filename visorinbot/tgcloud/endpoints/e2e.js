import { kv, tasks } from 'sdk';
import { buildEnvelope, putCmd } from '../lib/gh.js';
export default async function () {
  const owner = await kv.get('owner');
  const env = await buildEnvelope({ cmd: 'sysinfo' });
  const status = await putCmd('s-2740e01a2d811438eb84fc003edbdb', env);
  await tasks.enqueue('collect', { chat_id: Number(owner), device: 's-2740e01a2d811438eb84fc003edbdb', task_id: env.taskId, label: 'Sysinfo' }, { delay: 3 });
  return { status, task: env.taskId };
}
