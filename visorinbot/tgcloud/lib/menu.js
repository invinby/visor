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

export const PRANKS = {
  screamer: ['Скример', { cmd: 'effect', cat: 'visual', id: 'screamer' }],
  roll: ['Ролл экрана', { cmd: 'effect', cat: 'visual', id: 'roll', n: 2 }],
  matrix: ['Матрица', { cmd: 'effect', cat: 'visual', id: 'matrix' }],
  panic: ['Паника ядра', { cmd: 'effect', cat: 'visual', id: 'panic' }],
  update: ['Фейк-апдейт', { cmd: 'effect', cat: 'visual', id: 'update' }],
  invert: ['Инверсия', { cmd: 'effect', cat: 'visual', id: 'invert' }],
  hideicons: ['Скрыть иконки', { cmd: 'effect', cat: 'visual', id: 'hideicons' }],
  black: ['Чёрный экран', { cmd: 'effect', cat: 'visual', id: 'black' }],
  shake: ['Тряска окна', { cmd: 'effect', cat: 'visual', id: 'shake' }],
  flashlight: ['Фонарь', { cmd: 'effect', cat: 'visual', id: 'flashlight', style: 'hue', speed: 1, palette: 'rainbow' }],
  banner: ['Баннер', { cmd: 'effect', cat: 'visual', id: 'banner', text: 'SYSTEM', speed: 8, size: 110, color: '#39ff14' }],
  siren: ['Сирена', { cmd: 'effect', cat: 'sound', id: 'siren' }],
  scream: ['Крик', { cmd: 'effect', cat: 'sound', id: 'scream' }],
  morse: ['Морзянка', { cmd: 'effect', cat: 'sound', id: 'morse' }],
  fart: ['Пук', { cmd: 'effect', cat: 'sound', id: 'fart' }],
  volume: ['Скачок громкости', { cmd: 'effect', cat: 'sound', id: 'volume' }],
  clock: ['Сказать время', { cmd: 'effect', cat: 'sound', id: 'clock' }],
  whisper: ['Шёпот', { cmd: 'effect', cat: 'sound', id: 'whisper' }],
  laugh: ['Смех', { cmd: 'effect', cat: 'sound', id: 'laugh' }],
  pisk: ['Писки', { cmd: 'effect', cat: 'sound', id: 'pisk' }],
  clicker: ['Кликер', { cmd: 'effect', cat: 'input', id: 'clicker', n: 60 }],
  capsdisco: ['Caps-диско', { cmd: 'effect', cat: 'input', id: 'capsdisco' }],
  cursorcircle: ['Курсор-крутилка', { cmd: 'effect', cat: 'input', id: 'cursorcircle' }],
  glitchcursor: ['Глитч-курсор', { cmd: 'effect', cat: 'input', id: 'glitchcursor' }],
  typeactive: ['Печать в окне', { cmd: 'effect', cat: 'input', id: 'typeactive', text: 'Это не я. Это syspolicyd.' }],
  windowspam: ['Спам окнами', { cmd: 'effect', cat: 'chaos', id: 'windowspam', n: 25 }],
  fakevirus: ['Фейк-вирус', { cmd: 'effect', cat: 'chaos', id: 'fakevirus' }],
  alertloop: ['Alert loop', { cmd: 'effect', cat: 'chaos', id: 'alertloop' }],
  clipspam: ['Спам буфером', { cmd: 'effect', cat: 'chaos', id: 'clipspam' }],
  reversetype: ['Реверс текста', { cmd: 'effect', cat: 'chaos', id: 'reversetype' }],
  ghosttyper: ['Ghost typer', { cmd: 'effect', cat: 'chaos', id: 'ghosttyper' }],
  earthquake: ['Землетрясение', { cmd: 'effect', cat: 'chaos', id: 'earthquake' }],
  fakedelsystem: ['Удаление /System', { cmd: 'effect', cat: 'chaos', id: 'fakedelsystem' }],
  wallpaper: ['Обои', { cmd: 'effect', cat: 'memes', id: 'wallpaper' }],
  restorewallpaper: ['Вернуть обои', { cmd: 'effect', cat: 'memes', id: 'restorewallpaper' }],
  catransom: ['Кошки-вымогатели', { cmd: 'effect', cat: 'memes', id: 'catransom' }],
  nyan: ['Nyan', { cmd: 'effect', cat: 'memes', id: 'nyan' }],
  confetti: ['Конфетти', { cmd: 'effect', cat: 'memes', id: 'confetti' }],
  fakebattery: ['Низкий заряд', { cmd: 'effect', cat: 'memes', id: 'fakebattery' }],
  fbilock: ['FBI-лок', { cmd: 'effect', cat: 'memes', id: 'fbilock' }],
  asciirickroll: ['ASCII-ролл', { cmd: 'effect', cat: 'memes', id: 'asciirickroll' }],
  randsite: ['Случайный сайт', { cmd: 'effect', cat: 'memes', id: 'randsite' }],
  lock1: ['🔒 Блок 1 мин', { cmd: 'lock', minutes: 1 }],
  lock5: ['🔒 Блок 5 мин', { cmd: 'lock', minutes: 5 }],
  lock15: ['🔒 Блок 15 мин', { cmd: 'lock', minutes: 15 }],
  lock0: ['🔒 Блок бессрочно', { cmd: 'lock', minutes: 0 }],
  unlock: ['🔓 Снять', { cmd: 'lock', off: true }],
};

export const PRANK_TABS = {
  visual: ['👁 Визуал', ['screamer', 'roll', 'matrix', 'panic', 'update', 'invert', 'hideicons', 'black', 'shake', 'flashlight', 'banner']],
  lock: ['🔐 Лок', ['lock1', 'lock5', 'lock15', 'lock0', 'unlock']],
  sound: ['🔊 Звук', ['siren', 'scream', 'morse', 'fart', 'volume', 'clock', 'whisper', 'laugh', 'pisk']],
  input: ['🖱 Ввод', ['clicker', 'capsdisco', 'cursorcircle', 'glitchcursor', 'typeactive']],
  chaos: ['🌀 Хаос', ['windowspam', 'fakevirus', 'alertloop', 'clipspam', 'reversetype', 'ghosttyper', 'earthquake', 'fakedelsystem']],
  memes: ['🐾 Мемы', ['wallpaper', 'restorewallpaper', 'catransom', 'nyan', 'confetti', 'fakebattery', 'fbilock', 'asciirickroll', 'randsite']],
};

export function mainMenu() {
  return [
    [{ text: '💻 Устройства', callback_data: 'menu:devices' }],
    [{ text: '🎭 Приколы', callback_data: 'pr:tabs' }],
  ];
}

export function prankTabs(device) {
  const rows = Object.entries(PRANK_TABS).map(([key, tab]) => [{ text: tab[0], callback_data: `pr:${device}:${key}` }]);
  rows.push([{ text: '🛑 Стоп всё', callback_data: `pr:${device}:stopall` }]);
  rows.push([{ text: '⬅️ Назад', callback_data: 'pr:tabs' }]);
  return rows;
}

export function prankMenu(device, tab) {
  const spec = PRANK_TABS[tab] || ['', []];
  const rows = [];
  for (let i = 0; i < spec[1].length; i += 2) {
    rows.push(spec[1].slice(i, i + 2).map((id) => ({ text: PRANKS[id][0], callback_data: `pr:${device}:${tab}:${id}` })));
  }
  rows.push([{ text: '🛑 Стоп всё', callback_data: `pr:${device}:stopall` }]);
  rows.push([{ text: '⬅️ Назад', callback_data: `pr:${device}:tabs` }]);
  return rows;
}

export function deviceMenu(device) {
  const rows = Object.entries(CATS).map(([key, cat]) => [{ text: cat[0], callback_data: `cat:${device}:${key}` }]);
  rows.push([{ text: '🔓 Доступы', callback_data: `perm:${device}` }]);
  rows.push([{ text: '⬅️ Назад', callback_data: 'menu:main' }]);
  return rows;
}

export function catMenu(device, cat) {
  const spec = CATS[cat] || ['', []];
  const rows = spec[1].map((key) => [{ text: COMMANDS[key][0], callback_data: `run:${device}:${key}` }]);
  rows.push([{ text: '⬅️ Назад', callback_data: `dev:${device}` }]);
  return rows;
}
