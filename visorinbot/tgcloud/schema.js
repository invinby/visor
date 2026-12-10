import { table, integer, text, sql } from 'sdk/db';

export const devices = table('devices', {
  id: text('id').primaryKey(),
  name: text('name'),
  last_seen: integer('last_seen', { mode: 'timestamp' }),
  note: text('note'),
});

export const cmds = table('cmds', {
  id: text('id').primaryKey(),
  device: text('device'),
  kind: text('kind'),
  payload: text('payload'),
  status: text('status'),
  created: integer('created', { mode: 'timestamp' }).default(sql`(unixepoch())`),
});
