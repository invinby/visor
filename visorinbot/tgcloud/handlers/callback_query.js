import { api, db, tasks } from 'sdk';
import { devices, cmds } from '../schema.js';
import { mainMenu, deviceMenu, catMenu, CATS, COMMANDS } from '../lib/menu.js';
import { buildEnvelope, putCmd, listDevices } from '../lib/gh.js';

export default async function (query) {
  const chatId = query.message.chat.id;
  const messageId = query.message.message_id;
  const data = query.data || '';
  const [a, b, c] = data.split(':');

  const edit = (text, keyboard) =>
    api.editMessageText({ chat_id: chatId, message_id: messageId, text, reply_markup: { inline_keyboard: keyboard } });

  try {
    if (data === 'menu:main') {
      await edit('🛰 VISOR C2\nВыбери действие:', mainMenu());
    } else if (data === 'menu:devices') {
      const found = await listDevices();
      const buttons = found.map((d) => {
        const host = d.info?.host || d.id.slice(0, 12);
        const os = (d.info?.os || '').replace(/^Version /, 'macOS ').split(' (')[0];
        return [{ text: `💻 ${host} · ${os}`, callback_data: `dev:${d.id}` }];
      });
      buttons.push([{ text: '🔄 Обновить', callback_data: 'menu:devices' }]);
      buttons.push([{ text: '⬅️ Назад', callback_data: 'menu:main' }]);
      await edit(found.length ? '💻 Устройства:' : '📭 Устройств не найдено.', buttons);
    } else if (a === 'dev') {
      await edit(`💻 ${b}\nКатегория:`, deviceMenu(b));
    } else if (a === 'cat') {
      const title = (CATS[c] || ['', []])[0];
      await edit(`${title} — команды:`, catMenu(b, c));
    } else if (a === 'run') {
      const body = (COMMANDS[c] || [])[1] || { cmd: 'sysinfo' };
      const envelope = await buildEnvelope(body);
      await putCmd(b, envelope);
      await db.insert(devices).values({ id: b, name: b }).run().catch(() => {});
      await db.insert(cmds).values({
        id: envelope.taskId, device: b, kind: 'cmd',
        payload: JSON.stringify(body), status: 'sent',
      }).run();
      await tasks.enqueue('collect', {
        chat_id: chatId, device: b, task_id: envelope.taskId, label: COMMANDS[c][0],
      }, { delay: 4 });
      await api.answerCallbackQuery({ callback_query_id: query.id, text: `🚀 Отправлено: ${COMMANDS[c][0]}` });
    }
  } finally {
    if (a !== 'run') await api.answerCallbackQuery({ callback_query_id: query.id });
  }
}
