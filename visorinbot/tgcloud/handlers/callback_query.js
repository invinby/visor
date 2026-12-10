import { api, db } from 'sdk';
import { eq } from 'sdk/db';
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
      const rows = await db.select().from(devices).all();
      const buttons = rows.map((d) => [{ text: `📱 ${d.name || d.id}`, callback_data: `dev:${d.id}` }]);
      buttons.push([{ text: '⬅️ Назад', callback_data: 'menu:main' }]);
      await edit(rows.length ? '📱 Устройства:' : '📭 Пока нет устройств.', buttons);
    } else if (data === 'menu:add') {
      const found = await listDevices();
      const buttons = found.map((id) => [{ text: `➕ ${id}`, callback_data: `add:${id}` }]);
      buttons.push([{ text: '⬅️ Назад', callback_data: 'menu:main' }]);
      await edit(found.length ? '➕ Найдены устройства в облаке:' : '📭 В облаке устройств нет.', buttons);
    } else if (a === 'add') {
      await db.insert(devices).values({ id: b, name: b }).run();
      await edit(`✅ ${b} добавлено.`, deviceMenu(b));
    } else if (a === 'dev') {
      await db.update(devices).set({ last_seen: new Date() }).where(eq(devices.id, b)).run();
      await edit(`📱 ${b}\nКатегория:`, deviceMenu(b));
    } else if (a === 'cat') {
      const title = (CATS[c] || ['', []])[0];
      await edit(`${title} — команды:`, catMenu(b, c));
    } else if (a === 'run') {
      const body = (COMMANDS[c] || [])[1] || { cmd: 'sysinfo' };
      const envelope = buildEnvelope(body);
      await putCmd(b, envelope);
      await db.insert(cmds).values({
        id: envelope.taskId, device: b, kind: 'cmd',
        payload: JSON.stringify(body), status: 'sent',
      }).run();
      await api.answerCallbackQuery({ callback_query_id: query.id, text: `🚀 Отправлено: ${COMMANDS[c][0]}` });
    }
  } finally {
    if (a !== 'run') await api.answerCallbackQuery({ callback_query_id: query.id });
  }
}
