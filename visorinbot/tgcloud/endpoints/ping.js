export default async function (input, ctx) {
  return { pong: true, user: ctx.initData?.user?.id ?? null };
}
