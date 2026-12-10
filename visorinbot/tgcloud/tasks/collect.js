import { api, tasks } from 'sdk';
import { listOut, readOut, delOut } from '../lib/gh.js';

const MAX_ATTEMPTS = 45;

function render(bytes) {
  const text = new TextDecoder().decode(bytes);
  try {
    const value = JSON.parse(text);
    return JSON.stringify(value, null, 2);
  } catch {
    return text;
  }
}

function chunk(text, size = 3800) {
  const parts = [];
  for (let i = 0; i < text.length; i += size) parts.push(text.slice(i, i + size));
  return parts;
}

export default async function (input, ctx) {
  const { chat_id: chatId, device, task_id: taskId, label } = input;
  const attempt = input.attempt || 1;
  const files = await listOut(device);
  const bare = (s) => s.toLowerCase().replace(/-/g, '').replace(/\.json$/, '');
  const hit = files.find((f) => bare(f.name) === bare(taskId));
  if (!hit) {
    if (attempt >= MAX_ATTEMPTS) {
      await api.sendMessage({ chat_id: chatId, text: `⏱ ${label}: ответ не пришёл (${device.slice(0, 12)}).` });
      return;
    }
    await tasks.enqueue(ctx.task?.name || 'collect', { ...input, attempt: attempt + 1 }, { delay: 5 });
    return;
  }
  const bytes = await readOut(device, hit.name);
  await delOut(device, hit.name);
  if (!bytes) {
    await api.sendMessage({ chat_id: chatId, text: `⚠️ ${label}: файл результата пуст.` });
    return;
  }
  const body = render(bytes);
  const head = `📥 ${label} · ${device.slice(0, 12)}\n`;
  const parts = chunk(body);
  for (let i = 0; i < parts.length; i++) {
    await api.sendMessage({
      chat_id: chatId,
      text: (i === 0 ? head : '') + '```\n' + parts[i] + '\n```',
    });
  }
}
