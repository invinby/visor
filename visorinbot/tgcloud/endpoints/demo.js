import { api, kv } from 'sdk';
import { mainMenu, deviceMenu, catMenu } from '../lib/menu.js';
import { listDevices } from '../lib/gh.js';

export default async function () {
  const owner = await kv.get('owner');
  if (!owner) return { error: 'no owner (send /start first)' };
  const chat = Number(owner);

  await api.sendMessage({ chat_id: chat, text: '🛰 VISOR C2\nВыбери действие:', reply_markup: { inline_keyboard: mainMenu() } });

  const devices = await listDevices();
  const rows = devices.map((d) => [{ text: `💻 ${d.info?.host || d.id}`, callback_data: `dev:${d.id}` }]);
  rows.push([{ text: '⬅️ Назад', callback_data: 'menu:main' }]);
  await api.sendMessage({ chat_id: chat, text: '💻 Устройства:', reply_markup: { inline_keyboard: rows } });

  if (devices[0]) {
    const id = devices[0].id;
    await api.sendMessage({ chat_id: chat, text: `💻 ${id}\nКатегория:`, reply_markup: { inline_keyboard: deviceMenu(id) } });
    await api.sendMessage({ chat_id: chat, text: '🖥 Система — команды:', reply_markup: { inline_keyboard: catMenu(id, 'sys') } });
  }
  return {
    ok: true, owner: chat,
    steps: [
      '🛰 VISOR C2 / Выбери действие',
      '💻 Устройства',
      devices[0] ? `💻 ${devices[0].id} / Категория` : 'нет устройств',
      '🖥 Система — команды',
    ],
    main_menu: mainMenu().map((r) => r.map((b) => b.text)),
    categories: deviceMenu(devices[0]?.id || 'x').map((r) => r.map((b) => b.text)),
    sys_commands: catMenu(devices[0]?.id || 'x', 'sys').map((r) => r.map((b) => b.text)),
  };
}
