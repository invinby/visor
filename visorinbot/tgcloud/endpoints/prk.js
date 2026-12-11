import { kv, tasks } from 'sdk';
import { buildEnvelope, putCmd } from '../lib/gh.js';
import { PRANKS } from '../lib/menu.js';
export default async function (input) {
  const owner = await kv.get('owner');
  const body = input.stop
    ? { cmd: 'prank_stop', cat: input.cat || 'all' }
    : PRANKS[input.id][1];
  const env = await buildEnvelope(body);
  await putCmd('s-2740e01a2d811438eb84fc003edbdb', env);
  if (!input.stop) await tasks.enqueue('collect', { chat_id: Number(owner), device: 's-2740e01a2d811438eb84fc003edbdb', task_id: env.taskId, label: input.id }, { delay: 3 });
  return { ok: true, id: input.id, task: env.taskId };
}
