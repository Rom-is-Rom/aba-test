import crypto from "node:crypto";

const DEFAULT_BASE_URL = "https://checkout-sandbox.payway.com.kh";

export function getPaywayConfig() {
  const merchantId = process.env.PAYWAY_MERCHANT_ID;
  const apiKey = process.env.PAYWAY_API_KEY;
  const baseUrl = process.env.PAYWAY_BASE_URL || DEFAULT_BASE_URL;

  if (!merchantId) {
    throw new Error("Missing PAYWAY_MERCHANT_ID environment variable.");
  }

  if (!apiKey) {
    throw new Error("Missing PAYWAY_API_KEY environment variable.");
  }

  return { merchantId, apiKey, baseUrl };
}

export function json(data, status = 200) {
  return new Response(JSON.stringify(data, null, 2), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store"
    }
  });
}

export function formatAmount(value, currencyCode) {
  if (currencyCode === "KHR") {
    return String(Math.round(Number(value)));
  }

  return Number(value).toFixed(2);
}

export function newTranId() {
  const now = new Date();
  const parts = [
    String(now.getUTCFullYear()).slice(-2),
    String(now.getUTCMonth() + 1).padStart(2, "0"),
    String(now.getUTCDate()).padStart(2, "0"),
    String(now.getUTCHours()).padStart(2, "0"),
    String(now.getUTCMinutes()).padStart(2, "0"),
    String(now.getUTCSeconds()).padStart(2, "0")
  ];
  const random = Math.floor(Math.random() * 9000) + 1000;
  return `t${parts.join("")}${random}`;
}

export function reqTimeUtc() {
  const now = new Date();
  const parts = [
    String(now.getUTCFullYear()).padStart(4, "0"),
    String(now.getUTCMonth() + 1).padStart(2, "0"),
    String(now.getUTCDate()).padStart(2, "0"),
    String(now.getUTCHours()).padStart(2, "0"),
    String(now.getUTCMinutes()).padStart(2, "0"),
    String(now.getUTCSeconds()).padStart(2, "0")
  ];
  return parts.join("");
}

export function toBase64(text) {
  return Buffer.from(text, "utf8").toString("base64");
}

export function hmacBase64(message, key) {
  return crypto.createHmac("sha512", key).update(message, "utf8").digest("base64");
}

export function newItems(label, amountText) {
  const safeLabel = (label || "ABA Payment").replace(/"/g, '\\"');
  const payload = `[{"name":"${safeLabel}","quantity":1,"price":${amountText}}]`;
  return toBase64(payload);
}

export async function parsePaywayJsonResponse(response) {
  const text = await response.text();

  try {
    return JSON.parse(text);
  } catch {
    return {
      error: "Unexpected non-JSON response from PayWay.",
      raw: text
    };
  }
}
