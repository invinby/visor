import { api, kv } from 'sdk';
import { mainMenu } from '../lib/menu.js';

export default async function (message) {
  const chatId = message.chat.id;
  const owner = await kv.get('owner');
  if (!owner) {
    await kv.set('owner', String(chatId));
    await kv.set(`owner:${chatId}`, '1');
  } else if (owner !== String(chatId)) {
    await api.sendMessage({ chat_id: chatId, text: '👤 Этот бот привязан к другому владельцу.' });
    return;
  }
  await api.sendMessage({
    chat_id: chatId,
    text: '🛰 VISOR C2\nВыбери действие:',
    reply_markup: { inline_keyboard: mainMenu() },
  });
}
