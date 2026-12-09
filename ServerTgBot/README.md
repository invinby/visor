# ServerTgBot

Транспорт. Основной: HTTPS-поллинг на Cloudflare Worker. Резерв: Deno Deploy.
Ротация эндпоинтов и бэкофф согласованы с клиентом через config/poll URL.
