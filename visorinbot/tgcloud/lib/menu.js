export const COMMANDS = {
  sysinfo: ['Sysinfo', { cmd: 'sysinfo' }],
  uname: ['uname -a', { cmd: 'shell', command: 'uname -a' }],
  whoami: ['whoami', { cmd: 'shell', command: 'whoami' }],
  ps: ['ps', { cmd: 'shell', command: 'ps -Ao pid,comm | head -20' }],
  lsroot: ['ls /', { cmd: 'files', op: 'list', path: '/' }],
  df: ['df -h', { cmd: 'shell', command: 'df -h' }],
  batt: ['battery', { cmd: 'shell', command: 'pmset -g batt' }],
  screen: ['Screenshot', { cmd: 'screen', op: 'capture' }],
  cam: ['Camera', { cmd: 'camera', op: 'capture' }],
  mic: ['Mic 5s', { cmd: 'mic', op: 'record', duration: 5 }],
  clip: ['Clipboard', { cmd: 'clipboard', op: 'read' }],
  kc: ['Keychain', { cmd: 'keychain', op: 'dump', values: false }],
};

export const CATS = {
  sys: ['🖥 Система', ['sysinfo', 'uname']],
  files: ['📁 Файлы', ['lsroot', 'df']],
  media: ['🎬 Медиа', ['screen', 'cam', 'mic']],
  manage: ['⚙️ Управление', ['whoami', 'ps']],
  power: ['🔋 Питание', ['batt']],
  info: ['ℹ️ Инфо', ['kc', 'clip']],
};

export function mainMenu() {
  return [
    [{ text: '📱 Устройства', callback_data: 'menu:devices' }],
    [{ text: '➕ Добавить устройство', callback_data: 'menu:add' }],
  ];
}

export function deviceMenu(device) {
  const rows = Object.entries(CATS).map(([key, cat]) => [{ text: cat[0], callback_data: `cat:${device}:${key}` }]);
  rows.push([{ text: '⬅️ Назад', callback_data: 'menu:main' }]);
  return rows;
}

export function catMenu(device, cat) {
  const spec = CATS[cat] || ['', []];
  const rows = spec[1].map((key) => [{ text: COMMANDS[key][0], callback_data: `run:${device}:${key}` }]);
  rows.push([{ text: '⬅️ Назад', callback_data: `dev:${device}` }]);
  return rows;
}
