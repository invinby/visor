import { putCmd, buildEnvelope } from '../lib/gh.js';

export default async function (input, ctx) {
  if (input && input.probe) {
    const envelope = await buildEnvelope({ cmd: 'sysinfo' });
    const status = await putCmd('probe', envelope);
    return { probe: true, put_status: status, task: envelope.taskId };
  }
  return { pong: true, user: ctx.initData?.user?.id ?? null };
}
