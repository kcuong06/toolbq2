// ToolBQ Worker - License server + Telegram webhook (JavaScript)

const BOT_TOKEN = "8004316784:AAGXwEjyEOTG2Xc7eQBcuv9oEgFbnvaKv3s";
const ADMIN_ID = "5705746414";

async function sendMessage(chatId, text) {
  const url = `https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`;
  await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ chat_id: chatId, text }),
  });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);

    if (url.pathname === "/tg-webhook") {
      const update = await req.json();
      if (!update.message) return new Response("ok");
      const chatId = String(update.message.chat.id);
      const text = update.message.text || "";

      if (chatId !== ADMIN_ID) {
        await sendMessage(chatId, "❌ Bạn không có quyền.");
        return new Response("ok");
      }

      if (text.startsWith("/newkey")) {
        const parts = text.split(" ");
        if (parts.length < 3) {
          await sendMessage(chatId, "Dùng: /newkey <30d|7d> <maxDevices>");
        } else {
          const duration = parts[1];
          const maxDevices = parseInt(parts[2]) || 1;
          const key = crypto.randomUUID();
          const now = Math.floor(Date.now() / 1000);
          let expire = now;
          if (duration.endsWith("d")) {
            const days = parseInt(duration);
            expire = now + days * 24 * 3600;
          }
          await env.DB.prepare(
            "INSERT INTO licenses (key, expireAt, maxDevices, devices) VALUES (?, ?, ?, ?)"
          ).bind(key, expire, maxDevices, "[]").run();
          await sendMessage(chatId, `✅ Key tạo: ${key}\nHết hạn: ${duration}\nThiết bị: ${maxDevices}`);
        }
      } else if (text.startsWith("/info")) {
        const key = text.split(" ")[1];
        if (!key) {
          await sendMessage(chatId, "Dùng: /info <key>");
        } else {
          const row = await env.DB.prepare("SELECT * FROM licenses WHERE key = ?").bind(key).first();
          if (!row) {
            await sendMessage(chatId, "❌ Key không tồn tại.");
          } else {
            await sendMessage(chatId, `🔑 Key: ${row.key}\nHết hạn: ${new Date(row.expireAt * 1000).toISOString()}\nThiết bị tối đa: ${row.maxDevices}\nĐang dùng: ${row.devices}`);
          }
        }
      } else if (text.startsWith("/revoke")) {
        const key = text.split(" ")[1];
        if (!key) {
          await sendMessage(chatId, "Dùng: /revoke <key>");
        } else {
          await env.DB.prepare("DELETE FROM licenses WHERE key = ?").bind(key).run();
          await sendMessage(chatId, `❌ Key ${key} đã xoá.`);
        }
      } else {
        await sendMessage(chatId, "Lệnh có sẵn: /newkey /info /revoke");
      }
      return new Response("ok");
    }

    if (url.pathname === "/verify" && req.method === "POST") {
      const { key, deviceId } = await req.json();
      if (!key || !deviceId) {
        return new Response(JSON.stringify({ ok: false, error: "Thiếu tham số" }), { headers: { "Content-Type": "application/json" } });
      }
      const row = await env.DB.prepare("SELECT * FROM licenses WHERE key = ?").bind(key).first();
      if (!row) return Response.json({ ok: false, error: "Key không tồn tại" });
      const now = Math.floor(Date.now() / 1000);
      if (row.expireAt < now) return Response.json({ ok: false, error: "Key hết hạn" });
      let devices = JSON.parse(row.devices);
      if (!devices.includes(deviceId)) {
        if (devices.length >= row.maxDevices) return Response.json({ ok: false, error: "Vượt quá số thiết bị" });
        devices.push(deviceId);
        await env.DB.prepare("UPDATE licenses SET devices = ? WHERE key = ?").bind(JSON.stringify(devices), key).run();
      }
      return Response.json({ ok: true });
    }

    return new Response("Hello ToolBQ Worker!");
  },
};
