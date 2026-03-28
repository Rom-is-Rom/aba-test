import {
  getPaywayConfig,
  hmacBase64,
  json,
  parsePaywayJsonResponse,
  reqTimeUtc
} from "./_shared/payway.mjs";

export default async (req) => {
  if (req.method !== "GET") {
    return json({ error: "Method not allowed." }, 405);
  }

  try {
    const url = new URL(req.url);
    const tranId = url.searchParams.get("tranId");

    if (!tranId) {
      return json({ error: "tranId is required." }, 400);
    }

    const { merchantId, apiKey, baseUrl } = getPaywayConfig();
    const reqTime = reqTimeUtc();
    const hash = hmacBase64(reqTime + merchantId + tranId, apiKey);

    const response = await fetch(`${baseUrl}/api/payment-gateway/v1/payments/check-transaction-2`, {
      method: "POST",
      headers: {
        "content-type": "application/json"
      },
      body: JSON.stringify({
        req_time: reqTime,
        merchant_id: merchantId,
        tran_id: tranId,
        hash
      })
    });

    const parsed = await parsePaywayJsonResponse(response);
    return json(parsed, response.ok ? 200 : response.status);
  } catch (error) {
    return json({ error: error.message || "Unable to check payment status." }, 500);
  }
};
